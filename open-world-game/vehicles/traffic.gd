class_name Traffic
extends Node3D
## Cars that drive along the road around the player. Those left behind come back out of sight
## farther ahead, so a handful is enough for the whole world. They keep their distance, wait for
## people, honk, pass what blocks their lane, and turn into ordinary cars when somebody hits them
## or gets in.

const FILES: Array[String] = ["toyota_supra_a91", "dodge_charger_ev", "lamborghini_aventador", "kuhl_supra", "ferrari_daytona_sp3"]
const COLORS: Array[Color] = [Color(0.62, 0.08, 0.07), Color(0.8, 0.8, 0.78), Color(0.1, 0.2, 0.45), Color(0.42, 0.44, 0.46),
		Color(0.06, 0.28, 0.2), Color(0.75, 0.6, 0.35), Color(0.8, 0.35, 0.06), Color(0.25, 0.45, 0.6)]
## Number of cars per level of detail (settings).
const COUNTS: Array[int] = [4, 6, 8, 10]
## And in the cities, where nobody wants empty streets.
const CITY_COUNTS: Array[int] = [8, 11, 15, 20]
const FAR := 240.0  # cars farther away than this are taken back
const NEW_FROM := 110.0  # new ones appear beyond this distance, or beyond SEEN_FROM in front of the camera
const SEEN_FROM := 185.0
## In a city houses hide what comes and goes, so its cars stay closer: more to see for the same work.
const CITY_CLOSER := 0.7
const ACCELERATION := 2.4
const BRAKING := 4.0
const THINK := 3  # physics frames
const NEAR := 45.0
const WAIT_GAP := 6.0  # left in front of an obstacle, enough to steer around it


class Ride:
	var car: Car
	var way := 1.0  # 1: along the road's points, -1: against them
	var s := 0.0
	var side := 0.0
	var aim := 0.0  # where `side` is going
	var speed := 0.0
	var cruise := 11.0
	var yaw := 0.0
	var waited := 0.0
	var passing: Node3D
	var is_parked := false
	var loose := 0.0  # seconds since it stopped being part of the traffic
	var id := 0
	var look := 0  # index into FILES
	var tint := -1  # index into COLORS
	# Only when a friend's device runs the traffic: where the car is there.
	var there_s := 0.0
	var there := Transform3D.IDENTITY
	var is_loose := false
	var reported := 0.0
	var owed := 0.0  # seconds since it was last set on the ground


class Thing:
	var node: Node3D
	var ride: Ride
	var s := 0.0
	var side := 0.0
	var speed := 0.0  # along the road's points
	var half_width := 0.35
	var half_length := 0.35


@export var hero: Hero

var rides: Array[Ride] = []
var count := -1  # wanted; -1: as many as the settings say

var _models: Array[CarModel] = []
var _names: Array[String] = []
var _thread: Thread
var _places := {}  # node -> s, to find it again quickly
var _next_look := 0.0
var _beat := 0
var _aside := {}  # node -> beats until it is looked at again; it is far from any road
var _terrain: Terrain
var _started := false
var _closer := 1.0
## True while a friend hosts: his device decides, this one only shows.
var _remote := false
var _next_id := 1
var _gone := {}  # ids of cars that this player has taken
var _strays: Array[Car] = []  # those cars


func _ready() -> void:
	add_to_group(&"traffic")
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	var parked := ParkedCars.new()
	parked.name = "Parked"
	parked.traffic = self
	parked.hero = hero
	add_child(parked)
	_thread = Thread.new()
	_thread.start(_load_models, Thread.PRIORITY_LOW)


func _exit_tree() -> void:
	while _thread and _thread.is_alive():
		RenderingServer.force_sync()  # the thread may be waiting for the renderer
		OS.delay_msec(5)
	if _thread:
		_thread.wait_to_finish()


## Runs in the thread.
func _load_models() -> void:
	for file in FILES:
		var model := CarModel.ready_made("res://cars/%s.glb" % file)
		if model:
			_add_model.call_deferred(model, file)


