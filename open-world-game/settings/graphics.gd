extends Node
## Graphics quality (autoload "Graphics"): presets, custom values, saving, and an automatic mode
## that starts from a guess about the device and lowers the quality while the game runs too slowly.
##
## Scenes opt in through groups: "sun" (DirectionalLight3D), "lamps" (other lights),
## "grass" (with set_amount(), like world/grass/grass.gd), "plants" (Plants) and "terrain" (Terrain).

signal changed
## The quality that the player chose was far too much for this device: it is automatic again.
signal gave_up

const SAVE_PATH := "user://graphics.cfg"
## Read by the engine at startup (application/config/project_settings_override).
const OVERRIDE_PATH := "user://override.cfg"
## Exists while the game is starting; holds how many starts in a row did not get through.
const START_PATH := "user://starting"
const START_SECONDS := 6.0

const PRESET_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
## One value per preset, in the same order as PRESET_NAMES.
const PRESETS := {
	resolution = [0.65, 0.8, 1.0, 1.0],
	shadows = [0, 1, 2, 3],
	grass = [0.2, 0.5, 0.9, 1.0],
	detail = [0, 1, 2, 3],
	antialiasing = [0, 1, 1, 2],
	effects = [false, false, true, true],
}
const CUSTOM := 4
const VERSION := 5  # of the presets; raise it when they change
## Below this everything is only squares, and it hardly gets faster.
const MIN_RESOLUTION := 0.5
## With the upscaler the world is drawn with this share of the lines: that pays for it.
const UPSCALER_LINES := 0.88
## 3D is never drawn with more lines than this: on a small, very sharp screen nobody can tell.
const MAX_LINES := 1080.0
const MAX_LINES_PHONE := 900.0
## The automatic mode first lowers the resolution to this share, unseen by most, then the preset.
const MIN_ADAPTED := 0.8
## Phones that do not even reach 40 at the lowest quality get an even 30, which looks smoother
## than something that jumps between 25 and 40.
const STEADY_FPS := 30
const HOPELESS := 40.0
## At the even 30 it tries 60 again after this time; every try that fails doubles it.
const TRY_AFTER := 25.0
const TRY_AFTER_MOST := 400.0
const TRIAL := 5.0
## When the processor is what is slow, fewer pixels do not help: then there are fewer cars and people about,
## and small things are drawn less far away. One value per strain.
const MAX_STRAIN := 2
const STRAIN_COUNT: Array[float] = [1.0, 0.6, 0.35]
const STRAIN_REACH: Array[float] = [1.0, 0.8, 0.6]

## Directional shadow map size, filter, distance in metres, number of splits.
const SHADOW_LEVELS := [
	null,
	{size = 1024, filter = RenderingServer.SHADOW_QUALITY_HARD, distance = 24.0},
	{size = 2048, filter = RenderingServer.SHADOW_QUALITY_SOFT_LOW, distance = 45.0},
	{size = 4096, filter = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, distance = 80.0},
]

## Distances in metres: up to where trees are real models, and where the ground gets coarser.
## mesh_error: by how many pixels simplified models may differ. city: up to where its small things are.
const DETAIL_LEVELS := [
	{trees = 14.0, ground_near = 100.0, ground_far = 200.0, mesh_error = 4.0, city = 26.0},
	{trees = 32.0, ground_near = 130.0, ground_far = 280.0, mesh_error = 2.0, city = 45.0},
	{trees = 60.0, ground_near = 180.0, ground_far = 380.0, mesh_error = 1.0, city = 75.0},
	{trees = 80.0, ground_near = 260.0, ground_far = 550.0, mesh_error = 1.0, city = 120.0},
]

## True: `preset` is chosen, and adjusted while playing, by the game.
var auto := true
## Index into PRESET_NAMES, or CUSTOM.
var preset := 1
var values := {}
var fps_limit := 60
## Finds lost edges again after enlarging (settings/sharpen.gdshader). 0: from Medium on, 1: always, 2: never.
var upscaler := 0
## 0: no, 1: the number, 2: and what holds the game up.
var show_fps := 0
## Holds the frame rate even when the player chose the quality himself: first by a lower resolution, and when
## that is not nearly enough, by going back to the automatic mode.
var guard := true

