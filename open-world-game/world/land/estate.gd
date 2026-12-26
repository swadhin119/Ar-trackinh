class_name Estate
extends Node3D
## Land and houses of the player. He buys the ground in front of him nearly everywhere outside, chooses a house
## for it and gives it a name. It is his refuge: he heals there and wakes up there when he was hurt.

signal changed
signal message(text: String)

const SAVE_PATH := "user://land.cfg"
const MOST := 6
const LAND_COST := 1500
const AHEAD := 13.0
const ROOM := 34.0  # metres between two houses
const CLEAR := OwnHouse.HALF_PLOT * 1.35  # radius without trees
const FLOOR := 0.45  # above the highest corner
const STEEP := 3.6  # metres between the highest and the lowest corner of the house

@export var hero: Hero
@export var garage: Garage
@export var life: Life

var houses: Array[OwnHouse] = []

## Houses of friends in the game: number of the friend -> what he sent, with his colour.
var _shared := {}
## [number of the friend, house, colour]
var guests: Array[Array] = []
var _to_build: Array[Array] = []

var _terrain: Terrain
var _still := 0.0
var _next := 0.0
var _good := false
var _was_at := Vector3.INF
var _draft: OwnHouse
var _heal := 0.0


func _enter_tree() -> void:
	Plants.clearings.clear()
	for plot in _load():
		Plants.clearings.append(Vector3(plot.x, plot.z, CLEAR))


func _ready() -> void:
	add_to_group(&"estate")
	add_to_group(&"usable")
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	for plot in _load():
		_add(plot, plot.style)


static func _load() -> Array[Dictionary]:
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	var plots: Array[Dictionary] = []
	for section in file.get_sections():
		var at := [file.get_value(section, "x", NAN), file.get_value(section, "z", NAN), file.get_value(section, "turn", 0.0)]
		if at.all(func(v: Variant) -> bool: return v is float and is_finite(v)) and plots.size() < MOST:
			plots.append({x = at[0], z = at[1], turn = at[2], style = HouseStyle.read(file.get_value(section, "style", {}))})
	return plots


func save() -> void:
	var file := ConfigFile.new()
	for i in houses.size():
		var section := "plot%d" % i
		file.set_value(section, "x", houses[i].position.x)
		file.set_value(section, "z", houses[i].position.z)
		file.set_value(section, "turn", houses[i].rotation.y)
		file.set_value(section, "style", houses[i].style)
	file.save(SAVE_PATH)


func _add(plot: Dictionary, style: Dictionary) -> OwnHouse:
	var house := _raise(plot, style)
	houses.append(house)
	return house


func _raise(plot: Dictionary, style: Dictionary) -> OwnHouse:
	var house := OwnHouse.new()
	var there := Transform3D(Basis(Vector3.UP, plot.turn), Vector3(plot.x, 0.0, plot.z))
	house.transform = there
	house.position.y = _heights(there).y + FLOOR
	house.ground = func(x: float, z: float) -> float:
		var at := there * Vector3(x, 0.0, z)
		return _terrain.height_at(at.x, at.z) - house.position.y
	add_child(house)
	var day: DayNight = get_tree().get_first_node_in_group(&"day_night")
	house.night = day.night_amount() if day else 0.0
	house.build(style)
	return house


func _clear(x: float, z: float, on: bool) -> void:
	for plants: Plants in get_tree().get_nodes_in_group(&"plants"):
		if on:
			plants.cut(Vector3(x, z, CLEAR))
		else:
			plants.grow(Vector3(x, z, CLEAR))


## Lowest and highest ground below the house.
func _heights(there: Transform3D) -> Vector2:
	var low := INF
	var high := -INF
	for x: float in [-1.0, -0.33, 0.33, 1.0]:
		for z: float in [-7.5, -4.0, 0.0, 3.5]:
			var at := there * Vector3(x * 7.6, 0.0, z)
			var y := _terrain.height_at(at.x, at.z)
			low = minf(low, y)
			high = maxf(high, y)
	return Vector2(low, high)


func at(where: Vector3) -> OwnHouse:
	for house in houses:
		var place := house.to_local(where)
		if absf(place.x) < OwnHouse.HALF_PLOT and absf(place.z) < OwnHouse.HALF_PLOT + 1.5 and absf(place.y) < 12.0:
			return house
	return null


# ---------------------------------------------------------------- friends

## All his houses, for the devices of friends.
func pack() -> Array:
	var plots := []
	for house in houses:
		if house != _draft:
			plots.append([house.position.x, house.position.z, house.rotation.y, house.style])
	return plots


