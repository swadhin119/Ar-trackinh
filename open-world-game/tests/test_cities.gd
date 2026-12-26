extends SceneTree
## Checks the houses of the cities: they leave the streets, banks, shops and parked cars free, and their windows mirror the skyline.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_cities.gd

var _failures := 0
var home: Node3D
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


## Is there something of a Region between two places?
func _is_built(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to)
	ray.hit_from_inside = true
	ray.hit_back_faces = true
	for i in 6:
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return false
		if hit.collider is Region:
			return true
		ray.exclude += [hit.rid]
	return false


func _come(place: Vector3, region: Node) -> void:
	var hero: Node3D = home.get_node(^"Hero")
	hero.global_position = place
	var start := Time.get_ticks_msec()
	while not region.is_loaded() and Time.get_ticks_msec() - start < 20000:
		await process_frame
	for i in 6:
		await physics_frame


func _run() -> void:
	seed(5)
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	var terrain: Node3D = home.get_node(^"Terrain")
	var lands: Node3D = terrain.lands
	var parked: Node3D = home.get_node(^"Traffic/Parked")
	space = home.get_world_3d().direct_space_state
	for each: Array in [["Madrid", Road.MADRID, Vector3(1150.0, 26.0, -447.0)], ["Sagar", Road.SAGAR, Vector3(1820.0, 10.0, 2160.0)]]:
		var region := lands.get_node(each[0] as String)
		await _come(each[2], region)
		_check(region.is_loaded(), "%s is there" % each[0])
		if not region.is_loaded():
			continue
		var blocked := 0
		var last := Vector3.INF
		for i in range(0, Road.count(each[1]), 2):
			for side: float in [-3.4, 0.0, 3.4]:
				var at := Road.at(each[1] * Road.CITY + i, side)
				blocked += 1 if _is_built(at + Vector3.UP * 4.5, at + Vector3.UP * 0.6) else 0
			var middle := Road.at(each[1] * Road.CITY + i, 0.0) + Vector3.UP * 1.4
			if last != Vector3.INF and last.distance_to(middle) < 12.0:
				blocked += 1 if _is_built(last, middle) else 0
			last = middle
		_check(blocked == 0, "no house stands on the streets of %s (%d places)" % [each[0], blocked])
		var hidden := 0
		var places: Array = parked._places(each[1])
		for place in places:
			hidden += 1 if _is_built(place.at.origin + Vector3.UP * 3.0, place.at.origin + Vector3.UP * 0.5) else 0
		_check(places.size() > 20 and hidden == 0, "%d places to park, %d in a house" % [places.size(), hidden])
		var look: ShaderMaterial = region.material
		_check(look.shader.resource_path.ends_with("region_glass.gdshader") and look.get_shader_parameter(&"skyline") is Texture2D, "the windows of %s mirror its skyline" % each[0])
		await process_frame
		_check(lands.material.get_shader_parameter(&"skyline") == look.get_shader_parameter(&"skyline"), "and so do its wet streets")
		var tall := 0
		for part: MeshInstance3D in region._model.find_children("*", "MeshInstance3D", true, false):
			tall = maxi(tall, int(part.get_aabb().size.y))
		_check(tall > 90, "its highest houses are %d m high" % tall)
		if each[0] == "Madrid":
			for stand: Transform3D in BazaarSites.find() + BankSites.PLACES.map(BankSites.stand):
				if stand.origin.x < 700.0 or stand.origin.x > 1650.0 or stand.origin.z > -100.0:
					continue
				var inside := 0
				for x in range(-10, 11, 4):
					for z in range(-4, 13, 4):
						var at := stand * Vector3(x, 0.0, z)
						at.y = terrain.height_at(at.x, at.z)
						inside += 1 if _is_built(at + Vector3.UP * 7.0, at + Vector3.UP * 0.5) else 0
				_check(inside == 0, "the ground of the shops or bank at %.0f, %.0f is free (%d)" % [stand.origin.x, stand.origin.z, inside])

	# ---- the castle in the sea
	var castle := lands.get_node(^"Castle")
	await _come(Vector3(1430.0, 4.0, 2370.0), castle)
	_check(castle.is_loaded(), "the castle is there")
	var last_y := 1.9
	var is_even := true
	for i in 30:
		var z := lerpf(2366.0, 2424.0, i / 29.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(1430.0, 5.0, z), Vector3(1430.0, -3.0, z)))
		var y: float = hit.position.y if hit else -9.0
		is_even = is_even and absf(y - last_y) < 0.5
		last_y = y
	_check(is_even and terrain.height_at(1430.0, 2364.0) > 1.3, "a causeway leads from the beach to it (beach %.1f m, town %.1f m)" % [terrain.height_at(1430.0, 2364.0), last_y])
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
