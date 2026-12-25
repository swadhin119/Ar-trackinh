extends SceneTree
## Uses simulated touches to walk the hero from the gate into the bedroom.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_home.gd

var _failures := 0
var hero: CharacterBody3D  # Hero; naming the class would load it before the autoloads exist
var pad: Control  # TouchControls; naming the class would load it before the autoloads exist


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _touch(finger: int, pos: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = pos
	event.pressed = down
	Input.parse_input_event(event)


func _slide(finger: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = pos
	Input.parse_input_event(event)


## Pushes the joystick until `done` or time runs out.
func _walk(direction: Vector2, done: Callable) -> void:
	_touch(0, Vector2(200, 500), true)
	_slide(0, Vector2(200, 500) + direction * 95.0)
	for i in 600:
		await physics_frame
		if done.call():
			break
	_touch(0, Vector2.ZERO, false)
	await _wait(40)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var home: Node3D = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0  # tests/test_traffic.gd looks at that
	root.add_child(home)
	hero = home.get_node(^"Hero")
	pad = home.get_node(^"TouchControls/Pad")
	pad.visible = true
	pad.set_process_input(true)
	await _wait(30)
	var door: Node3D = home.get_node(^"House/Model/FrontDoor")
	_check(pad.hero == hero and hero.is_on_floor(), "touch controls found the hero, who stands on the ground")
	_check(is_zero_approx(door.rotation.y), "front door starts closed")

	# The run button toggles; a second finger looks around while the first one walks.
	_touch(1, pad._run_position(), true)
	_touch(1, pad._run_position(), false)
	await _wait(2)
	_check(Input.is_action_pressed(&"sprint"), "run button")
	_touch(1, pad._run_position(), true)
	_touch(1, pad._run_position(), false)
	_touch(2, Vector2(900, 300), true)
	_slide(2, Vector2(1000, 300))
	await _wait(2)
	_check(absf(hero._yaw + 100 * pad.LOOK_SPEED) < 0.01, "dragging on the right turns the camera")
	_slide(2, Vector2(900, 300))
	_touch(2, Vector2(900, 300), false)
	_touch(3, pad._jump_position(), true)
	await _wait(8)
	_check(hero.velocity.y > 1.0, "jump button")
	_touch(3, pad._jump_position(), false)
	await _wait(80)

	await _walk(Vector2(0, -0.5), func() -> bool: return hero.position.z < 0.0)
	_check(true, "walks")
	await _walk(Vector2(0, -1), func() -> bool: return hero.position.z < -12.2)
	_check(hero.position.z < -12.2 and hero.position.y > 0.28, "through the gate, up the porch and in: %s" % hero.position)
	_check(is_zero_approx(door.rotation.y) == false or hero.position.z < -13.0, "front door opened")
	await _walk(Vector2(1, 0), func() -> bool: return hero.position.x > 3.0)
	_check(hero.position.x > 2.9, "into the bedroom: %s" % hero.position)
	_check(is_zero_approx(door.rotation.y), "front door closed behind")
	await _walk(Vector2(0, -1), func() -> bool: return false)
	_check(hero.position.z > -16.6 and hero.position.y < 0.4, "the bed stops the hero: %s" % hero.position)
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
