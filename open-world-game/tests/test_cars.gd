extends SceneTree
## Builds a car from a file, gets in, drives, steers, brakes, reverses and gets out again.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_cars.gd

var _failures := 0
const SAVE_PATH := "user://cars.cfg"

var garage: Node3D  # Garage; naming the class here would load it before the autoloads exist
var hero: CharacterBody3D  # Hero; naming the class would load it before the autoloads exist


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _until(done: Callable, frames := 600) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frame
	return false


## Waits for the thread, which does not care about simulated time.
func _built() -> bool:
	for i in 4000:
		if garage.busy.is_empty() and garage._thread == null:
			return true
		OS.delay_msec(5)
		await process_frame
	return false


## A car that is a single piece, wheels and all.
func _fused_car() -> Node3D:
	var points := PackedVector3Array()
	var box := func(from: Vector3, to: Vector3) -> void:
		var mesh := BoxMesh.new()
		mesh.size = to - from
		for v in mesh.get_faces():
			points.append(v + (from + to) / 2.0)
	box.call(Vector3(-0.85, 0.4, -2.1), Vector3(0.85, 0.9, 2.1))
	box.call(Vector3(-0.7, 0.9, -1.4), Vector3(0.7, 1.4, 0.7))
	for x: float in [-0.8, 0.8]:
		for z: float in [-1.3, 1.3]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.34
			wheel.bottom_radius = 0.34
			wheel.height = 0.22
			wheel.radial_segments = 24
			wheel.rings = 1
			var first := points.size()
			for v in wheel.get_faces():
				points.append(Vector3(v.y, v.z, v.x) + Vector3(x, 0.34, z))
			for each: Vector3 in [points[first], points[0], points[1]]:  # welds it to the body
				points.append(each)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in points:
		tool.add_vertex(v)
	tool.index()
	tool.generate_normals()
	var root_node := Node3D.new()
	var shape := MeshInstance3D.new()
	shape.mesh = tool.commit()
	root_node.add_child(shape)
	return root_node


