extends SceneTree
## Checks the way to Kata Nagar and the road up the mountain: the bridge carries a car, nobody gets
## out of the river on the city's side, and a car can drive to the turning place at the top.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_river.gd

var _failures := 0
var _car: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _press(action: StringName, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


## Steers along the points like a careful driver. Returns how far it got, and the largest height above the points.
func _follow(points: PackedVector3Array, speed: float, seconds: float) -> Vector2:
	var next := 1
	var off := 0.0
	for i in int(seconds * 60.0):
		var here := _car.global_position
		while next < points.size() - 1 and Vector2(points[next].x - here.x, points[next].z - here.z).length() < 7.0:
			next += 1
		var to := points[next] - here
		off = maxf(off, absf(here.y - points[maxi(next - 3, 0)].y))
		if next == points.size() - 1 and Vector2(to.x, to.z).length() < 7.0:
			break
		var turn := wrapf(atan2(to.x, to.z) - atan2(_car.global_basis.z.x, _car.global_basis.z.z), -PI, PI)
		_press(&"move_left", turn > 0.06)
		_press(&"move_right", turn < -0.06)
		_press(&"move_forward", _car.speed < speed)
		_press(&"move_back", _car.speed > speed + 3.0)
		await physics_frame
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(action)
	return Vector2(float(next) / (points.size() - 1), off)


func _run() -> void:
	var home: Node3D = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0
	root.add_child(home)
	root.get_node(^"Graphics").set_preset(0)
	var hero: CharacterBody3D = home.get_node(^"Hero")
	var terrain: Terrain = home.get_node(^"Terrain")
	var garage: Node = home.get_node(^"Garage")
	await _wait(10)

	# The deck, metre by metre, from the ring road into the city.
	var space := terrain.get_world_3d().direct_space_state
	var step := 0.0
	var lowest := INF
	for x: float in [51.5, 53.0, 59.0, 60.5]:
		var last := INF
		for z in range(22, -175, -1):
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 6.0, z), Vector3(x, -12.0, z)))
			var y: float = hit.position.y if hit else -99.0
			lowest = minf(lowest, y)
			if last != INF:
				step = maxf(step, absf(y - last))
			last = y
	_check(lowest > -0.1 and step < 0.15, "the bridge has no hole and no step (lowest %.2f m, step %.2f m)" % [lowest, step])
	_check(Road.is_paved(Vector3(53, 2, -80)) and not Road.is_paved(Vector3(20, 0, -80)), "it counts as road")

	# Out of the river: impossible to the north, easy to the south.
	var climbed := ""
	for x in range(-420, 461, 40):
		if absf(x - 56.0) < 25.0:
			continue
		var bank := River.banks(x)
		hero.global_position = Vector3(x, -7.5, bank.x + 6.0)
		hero.velocity = Vector3.ZERO
		hero._yaw = 0.0
		Input.action_press(&"sprint")
		Input.action_press(&"move_forward")
		for i in 150:
			_press(&"jump", i % 30 < 5)
			await physics_frame
		if hero.global_position.y > -1.0:
			climbed += " %d" % x
		Input.action_release(&"jump")
	_check(climbed == "", "nobody climbs out on the city's side" + climbed)
	hero.global_position = Vector3(0, -7.5, River.banks(0.0).y - 6.0)
	hero._yaw = PI
	await _wait(420)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_check(hero.global_position.y > -0.5, "but one gets out on the side of the house (%.1f m)" % hero.global_position.y)

	# By car.
	while garage.cars.is_empty() or not garage.busy.is_empty() or garage._thread:
		await process_frame
	_car = garage.cars.values()[0]
	_car.place(Vector3(53.0, 0.3, 18.0), PI)
	garage.enter(_car)
	await _wait(60)
	var over := PackedVector3Array()
	for z in range(16, -200, -2):
		over.append(Vector3(53.0 if z > -160 else 54.0, 0.6, z))
	var result := await _follow(over, 20.0, 40.0)
	_check(result.x > 0.95 and result.y < 3.5, "a car drives over the bridge into the city (%d %%)" % roundi(result.x * 100.0))

	var up := MountainRoad.points()
	var steep := 0.0
	var paved := true
	for i in range(1, up.size()):
		steep = maxf(steep, absf(up[i].y - up[i - 1].y) / Vector2(up[i].x - up[i - 1].x, up[i].z - up[i - 1].z).length())
		paved = paved and Road.is_paved(up[i]) and absf(terrain.height_at(up[i].x, up[i].z) - up[i].y) < 0.6
	_check(paved and steep < 0.17, "the mountain road lies on the ground, at most %d %% steep" % roundi(steep * 100.0))
	_car.place(up[3] + Vector3.UP * 0.4, atan2(up[5].x - up[3].x, up[5].z - up[3].z))
	await _wait(60)
	result = await _follow(up, 10.0, 100.0)
	_check(result.x > 0.95 and result.y < 4.0, "a car climbs %d m to the turning place (%d %% of the way)" % [roundi(up[-1].y - up[0].y), roundi(result.x * 100.0)])
	home.queue_free()
	await process_frame
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