func _add_model(model: CarModel, file: String) -> void:
	_models.append(model)
	_names.append(file)


func _physics_process(delta: float) -> void:
	if _thread and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null
	if _remote:
		_show_remote(delta)
		return
	_next_look -= delta
	if _next_look <= 0.0 and _models.size() == (FILES.size() if _thread else _models.size()):
		_next_look = 0.25
		_keep_up()
	if rides.is_empty():
		return
	# All cars move in every frame, but they look around and think only in every third.
	_beat = (_beat + 1) % THINK
	var things: Array[Thing] = []
	var movers: Array[Car] = []
	if _beat == 0:
		things = _things()
	elif _beat == 1:
		for car: Car in get_tree().get_nodes_in_group(&"cars"):
			if car.puppet or not car.autopilot and not car.freeze:
				movers.append(car)
	for ride in rides:
		if not ride.car.autopilot:
			_rest(ride, delta)
			continue
		if movers and _is_hit(ride, movers):
			ride.car.release(ride.speed, true)
			ride.loose = 0.0
			continue
		if _beat == 0:
			_drive(ride, things, delta * THINK)
		_move(ride, delta)


## Those far away are set on the ground only in every third frame, and slide straight on in between.
func _move(ride: Ride, delta: float) -> void:
	ride.owed += delta
	if (_beat + ride.id) % THINK and ride.car.global_position.distance_squared_to(hero.global_position) > NEAR * NEAR:
		ride.car.global_position += ride.car.global_basis.z * ride.speed * delta
		return
	_place(ride, ride.owed)
	ride.owed = 0.0


# ---------------------------------------------------------------- coming and going

## Where all players are.
func _viewers() -> Array[Vector3]:
	var places: Array[Vector3] = [hero.global_position]
	for friend: Friend in get_tree().get_nodes_in_group(&"friends"):
		if friend.is_here():
			places.append(friend.place())
	return places


func _distance(place: Vector3) -> float:
	var least := INF
	for viewer in _viewers():
		least = minf(least, viewer.distance_to(place))
	return least


## Brings the number of cars to what it should be and moves those left behind.
func _keep_up() -> void:
	var in_city := is_city(hero.global_position)
	_closer = CITY_CLOSER if in_city else 1.0
	var wanted := count if count >= 0 else ceili((CITY_COUNTS if in_city else COUNTS)[Graphics.values.detail] * Graphics.bustle())
	# Players that are together share the traffic, those elsewhere get their own.
	var spots: Array[Vector3] = []
	for viewer in _viewers():
		if spots.all(func(spot: Vector3) -> bool: return spot.distance_to(viewer) > FAR * 0.7):
			spots.append(viewer)
	var most := wanted * spots.size() + rides.filter(func(ride: Ride) -> bool: return ride.is_parked).size()
	for i in range(rides.size() - 1, -1, -1):
		var ride := rides[i]
		var away := _distance(ride.car.global_position)
		var useless := away > FAR * (_closer + 0.1) or ride.car.is_wrecked and ride.loose > 20.0 and away > 50.0 or not ride.is_parked and rides.size() > most and (away > 60.0 or count == 0)
		if useless and ride.car.driver == null:
			rides.remove_at(i)
			ride.car.queue_free()
	for ride in rides:
		ride.car.set_heard(ride.car.global_position.distance_to(spots[0]) < 60.0)
	var enough := true
	for spot in spots:
		var near := rides.filter(func(ride: Ride) -> bool: return not ride.is_parked and ride.car.global_position.distance_to(spot) < FAR * _closer).size()
		if near < wanted and rides.size() < most and _models:
			var ride := _free_spot(spot)
			if ride:
				_add(ride)
				enough = false
	_started = _started or enough


