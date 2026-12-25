extends SceneTree
## Plays the hero with simulated input and checks the result.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_hero.gd

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame


func _run() -> void:
	var world: Node3D = load("res://world/test_ground.tscn").instantiate()
	root.add_child(world)
	var hero: CharacterBody3D = world.get_node(^"Hero")
	var skeleton: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	await _wait(1.0)
	_check(hero.is_on_floor(), "stands on the floor")
	_check(hero.get_node(^"Model").find_children("*", "MeshInstance3D", true, false).all(
			func(m: MeshInstance3D) -> bool: return m.mesh == null or m.mesh.surface_get_material(0).resource_path.ends_with(".tres")),
			"every mesh uses its material file")

	# Camera looks along -Z, so forward is -Z.
	for gait: Array in [["walk", 1.5], ["", 3.4], ["sprint", 5.0]]:
		hero.position = Vector3(0, 0, 60)
		Input.action_press(&"move_forward")
		if gait[0]:
			Input.action_press(gait[0])
		await _wait(1.5)
		var speed := Vector2(hero.velocity.x, hero.velocity.z).length()
		_check(absf(speed - gait[1]) < 0.05 and hero.velocity.z < 0.0, "%s speed %.2f m/s" % [gait[0] if gait[0] else "jog", speed])
		_check(hero.model.global_basis.z.dot(Vector3.FORWARD) > 0.99, "  faces the way it moves")
		var slide := await _foot_slide(skeleton)
		_check(slide < speed * 0.25, "  planted foot slides %.2f m/s" % slide)
		if gait[0]:
			Input.action_release(gait[0])
	Input.action_release(&"move_forward")
	await _wait(1.5)
	_check(hero.velocity.length() < 0.01, "stops")
	var lean := 0.0
	for i in 420:
		await physics_frame
		var feet := (skeleton.get_bone_global_pose(skeleton.find_bone("LeftFoot")).origin + skeleton.get_bone_global_pose(skeleton.find_bone("RightFoot")).origin) / 2.0
		lean = maxf(lean, (skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin - feet).angle_to(Vector3.UP))
	_check(lean < deg_to_rad(11.0), "stands upright all the time (%.0f degrees)" % rad_to_deg(lean))

	var floor_y := hero.position.y
	Input.action_press(&"jump")
	await _wait(0.05)
	Input.action_release(&"jump")
	var peak := 0.0
	var states := {}
	for i in 90:
		await physics_frame
		peak = maxf(peak, hero.position.y - floor_y)
		states[hero._state] = true
	_check(absf(peak - hero.jump_height) < 0.08, "jumps %.2f m" % peak)
	_check(states.has(&"jump") and states.has(&"fall") and states.has(&"land") and hero._state == &"ground",
			"jump animations: %s" % [states.keys()])
	hero.position = Vector3(9, 0, -1)
	Input.action_press(&"move_forward")
	await _wait(3.2)
	Input.action_release(&"move_forward")
	_check(hero.position.y > 1.5, "climbs the ramp to %.2f m" % hero.position.y)
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)


## Median horizontal speed of whichever foot is lowest.
func _foot_slide(skeleton: Skeleton3D) -> float:
	var feet := [skeleton.find_bone("LeftToes"), skeleton.find_bone("RightToes")]
	var last := []
	var speeds := []
	for i in 90:
		await physics_frame
		var now := feet.map(func(b: int) -> Vector3: return skeleton.global_transform * skeleton.get_bone_global_pose(b).origin)
		if last:
			var low := 0 if now[0].y < now[1].y else 1
			var move: Vector3 = now[low] - last[low]
			speeds.append(Vector2(move.x, move.z).length() * 60.0)
		last = now
	speeds.sort()
	return speeds[speeds.size() / 2]
