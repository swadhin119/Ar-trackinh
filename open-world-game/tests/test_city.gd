extends SceneTree
## Checks the neon city: ground, walls, loading and giving up its parts, and the traffic loop.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_city.gd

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


## Until nothing is loading any more, however fast the frames go by.
func _loaded(city: City) -> void:
	await _wait(10)
	for i in 4000:
		if not city.is_loading():
			break
		OS.delay_msec(1)
		await process_frame
	await _wait(5)


func _run() -> void:
	var home: Node3D = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0
	root.add_child(home)
	var graphics: Node = root.get_node(^"Graphics")
	graphics.set_preset(1)
	var city: City = home.get_node(^"City")
	var hero: CharacterBody3D = home.get_node(^"Hero")
	var terrain: Terrain = home.get_node(^"Terrain")
	var day: DayNight = home.get_node(^"DayNight")
	var plants: Plants = home.get_node(^"Plants")
	await _loaded(city)

	var uneven := 0.0
	for x in range(-124, 186, 6):
		for z in range(-350, -162, 6):
			uneven = maxf(uneven, absf(terrain.height_at(x, z)))
	_check(uneven < 0.01, "level ground under the city (%.3f m)" % uneven)
	var in_way := 0
	for i in range(0, plants._data.size(), Plants.FLOATS):
		in_way += int(City.distance(Vector3(plants._data[i], 0, plants._data[i + 2])) < 2.0)
	_check(in_way == 0, "no tree stands in it")

	var towers := city.parts.filter(func(part: City.Part) -> bool: return part.name.begins_with("base") and part.node != null)
	_check(towers.size() == 18, "all blocks have their towers")
	_check(city.near_count() == 0, "no street furniture is loaded at home")
	_check(day._mood == 0.0, "the sky at home is the usual one")

	# The avenue: from the ring road to the gate and on, sprinting.
	hero.global_position = Vector3(59, 0.5, 20)
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	hero._yaw = 0.0
	var most := 0
	for i in 60 * 75:
		await physics_frame
		most = maxi(most, city.near_count())
		if hero.position.z < -294.0:
			break
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_check(hero.position.z < -294.0 and absf(hero.position.x - 59.0) < 3.0, "ran over the bridge and through the city")
	_check(most >= 2 and most <= 9, "only the blocks nearby had their small things: %d of 18 at most" % most)
	_check(day._mood > 0.99, "the sky is violet there")

	var clear := true
	var space := terrain.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = SphereShape3D.new()
	body.shape.radius = 0.5
	body.collision_mask = 3
	var bend := 0.0
	for i in Road.count(1):
		for side: float in [-3.0, 0.0, 3.0]:
			body.transform.origin = Road.at(Road.CITY + i, side) + Vector3.UP
			clear = clear and space.intersect_shape(body, 1).is_empty()
		bend = maxf(bend, Road.heading(Road.CITY + i).angle_to(Road.heading(Road.CITY + i + 1)))
	_check(clear, "nothing stands on the traffic loop")
	_check(bend < 0.5, "it closes without a kink (%.2f)" % bend)
	_check(is_inf(Road.way(5, Road.CITY + 5)) and Road.loop_of(Road.around(Road.CITY - 3.0)) == 1 and Road.loop_of(Road.around(-3.0)) == 0, "the two roads are kept apart")

	# Into a wall.
	hero.global_position = Vector3(56, 0.2, -248)
	hero._yaw = -PI / 2.0
	Input.action_press(&"move_forward")
	await _wait(300)
	Input.action_release(&"move_forward")
	_check(hero.position.x > 60.0 and hero.position.x < 64.5, "walls are solid (%.1f)" % hero.position.x)

	var traffic: Node3D = home.get_node(^"Traffic")
	traffic.count = 6
	for i in 60 * 40:
		await physics_frame
		if traffic.rides.size() == 6 and i > 600:
			break
	_check(traffic.rides.size() == 6 and traffic.rides.all(func(ride: RefCounted) -> bool: return Road.loop_of(ride.s) == 1), "%d cars drive in the city" % traffic.rides.size())
	await _wait(600)
	var off := 0.0
	for ride in traffic.rides:
		off = maxf(off, absf(ride.car.global_position.y))
	_check(off < 0.3, "on its streets (%.2f m)" % off)

	hero.global_position = Vector3(0, 0.5, 200)
	await _wait(30)
	_check(city.near_count() == 0, "all of it is given up again after leaving")
	var far: Array = city.parts.filter(func(part: City.Part) -> bool: return part.node != null and part.node.visible)
	_check(far.size() == 1 and far[0].name == "far", "from far away it is a single mesh")
	home.queue_free()
	await process_frame
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