## The houses of a friend, as they came from his device. Nothing in it is trusted.
func share(peer: int, plots: Array, color: Color) -> void:
	var good: Array[Dictionary] = []
	for plot: Variant in plots.slice(0, MOST):
		if plot is Array and plot.size() == 4 and plot.slice(0, 3).all(func(v: Variant) -> bool: return v is float and is_finite(v) and absf(v) < 10000.0):
			var clean := {x = plot[0], z = plot[1], turn = plot[2], style = HouseStyle.read(plot[3]), color = color}
			if _is_good_ground(clean):
				good.append(clean)
	var old: Array = _shared.get(peer, [])
	if old == good:
		return
	_shared[peer] = good
	_take_down(peer, good)
	_queue(peer)


## He has left.
func unshare(peer: int) -> void:
	if _shared.erase(peer):
		_take_down(peer, [])
		_to_build = _to_build.filter(func(entry: Array) -> bool: return entry[0] != peer)
		_share_again()


## Removes what is not among `plots` any more.
func _take_down(peer: int, plots: Array) -> void:
	for guest in guests.duplicate():
		if guest[0] == peer and guest[2] not in plots:
			guests.erase(guest)
			var house: OwnHouse = guest[1]
			remove_child(house)
			house.queue_free()
			_clear(house.position.x, house.position.z, false)


func _share_again() -> void:
	for peer: int in _shared:
		_queue(peer)


func _queue(peer: int) -> void:
	_to_build = _to_build.filter(func(entry: Array) -> bool: return entry[0] != peer)
	for plot: Dictionary in _shared[peer]:
		if not guests.any(func(guest: Array) -> bool: return guest[0] == peer and guest[2] == plot):
			_to_build.append([peer, plot])


## One at a time, so that nothing stutters. Where this player has a house of his own, only that is shown.
func _build_next() -> void:
	var entry: Array = _to_build.pop_front()
	var plot: Dictionary = entry[1]
	var where := Vector3(plot.x, 0.0, plot.z)
	if _is_taken(where, ROOM - 1.0):
		return
	var vehicles: Array = garage.cars.values()
	if garage.ride():
		vehicles.append(garage.ride())
	if vehicles.any(func(vehicle: Node3D) -> bool: return Road.flat(vehicle.global_position).distance_to(Road.flat(where)) < CLEAR):
		_to_build.append(entry)  # not on top of a car: later
		return
	_clear(plot.x, plot.z, true)
	var house := _raise(plot, plot.style)
	guests.append([entry[0], house, plot])
	var at_home := house.to_local(hero.global_position)
	if not garage.ride() and absf(at_home.x) < CLEAR and absf(at_home.z) < CLEAR and absf(at_home.y) < 8.0:
		var door := house.to_global(Vector3(0.0, 0.0, OwnHouse.HALF_PLOT + 2.0))
		door.y = _terrain.height_at(door.x, door.z) + 0.2
		hero.stand_up(door, house.rotation.y)


# ---------------------------------------------------------------- buying

func _plot() -> Dictionary:
	var turn := hero.model.global_rotation.y
	var middle := hero.global_position + Vector3(sin(turn), 0.0, cos(turn)) * AHEAD
	return {x = middle.x, z = middle.z, turn = turn + PI}


func _is_taken(where: Vector3, room: float) -> bool:
	return houses.any(func(house: OwnHouse) -> bool: return Road.flat(house.position).distance_to(Road.flat(where)) < room) \
			or guests.any(func(guest: Array) -> bool: return Road.flat(guest[1].position).distance_to(Road.flat(where)) < room)


## Is it free, fairly level ground, away from roads and water?
func can_build(plot: Dictionary) -> bool:
	return _is_good_ground(plot) and not _is_taken(Vector3(plot.x, 0.0, plot.z), ROOM) and not _is_built_up(plot)


