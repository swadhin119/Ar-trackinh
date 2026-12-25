class_name Traffic
extends Node3D
## Cars that drive along the road around the player. Those left behind come back out of sight
## farther ahead, so a handful is enough for the whole world. They keep their distance, wait for
## people, honk, pass what blocks their lane, and turn into ordinary cars when somebody hits them
## or gets in.

const FILES: Array[String] = ["normal_car_1", "normal_car_2", "sports_car", "sports_car_2", "suv", "taxi", "police"]
const PAINTABLE: Array[String] = ["normal_car_1", "normal_car_2", "sports_car", "sports_car_2", "suv"]
const COLORS: Array[Color] = [Color(0.62, 0.08, 0.07), Color(0.8, 0.8, 0.78), Color(0.1, 0.2, 0.45), Color(0.42, 0.44, 0.46),
		Color(0.06, 0.28, 0.2), Color(0.75, 0.6, 0.35), Color(0.8, 0.35, 0.06), Color(0.25, 0.45, 0.6)]
## Number of cars per level of detail (settings).
const COUNTS: Array[int] = [4, 6, 8, 10]
const FAR := 240.0  # cars farther away than this are taken back
const NEW_FROM := 110.0  # new ones appear beyond this distance, or beyond SEEN_FROM in front of the camera
const SEEN_FROM := 185.0
const ACCELERATION := 2.4
const BRAKING := 4.0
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
	var loose := 0.0  # seconds since it stopped being part of the traffic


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
var _terrain: Terrain
var _started := false


func _ready() -> void:
	add_to_group(&"traffic")
	_terrain = get_tree().get_first_node_in_group(&"terrain")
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
		var scene := load("res://cars/%s.glb" % file) as PackedScene
		if scene:
			var root := scene.instantiate()
			var builder := CarBuilder.new()
			var model := builder.build(root)
			root.free()
			if model:
				_add_model.call_deferred(model, file)


func _add_model(model: CarModel, file: String) -> void:
	_models.append(model)
	_names.append(file)


func _physics_process(delta: float) -> void:
	if _thread and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null
	_next_look -= delta
	if _next_look <= 0.0 and _models.size() == (FILES.size() if _thread else _models.size()):
		_next_look = 0.25
		_keep_up()
	if rides.is_empty():
		return
	var things := _things()
	for ride in rides:
		if ride.car.autopilot:
			if _is_hit(ride):
				ride.car.release(ride.speed)
				ride.loose = 0.0
			else:
				_drive(ride, things, delta)
		else:
			_rest(ride, delta)


# ---------------------------------------------------------------- coming and going

func _viewer() -> Vector3:
	return hero.global_position


## Brings the number of cars to what it should be and moves those left behind.
func _keep_up() -> void:
	var wanted := count if count >= 0 else COUNTS[Graphics.values.detail]
	for i in range(rides.size() - 1, -1, -1):
		var ride := rides[i]
		var away := ride.car.global_position.distance_to(_viewer())
		var useless := away > FAR or rides.size() > wanted and (away > 60.0 or count == 0)
		if useless and ride.car.driver == null:
			rides.remove_at(i)
			ride.car.queue_free()
	if rides.size() < wanted and _models:
		var spot := _free_spot()
		if spot:
			_add(spot)
		else:
			_started = true
	elif rides.size() >= wanted:
		_started = true


## A new ride somewhere on the road where nobody sees it appear, or null.
func _free_spot() -> Ride:
	var camera := get_viewport().get_camera_3d()
	for attempt in 12:
		var i := randi() % Road.count()
		var place := Road.point(i)
		var away := place.distance_to(_viewer())
		var seen := camera != null and (place - camera.global_position).dot(-camera.global_basis.z) > 0.0
		var nearest := 45.0 if not _started else (SEEN_FROM if seen else NEW_FROM)
		if away < nearest or away > FAR - 15.0:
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
	ride.car = Car.create(_models[pick])
	if _names[pick] in PAINTABLE:
		ride.car.paint(COLORS[randi() % COLORS.size()])
	ride.cruise = randf_range(9.5, 13.5)
	ride.speed = ride.cruise * 0.8
	ride.side = _lane(ride)
	ride.aim = ride.side
	var ahead := Road.heading(ride.s) * ride.way
	ride.yaw = atan2(ahead.x, ahead.z)
	add_child(ride.car)
	ride.car.night = get_tree().get_first_node_in_group(&"day_night").night_amount()
	for blob: Node3D in ride.car.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0
	ride.car.start_autopilot()
	_place(ride, 0.0)
	ride.car.reset_physics_interpolation()
	rides.append(ride)


