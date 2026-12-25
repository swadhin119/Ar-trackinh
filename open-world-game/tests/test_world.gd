extends SceneTree
## Checks the open world: ground, border, trees, day and night, and a run along the whole road.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_world.gd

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
	home.get_node(^"Traffic").count = 0  # tests/test_traffic.gd looks at that
	root.add_child(home)
	await _wait(5)
	var terrain: Terrain = home.get_node(^"Terrain")
	var plants: Plants = home.get_node(^"Plants")
	var hero: Hero = home.get_node(^"Hero")
	var day: DayNight = home.get_node(^"DayNight")
	var space := terrain.get_world_3d().direct_space_state

	seed(5)
	var worst := 0.0
	for i in 1500:
		var x := randf_range(-490, 490)
		var z := randf_range(-490, 490)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 500, z), Vector3(x, -50, z), 1)
		var hit := space.intersect_ray(ray)
		while hit and hit.collider != terrain:
			ray.exclude = ray.exclude + [hit.rid]
			hit = space.intersect_ray(ray)
		worst = maxf(worst, absf(hit.position.y - terrain.height_at(x, z)) if hit else INF)
	_check(worst < 0.01, "the drawn ground is the solid ground (%.4f m)" % worst)

	# Along the road, from waypoint to waypoint.
	var road := Terrain.load_floats("res://world/terrain/road.bin")
	var clear := true
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = SphereShape3D.new()
	body.shape.radius = 0.5
	body.collision_mask = 3
	for i in range(0, road.size(), 3):
		for side: float in [-2.0, 0.0, 2.0]:
			body.transform.origin = Vector3(road[i], 0, road[i + 2]) + Vector3(side, 0, side)
			body.transform.origin.y = terrain.height_at(body.transform.origin.x, body.transform.origin.z) + 1.2
			clear = clear and space.intersect_shape(body, 1).is_empty()
	_check(clear, "nothing stands on the road")

	Input.action_press(&"sprint")
	hero.global_position = Vector3(road[0], road[1] + 0.2, road[2])
	var target := 3
	var frames := 0
	var lowest := INF
	while target < road.size() and frames < 24000:
		var way := Vector2(road[target] - hero.position.x, road[target + 2] - hero.position.z)
		if way.length() < 2.0:
			target += 9
			continue
		hero._yaw = atan2(-way.x, -way.y)
		Input.action_press(&"move_forward")
		await physics_frame
		frames += 1
		lowest = minf(lowest, hero.position.y - terrain.height_at(hero.position.x, hero.position.z))
	_check(target >= road.size() and lowest > -0.1, "ran around the whole road in %d s" % (frames / 60))

	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	var held := true
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		hero.global_position = way * 480.0 + Vector3.UP * 600.0
		var stop := hero.move_and_collide(way * 100.0)
		held = held and stop and hero.position.length() < 800.0 and absf(hero.position.dot(way)) < 501.0
	_check(held, "nobody gets past the border")
	hero.global_position = Vector3(100, -80, 100)
	await _wait(120)
	_check(absf(hero.position.y - terrain.height_at(hero.position.x, hero.position.z)) < 0.3, "a hero below the ground comes back up")

	await process_frame
	var few := plants.near_count()
	plants.set_near_distance(90.0)
	await process_frame
	await process_frame
	_check(few > 0 and plants.near_count() > few, "real trees near the camera: %d, then %d" % [few, plants.near_count()])

	var lake: Node3D = home.get_node(^"Lake")
	var deep: float = Lake.depth_at(terrain, lake.position.x, lake.position.z)
	_check(deep > 0.8 and deep < 1.6 and Lake.depth_at(terrain, 0.0, 26.0) == 0.0, "the lake is %.1f m deep and not on the road" % deep)
	var dry := true
	for i in Road.count():
		dry = dry and Lake.depth_at(terrain, Road.point(i).x, Road.point(i).z) == 0.0
	_check(dry, "no part of the road is under water")

	day.set_process(false)
	var lamps: Node3D = home.get_node(^"StreetLamps")
	day.hour = 12.0
	day.update()
	var noon: float = day.light.light_energy
	_check(day.night_amount() == 0.0 and lamps.night == 0.0 and day.clock_text() == "12:00 PM", "noon: lamps off")
	day.hour = 0.0
	day.update()
	_check(day.night_amount() == 1.0 and lamps.night == 1.0 and day.light.light_energy < noon * 0.5 and day.clock_text() == "12:00 AM", "midnight: lamps on")
	var jump := 0.0
	var before := day.light.light_energy
	for i in 1440:
		day.hour = i / 60.0
		day.update()
		jump = maxf(jump, absf(day.light.light_energy - before))
		before = day.light.light_energy
	_check(jump < 0.1, "light changes smoothly all day (%.3f)" % jump)
	day.hour = 23.0
	day.set_process(true)
	home.get_node(^"Clock").button.pressed.emit()
	await _wait(120)
	_check(day.hour > 1.9 and day.hour < 2.3, "a tap on the clock skips three hours")
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
