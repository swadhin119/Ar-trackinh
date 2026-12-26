extends SceneTree
## Checks the lands beyond the tunnel: the way there, ground and roads, borders, and that buildings
## come and go. Run: godot --headless --path . -s tests/test_lands.gd

var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: Variant, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	_failed += 0 if ok else 1


func _hit(space: PhysicsDirectSpaceState3D, x: float, z: float, from: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -200.0, z), 1))
	return hit.position.y if hit else -INF


func _run() -> void:
	var home: Node3D = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	await physics_frame
	await physics_frame
	var terrain: Node3D = home.get_node("Terrain")
	var lands: Node3D = home.get_node("Lands")
	var hero: CharacterBody3D = home.get_node("Hero")
	var space := home.get_world_3d().direct_space_state
	var camera := Camera3D.new()
	home.add_child(camera)

	# ---- in the valley nothing of it is drawn, and the other way round
	camera.position = Vector3(0, 5, 0)
	camera.make_current()
	await process_frame
	await process_frame
	_check(not home.get_node("JunglePlants").visible and home.get_node("Plants").visible, "the lands are hidden in the valley")
	_check(get_nodes_in_group(&"regions").all(func(region: Node) -> bool: return not region.is_loaded()), "and no building there is loaded")

	# ---- through the tunnel
	camera.position = Vector3(350, 12, 300)
	var tunnel := lands.get_node("Tunnel")
	for i in 600:
		await process_frame
		if tunnel.is_loaded():
			break
	_check(tunnel.is_loaded(), "the tunnel is there when one comes near")
	await physics_frame
	await physics_frame
	var data: PackedFloat32Array = FileAccess.get_file_as_bytes("res://world/terrain/tunnel.bin").to_float32_array()
	var clear := true
	var low := INF
	for i in range(2, data.size() - 2, 2):
		for k in 6:
			var at := Vector2(data[i], data[i + 1]).lerp(Vector2(data[i + 2], data[i + 3]), k / 6.0)
			var from := Vector3(at.x, 7.5, at.y)
			var ground := _hit(space, at.x, at.y, 10.0)
			var way := Vector2(data[i + 2], data[i + 3]) - at
			clear = clear and absf(ground - 6.0) < 0.5 and (way.length() < 0.1 or space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(way.x, 0, way.y) * 0.98, 1)).is_empty())
			low = minf(low, _hit(space, at.x, at.y, 500.0))
	_check(clear, "the road through the tunnel is clear and level")
	_check(low > 14.0, "a closed hill lies above it, at least %.1f m high" % low)

	# ---- ground and roads
	var worst := 0.0
	seed(3)
	for i in 400:
		var x := randf_range(560.0, 3500.0)
		var z := randf_range(-950.0, 2980.0)
		if absf(z - 600.0) < 190.0 and x < 1800.0 or Rect2(2500, -700, 500, 460).has_point(Vector2(x, z)) or Rect2(1550, 1955, 540, 350).has_point(Vector2(x, z)):
			continue
		var top := _hit(space, x, z, 500.0)
		if top > terrain.height_at(x, z) + 0.5:
			continue  # a stone or the hill of the tunnel
		if [Vector2(8, 0), Vector2(-8, 0), Vector2(0, 8), Vector2(0, -8)].any(func(off: Vector2) -> bool: return absf(terrain.height_at(x + off.x, z + off.y) - top) > 6.0):
			continue  # beside a cliff the physics engine is less exact
		worst = maxf(worst, absf(top - terrain.height_at(x, z)))
	_check(worst < 0.05, "height_at() is the ground that one stands on (%.3f m off)" % worst)
	for loop in [2, 3, 4, 5, 6]:
		worst = 0.0
		var steep := 0.0
		for i in range(0, Road.count(loop), 3):
			var point := Road.point(loop * Road.CITY + i)
			worst = maxf(worst, absf(_hit(space, point.x, point.z, point.y + 1.5) - point.y))
			steep = maxf(steep, absf(Road.direction(loop * Road.CITY + i).y))
		_check(worst < 0.8 and steep < 0.25, "road %d lies on solid ground (%.2f m off, %.0f %% steep)" % [loop, worst, steep * 100.0])
	var right := true
	for i in 60:
		var place := Vector3(randf_range(-400, 3400), 0, randf_range(-900, 2900))
		var best := INF
		for loop in 7:
			for k in Road.count(loop):
				best = minf(best, Road.flat(Road.point(loop * Road.CITY + k)).distance_to(Road.flat(place)))
		right = right and absf(Road.flat(Road.point(Road.nearest_s(place))).distance_to(Road.flat(place)) - best) < 0.01
	_check(right, "the nearest road is found")

	# ---- the way south, the snowy mountain, the sea
	var gap := 0.0
	var rise := 0.0
	var before := Road.point(Road.nearest_s(Vector3(1812, 0, 243)))
	for z in range(260, 1240, 10):  # follows the lowest value of the distance to a road
		var x := before.x
		for k in range(-30, 31):
			if absf(Lands.road_distance(before.x + k * 0.5, z)) < absf(Lands.road_distance(x, z)):
				x = before.x + k * 0.5
		gap = maxf(gap, absf(Lands.road_distance(x, z)))
		var here := Vector3(x, terrain.height_at(x, z), z)
		rise = maxf(rise, absf(here.y - before.y) / 10.0 if z > 270 else 0.0)
		before = here
	_check(gap < 1.5 and rise < 0.2, "a road leads through the mountains (%.1f m off, %.0f %% steep)" % [gap, rise * 100.0])
	_check(terrain.height_at(2800, 1640) > 205.0 and terrain.water_level(1700, 2600) == 0.0 and terrain.height_at(1700, 2600) < -5.0, "a high mountain, a deep sea")

	# ---- he swims in it
	camera.position = Vector3(1700, 5, 2590)
	hero.global_position = Vector3(1700, -4.0, 2600)
	for i in 150:
		await physics_frame
	_check(hero.swimming and hero.emote == "swim" and hero.global_position.y > -1.3 and hero.global_position.y < -0.7, "he swims at the surface (%.2f m)" % hero.global_position.y)
	hero.global_position = Vector3(1700, terrain.height_at(1700, 2380) + 0.2, 2380)
	for i in 30:
		await physics_frame
	_check(not hero.swimming and hero.emote == "" and hero.is_on_floor(), "and walks on the beach")

	# ---- nobody falls off
	var held := true
	for each: Array in [[Vector3(3560, 600, 0), Vector3.RIGHT], [Vector3(2000, 600, -1000), Vector3.FORWARD], [Vector3(2200, 600, 3030), Vector3.BACK], [Vector3(540, 600, 1800), Vector3.LEFT], [Vector3(3560, 600, 2500), Vector3.RIGHT], [Vector3(540, 600, 800), Vector3.LEFT], [Vector3(540, 600, -800), Vector3.LEFT]]:
		hero.global_position = each[0]
		held = held and hero.move_and_collide(each[1] * 100.0) != null
	_check(held, "nobody gets past the border")

	# ---- buildings come and go
	for each: Array in [["Madrid", Vector3(1180, 20, -480)], ["Nevada", Vector3(2750, 60, -520)], ["Airport", Vector3(1300, 20, 560)], ["Sagar", Vector3(1820, 12, 2300)], ["Raceway", Vector3(1110, 16, 1690)], ["Windmills", Vector3(2300, 30, 2000)], ["Jungle", Vector3(2800, 25, 640)]]:
		camera.position = each[1]
		var region := lands.get_node(each[0] as String)
		var start := Time.get_ticks_msec()
		while not region.is_loaded() and Time.get_ticks_msec() - start < 15000:
			await process_frame
		_check(region.is_loaded(), "%s is there after %.1f s" % [each[0], (Time.get_ticks_msec() - start) / 1000.0])
		if each[0] == "Sagar":
			await physics_frame
			await physics_frame
			var highest := -INF
			var lowest := INF
			for i in 41:
				var deck := _hit(space, lerpf(1885.0, 1932.0, i / 40.0), lerpf(2288.0, 2707.0, i / 40.0), 60.0)
				highest = maxf(highest, deck)
				lowest = minf(lowest, deck)
			_check(lowest > 1.0 and highest < 30.0, "one can drive over the sea to the island (deck %.1f to %.1f m)" % [lowest, highest])
			_check(lands.get_node("Sagar")._spinning.size() == 1, "the big wheel turns")
	_check(not lands.get_node("Madrid").is_loaded() and not home.get_node("Plants").visible, "what is far away is given up")
	hero.global_position = Vector3(2800, terrain.height_at(2800, 640) + 1.0, 640)
	for i in 60:
		await process_frame
	var trunks := 0
	for body: Node in home.get_node("JunglePlants").get_children():
		trunks += 1 if body is StaticBody3D else 0
	_check(trunks > 0 and trunks < 40, "trunks are solid only around the player (%d cells)" % trunks)
	print("FAILED %d" % _failed if _failed else "all good")
	quit(1 if _failed else 0)