static func is_city(place: Vector3) -> bool:
	return City.distance(place) < 30.0 or place.x > Terrain.HALF and (Lands.city_distance(place.x, place.z) < 40.0 or Road.loop_of(Road.nearest_s(place)) == Road.MADRID)


## A new ride somewhere on the road where nobody sees it appear, or null.
func _free_spot(center: Vector3) -> Ride:
	var camera := get_viewport().get_camera_3d()
	var ways := Road.ways_near(center)
	var here: int = ways[randi() % ways.size()]
	var loop := Road.loop_of(here)
	for attempt in 12:
		var i := loop * Road.CITY + randi() % Road.count(loop)
		if loop >= Road.HIGHWAY:  # long roads: not far from here
			i = int(Road.around(here + randi_range(20, 115) * (1 if randf() < 0.5 else -1)))
		var place := Road.point(i)
		var away := place.distance_to(center)
		var seen := camera != null and (place - camera.global_position).dot(-camera.global_basis.z) > 0.0
		var nearest := 45.0 if not _started else (SEEN_FROM if seen else NEW_FROM) * _closer
		if minf(away, _distance(place)) < nearest or away > FAR * _closer - 15.0:
			continue
		var ride := Ride.new()
		ride.way = 1.0 if randf() < 0.5 else -1.0
		ride.s = i
		var free := true
		for other in rides:
			free = free and (other.way != ride.way or absf(Road.way(ride.s, other.s)) > 25.0)
		if free:
			return ride
	return null


func _add(ride: Ride) -> void:
	# The model that is out least often.
	var used := {}
	for other in rides:
		used[other.car.model] = used.get(other.car.model, 0) + 1
	var pick := randi() % _models.size()
	for i in _models.size():
		if used.get(_models[i], 0) < used.get(_models[pick], 0):
			pick = i
	ride.tint = randi() % COLORS.size()
	ride.look = FILES.find(_names[pick])
	ride.id = _next_id
	_next_id = _next_id % 60000 + 1
	ride.cruise = randf_range(9.5, 13.5)
	ride.speed = ride.cruise * 0.8
	ride.side = _lane(ride)
	ride.aim = ride.side
	var ahead := Road.heading(ride.s) * ride.way
	ride.yaw = atan2(ahead.x, ahead.z)
	_make(ride, _models[pick])
	_place(ride, 0.0)
	ride.car.reset_physics_interpolation()
	rides.append(ride)


func _make(ride: Ride, model: CarModel) -> void:
	ride.car = Car.create(model)
	ride.car.source = "res://cars/%s.glb" % FILES[ride.look]
	ride.car.tint = ride.tint
	if ride.tint >= 0:
		ride.car.paint(COLORS[ride.tint])
	add_child(ride.car)
	ride.car.night = get_tree().get_first_node_in_group(&"day_night").night_amount()
	for blob: Node3D in ride.car.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0
	ride.car.start_autopilot()


func _lane(ride: Ride) -> float:
	return -Road.LANE * ride.way


## A parked car that somebody may get into, see ParkedCars. It belongs to the traffic, but does not drive.
func add_parked(model: int, tint: int, at: Transform3D) -> Ride:
	var ride := Ride.new()
	var place := Road.locate(at.origin)
	ride.s = place.x
	ride.side = place.y
	ride.way = 1.0 if at.basis.z.dot(Road.heading(place.x)) > 0.0 else -1.0
	ride.is_parked = true
	ride.tint = tint
	ride.look = FILES.find(_names[model])
	ride.id = _next_id
	_next_id = _next_id % 60000 + 1
	_make(ride, _models[model])
	ride.car.follow(at, 0.0, 0.0, 0.0)
	ride.car.reset_physics_interpolation()
	ride.car.release(0.0)
	if _remote:
		_strays.append(ride.car)  # the host does not know it, so it is this player's own
	else:
		rides.append(ride)
	return ride


func holds(ride: Ride) -> bool:
	return is_instance_valid(ride.car) and (rides.has(ride) or _strays.has(ride.car))


