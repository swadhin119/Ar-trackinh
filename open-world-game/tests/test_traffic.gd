extends SceneTree
## Checks the traffic: it stays on the road and in its lane, waits for people, passes parked cars,
## and becomes real cars when it is hit or taken.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_traffic.gd

var _failures := 0
var home: Node3D
var traffic: Node3D
var hero: Node3D
var garage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _until(done: Callable, frames: int) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frame
	return false


## Leaves one car, about `metres` behind the given place of the road, driving towards it.
func _single(s: float, metres: float) -> RefCounted:
	traffic.count = 1
	for i in range(traffic.rides.size() - 1, 0, -1):
		traffic.rides[i].car.queue_free()
		traffic.rides.remove_at(i)
	var ride: RefCounted = traffic.rides[0]
	ride.way = 1.0
	ride.s = fposmod(s - metres / Road.step(), Road.count())
	ride.side = -Road.LANE
	ride.aim = ride.side
	ride.speed = 8.0
	ride.passing = null
	ride.waited = 0.0
	var ahead := Road.heading(ride.s)
	ride.yaw = atan2(ahead.x, ahead.z)
	return ride


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]) if args else 3)
	home = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 10
	root.add_child(home)
	traffic = home.get_node(^"Traffic")
	hero = home.get_node(^"Hero")
	garage = home.get_node(^"Garage")
	for i in 4000:
		if traffic._thread == null and garage.busy.is_empty() and garage._thread == null:
			break
		OS.delay_msec(5)
		await process_frame
	_check(traffic._models.size() >= 4, "%d models" % traffic._models.size())
	_check(await _until(func() -> bool: return traffic.rides.size() == 10, 1200), "ten cars on the road")

	var terrain: Terrain = home.get_node(^"Terrain")
	var off := 0.0
	var high := 0.0
	var closest := INF
	var jerk := 0.0
	var moved := 0.0
	var last := {}
	for frame in 2400:
		await physics_frame
		for ride in traffic.rides:
			var car = ride.car
			var place := Road.locate(car.global_position)
			off = maxf(off, absf(place.y + Road.LANE * ride.way))
			high = maxf(high, absf(car.global_position.y - terrain.height_at(car.global_position.x, car.global_position.z)))
			if last.has(car):
				jerk = maxf(jerk, last[car].distance_to(car.global_position))
				moved += last[car].distance_to(car.global_position)
			last[car] = car.global_position
			for other in traffic.rides:
				if other != ride:
					closest = minf(closest, car.global_position.distance_to(other.car.global_position))
	_check(off < 0.6, "they keep to the left lane (%.2f m off)" % off)
	_check(high < 0.12, "wheels on the ground (%.3f m)" % high)
	_check(jerk < 0.3, "they move smoothly (%.2f m per frame)" % jerk)
	_check(moved / 40.0 / 10.0 > 7.0, "average speed %.0f km/h" % (moved / 40.0 / 10.0 * 3.6))
	_check(closest > 3.0, "they never run into each other (%.1f m)" % closest)

	# Somebody stands in the way.
	var spot := 5.0
	hero.global_position = Road.at(spot, -Road.LANE) + Vector3.UP * 0.1
	var ride := _single(spot, 60.0)
	await _until(func() -> bool: return ride.speed < 0.1, 900)
	var gap := Road.way(ride.s, spot)
	_check(gap > 5.0 and gap < 12.0 and ride.car.autopilot, "stops in front of the hero (%.1f m)" % gap)
	await _wait(200)
	_check(ride.car._horn.playing or ride.waited > 2.5 or ride.passing != null, "honks")
	# Get in: walk to its door.
	await _until(func() -> bool: return ride.speed < 0.1, 300)
	hero.global_position = ride.car.global_transform * Vector3(-ride.car.model.size.x / 2.0 - 0.8, 0.1, 0.0)  # away from the parked cars
	await _wait(240)
	_check(ride.speed < 0.1 and garage.car_in_reach() == ride.car, "it waits while the hero stands at the door")
	garage.use()
	var taken = ride.car
	await _until(func() -> bool: return garage.driven == taken, 400)
	_check(garage.driven == taken and not taken.autopilot and root.get_camera_3d() == taken._camera, "the hero takes the car")
	var from: Vector3 = taken.global_position
	Input.action_press(&"move_forward")
	await _wait(150)
	Input.action_release(&"move_forward")
	_check(taken.speed > 8.0 and taken.global_position.distance_to(from) > 10.0 and taken.global_basis.y.y > 0.95, "and drives it")
	taken.linear_velocity = Vector3.ZERO
	await _wait(10)
	garage.use()
	_check(garage.driven == null, "gets out again")
	hero.global_position = Vector3(-2, 0.1, 0)
	taken.queue_free()
	traffic.rides.clear()
	traffic._started = false
	await _until(func() -> bool: return traffic.rides.size() == 1, 600)

	# A car parked in the lane.
	var parked = garage.cars.values()[0]
	var ahead := Road.heading(spot)
	parked.place(Road.at(spot, -Road.LANE), atan2(ahead.x, ahead.z))
	ride = _single(spot, 50.0)
	var touched := false
	var passed := false
	for i in 2400:
		await physics_frame
		touched = touched or not ride.car.autopilot
		if Road.way(spot, ride.s) > 25.0:
			passed = true
			break
	_check(passed and not touched, "passes a parked car")
	_check(absf(ride.side + Road.LANE) < 0.5, "and returns to its lane")
	_check(parked.global_position.distance_to(Road.at(spot, -Road.LANE)) < 0.6, "without touching it")

	# The player crashes into one.
	ride = _single(spot, 30.0)
	garage.enter(parked)
	parked.place(Road.at(ride.s, -Road.LANE) - Road.heading(ride.s) * 14.0, ride.yaw)
	parked.linear_velocity = Road.heading(ride.s) * 20.0
	Input.action_press(&"move_forward")
	_check(await _until(func() -> bool: return not ride.car.autopilot, 300), "a crash turns it into a real car")
	Input.action_release(&"move_forward")
	await _wait(5)
	var fastest := 0.0
	for i in 60:
		fastest = maxf(fastest, ride.car.linear_velocity.length())
		await physics_frame
	_check(fastest > 10.0 and fastest < 25.0 and ride.car.global_position.y < 8.0, "that is pushed, not catapulted (%.0f km/h)" % (fastest * 3.6))
	garage.driven.linear_velocity = Vector3.ZERO
	await _wait(5)
	garage.leave()
	hero.global_position = Vector3(-2, 0.1, 0)
	parked.place(Vector3(4, 0, 21), PI / 2.0)
	ride.car.place(Road.at(spot, -Road.LANE), atan2(ahead.x, ahead.z))
	_check(await _until(func() -> bool: return ride.car.autopilot and ride.speed > 3.0, 900), "drives on after a while")

	# Far away from here.
	traffic.count = 6
	hero.global_position = Road.at(370.0, 6.0) + Vector3.UP
	await _wait(60)
	_check(await _until(func() -> bool:
		return traffic.rides.size() == 6 and traffic.rides.all(func(r: RefCounted) -> bool: return r.car.global_position.distance_to(hero.global_position) < 260.0), 1200), "the traffic follows the hero")
	traffic.count = 0
	await _wait(60)
	_check(traffic.rides.is_empty(), "and can be switched off")
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
