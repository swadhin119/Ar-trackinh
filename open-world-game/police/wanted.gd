class_name Wanted
extends Node3D
## The police: up to six stars for crimes, and who comes for them.
## 1 star: one car whose crew wants to arrest. 2: two cars, and they shoot. 3 and 4: three cars that also shoot
## while driving. 5: the army with a jeep and a helicopter. 6: a tank too.
## They must see the player to follow him; otherwise they drive to where he was seen last and look around.
## He gets away by staying unseen for a while, or at once by changing into another car where nobody sees it.

signal changed
## Got away or was caught.
signal ended(escaped: bool)

## Points needed for each star.
const LEVELS: Array[int] = [100, 180, 290, 430, 600, 800]
## What a crime counts, and the stars it brings at least.
const CRIMES: Dictionary[StringName, Array] = {
	&"kill": [10, 0], &"theft": [40, 1], &"police": [45, 2], &"soldier": [90, 3], &"army": [120, 3], &"trespass": [60, 2], &"tank": [200, 4], &"bank": [250, 4], &"big_bank": [350, 5], &"wreck": [30, 2],
}
const CARS: Array[int] = [0, 1, 2, 3, 3, 3, 3]
const MOST := 6
const SEES := 130.0
const SEES_STRANGE := 20.0  # so close they recognise him in a car they do not know
const FLIES_SEES := 230.0
const LOST := 270.0  # units farther away are taken back
const LONELY := 55.0  # no witness closer than this

@export var hero: Hero
@export var garage: Garage
@export var life: Life
@export var crowd: Crowd
@export var traffic: Traffic

var stars := 0
var points := 0.0
## Seconds since somebody saw him last.
var unseen := 0.0
var last_seen := Vector3.ZERO
## What they know he drives; null: he is on foot.
var known_ride: Node3D
var units: Array[Patrol] = []
var chopper: Chopper
## Money of a bank that is his only when he gets away.
var loot := 0
## For tests: nobody cares about anything.
var asleep := false

var _next := 0.0
var _next_unit := 0.0
var _chopper_back := 0.0
var _arrest := 0.0
var _terrain: Terrain
var _witnessed: Node3D


func _ready() -> void:
	add_to_group(&"wanted")
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	garage.entered.connect(_got_in)


# ---------------------------------------------------------------- crimes

func crime(kind: StringName, text := "") -> void:
	if asleep or life.is_down:
		return
	var weight: Array = CRIMES[kind]
	points += weight[0] * (2.0 if stars > 0 and kind == &"kill" else 1.0)
	var now := int(weight[1])
	for i in LEVELS.size():
		if points >= LEVELS[i]:
			now = maxi(now, i + 1)
	if now > stars:
		if stars == 0:
			_next_unit = 2.5
			_chopper_back = 6.0
		stars = mini(now, MOST)
		points = maxf(points, LEVELS[stars - 1])
	if stars > 0:
		_notice()
		if text:
			life.message.emit(text)
	changed.emit()


## They know where he is and in what.
func _notice() -> void:
	unseen = 0.0
	last_seen = target()
	known_ride = garage.ride()


## Somebody got into something. Is it his?
func _got_in(vehicle: Node3D) -> void:
	if asleep or vehicle.has_meta(&"taken"):
		return
	vehicle.set_meta(&"taken", true)
	var owner_ := vehicle.get_parent()
	var alone := _is_lonely(vehicle)
	if owner_ is Traffic or vehicle is Car and (vehicle as Car).source == Army.COACH and owner_ is Army:
		if stars == 0 or not alone:
			crime(&"theft", "You stole this car! The police are coming.")
		if stars > 0 and alone and unseen > 1.0:
			known_ride = null  # nobody saw it
	elif owner_ is Army:
		crime(&"tank" if vehicle is Tank or vehicle is Launcher else &"army", "ALARM! You stole a vehicle of the army.")
	elif vehicle is Helicopter and MilitaryBase.contains(vehicle.global_position):
		crime(&"tank", "ALARM! You stole the helicopter of the army.")
	elif vehicle.get_meta(&"police", false):
		crime(&"police", "You stole a police car!")


## Nobody close by who could tell the police about it.
func _is_lonely(except: Node3D = null) -> bool:
	var here := target()
	for person in crowd.walkers:
		if not person.is_down() and person.global_position.distance_to(here) < LONELY:
			return false
	for ride in traffic.rides:
		if ride.car != except and ride.car.autopilot and ride.car.global_position.distance_to(here) < LONELY:
			return false
	return true


# ---------------------------------------------------------------- where he is

func target() -> Vector3:
	var ride := garage.ride()
	return ride.global_position if ride else hero.global_position