func take_back(ride: Ride) -> void:
	rides.erase(ride)
	_strays.erase(ride.car)
	ride.car.queue_free()


# ---------------------------------------------------------------- driving

## Everything that can be in the way, in road coordinates.
func _things() -> Array[Thing]:
	var things: Array[Thing] = []
	for ride in rides:
		if ride.car.autopilot:
			var thing := Thing.new()
			thing.node = ride.car
			thing.ride = ride
			thing.s = ride.s
			thing.side = ride.side
			thing.speed = ride.speed * ride.way
			thing.half_width = ride.car.model.size.x / 2.0
			thing.half_length = ride.car.model.size.z / 2.0
			things.append(thing)
	var known := {}
	var aside := {}
	var others: Array[Node] = get_tree().get_nodes_in_group(&"people")
	others.append_array(get_tree().get_nodes_in_group(&"cars"))
	for node: Node3D in others:
		var car := node as Car
		if car and car.autopilot and not car.puppet or node is Hero and not node.model.visible:
			continue
		var rest: int = _aside.get(node, 0)
		if rest > 0:
			aside[node] = rest - 1
			continue
		var place := Road.locate(node.global_position, _places.get(node, -1.0))
		if absf(place.y) > 28.0:
			aside[node] = 7
		known[node] = place.x
		if absf(place.y) > 7.0:
			continue
		var thing := Thing.new()
		thing.node = node
		thing.s = place.x
		thing.side = place.y
		var along := Road.heading(place.x)
		thing.speed = (car.motion() if car else (node as CharacterBody3D).velocity).dot(along)
		if car:
			# A car standing across the road takes up its length.
			var turned := absf(car.global_basis.z.dot(along))
			var half := car.model.size / 2.0
			thing.half_width = lerpf(half.z, half.x, turned)
			thing.half_length = lerpf(half.x, half.z, turned)
		things.append(thing)
	_places = known
	_aside = aside
	return things


func _drive(ride: Ride, things: Array[Thing], delta: float) -> void:
	var half := ride.car.model.size / 2.0
	var limit := ride.cruise
	# Slower through bends.
	var bend := Road.heading(ride.s).angle_to(Road.heading(ride.s + 8.0 * ride.way)) / (8.0 * Road.step(ride.s))
	limit = minf(limit, sqrt(2.2 / maxf(bend, 0.001)))
	if ride.passing:
		limit = 5.0

	var blocker: Thing
	var room := INF
	var beside := false
	var past := true
	for thing in things:
		if thing.ride == ride:
			continue
		var ahead := Road.way(ride.s, thing.s) * ride.way
		var gap := ahead - half.z - thing.half_length
		if thing.node == ride.passing:
			past = ahead < -(half.z + thing.half_length + 1.5)
			continue
		var clearance := half.x + thing.half_width + (0.45 if thing.node is Hero else 0.3)
		if thing.node is Hero and absf(ahead) < half.z + 2.0 and absf(thing.side - ride.side) < half.x + 1.9 and ride.speed < 2.0:
			beside = true  # somebody wants to get in
		if ahead < 0.0 or gap > 60.0:
			continue
		var low := minf(ride.side, ride.aim) - clearance
		var high := maxf(ride.side, ride.aim) + clearance
		if thing.side > low and thing.side < high and gap < room:
			room = gap
			blocker = thing
	if ride.passing and (past or not is_instance_valid(ride.passing)):
		ride.passing = null
		ride.aim = _lane(ride)

	var push := ACCELERATION * (1.0 - pow(ride.speed / maxf(limit, 0.5), 4.0))
	if blocker:
		var closing := ride.speed - blocker.speed * ride.way
		var keep := 2.0 if blocker.ride else WAIT_GAP
		var wish := keep + maxf(ride.speed * 1.1 + ride.speed * closing / (2.0 * sqrt(ACCELERATION * BRAKING)), 0.0)
		push -= ACCELERATION * pow(wish / maxf(room, 0.2), 2.0)
	ride.speed = maxf(ride.speed + clampf(push, -9.0, ACCELERATION) * delta, 0.0)
	if beside or blocker and room < 0.6:
		ride.speed = 0.0

	if ride.speed < 0.4 and blocker and blocker.ride == null and not beside:
		var before := ride.waited
		ride.waited += delta
		if ride.waited > 2.5 and fmod(ride.waited, 5.0) < fmod(before, 5.0) or before <= 2.5 and ride.waited > 2.5:
			ride.car.honk()
		if ride.waited > 3.5 and absf(blocker.speed) < 0.3:
			_try_to_pass(ride, blocker, things)
	elif ride.speed > 2.0:
		ride.waited = 0.0


