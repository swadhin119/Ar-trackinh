extends SceneTree
## Checks presets, custom values, saving and the automatic mode.
## Run: godot --headless --path . -s tests/test_graphics.gd   (resets this machine's saved graphics settings)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _run() -> void:
	var graphics: Node = root.get_node(^"Graphics")
	change_scene_to_file("res://world/home.tscn")
	await scene_changed
	await process_frame
	var sun: DirectionalLight3D = get_first_node_in_group(&"sun")
	var grass: MultiMeshInstance3D = current_scene.get_node(^"Grass")
	var lamp: Light3D = get_first_node_in_group(&"lamps")

	graphics.set_preset(0)
	_check(not sun.shadow_enabled and not lamp.shadow_enabled and absf(grass.multimesh.visible_instance_count - grass.multimesh.instance_count * graphics.PRESETS.grass[0]) < 2.0 and is_equal_approx(root.scaling_3d_scale, graphics.PRESETS.resolution[0])
			and get_first_node_in_group(&"blob_shadows").visible, "low")
	graphics.set_preset(3)
	_check(sun.shadow_enabled and lamp.shadow_enabled and grass.visible and root.msaa_3d == Viewport.MSAA_4X
			and grass.multimesh.visible_instance_count == grass.multimesh.instance_count, "ultra")
	graphics.set_value(&"grass", 0.4)
	graphics.set_fps_limit(30)
	_check(graphics.preset == graphics.CUSTOM and not graphics.auto and Engine.max_fps == 30
			and grass.multimesh.visible_instance_count < grass.multimesh.instance_count / 2, "custom value")
	graphics.values = {}
	graphics.fps_limit = 0
	graphics._load()
	_check(is_equal_approx(graphics.values.grass, 0.4) and graphics.values.shadows == 3 and graphics.fps_limit == 30, "saved and loaded")
	# Saved by a game whose presets were different.
	var old := ConfigFile.new()
	old.set_value("graphics", "auto", false)
	old.set_value("graphics", "preset", 1)
	old.set_value("values", "grass", 0.1)
	old.save(graphics.SAVE_PATH)
	graphics._load()
	_check(graphics.preset == 1 and is_equal_approx(graphics.values.grass, graphics.PRESETS.grass[1]), "an update brings the new presets")
	graphics.preset = graphics.CUSTOM
	graphics.set_value(&"grass", 0.4)

	graphics.set_fps_limit(60)
	graphics.set_auto()
	graphics.preset = 2
	graphics._use_preset()
	graphics._settle_time = 0.0
	for i in 600:
		graphics._adapt(0.1, 58.0)
	_check(graphics.preset == 2, "auto keeps the quality while the game runs well")
	for i in 40:
		graphics._adapt(0.1, 40.0)
	_check(graphics.preset == 2 and graphics.adapted < 1.0, "auto lowers the resolution first")
	for i in 1500:
		graphics._adapt(0.1, 60.0)
	_check(graphics.preset == 2 and graphics.adapted == 1.0, "auto brings the resolution back")
	for i in 25:
		graphics._adapt(0.1, 35.0)
	_check(graphics.preset == 1, "auto then lowers the quality")
	for i in 1200:
		graphics._adapt(0.1, 45.0)
	_check(graphics.preset == 0 and Engine.max_fps == 60, "45 pictures are better than an even 30")
	for i in 1200:
		graphics._adapt(0.1, 20.0)
	_check(graphics.preset == 0 and is_equal_approx(graphics.values.resolution, graphics.MIN_RESOLUTION), "auto goes down to the lowest")
	_check(Engine.max_fps == 30, "and then keeps an even 30")
	_check(graphics.bustle() < 0.5 and root.scaling_3d_scale > 0.39, "with fewer cars and people, and a picture that is not all squares")
	for i in 500:
		if Engine.max_fps == 30:
			graphics._adapt(0.1, 30.0)
	_check(Engine.max_fps == 60, "later it tries 60 again")
	for i in 60:
		graphics._adapt(0.1, 29.0)
	_check(Engine.max_fps == 30, "that was too much: back to 30")
	for i in 700:
		if Engine.max_fps == 30:
			graphics._adapt(0.1, 30.0)
	for i in 100:
		graphics._adapt(0.1, 59.0)
	_check(Engine.max_fps == 60, "and stays at 60 when that works")
	for i in 6000:
		graphics._adapt(0.1, 60.0)
	_check(graphics.bustle() == 1.0 and graphics.adapted == 1.0 and is_equal_approx(graphics.values.resolution, graphics.PRESETS.resolution[0]), "everything comes back")
	graphics.set_auto()
	graphics.preset = 1
	graphics._use_preset()
	graphics._settle_time = 0.0
	for i in 25:
		graphics._adapt(0.1, 45.0, 21.0, 9.0)
	_check(graphics.adapted == 1.0 and graphics.preset == 1 and graphics.bustle() < 1.0, "a slow processor gets fewer cars, not fewer pixels")
	graphics.set_fps_limit(60)
	_check(Engine.max_fps == 60, "unless the player wants something else")

	# The guard: also when he chose the quality himself.
	graphics.set_preset(3)
	graphics._settle_time = 0.0
	for i in 60:
		graphics._adapt(0.1, 48.0)
	_check(graphics.preset == 3 and not graphics.auto and graphics.adapted < 1.0, "a chosen quality stays, with fewer pixels")
	for i in 100:
		graphics._adapt(0.1, 18.0)
	_check(graphics.auto and graphics.preset < 3, "unless it is far too much: then it becomes automatic")

	# The upscaler: fewer lines, sharpened again. A choice of its own beside the quality.
	var lines := func(quality: int, how: int) -> float:
		graphics.set_preset(quality)
		graphics.set_upscaler(how)
		return graphics.get_viewport().scaling_3d_scale
	_check(lines.call(1, 0) < lines.call(1, 2) and lines.call(0, 0) == lines.call(0, 2), "the upscaler saves pixels from Medium on")
	graphics.set_preset(0)
	graphics.set_upscaler(1)
	_check(graphics._sharpen.visible and graphics.preset == 0, "it can be switched on for every quality")
	graphics.upscaler = 0
	graphics._load()
	_check(graphics.upscaler == 1, "and that is remembered")
	graphics.set_upscaler(2)
	_check(not graphics._sharpen.visible, "and off")
	graphics.set_upscaler(0)
	graphics.set_compatibility_mode(true)
	_check(graphics.is_compatibility_mode_chosen(), "old phone mode on")
	graphics.set_compatibility_mode(false)
	_check(not graphics.is_compatibility_mode_chosen(), "old phone mode off")

	for start in 2:
		graphics.watch_start()
	_check(not graphics.is_compatibility_mode_chosen(), "one crash at the start changes nothing")
	graphics.watch_start()
	_check(graphics.is_compatibility_mode_chosen(), "two crashes in a row switch to OpenGL")
	graphics.set_compatibility_mode(false)
	graphics.start_succeeded()
	_check(not FileAccess.file_exists(graphics.START_PATH), "a good start clears the count")

	var menu: CanvasLayer = current_scene.get_node(^"SettingsMenu")
	menu.open()
	_check(paused and menu._panel.visible, "menu pauses the game")
	var next: Button = menu._panel.get_child(0).get_child(1).get_child(3)
	graphics.set_auto()
	var seen := []
	for i in 5:
		next.pressed.emit()
		seen.append(-1 if graphics.auto else graphics.preset)
	_check(seen == [0, 1, 2, 3, -1], "quality button cycles: %s" % [seen])
	menu.close()
	_check(not paused, "menu resumes the game")
	DirAccess.remove_absolute(graphics.SAVE_PATH)
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