func _run() -> void:
	var fused := _fused_car()
	var model := CarBuilder.new().build(fused)
	fused.free()
	_check(model != null and not model.found_wheels and model.wheel_meshes.size() == 4 and model.wheel_meshes.all(func(mesh: ArrayMesh) -> bool: return mesh != null),
			"wheels that are one piece with the body are cut out")
	var spread := absf(model.wheel_positions[0].z - model.wheel_positions[2].z) / model.size.z if model else 0.0
	_check(absf(spread - 2.6 / 4.2) < 0.04 and absf(model.wheel_radii[0] / model.size.z - 0.34 / 4.2) < 0.012, "in the right places, with the right size")
	# Never touch what the player has in the garage.
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.rename_absolute(SAVE_PATH, SAVE_PATH + ".test")
	# As if the game had been closed while it built its own car.
	var save := ConfigFile.new()
	save.set_value("state", "building", "res://cars/kuhl_supra.glb")
	save.save(SAVE_PATH)
	var home: Node3D = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0  # tests/test_traffic.gd looks at that
	root.add_child(home)
	garage = home.get_node(^"Garage")
	hero = home.get_node(^"Hero")
	await _wait(5)
	_check(await _built() and garage.cars.size() >= 1, "the game's own cars are parked")
	var own: String = garage.list()[0]
	_check(own.begins_with("res://"), "own car listed first")

	# A file from outside, as the phone's file window hands it over.
	var messages := []
	garage.message.connect(func(text: String) -> void: messages.append(text))
	var junk := "user://junk.glb"
	FileAccess.open(junk, FileAccess.WRITE).store_string("this is not a model, only some text")
	_check(garage.add_file(junk) == "" and "not a GLB" in messages[-1], "a wrong file is refused")
	DirAccess.remove_absolute(junk)
	var before: int = garage.list().size()
	var path: String = garage.add_file(ProjectSettings.globalize_path("res://tests/data/suv.glb"))
	_check(garage.list().size() == before + 1 and path.begins_with("user://cars"), "a GLB file joins the garage")
	_check(await _built() and garage.cars.has(path), "it becomes a car")
	var car: Node3D = garage.cars[path]
	var road_side: float = car.global_position.z
	_check(road_side > 20.0 and road_side < 32.0, "and waits on the road, not behind the fence")
	_check(car.model.found_wheels and car.model.wheel_positions.size() == 4, "with four wheels of its own")
	await _wait(120)
	_check(car.global_basis.y.y > 0.98 and car.linear_velocity.length() < 0.1, "it stands still on its wheels")
	var ground: float = (home.get_tree().get_first_node_in_group(&"terrain") as Terrain).height_at(car.global_position.x, car.global_position.z)
	_check(absf(car.global_position.y - ground) < 0.06, "at the right height (%.3f)" % (car.global_position.y - ground))

	# On the open road.
	car.place(Vector3(-14, 0, 26), PI / 2.0)
	hero.global_position = Vector3(-14, 0.1, 23.9)
	await _wait(60)
	_check(garage.car_in_reach() == car, "the hero stands next to it")
	garage.use()
	await _until(func() -> bool: return garage.driven == car)  # he walks to the door and opens it
	_check(garage.driven == car and not hero.model.visible and root.get_camera_3d() == car._camera, "gets in")
	var start: Vector3 = car.global_position
	var time := 0
	Input.action_press(&"move_forward")
	while car.speed < 60 / 3.6 and time < 900:
		time += 1
		await physics_frame
	_check(time > 130 and time < 480, "0 to 60 km/h in %.1f s" % (time / 60.0))
	_check(car.global_position.x > start.x + 5.0 and absf(car.global_position.z - 26.0) < 2.0, "drives straight ahead, nose first")
	_check(hero.global_position.distance_to(car.global_position) < 1.0, "the hero comes along")
	garage.use()
	_check(garage.driven == car, "no getting out at speed")
	Input.action_release(&"move_forward")
	Input.action_press(&"move_back")
	time = 0
	while car.speed > 0.6 and time < 900:
		time += 1
		await physics_frame
	_check(time < 300, "brakes to a stop in %.1f s" % (time / 60.0))
	await _wait(100)
	_check(car.speed < -1.0, "then reverses")
	Input.action_release(&"move_back")

	# Gears, drift, grass and sounds, on a long street of the city.
	car.place(Vector3(56, 0, -176), PI)
	await _wait(40)
	var gears := []
	var shifts := 0
	Input.action_press(&"move_forward")
	for i in 330:
		await physics_frame
		if gears.is_empty() or gears[-1] != car.drive.gear:
			gears.append(car.drive.gear)
			shifts += 1
	_check(gears == [1, 2, 3] or gears == [1, 2, 3, 4], "shifts up through the gears: %s at %.0f km/h" % [gears, car.speed * 3.6])
	_check(car.paved and car._engine_high.playing and car._rolling.playing and not car._stones.playing, "engine and tyres are heard")
	Input.action_release(&"move_forward")
	car.place(Vector3(56, 0, -176), PI)
	await _wait(10)
	car.linear_velocity = Vector3(0, 0, -15)
	await _wait(5)
	Input.action_press(&"move_left")
	await _wait(12)
	Input.action_press(&"jump")
	var slip := 0.0
	var loud := 0.0
	for i in 40:
		await physics_frame
		slip = maxf(slip, absf(atan2(car.linear_velocity.dot(car.global_basis.x), car.speed)))
		loud = maxf(loud, car.sliding)
	Input.action_release(&"jump")
	Input.action_release(&"move_left")
	_check(rad_to_deg(slip) > 15.0 and loud > 0.5 and car.global_basis.y.y > 0.9, "the handbrake lets it drift (%.0f degrees)" % rad_to_deg(slip))
	car.place(Vector3(20, 0, 5), PI / 2.0)
	await _wait(60)
	_check(not car.paved and car._grip < 0.7, "grass is slippery")
	car.place(Vector3(56, 0, -244), PI / 2.0)
	await _wait(60)
	car.linear_velocity = Vector3(12, 0, 0)
	_check(await _until(func() -> bool: return car._hit.playing, 120), "a crash into a wall is heard")

	# The same with fingers.
	var pad: Control = home.get_node(^"TouchControls/Pad")
	root.size = Vector2i(1280, 720)
	await _wait(5)
	var pedals: Dictionary = pad._buttons()
	_check(pedals.has(&"GAS") and pedals.has(&"OUT") and pedals.has(&"DRIFT"), "pedals on the touchscreen")
	car.place(Vector3(-40, 0, 26), PI / 2.0)
	await _wait(30)
	pad._touch_down(1, pedals[&"GAS"].at)
	await _wait(150)
	_check(car.speed > 3.0, "GAS button")
	var rolled: float = car._roll
	await _wait(10)
	var rim: Node3D = car._rims[0]
	_check(car._roll - rolled > 0.3 and rim.basis.get_euler().length() > 0.01 and rim.get_child_count() > 0, "its wheels are seen rolling")
	pad._touch_up(1)
	_check(not Input.is_action_pressed(&"move_forward"), "let go")

	# Left is left. The houses would be in the way here.
	for body: StaticBody3D in home.get_node(^"Village").find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 0
	car.place(Vector3(-40, 0, 12), PI / 2.0)
	await _wait(30)
	var heading: float = car.global_rotation.y
	Input.action_press(&"move_forward")
	Input.action_press(&"move_left")
	await _wait(90)
	_check(angle_difference(heading, car.global_rotation.y) > 0.3, "steers left")
	var front: Vector3 = car._rims[0].basis.x
	var rear: Vector3 = car._rims[-1].basis.x
	_check(front.signed_angle_to(Vector3.RIGHT, Vector3.DOWN) > 0.25 and rear.angle_to(Vector3.RIGHT) < 0.01, "and only the front wheels are seen turning left")
	_check(car.global_basis.y.y > 0.9, "and stays on its wheels")
	Input.action_release(&"move_left")
	await _wait(200)
	Input.action_press(&"move_right")
	var steady := 1.0
	for i in 150:
		steady = minf(steady, car.global_basis.y.y)
		await physics_frame
	_check(steady > 0.8, "a sharp turn at speed does not tip it over (%.2f)" % steady)
	Input.action_release(&"move_right")
	Input.action_release(&"move_forward")
	Input.action_press(&"jump")
	await _until(func() -> bool: return car.linear_velocity.length() < 0.5)
	Input.action_release(&"jump")

	# On its roof.
	car.global_transform = Transform3D(Basis(Vector3.FORWARD, PI), car.global_position + Vector3.UP * 2.0)
	_check(await _until(func() -> bool: return car.global_basis.y.y > 0.9 and car.linear_velocity.length() < 0.3), "gets back on its wheels after a rollover")
	garage.use()
	await _wait(30)
	_check(garage.driven == null and hero.model.visible and hero.is_on_floor(), "gets out")
	_check(hero.global_position.distance_to(car.global_position) < 4.0, "next to the car")

	# The menu's buttons.
	var length: float = car.model.size.z
	garage.resize(path, 1)
	await _built()
	car = garage.cars[path]
	_check(absf(car.model.size.z / length - 1.1) < 0.02, "larger on request")
	var hull: PackedVector3Array = car.model.hull.duplicate()
	garage.turn_around(path)
	await _built()
	car = garage.cars[path]
	_check(car.model.hull != hull and garage.get_value(path, "flip", false), "turned around on request")
	garage.remove(path)
	await _wait(2)
	_check(not FileAccess.file_exists(path) and not garage.cars.has(path), "deleted")

	home.queue_free()
	await _wait(3)
	DirAccess.remove_absolute(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH + ".test"):
		DirAccess.rename_absolute(SAVE_PATH + ".test", SAVE_PATH)
	print("%d failure(s)" % _failures)
	quit(_failures)