## Share of the chosen resolution in use now; below 1 only while the automatic mode needs it.
var adapted := 1.0

var _slow_time := 0.0
var _good_time := 0.0
var _good_needed := 12.0
var _steady := false
var _steady_time := 0.0
var _try_after := TRY_AFTER
var _trial := 0.0
var _settle_time := 4.0
var _strain := 0
var _sharpen: ColorRect
## Milliseconds per picture, evened out. gpu is 0 where the device does not tell.
var cpu_ms := 0.0
var gpu_ms := 0.0
var _frame_begun := 0
var _look_for_loading := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile"):
		watch_start()
	_load()
	get_tree().scene_changed.connect(apply)
	get_tree().process_frame.connect(func() -> void: _frame_begun = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(_measure)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	apply.call_deferred()


## Just before a picture is drawn: what the last one took.
func _measure() -> void:
	var view := get_viewport().get_viewport_rid()
	var steps := clampf(Engine.physics_ticks_per_second / maxf(Engine.get_frames_per_second(), 10.0), 0.0, 4.0)
	var cpu := (Time.get_ticks_usec() - _frame_begun) / 1000.0 + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0 * steps \
			+ RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
	cpu_ms = lerpf(cpu_ms, cpu, 0.05)
	gpu_ms = lerpf(gpu_ms, RenderingServer.viewport_get_measured_render_time_gpu(view), 0.05)


## How many cars and people there should be, of the usual number.
func bustle() -> float:
	return STRAIN_COUNT[_strain]


## One line that tells what holds the game up.
func report() -> String:
	return "%d FPS   processor %.0f ms   picture %s ms   %d calls   %d lines   %s%s%s" % [Engine.get_frames_per_second(), cpu_ms, "%.0f" % gpu_ms if gpu_ms > 0.0 else "?",
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), get_viewport().scaling_3d_scale * get_window().size.y,
			"Custom" if preset == CUSTOM else PRESET_NAMES[preset], " auto" if auto else "", " -%d" % _strain if _strain else ""]


func _notification(what: int) -> void:
	# Leaving the game normally is not a crash.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		start_succeeded()


## Some phones crash on Vulkan as soon as something is drawn, before the player can reach the
## settings. After two failed starts in a row the game switches itself to OpenGL.
func watch_start() -> void:
	var failed := int(FileAccess.get_file_as_string(START_PATH)) if FileAccess.file_exists(START_PATH) else 0
	if failed >= 2 and not is_compatibility_mode_running():
		set_compatibility_mode(true)
		failed = 0
	var file := FileAccess.open(START_PATH, FileAccess.WRITE)
	if file:
		file.store_string(str(failed + 1))
		file.close()
	get_tree().create_timer(START_SECONDS).timeout.connect(start_succeeded)


func start_succeeded() -> void:
	if FileAccess.file_exists(START_PATH):
		DirAccess.remove_absolute(START_PATH)


func set_auto() -> void:
	auto = true
	adapted = 1.0
	_calm()
	_good_needed = 12.0
	preset = guess_preset()
	_use_preset()


func set_preset(index: int) -> void:
	auto = false
	adapted = 1.0
	_calm()
	preset = index
	_use_preset()


func _calm() -> void:
	_steady = false
	_trial = 0.0
	_try_after = TRY_AFTER
	_strain = 0


## Changes one value of PRESETS and switches to "Custom".
func set_value(key: StringName, value: Variant) -> void:
	auto = false
	adapted = 1.0
	preset = CUSTOM
	values[key] = value
	_commit()


func set_fps_limit(limit: int) -> void:
	fps_limit = limit
	_calm()
	_commit()


func set_guard(on: bool) -> void:
	guard = on
	if not on and not auto:
		adapted = 1.0
	_commit()


func set_upscaler(how: int) -> void:
	upscaler = how
	_commit()


func is_upscaling() -> bool:
	return upscaler == 1 or upscaler == 0 and values.detail >= 1


func set_show_fps(how: int) -> void:
	show_fps = how
	_commit()