func _is_good_ground(plot: Dictionary) -> bool:
	var where := Vector3(plot.x, 0.0, plot.z)
	var bounds := absf(where.x) < 470.0 and absf(where.z) < 470.0
	if where.x > Terrain.HALF:
		bounds = Lands.city_distance(where.x, where.z) > 16.0 and Rect2(560.0, -970.0, 2970.0, 3980.0).has_point(Vector2(where.x, where.z))
	if not bounds or City.distance(where) < 20.0 or River.distance(where) < 18.0 and absf(where.x) < Terrain.HALF or MilitaryBase.contains(where):
		return false
	var there := Transform3D(Basis(Vector3.UP, plot.turn), where)
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var spot := there * Vector3(x * 13.0, 0.0, z * 13.0)
			if Road.is_paved(spot) or MilitaryBase.contains(spot) or _road(spot) < 7.5:
				return false
			if _terrain.water_level(spot.x, spot.z) > _terrain.height_at(spot.x, spot.z) - 0.3:
				return false
	for bank in BankSites.PLACES:
		if (bank.at as Vector2).distance_to(Road.flat(where)) < 34.0:
			return false
	if Road.flat(where).length() < 34.0 or where.distance_to(Lands.camp() * Vector3(1, 0, 1)) < 45.0:
		return false
	var heights := _heights(there)
	return heights.y - heights.x <= STEEP


## Trees do not matter, they are felled.
func _is_built_up(plot: Dictionary) -> bool:
	var there := Transform3D(Basis(Vector3.UP, plot.turn), Vector3(plot.x, 0.0, plot.z))
	var heights := _heights(there)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(21.0, 6.0, 21.0)
	query.transform = there.translated(Vector3.UP * (heights.y + 4.2))
	query.collision_mask = 1
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 16):
		if not (hit.collider is StaticBody3D and (hit.collider.get_parent() is Terrain or hit.collider.get_parent() is Lands or hit.collider.get_parent() is Plants)):
			return true
	return false


static func _road(where: Vector3) -> float:
	if where.x > Terrain.HALF:
		return Lands.road_distance(where.x, where.z)
	return absf(Road.distances().get_pixel(clampi(int(where.x + 512.0), 0, 1023), clampi(int(where.z + 512.0), 0, 1023)).r)


func offer() -> String:
	if garage.ride() or life.is_down or _draft:
		return ""
	if at(hero.global_position):
		return "HOUSE"
	return "BUY LAND" if _good and _still > 1.0 else ""


func use() -> void:
	var studio: Studio = get_tree().get_first_node_in_group(&"studio")
	var house := at(hero.global_position)
	if house:
		studio.open_house(house, false)
		return
	if houses.size() >= MOST:
		message.emit("You own %d plots. That is all one can have." % MOST)
		return
	var plot := _plot()
	if not can_build(plot):
		return
	_clear(plot.x, plot.z, true)
	_draft = _add(plot, HouseStyle.usual())
	studio.open_house(_draft, true)


## The player has decided. An empty style: he does not want it.
func settle(house: OwnHouse, was: Dictionary, now: Dictionary) -> void:
	var is_new := house == _draft
	_draft = null
	_good = false
	_next = 0.0
	var cost := price(was, now, is_new) if now else 0
	var bought: bool = not now.is_empty() and life.pay(cost)
	if bought:
		if is_new:
			Plants.clearings.append(Vector3(house.position.x, house.position.z, CLEAR))
			message.emit("This land is yours now.")
		house.build(now)
		save()
	elif is_new:
		houses.erase(house)
		remove_child(house)
		house.queue_free()
		_clear(house.position.x, house.position.z, false)
		_share_again()  # one of a friend may have waited for this place
	else:
		house.build(was)
	changed.emit()


static func price(was: Dictionary, now: Dictionary, is_new: bool) -> int:
	return LAND_COST + HouseStyle.worth(now) if is_new else HouseStyle.price(was, now)


## Where he wakes up, closest first.
func doors() -> Array[Vector3]:
	var places: Array[Vector3] = []
	for house in houses:
		if house != _draft:
			places.append(house.to_global(Vector3(0.0, 0.1, OwnHouse.BACK + 0.5)))
	return places


func _physics_process(delta: float) -> void:
	var here := hero.global_position
	_still = _still + delta if here.distance_to(_was_at) < 0.03 else 0.0
	_was_at = here
	if _to_build:
		_build_next()
	for house: OwnHouse in houses + guests.map(func(guest: Array) -> OwnHouse: return guest[1]):
		house.swing(delta, not garage.ride() and here.distance_to(house.to_global(Vector3(0.0, 0.0, OwnHouse.BACK + house.size().y / 2.0))) < 2.6)
		if life.health < Life.MOST and not life.is_down and house.holds(here) and _heal <= 0.0:
			_heal = 0.25
			life.heal(2.0)
	_heal -= delta
	_next -= delta
	if _next < 0.0 and _still > 0.6 and not garage.ride():
		_next = 1.0
		_good = absf(here.y - _terrain.height_at(here.x, here.z)) < 0.5 and can_build(_plot())
	elif _still == 0.0:
		_good = false
		_next = 0.0
