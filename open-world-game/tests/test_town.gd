extends SceneTree
## Checks that no road slows a car down, and that the cities are full of cars and people.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_town.gd

var _failures := 0
var home: Node3D
var hero: Node3D
var terrain: Terrain


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _go(x: float, z: float) -> void:
	hero.global_position = Vector3(x, terrain.height_at(x, z) + 0.5, z)


func _run() -> void:
	seed(5)
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	hero = home.get_node(^"Hero")
	terrain = home.get_node(^"Terrain")
	var traffic := home.get_node(^"Traffic")
	var crowd := home.get_node(^"Crowd")
	var garage := home.get_node(^"Garage")
	var graphics := root.get_node(^"Graphics")
	graphics.set_process(false)  # this computer is slow; the numbers must not depend on it
	graphics._strain = 0
	graphics.set_preset(1)

	# ---- every road is a road, the tunnel and the bridges too
	for loop in Road.PATHS.size():
		var bad := 0
		for i in Road.count(loop):
			for side: float in [-3.6, 0.0, 3.6]:
				bad += 0 if Road.is_paved(Road.at(loop * Road.CITY + i, side) + Vector3.UP * 0.5) else 1
		_check(bad == 0, "road %d is paved from edge to edge (%d places not)" % [loop, bad])
	var tunnel := Terrain.load_floats("res://world/terrain/tunnel.bin")
	var dirt := 0
	for i in range(2, tunnel.size(), 2):
		dirt += 0 if Road.is_paved(Vector3(tunnel[i], tunnel[1] + 0.5, tunnel[i + 1])) else 1
	_check(dirt == 0, "so is the tunnel (%d places not)" % dirt)
	_check(Road.is_paved(Vector3(1908, 15, 2500)), "and the bridge to the island")
	_check(not Road.is_paved(Vector3(560, 60, 300)) and not Road.is_paved(Vector3(1908, 0, 2500)), "but not the hill above, nor the water below")
	for i in 4000:
		if traffic._thread == null and garage.busy.is_empty() and garage._thread == null:
			break
		OS.delay_msec(5)
		await process_frame

	# ---- full gas through the tunnel
	var car: RigidBody3D = garage.cars.values()[0]
	var line := PackedVector2Array()
	for i in range(2, tunnel.size(), 2):
		line.append(Vector2(tunnel[i], tunnel[i + 1]))
	var first := (line[8] - line[0]).normalized()
	var start := line[0] + first * 25.0
	car.place(Vector3(start.x, tunnel[1] + 0.3, start.y), atan2(first.x, first.y))
	hero.global_position = car.global_position + Vector3(3, 0.5, 0)
	await _wait(20)
	garage.enter(car)
	Input.action_press("move_forward")
	var top := 0.0
	for i in 700:
		var here := Vector2(car.global_position.x, car.global_position.z)
		var near := 0
		for k in line.size():
			if line[k].distance_squared_to(here) < line[near].distance_squared_to(here):
				near = k
		if near > line.size() - 12:
			break
		var aim := line[near]
		for k in range(near, line.size()):
			aim = line[k]
			if aim.distance_to(here) > 14.0:
				break
		var local := car.global_transform.affine_inverse() * Vector3(aim.x, car.global_position.y, aim.y)
		var turn := clampf(atan2(local.x, local.z) * 2.0, -1.0, 1.0)
		Input.action_release("move_left")
		Input.action_release("move_right")
		if absf(turn) > 0.02:
			Input.action_press("move_left" if turn > 0.0 else "move_right", absf(turn))
		await physics_frame
		top = maxf(top, car.speed * 3.6)
	for action: String in ["move_forward", "move_left", "move_right"]:
		Input.action_release(action)
	_check(top > 85.0, "a car becomes fast in the tunnel (%.0f km/h)" % top)
	car.linear_velocity = Vector3.ZERO
	await _wait(5)
	garage.leave()

	# ---- cities
	var parked: Node3D = traffic.get_node("Parked")
	for each: Array in [["Kata Nagar", 56.0, -250.0], ["Madrid", 1150.0, -450.0], ["Sagar City", 1950.0, 2090.0]]:
		_go(each[1], each[2])
		await _wait(1500)
		var close: int = crowd.walkers.filter(func(p: Node3D) -> bool: return p.global_position.distance_to(hero.global_position) < 80.0).size()
		var driving: int = traffic.rides.filter(func(r: RefCounted) -> bool: return r.car.autopilot).size()
		_check(driving >= 10, "%s: %d cars drive" % [each[0], driving])
		_check(parked.shown.size() >= 12, "%s: %d cars stand along the streets" % [each[0], parked.shown.size()])
		_check(close >= 10 and crowd.walkers.size() <= 18, "%s: %d people, %d of them close by" % [each[0], crowd.walkers.size(), close])
	var on := {}
	for ride in traffic.rides:
		on[Road.loop_of(ride.s)] = true
	_check(on.has(Road.SAGAR), "cars drive through the inner streets of Sagar City")

	# ---- a parked car becomes real, and can be stolen
	var spot: RefCounted = parked.shown.filter(func(p: RefCounted) -> bool: return p.at.origin.distance_to(hero.global_position) > 30.0)[0]
	hero.global_position = spot.at * Vector3(2.4, 0.3, 0.0)
	await _wait(60)
	var ride: RefCounted = parked._empty.get(spot)
	_check(ride != null and ride.car.global_position.distance_to(spot.at.origin) < 0.6, "a parked car is a real one when the hero comes")
	_check(parked._empty.size() <= 3, "never many at once (%d)" % parked._empty.size())
	if ride:
		await _wait(300)
		_check(not ride.car.autopilot and absf(ride.car.speed) < 0.3, "it stays where it is")
		garage.enter(ride.car)
		await _wait(5)
		_check(garage.ride() == ride.car and home.get_node(^"Wanted").stars > 0, "taking it is theft")
		garage.leave()
	_go(1300, 560)
	await _wait(90)
	_check(parked.shown.is_empty(), "outside the cities none stand around")
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