## OpenGL runs on old phones and avoids broken Vulkan drivers. Takes effect at the next start.
func set_compatibility_mode(on: bool) -> void:
	if on:
		var file := ConfigFile.new()
		for suffix: String in ["", ".mobile"]:
			file.set_value("rendering", "renderer/rendering_method" + suffix, "gl_compatibility")
		file.save(OVERRIDE_PATH)
	else:
		DirAccess.remove_absolute(OVERRIDE_PATH)
	changed.emit()


func is_compatibility_mode_chosen() -> bool:
	return FileAccess.file_exists(OVERRIDE_PATH)


func is_compatibility_mode_running() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## A cautious first guess; the automatic mode corrects it downwards.
func guess_preset() -> int:
	var memory_gb: float = OS.get_memory_info().physical / 1073741824.0
	if OS.has_feature("mobile"):
		if is_compatibility_mode_running() or OS.has_feature("arm32") or memory_gb < 5.0 or OS.get_processor_count() < 8:
			return 0
		return 1 if memory_gb < 9.0 else 2
	return 1 if is_compatibility_mode_running() or memory_gb < 6.0 else 3


func apply() -> void:
	Engine.max_fps = STEADY_FPS if _steady else fps_limit
	# A phone that is too slow for the physics slows down a little instead of getting stuck.
	Engine.max_physics_steps_per_frame = 4
	var viewport := get_viewport()
	var lines := maxf(get_window().size.y, 1.0)
	viewport.scaling_3d_scale = clampf(values.resolution * adapted * minf(1.0, (MAX_LINES_PHONE if OS.has_feature("mobile") else MAX_LINES) / lines), 0.25, 1.0)
	if is_upscaling():
		viewport.scaling_3d_scale = maxf(viewport.scaling_3d_scale * UPSCALER_LINES, 0.25)
	_show_upscaler(viewport.scaling_3d_scale)
	viewport.msaa_3d = values.antialiasing

	var shadow: Variant = SHADOW_LEVELS[values.shadows]
	if shadow:
		RenderingServer.directional_shadow_atlas_set_size(shadow.size, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(shadow.filter)
		RenderingServer.positional_soft_shadow_filter_set_quality(shadow.filter)
	else:  # unused shadow maps would only take up memory
		RenderingServer.directional_shadow_atlas_set_size(256, true)
	viewport.positional_shadow_atlas_size = 2048 if values.shadows >= 2 else 0
	for blob: Node3D in get_tree().get_nodes_in_group(&"blob_shadows"):
		blob.visible = shadow == null
	for sun: DirectionalLight3D in get_tree().get_nodes_in_group(&"sun"):
		sun.shadow_enabled = shadow != null
		sun.light_cull_mask = 0xFFFFF if shadow else 0xFFFFF & ~(1 << (House.INSIDE_LAYER - 1))
		if shadow:
			sun.directional_shadow_max_distance = shadow.distance
			# One picture for all distances: with several, tall houses are missing in that of the nearest.
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	for lamp: Light3D in get_tree().get_nodes_in_group(&"lamps"):
		lamp.shadow_enabled = values.shadows >= 2

	for grass: MultiMeshInstance3D in get_tree().get_nodes_in_group(&"grass"):
		if grass.multimesh:
			grass.set_amount(values.grass)

	var detail: Dictionary = DETAIL_LEVELS[values.detail]
	var reach := STRAIN_REACH[_strain]
	viewport.mesh_lod_threshold = detail.mesh_error / reach
	for plants: Plants in get_tree().get_nodes_in_group(&"plants"):
		plants.set_near_distance(detail.trees * reach)
		plants.set_look(values.detail >= 2, shadow != null)
	for terrain: Terrain in get_tree().get_nodes_in_group(&"terrain"):
		terrain.set_detail(detail.ground_near * reach, detail.ground_far * reach)
		terrain.set_look(values.detail >= 2, shadow.distance if shadow else 0.0)

	for city: City in get_tree().get_nodes_in_group(&"city"):
		city.set_near_distance(detail.city * reach)

	# Windows and wet streets of the cities, see world/mirror.gdshaderinc.
	RenderingServer.global_shader_parameter_set(&"mirror_power", 1.0 if values.detail >= 1 else 0.0)

	var world := viewport.find_world_3d()
	if world and world.environment:
		world.environment.glow_enabled = values.effects
		var sky := world.environment.sky
		# The sky mirrored in cars and windows.
		world.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if values.detail >= 1 else Environment.REFLECTION_SOURCE_DISABLED
		if sky:  # sharper reflections
			sky.radiance_size = Sky.RADIANCE_SIZE_128 if values.detail >= 2 else Sky.RADIANCE_SIZE_32
		world.environment.ssao_enabled = values.effects  # Forward+ only; ignored elsewhere
	changed.emit()


## A picture-sized rectangle behind all buttons and texts and in front of the world.
func _show_upscaler(scale: float) -> void:
	if _sharpen == null:
		var layer := CanvasLayer.new()
		layer.layer = -100
		add_child(layer)
		_sharpen = ColorRect.new()
		_sharpen.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sharpen.color = Color(0, 0, 0, 0)  # if a phone cannot build the shader, nothing covers the world
		_sharpen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sharpen.material = ShaderMaterial.new()
		(_sharpen.material as ShaderMaterial).shader = preload("res://settings/sharpen.gdshader")
		layer.add_child(_sharpen)
	_sharpen.visible = is_upscaling()
	(_sharpen.material as ShaderMaterial).set_shader_parameter(&"small", scale)


func _process(delta: float) -> void:
	if (auto or guard) and not get_tree().paused:
		_look_for_loading -= delta
		if _look_for_loading <= 0.0:
			_look_for_loading = 0.5
			if _is_loading():
				_settle_time = maxf(_settle_time, 1.5)
		_adapt(delta, Engine.get_frames_per_second(), cpu_ms, gpu_ms)


## While cars are being built from their files the game is slow for a moment; that says nothing about it.
func _is_loading() -> bool:
	for group: StringName in [&"garage", &"traffic", &"party"]:
		var node := get_tree().get_first_node_in_group(group)
		if node and node.get(&"_thread") != null:
			return true
	return false


## After a few seconds below about 85 % of the target it lowers the resolution, then the preset. If the processor
## is what is slow, there are fewer cars and people instead. When all is well for a while everything
## comes back; if that was too much, the next try waits longer.
func _adapt(delta: float, fps: float, cpu := 0.0, gpu := 0.0) -> void:
	_settle_time -= delta
	if _settle_time > 0.0:  # loading, or the last change is still settling in
		_slow_time = 0.0
		_good_time = 0.0
		return
	var goal := 60.0 if fps_limit == 0 else minf(fps_limit, 60.0)
	if _steady and _try_again(delta, goal, fps, cpu, gpu):
		return
	if _trial > 0.0:
		_trial -= delta
		if _trial > 0.0:
			return
		if fps < HOPELESS:
			_try_after = minf(_try_after * 2.0, TRY_AFTER_MOST)
			_hold_steady()
			return
		_try_after = TRY_AFTER
	var target := float(STEADY_FPS) if _steady else goal
	_slow_time = _slow_time + delta if fps < target * 0.85 else maxf(_slow_time - delta, 0.0)
	_good_time = _good_time + delta if fps > target * 0.95 else 0.0
	var far_off := fps < target * 0.6  # then small steps would take too long
	if _slow_time >= (1.2 if far_off else 2.0):
		_slow_time = 0.0
		_good_needed = minf(_good_needed * 2.0, 300.0)
		_settle_time = 1.0
		_do_less(fps, target, far_off, gpu > 0.0 and cpu > gpu * 1.2 and cpu > 700.0 / target)
	elif _good_time >= _good_needed and (adapted < 1.0 or _strain or auto and values.resolution < PRESETS.resolution[mini(preset, 3)]):
		_good_time = 0.0
		_settle_time = 1.0
		if adapted < 1.0:
			adapted = minf(adapted + 0.1, 1.0)
			apply()
		elif auto and values.resolution < PRESETS.resolution[mini(preset, 3)]:
			values.resolution = minf(values.resolution + 0.05, PRESETS.resolution[mini(preset, 3)])
			_commit()
		else:
			_strain -= 1
			apply()


func _do_less(fps: float, target: float, far_off: bool, by_processor: bool) -> void:
	if by_processor and _strain < MAX_STRAIN:
		_strain += 1
		apply()
	elif not auto:
		if adapted > MIN_ADAPTED + 0.01:
			adapted = maxf(adapted - 0.1, MIN_ADAPTED)
			apply()
		elif fps < target * 0.7:
			auto = true
			preset = mini(preset, 3)
			adapted = 0.9
			if preset > 0:
				preset -= 1
			_use_preset()
			gave_up.emit()
	elif adapted > MIN_ADAPTED + 0.01 and not by_processor and not (far_off and preset > 0 and preset < CUSTOM):
		adapted = maxf(adapted - 0.1, MIN_ADAPTED)
		apply()
	elif preset > 0:
		_settle_time = 1.5
		adapted = 0.9
		preset -= 1
		_use_preset()
	elif _strain < MAX_STRAIN:
		_strain += 1
		apply()
	elif values.resolution > MIN_RESOLUTION and not by_processor:
		values.resolution = maxf(values.resolution - 0.05, MIN_RESOLUTION)
		_commit()
	elif not _steady and target > STEADY_FPS and fps < HOPELESS:
		_hold_steady()


func _hold_steady() -> void:
	_steady = true
	_steady_time = 0.0
	_trial = 0.0
	_good_needed = 12.0  # there may be room for a better picture now
	apply()


## At the even 30: is it time to try the full rate again?
func _try_again(delta: float, goal: float, fps: float, cpu: float, gpu: float) -> bool:
	if goal <= STEADY_FPS:
		return false
	_steady_time += delta
	var has_room := gpu > 0.0 and maxf(cpu, gpu) < 700.0 / goal and _steady_time > 8.0 and _try_after < TRY_AFTER_MOST
	if fps < STEADY_FPS * 0.9 or _steady_time < _try_after and not has_room:
		return false
	_steady = false
	_trial = TRIAL
	apply()
	return true


func _use_preset() -> void:
	for key: StringName in PRESETS:
		values[key] = PRESETS[key][preset]
	_commit()


func _commit() -> void:
	apply()
	var file := ConfigFile.new()
	file.set_value("graphics", "version", VERSION)
	file.set_value("graphics", "auto", auto)
	file.set_value("graphics", "preset", preset)
	file.set_value("graphics", "fps_limit", fps_limit)
	file.set_value("graphics", "show_fps", show_fps)
	file.set_value("graphics", "guard", guard)
	file.set_value("graphics", "upscaler", upscaler)
	for key: StringName in values:
		file.set_value("values", key, values[key])
	file.save(SAVE_PATH)


func _load() -> void:
	var file := ConfigFile.new()
	var found := file.load(SAVE_PATH) == OK
	auto = file.get_value("graphics", "auto", true)
	preset = clampi(file.get_value("graphics", "preset", 1), 0, CUSTOM) if found else guess_preset()
	fps_limit = maxi(file.get_value("graphics", "fps_limit", 60), 0)
	show_fps = clampi(int(file.get_value("graphics", "show_fps", 0)), 0, 2)
	upscaler = clampi(int(file.get_value("graphics", "upscaler", 0)), 0, 2)
	# The presets of an older version of the game do not count any more.
	guard = file.get_value("graphics", "guard", true)
	var old: bool = file.get_value("graphics", "version", 1) != VERSION
	if old and auto:
		preset = guess_preset()
	for key: StringName in PRESETS:
		var standard: Variant = PRESETS[key][mini(preset, 3)]
		values[key] = standard if (old or auto) and preset != CUSTOM else file.get_value("values", key, standard)
	values.shadows = clampi(values.shadows, 0, SHADOW_LEVELS.size() - 1)
	values.detail = clampi(values.detail, 0, DETAIL_LEVELS.size() - 1)
	values.antialiasing = clampi(values.antialiasing, 0, 2)
	values.resolution = clampf(values.resolution, MIN_RESOLUTION, 1.0)
	values.grass = clampf(values.grass, 0.0, 1.0)