## Steers around whatever blocks the lane, on the side of the middle line, if nobody is coming.
func _try_to_pass(ride: Ride, blocker: Thing, things: Array[Thing]) -> void:
	var half := ride.car.model.size / 2.0
	var aim := blocker.side + ride.way * (half.x + blocker.half_width + 0.6)
	if aim * ride.way > Road.HALF_WIDTH - half.x + 0.3:
		return
	for thing in things:
		var ahead := Road.way(ride.s, thing.s) * ride.way
		if thing.ride == ride or thing == blocker or ahead < 0.0 or ahead > 75.0:
			continue
		if absf(thing.side - aim) < half.x + thing.half_width + 0.3 and (thing.speed * ride.way < 0.0 or ahead < 25.0):
			return
	ride.passing = blocker.node
	ride.aim = aim
	ride.waited = 0.0


## Moves the car on and sets it on the ground.
func _place(ride: Ride, delta: float) -> void:
	ride.s = Road.around(ride.s + ride.speed * ride.way * delta / Road.step(ride.s))
	var before := ride.side
	ride.side = move_toward(ride.side, ride.aim, minf(ride.speed * 0.6, absf(ride.aim - ride.side) * 1.2 + 0.2) * delta)
	var ahead := Road.heading(ride.s) * ride.way
	if delta > 0.0 and ride.speed > 0.3:
		ahead += Road.heading(ride.s).cross(Vector3.UP) * (ride.side - before) / (ride.speed * delta)
	var yaw := lerp_angle(ride.yaw, atan2(ahead.x, ahead.z), 1.0 - exp(-minf(ride.speed, 6.0) * 1.2 * delta) if delta > 0.0 else 1.0)
	var steer := 0.0
	if delta > 0.0 and ride.speed > 0.5:
		steer = clampf(angle_difference(ride.yaw, yaw) / delta / ride.speed * ride.car.model.size.z * 0.6, -0.5, 0.5)
	ride.yaw = yaw
	var middle := Road.at(ride.s, ride.side)
	var front := Vector3(sin(yaw), 0.0, cos(yaw)) * ride.car.model.size.z * 0.32
	var right := front.cross(Vector3.UP).normalized() * ride.car.model.size.x * 0.4
	var on_deck := middle.y > Lands.DECK - 0.1 and Road.loop_of(ride.s) == Road.DESERT
	var ends: Array[Vector3] = []
	for corner: Vector3 in [middle + front, middle - front, middle + right, middle - right]:
		ends.append(Vector3(corner.x, middle.y + 0.06 if on_deck else _terrain.height_at(corner.x, corner.z), corner.z))
	var nose := (ends[0] - ends[1]).normalized()
	var up := (ends[2] - ends[3]).cross(nose).normalized()
	middle.y = (ends[0].y + ends[1].y) / 2.0
	ride.car.follow(Transform3D(Basis(up.cross(nose), up, nose), middle), ride.speed, steer, delta)


# ---------------------------------------------------------------- crashes

