extends SceneTree
## The controls on the screen and how they are set up; and that heavy car files become light cars:
##   godot --headless --path . --fixed-fps 60 -s tests/test_controls.gd

var _failures := 0
var pad: Control


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _triangles(mesh: Mesh) -> int:
	var sum := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		sum += (indices.size() if indices else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return sum


func _run() -> void:
	var settings: Script = load("res://ui/control_settings.gd")
	var kept := FileAccess.get_file_as_bytes(settings.SAVE_PATH)
	DirAccess.remove_absolute(settings.SAVE_PATH)
	settings.read()
	root.size = Vector2i(1280, 720)
	var home: Node3D = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0
	root.add_child(home)
	pad = home.get_node(^"TouchControls/Pad")
	pad.visible = true
	pad.set_process_input(true)
	var hero: Node3D = home.get_node(^"Hero")
	var life: Node = home.get_node(^"Life")
	await _wait(30)

	# ---- joystick
	var low := Vector2(180, 560)
	pad._touch_down(1, low)
	pad._drag(1, low + Vector2(0, -5))
	_check(not Input.is_action_pressed(&"move_forward"), "a trembling thumb does not move him")
	pad._drag(1, low + Vector2(0, -80))
	_check(Input.is_action_pressed(&"move_forward") and not Input.is_action_pressed(&"sprint"), "pushed up he walks")
	pad._drag(1, low + Vector2(0, -145))
	_check(Input.is_action_pressed(&"sprint"), "further up he runs")
	pad._drag(1, low + Vector2(0, -50))
	_check(not Input.is_action_pressed(&"sprint"), "and back again")
	pad._drag(1, low + Vector2(0, -145))
	pad._touch_up(1)
	_check(not Input.is_action_pressed(&"sprint") and not Input.is_action_pressed(&"move_forward"), "let go he stops")
	pad._touch_down(1, low)
	pad._drag(1, low + Vector2(0, -210))
	pad._touch_up(1)
	await _wait(10)
	_check(Input.is_action_pressed(&"sprint") and Input.is_action_pressed(&"move_forward"), "let go far up he keeps running")
	pad._touch_down(1, low)
	pad._touch_up(1)
	_check(not Input.is_action_pressed(&"sprint") and not Input.is_action_pressed(&"move_forward"), "until the joystick is touched again")

	# ---- weapons
	life.give_weapon("rifle")
	hero.arms.choose(2)
	await _wait(5)
	var buttons: Dictionary = pad._buttons()
	_check(buttons.has(&"FIRE") and buttons.has(&"AIM") and not buttons.has(&"FIRE 2"), "weapon buttons")
	var overlaps := []
	for a: StringName in buttons:
		for b: StringName in buttons:
			if a < b and buttons[a].at.distance_to(buttons[b].at) < buttons[a].radius + buttons[b].radius and not buttons[a].has("wide") and not buttons[b].has("wide"):
				overlaps.append([a, b])
	_check(overlaps.is_empty(), "no two buttons lie on each other %s" % [overlaps])
	settings.change(&"left_fire", true)
	buttons = pad._buttons()
	pad._touch_down(4, buttons[&"FIRE 2"].at)
	pad._touch_down(5, buttons[&"FIRE"].at)
	pad._touch_up(4)
	_check(Input.is_action_pressed(&"fire"), "one of two fire buttons is still held")
	pad._touch_up(5)
	_check(not Input.is_action_pressed(&"fire"), "now none")
	settings.change(&"look", 2.0)
	var before: float = hero._yaw
	pad._touch_down(2, Vector2(700, 200))
	pad._drag(2, Vector2(750, 200))
	pad._touch_up(2)
	_check(absf(before - hero._yaw - 50 * pad.LOOK_SPEED * 2.0) < 0.001, "the camera speed can be set")

	# ---- moving the buttons
	var usual: Vector2 = pad._buttons()[&"JUMP"].at
	pad.edit("walk")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = usual
	pad._edit_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = usual + Vector2(-60, -40)
	pad._edit_input(drag)
	pad.resize_edited(0.1)
	pad.edit("")
	settings.read()
	var now: Dictionary = pad._buttons()[&"JUMP"]
	_check(now.at.distance_to(usual + Vector2(-60, -40)) < 1.0 and settings.place(&"JUMP")[2] > 1.05, "a button stays where the player put it, also after a restart")
	_check(not Input.is_action_pressed(&"jump"), "and moving it does not press it")
	settings.reset_places()
	_check(pad._buttons()[&"JUMP"].at == usual, "and it goes back")
	var file := FileAccess.open(settings.SAVE_PATH, FileAccess.WRITE)
	file.store_string("[controls]\nlook=\"x\"\nsteering=77\nsize=900.0\n[places]\nJUMP=[1,2]\nFIRE=[nan,0.0,1.0]\n")
	file.close()
	settings.read()
	_check(settings.value(&"look") == 1.0 and settings.value(&"steering") == 2 and settings.value(&"size") == 1.4 and settings.moved.is_empty(), "a broken file does no harm")
	DirAccess.remove_absolute(settings.SAVE_PATH)
	settings.read()

	# ---- driving
	var garage: Node3D = home.get_node(^"Garage")
	for i in 4000:
		if not garage.cars.is_empty():
			break
		OS.delay_msec(5)
		await process_frame
	garage.enter(garage.cars.values()[0])
	await _wait(5)
	settings.change(&"steering", 1)
	buttons = pad._buttons()
	pad._touch_down(1, buttons[&"LEFT"].at)
	_check(Input.is_action_pressed(&"move_left"), "arrows steer")
	pad._drag(1, buttons[&"RIGHT"].at)
	_check(Input.is_action_pressed(&"move_right") and not Input.is_action_pressed(&"move_left"), "the thumb slides from one to the other")
	pad._touch_down(2, buttons[&"GAS"].at)
	pad._drag(2, buttons[&"BRAKE"].at)
	_check(Input.is_action_pressed(&"move_back") and not Input.is_action_pressed(&"move_forward"), "and from the gas to the brake")
	pad._touch_up(1)
	pad._touch_up(2)
	_check(not Input.is_action_pressed(&"move_right") and not Input.is_action_pressed(&"move_back"), "let go")
	garage.leave()
	await _wait(3)
	var menu: CanvasLayer = home.get_node(^"SettingsMenu")
	menu.open()
	menu._start_edit()
	_check(pad._editing == "walk", "the layout is opened from the settings")
	menu._end_edit()
	menu.close()
	_check(pad._editing == "" and not paused, "and closed again")

	# ---- heavy files
	var path := "user://cars/test heavy.glb"
	DirAccess.make_dir_recursive_absolute("user://cars")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://cars/kuhl_supra.glb"), ProjectSettings.globalize_path(path))
	var garage_class: Script = garage.get_script()
	var start := Time.get_ticks_msec()
	var result: Dictionary = garage_class.read_model(path, true, 1.0, 512)
	var first := Time.get_ticks_msec() - start
	_check(result.model != null, "an added file becomes a car")
	if result.model:
		var body := _triangles(result.model.body)
		_check(body <= 16000 * 1.7 and result.model.body.get_surface_count() <= 14, "a light one: %d triangles, %d surfaces" % [body, result.model.body.get_surface_count()])
		_check(result.model.far != null and result.model.far.get_surface_count() <= 2, "with a simple version for far away")
		garage_class._kept = {}
		start = Time.get_ticks_msec()
		var again: Dictionary = garage_class.read_model(path, true, 1.0, 512)
		var second := Time.get_ticks_msec() - start
		_check(again.model != null and _triangles(again.model.body) == body and again.model.wheel_positions == result.model.wheel_positions and second < first, "the next time it comes ready from the disk: %d instead of %d ms" % [second, first])
	DirAccess.remove_absolute(path)

	if kept:
		file = FileAccess.open(settings.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(kept)
		file.close()
	else:
		DirAccess.remove_absolute(settings.SAVE_PATH)
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