func _lane(ride: Ride) -> float:
	return -Road.LANE * ride.way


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
	var others: Array[Node] = get_tree().get_nodes_in_group(&"people")
	others.append_array(get_tree().get_nodes_in_group(&"cars"))
	for node: Node3D in others:
		var car := node as Car
		if car and car.autopilot or node is Hero and not node.model.visible:
			continue
		var place := Road.locate(node.global_position, _places.get(node, -1.0))
		known[node] = place.x
		if absf(place.y) > 7.0:
			continue
		var thing := Thing.new()
		thing.node = node
		thing.s = place.x
		thing.side = place.y
		var along := Road.heading(place.x)
		thing.speed = (car.linear_velocity if car else (node as CharacterBody3D).velocity).dot(along)
		if car:
			# A car standing across the road takes up its length.
			var turned := absf(car.global_basis.z.dot(along))
			var half := car.model.size / 2.0
			thing.half_width = lerpf(half.z, half.x, turned)
			thing.half_length = lerpf(half.x, half.z, turned)
		things.append(thing)
	_places = known
	return things


func _drive(ride: Ride, things: Array[Thing], delta: float) -> void:
	var half := ride.car.model.size / 2.0
	var limit := ride.cruise
	# Slower through bends.
	var bend := Road.heading(ride.s).angle_to(Road.heading(ride.s + 8.0 * ride.way)) / (8.0 * Road.step())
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
		var clearance := half.x + thing.half_width + (0.3 if thing.ride else 0.45)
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
	_place(ride, delta)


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
	ride.s = fposmod(ride.s + ride.speed * ride.way * delta / Road.step(), Road.count())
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
	var ends: Array[Vector3] = []
	for corner: Vector3 in [middle + front, middle - front, middle + right, middle - right]:
		ends.append(Vector3(corner.x, _terrain.height_at(corner.x, corner.z), corner.z))
	var nose := (ends[0] - ends[1]).normalized()
	var up := (ends[2] - ends[3]).cross(nose).normalized()
	middle.y = (ends[0].y + ends[1].y) / 2.0
	ride.car.follow(Transform3D(Basis(up.cross(nose), up, nose), middle), ride.speed, steer, delta)


# ---------------------------------------------------------------- crashes

## Is a car that moves freely about to touch this one? It gets real physics just before.
func _is_hit(ride: Ride) -> bool:
	for car: Car in get_tree().get_nodes_in_group(&"cars"):
		if car.autopilot or car.freeze or car.global_position.distance_squared_to(ride.car.global_position) > 144.0:
			continue
		var relative := car.linear_velocity - ride.car.global_basis.z * ride.speed
		if relative.length() < 0.5:
			continue
		var inverse := ride.car.global_transform.affine_inverse()
		var half := ride.car.model.size / 2.0
		var size := car.model.size / 2.0
		var soon := relative * 0.05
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
	if ride.loose < 5.0 or car.linear_velocity.length() > 0.3 or car.global_basis.y.y < 0.95:
		return
	var place := Road.locate(car.global_position)
	if absf(place.y) > 4.0 or car.global_basis.z.dot(Road.heading(place.x)) * ride.way < 0.6 or car.global_position.distance_to(_viewer()) < 3.5:
		return
	ride.s = place.x
	ride.side = place.y
	ride.aim = _lane(ride)
	ride.speed = 0.0
	ride.waited = 0.0
	ride.passing = null
	ride.yaw = atan2(car.global_basis.z.x, car.global_basis.z.z)
	car.start_autopilot()