func motion() -> Vector3:
	var ride := garage.ride() as RigidBody3D
	return ride.linear_velocity if ride else hero.velocity


func is_seen() -> bool:
	return stars > 0 and unseen < 0.6


## Whether the stars blink because they have lost him.
func is_searching() -> bool:
	return stars > 0 and unseen > 3.0


## Seconds that he must stay unseen.
func patience() -> float:
	return 16.0 + 7.0 * stars


## Where the units should go: to him, or to where they lost him.
func goal() -> Vector3:
	return target() if unseen < 2.5 else last_seen


## Can somebody at `from` make him out?
func spots(from: Vector3, reach: float, eye: CollisionObject3D = null) -> bool:
	var there := target()
	if from.distance_to(there) > reach:
		return false
	var out: Array[RID] = [hero.get_rid()]
	if garage.ride():
		out.append((garage.ride() as CollisionObject3D).get_rid())
	if eye:
		out.append(eye.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.5, there + Vector3.UP * 1.2, 1, out)).is_empty()


func _look_out() -> bool:
	var reach := SEES
	if garage.ride() != known_ride:
		reach = SEES_STRANGE if garage.ride() else SEES * 0.5
	if garage.flown and garage.flown.height > 12.0:
		reach *= 1.6
	for unit in units:
		if unit.is_alive() and spots(unit.car.global_position, reach, unit.car):
			return true
		for officer in unit.officers:
			if is_instance_valid(officer) and not officer.is_down() and spots(officer.global_position, reach * 0.8):
				return true
	return chopper != null and not chopper.is_falling and spots(chopper.global_position, FLIES_SEES if reach > SEES_STRANGE else SEES_STRANGE * 2.0, chopper)


func _physics_process(delta: float) -> void:
	if stars == 0:
		if points > 0.0:
			points = maxf(points - delta * 0.12, 0.0)
		if units.is_empty() and chopper == null:
			return
	for i in range(units.size() - 1, -1, -1):
		units[i].drive(delta)
	_next -= delta
	if _next <= 0.0:
		_next = 0.25
		_keep_units()
		if stars > 0:
			_follow_up(0.25)


func _follow_up(delta: float) -> void:
	if life.is_down:
		_finish(false)
		return
	if _look_out():
		if unseen > 3.0:
			life.message.emit("The police have found you!")
		_notice()
		_witnessed = null
		changed.emit()
	else:
		var before := unseen
		unseen += delta
		var ride := garage.ride()
		if ride and ride != known_ride and unseen > 1.5 and ride != _witnessed:
			if _is_lonely(ride):
				if before < patience() - 4.0:
					unseen = patience() - 4.0
					life.message.emit("Nobody saw you change cars. The police do not know this one.")
			else:
				_witnessed = ride
				known_ride = ride
				unseen = 0.0
				last_seen = target()
				life.message.emit("Somebody told the police about your new car!")
		if before <= 3.0 and unseen > 3.0:
			changed.emit()
		if unseen > patience():
			_finish(true)
			return
	_try_arrest(delta)


## With one or two stars they arrest him when he stands still next to an officer.
func _try_arrest(delta: float) -> void:
	var near := false
	if stars <= 2 and motion().length() < 1.6:
		for unit in units:
			for officer in unit.officers:
				if is_instance_valid(officer) and not officer.is_down() and officer.global_position.distance_to(target()) < (2.3 if garage.ride() == null else 4.0):
					near = true
	_arrest = _arrest + delta if near else 0.0
	if _arrest > 1.6:
		_arrest = 0.0
		life.arrest()
		_finish(false)


## Somebody has talked to them: they stop looking for him.
func forget() -> void:
	if stars > 0:
		_finish(true)


func _finish(escaped: bool) -> void:
	stars = 0
	points = 0.0
	unseen = 0.0
	known_ride = null
	_witnessed = null
	if loot:
		if escaped:
			life.earn(loot, "You got away with Rs %d!" % loot)
		else:
			life.message.emit("The money of the bank is lost.")
		loot = 0
	elif escaped:
		life.message.emit("You got away from the police.")
	changed.emit()
	ended.emit(escaped)


# ---------------------------------------------------------------- who is out