## Is a car that moves freely about to touch this one? It gets real physics just before.
func _is_hit(ride: Ride, movers: Array[Car]) -> bool:
	for car in movers:
		if car == ride.car or car.global_position.distance_squared_to(ride.car.global_position) > 144.0:
			continue
		var relative := car.motion() - ride.car.global_basis.z * ride.speed
		if relative.length() < 0.5:
			continue
		var inverse := ride.car.global_transform.affine_inverse()
		var half := ride.car.model.size / 2.0
		var size := car.model.size / 2.0
		var soon := relative * 0.08  # until the next look, and a little
		for x: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var corner := inverse * (car.global_transform * Vector3(size.x * x, 0.5, size.z * z) + soon)
				if absf(corner.x) < half.x + 0.12 and absf(corner.z) < half.z + 0.12 and absf(corner.y) < 2.0:
					return true
	return false


## After a crash: drives on when it still stands in its lane, otherwise stays until nobody is near.
func _rest(ride: Ride, delta: float) -> void:
	var car := ride.car
	if car.driver:
		ride.loose = -INF  # it belongs to the player now
		return
	ride.loose += delta
	if ride.is_parked or car.is_wrecked or car.health < car.most_health * 0.6 or ride.loose < 5.0 or car.linear_velocity.length() > 0.3 or car.global_basis.y.y < 0.95:
		return
	var place := Road.locate(car.global_position)
	if absf(place.y) > 4.0 or car.global_basis.z.dot(Road.heading(place.x)) * ride.way < 0.6 or _distance(car.global_position) < 3.5:
		return
	ride.s = place.x
	ride.side = place.y
	ride.aim = _lane(ride)
	ride.speed = 0.0
	ride.waited = 0.0
	ride.passing = null
	ride.yaw = atan2(car.global_basis.z.x, car.global_basis.z.z)
	car.start_autopilot()


# ---------------------------------------------------------------- playing with friends

## The finished model of one of the FILES, any for "", or null.
func model_of(file: String) -> CarModel:
	if file.is_empty() and _models:
		return _models[0]
	var i := _names.find(file)
	return _models[i] if i >= 0 else null


## Switches between running the traffic and showing that of the host.
func set_remote(on: bool) -> void:
	_remote = on
	_started = false
	_gone.clear()
	for ride in rides:
		if ride.car.driver:
			_strays.append(ride.car)
		else:
			ride.car.queue_free()
	rides.clear()


## Everything about the traffic in a few bytes per car, for the guests.
func snapshot() -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	for ride in rides:
		if is_inf(ride.loose):  # belongs to the host himself now
			continue
		var is_loose := not ride.car.autopilot
		out.put_u16(ride.id)
		out.put_u8(ride.look)
		out.put_u8(ride.tint + 1)
		out.put_u8(int(ride.way > 0.0) | int(is_loose) << 1)
		if is_loose:
			Moment.put_transform(out, ride.car.global_transform)
		else:
			out.put_float(ride.s)
			out.put_half(ride.side)
			out.put_half(ride.speed)
	return out.data_array


