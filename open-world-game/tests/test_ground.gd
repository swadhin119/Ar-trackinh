extends SceneTree
## Cars on the ground: none sinks in at the airport, grass slows them down, water stops them.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_ground.gd

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _run() -> void:
	var home: Node3D = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	var garage: Node3D = home.get_node(^"Garage")
	var hero: CharacterBody3D = home.get_node(^"Hero")
	home.get_node(^"Traffic").count = 0
	home.get_node(^"Crowd")._count = 0
	var lands: Node3D = home.get_node(^"Terrain").lands
	await _wait(5)
	var make := func(where: Vector3, turn: float) -> RigidBody3D:
		var car: RigidBody3D = load("res://vehicles/car.gd").create(load("res://vehicles/car_model.gd").ready_made("res://cars/toyota_supra_a91.glb"))
		home.add_child(car)
		car.place(where, turn)
		return car

	# At the airport, where the concrete may not be loaded yet.
	var parked: RigidBody3D = make.call(Vector3(1300, 9, 560), 0.0)
	await _wait(150)
	_check(absf(parked.global_position.y - 9.0) < 0.12, "a car stands on the concrete before the airport is loaded (%.2f)" % parked.global_position.y)
	parked.global_position.y = 8.0
	parked.freeze = true
	await _wait(200)
	_check(absf(parked.global_position.y - 9.0) < 0.12, "a car that is stuck below comes up again (%.2f)" % parked.global_position.y)
	# Over the edge of the concrete at speed.
	garage.enter(parked)
	parked.place(Vector3(1820, 9.2, 560), -PI / 2.0)
	parked.global_position.y = lands.height_at(1820, 560) + 0.3
	Input.action_press(&"move_forward")
	var lowest := INF
	for i in 420:
		await physics_frame
		lowest = minf(lowest, parked.global_position.y - lands.height_at(parked.global_position.x, parked.global_position.z))
	_check(lowest > -0.35 and parked.global_position.x < 1770.0, "drives up onto it from the grass (lowest %.2f, x %d)" % [lowest, parked.global_position.x])

	# Road and grass.
	var paved: float = 0.0
	parked.place(Vector3(1040, 9, 720), PI / 2.0)
	await _wait(600)
	paved = parked.speed
	parked.place(Vector3(1300, lands.height_at(1300, 800), 800), PI / 2.0)
	var fastest := 0.0
	for i in 600:
		await physics_frame
		fastest = maxf(fastest, parked.speed if i > 300 else 0.0)
	_check(paved > 25.0 and fastest > 6.0 and fastest < 18.0, "%.0f km/h on the runway, %.0f on grass" % [paved * 3.6, fastest * 3.6])

	# Water.
	var lake: PackedFloat32Array = load("res://world/lake/lake.gd").place
	var level := lake[3]
	parked.place(Vector3(lake[0], level - 1.0, lake[1]), 0.0)
	await _wait(180)
	_check(parked.is_drowned and absf(parked.speed) < 0.5, "a car in the lake does not drive (%.1f m/s)" % parked.speed)
	parked.place(Vector3(0, 0.1, 26), PI / 2.0)
	await _wait(120)
	_check(not parked.is_drowned and parked.speed > 5.0, "taken out of it, it runs again")
	Input.action_release(&"move_forward")
	print("%d failures" % _failures)
	quit(1 if _failures else 0)