func _keep_units() -> void:
	var here := target()
	for i in range(units.size() - 1, -1, -1):
		var unit := units[i]
		var away := unit.where().distance_to(here)
		var useless := unit.is_done and away > 60.0 or away > LOST or unit.lost_for > 9.0 and away > 45.0 or stars == 0 and away > 90.0
		if useless and not unit.has_player() and (away > LOST or not _is_seen_by_camera(unit.where())):
			unit.remove()
			units.remove_at(i)
	if stars == 0:
		if chopper:
			chopper.is_leaving = true
			if chopper.global_position.distance_to(here) > 300.0:
				chopper.queue_free()
				chopper = null
		return
	_next_unit -= 0.25
	_chopper_back -= 0.25
	if _next_unit <= 0.0:
		var kind := _missing()
		if kind and _send(kind):
			_next_unit = 1.5 if stars > 2 else 3.0
	if stars >= 5 and chopper == null and _chopper_back <= 0.0 and Chopper.is_ready():
		chopper = Chopper.new()
		chopper.wanted = self
		add_child(chopper)
		var from := Vector2.from_angle(randf() * TAU) * 260.0
		chopper.global_position = Vector3(here.x + from.x, _terrain.height_at(here.x + from.x, here.z + from.y) + 60.0, here.z + from.y)
		chopper.reset_physics_interpolation()


func chopper_lost() -> void:
	chopper = null
	_chopper_back = 45.0
	crime(&"wreck")


## What should be here and is not.
func _missing() -> StringName:
	var out := {}
	for unit in units:
		if unit.is_alive() and not unit.is_done:
			out[unit.kind] = out.get(unit.kind, 0) + 1
	var cars := CARS[stars]
	if Graphics.values.detail == 0:
		cars = mini(cars, 2)
	if out.get(&"police", 0) < cars:
		return &"police"
	if stars >= 6 and out.get(&"tank", 0) < 1:
		return &"tank"
	if stars >= 5 and out.get(&"army", 0) < 1:
		return &"army"
	return &""


func _send(kind: StringName) -> bool:
	if not Patrol.is_ready(kind, crowd):
		return false
	var spot := _find_spot()
	if spot == Transform3D.IDENTITY:
		return false
	units.append(Patrol.new(self, kind, spot))
	return true


func _is_seen_by_camera(where: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_to(where) < 170.0 and camera.is_position_in_frustum(where + Vector3.UP)


## A place on a road or, where there is none, in the open, out of his sight and not far.
func _find_spot() -> Transform3D:
	var here := goal()
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(2.6, 1.4, 6.0)
	query.collision_mask = 3
	var s := Road.nearest_s(here)
	var on_road := Road.flat(Road.point(s)).distance_to(Road.flat(here)) < 90.0
	for attempt in 10:
		var at := Vector3.ZERO
		var ahead := Vector3.BACK
		if on_road and attempt < 7:
			var along := Road.around(s + randf_range(70.0, 170.0) / Road.step(s) * (1.0 if randf() < 0.5 else -1.0))
			at = Road.at(along, 0.0)
			ahead = Road.heading(along)
		else:
			var out := Vector2.from_angle(randf() * TAU) * randf_range(75.0, 130.0)
			at = Vector3(here.x + out.x, 0.0, here.z + out.y)
			at.y = _terrain.height_at(at.x, at.z)
			if absf(_terrain.height_at(at.x + 4.0, at.z) - at.y) > 1.3 or absf(_terrain.height_at(at.x, at.z + 4.0) - at.y) > 1.3 or _terrain.water_level(at.x, at.z) > at.y or not _is_inside(at):
				continue
			ahead = Vector3(-out.x, 0.0, -out.y).normalized()
		if at.distance_to(target()) < 60.0 or _is_seen_by_camera(at):
			continue
		if ahead.dot(here - at) < 0.0:
			ahead = -ahead
		var there := Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)), at)
		query.transform = there.translated(Vector3.UP * 1.4)
		if space.intersect_shape(query, 1).is_empty():
			return there
	return Transform3D.IDENTITY


func _is_inside(at: Vector3) -> bool:
	return absf(at.z) < 480.0 and at.x > -480.0 if at.x < Terrain.HALF else Lands.contains(at) and Aircraft.EDGE.has_point(Road.flat(at))


## A shot at the player from a vehicle: `chance` close by, less from far and when he is fast.
func fire_at(from: Vector3, away: float, chance: float, damage: float, by: Node3D) -> void:
	var there := target() + Vector3.UP * 1.0
	var hits := randf() < clampf(chance - away / 260.0 - motion().length() * 0.006, 0.04, chance) and crowd.may_hit()
	var ride := garage.ride()
	if hits:
		if ride:
			ride.hurt(damage * 1.4, by)
		else:
			life.hurt(damage, from)
	else:
		there += Vector3(randfn(0.0, 1.0), randf_range(-0.8, 0.8), randfn(0.0, 1.0)) * 1.2 + (there - from).normalized() * 8.0
	(get_tree().get_first_node_in_group(&"combat") as Combat).show_shot(from, there, "shot_rifle", by)