func apply_snapshot(data: PackedByteArray) -> void:
	if not _remote:
		return
	var from := StreamPeerBuffer.new()
	from.data_array = data
	var known := {}
	for ride in rides:
		known[ride.id] = ride
	var alive := {}
	while from.get_available_bytes() >= 13:
		var id := from.get_u16()
		var look := from.get_u8()
		var tint := from.get_u8() - 1
		var flags := from.get_u8()
		var is_loose := flags & 2 != 0
		var way := 1.0 if flags & 1 else -1.0
		var there := Transform3D.IDENTITY
		var s := 0.0
		var side := 0.0
		var speed := 0.0
		if is_loose:
			if from.get_available_bytes() < 20:
				return
			there = Moment.take_transform(from)
		else:
			s = from.get_float()
			side = from.get_half()
			speed = from.get_half()
			if not is_finite(s + side + speed) or absf(side) > 10.0 or speed < 0.0 or speed > 60.0:
				continue
			s = Road.around(s)
			there.origin = Road.at(s, side)
		if look >= FILES.size() or tint >= COLORS.size() or not Moment.is_sane(there.origin) or _gone.has(id):
			continue
		if there.origin.distance_to(hero.global_position) > FAR + 40.0:
			continue
		var ride: Ride = known.get(id)
		if ride == null:
			var model := model_of(FILES[look])
			if model == null:
				continue  # still being built
			ride = Ride.new()
			ride.id = id
			ride.look = look
			ride.tint = tint
			ride.way = way
			ride.s = s
			ride.side = side
			ride.speed = speed
			var ahead := Road.heading(s) * way
			ride.yaw = atan2(ahead.x, ahead.z)
			_make(ride, model)
			if is_loose:
				ride.car.follow(there, 0.0, 0.0, 0.0)
			else:
				_place(ride, 0.0)
			ride.car.reset_physics_interpolation()
			rides.append(ride)
		alive[id] = true
		ride.is_loose = is_loose
		ride.there = there
		ride.way = way
		if not is_loose:
			ride.there_s = s
			ride.aim = side
			ride.speed = lerpf(ride.speed, speed, 0.5)
	for i in range(rides.size() - 1, -1, -1):
		if not alive.has(rides[i].id) and rides[i].car.driver == null:
			rides[i].car.queue_free()
			rides.remove_at(i)


## Moves the host's cars on between two snapshots.
func _show_remote(delta: float) -> void:
	var party: Party = get_tree().get_first_node_in_group(&"party")
	_beat = (_beat + 1) % THINK
	var movers: Array[Car] = []
	for car: Car in get_tree().get_nodes_in_group(&"cars"):
		if car.puppet or not car.autopilot and not car.freeze:
			movers.append(car)
	for i in range(rides.size() - 1, -1, -1):
		var ride := rides[i]
		if ride.car.driver:  # this player got in: from now on it is his car
			_gone[ride.id] = true
			_strays.append(ride.car)
			rides.remove_at(i)
			party.traffic_taken(ride.id)
			continue
		if ride.is_loose:
			var here := ride.car.global_transform
			ride.car.follow(ride.there if here.origin.distance_to(ride.there.origin) > 8.0 else here.interpolate_with(ride.there, 1.0 - exp(-12.0 * delta)), 0.0, 0.0, delta)
			var place := Road.locate(ride.there.origin, ride.s)
			ride.s = place.x
			ride.side = place.y
			ride.yaw = atan2(ride.there.basis.z.x, ride.there.basis.z.z)
			continue
		ride.there_s = Road.around(ride.there_s + ride.speed * ride.way * delta / Road.step(ride.s))
		_move(ride, delta)
		var off := Road.way(ride.s, ride.there_s)
		var jump := absf(off) > 24.0
		ride.s = ride.there_s if jump else Road.around(ride.s + off / Road.step(ride.s) * (1.0 - exp(-4.0 * delta)))
		if jump:
			_place(ride, 0.0)
			ride.car.reset_physics_interpolation()
		ride.car.set_heard(ride.car.global_position.distance_to(hero.global_position) < 60.0)
		ride.reported = maxf(ride.reported - delta, 0.0)
		if ride.reported == 0.0 and ride.id % THINK == _beat and _is_hit(ride, movers):
			ride.reported = 0.5
			party.traffic_hit(ride.id)
	_strays = _strays.filter(func(car: Car) -> bool: return is_instance_valid(car))
	for car in _strays:
		if car.driver == null and car.global_position.distance_to(hero.global_position) > FAR:
			car.queue_free()


## A guest's car touches this one.
func hit(id: int) -> void:
	for ride in rides:
		if ride.id == id and ride.car.autopilot:
			ride.car.release(ride.speed, true)
			ride.loose = 0.0


## A guest got into this one.
func give_away(id: int) -> void:
	for ride in rides:
		if ride.id == id and ride.car.driver == null:
			rides.erase(ride)
			ride.car.queue_free()
			return
