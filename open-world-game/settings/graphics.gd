extends Node
## Graphics quality (autoload "Graphics"): presets, custom values, saving, and an automatic mode
## that starts from a guess about the device and lowers the quality while the game runs too slowly.
##
## Scenes opt in through groups: "sun" (DirectionalLight3D), "lamps" (other lights),
## "grass" (MultiMeshInstance3D in random order), "plants" (Plants) and "terrain" (Terrain).

signal changed

const SAVE_PATH := "user://graphics.cfg"
## Read by the engine at startup (application/config/project_settings_override).
const OVERRIDE_PATH := "user://override.cfg"
## Exists while the game is starting; holds how many starts in a row did not get through.
const START_PATH := "user://starting"
const START_SECONDS := 6.0

const PRESET_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
## One value per preset, in the same order as PRESET_NAMES.
const PRESETS := {
	resolution = [0.6, 0.75, 0.9, 1.0],
	shadows = [0, 1, 2, 3],
	grass = [0.0, 0.4, 0.75, 1.0],
	detail = [0, 1, 2, 3],
	antialiasing = [0, 0, 1, 2],
	effects = [false, false, true, true],
}
const CUSTOM := 4
const MIN_RESOLUTION := 0.4

## Directional shadow map size, filter, distance in metres, number of splits.
const SHADOW_LEVELS := [
	null,
	{size = 1024, filter = RenderingServer.SHADOW_QUALITY_HARD, distance = 18.0, mode = DirectionalLight3D.SHADOW_ORTHOGONAL},
	{size = 2048, filter = RenderingServer.SHADOW_QUALITY_SOFT_LOW, distance = 30.0, mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS},
	{size = 4096, filter = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, distance = 45.0, mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS},
]

## Distances in metres: up to where trees are real models, and where the ground gets coarser.
const DETAIL_LEVELS := [
	{trees = 18.0, ground_near = 100.0, ground_far = 200.0},
	{trees = 32.0, ground_near = 130.0, ground_far = 280.0},
	{trees = 50.0, ground_near = 180.0, ground_far = 380.0},
	{trees = 80.0, ground_near = 260.0, ground_far = 550.0},
]

## True: `preset` is chosen, and adjusted while playing, by the game.
var auto := true
## Index into PRESET_NAMES, or CUSTOM.
var preset := 1
var values := {}
var fps_limit := 60
var show_fps := false

var _slow_time := 0.0
var _settle_time := 4.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile"):
		watch_start()
	_load()
	get_tree().scene_changed.connect(apply)
	apply.call_deferred()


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
	preset = guess_preset()
	_use_preset()


func set_preset(index: int) -> void:
	auto = false
	preset = index
	_use_preset()


## Changes one value of PRESETS and switches to "Custom".
func set_value(key: StringName, value: Variant) -> void:
	auto = false
	preset = CUSTOM
	values[key] = value
	_commit()


func set_fps_limit(limit: int) -> void:
	fps_limit = limit
	_commit()


func set_show_fps(on: bool) -> void:
	show_fps = on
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
		if is_compatibility_mode_running() or OS.has_feature("arm32") or memory_gb < 3.5 or OS.get_processor_count() < 8:
			return 0
		return 1 if memory_gb < 7.0 else 2
	return 1 if is_compatibility_mode_running() or memory_gb < 6.0 else 3


func apply() -> void:
	Engine.max_fps = fps_limit
	var viewport := get_viewport()
	viewport.scaling_3d_scale = values.resolution
	viewport.msaa_3d = values.antialiasing

	var shadow: Variant = SHADOW_LEVELS[values.shadows]
	if shadow:
		RenderingServer.directional_shadow_atlas_set_size(shadow.size, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(shadow.filter)
		RenderingServer.positional_soft_shadow_filter_set_quality(shadow.filter)
	for sun: DirectionalLight3D in get_tree().get_nodes_in_group(&"sun"):
		sun.shadow_enabled = shadow != null
		if shadow:
			sun.directional_shadow_max_distance = shadow.distance
			sun.directional_shadow_mode = shadow.mode
	for lamp: Light3D in get_tree().get_nodes_in_group(&"lamps"):
		lamp.shadow_enabled = values.shadows >= 2

	for grass: MultiMeshInstance3D in get_tree().get_nodes_in_group(&"grass"):
		if grass.multimesh:
			grass.visible = values.grass > 0.0
			grass.multimesh.visible_instance_count = int(grass.multimesh.instance_count * values.grass)

	var detail: Dictionary = DETAIL_LEVELS[values.detail]
	for plants: Plants in get_tree().get_nodes_in_group(&"plants"):
		plants.set_near_distance(detail.trees)
	for terrain: Terrain in get_tree().get_nodes_in_group(&"terrain"):
		terrain.set_detail(detail.ground_near, detail.ground_far)

	var world := viewport.find_world_3d()
	if world and world.environment:
		world.environment.glow_enabled = values.effects
		world.environment.ssao_enabled = values.effects  # Forward+ only; ignored elsewhere
	changed.emit()


func _process(delta: float) -> void:
	if auto and not get_tree().paused:
		_adapt(delta, Engine.get_frames_per_second())


## Steps down after a few seconds below about 80 % of the target. It never steps back up:
## with a frame limit there is no telling whether there is room, and going back and forth is worse.
func _adapt(delta: float, fps: float) -> void:
	_settle_time -= delta
	if _settle_time > 0.0:  # loading, or the last change is still settling in
		_slow_time = 0.0
		return
	var target := 60.0 if fps_limit == 0 else minf(fps_limit, 60.0)
	_slow_time = _slow_time + delta if fps < target * 0.8 else maxf(_slow_time - delta, 0.0)
	if _slow_time < 3.0:
		return
	_slow_time = 0.0
	_settle_time = 3.0
	if preset > 0:
		preset -= 1
		_use_preset()
	elif values.resolution > MIN_RESOLUTION:
		values.resolution = maxf(values.resolution - 0.1, MIN_RESOLUTION)
		_commit()


func _use_preset() -> void:
	for key: StringName in PRESETS:
		values[key] = PRESETS[key][preset]
	_commit()


func _commit() -> void:
	apply()
	var file := ConfigFile.new()
	file.set_value("graphics", "auto", auto)
	file.set_value("graphics", "preset", preset)
	file.set_value("graphics", "fps_limit", fps_limit)
	file.set_value("graphics", "show_fps", show_fps)
	for key: StringName in values:
		file.set_value("values", key, values[key])
	file.save(SAVE_PATH)


func _load() -> void:
	var file := ConfigFile.new()
	var found := file.load(SAVE_PATH) == OK
	auto = file.get_value("graphics", "auto", true)
	preset = clampi(file.get_value("graphics", "preset", 1), 0, CUSTOM) if found else guess_preset()
	fps_limit = maxi(file.get_value("graphics", "fps_limit", 60), 0)
	show_fps = file.get_value("graphics", "show_fps", false)
	for key: StringName in PRESETS:
		values[key] = file.get_value("values", key, PRESETS[key][mini(preset, 3)])
	values.shadows = clampi(values.shadows, 0, SHADOW_LEVELS.size() - 1)
	values.detail = clampi(values.detail, 0, DETAIL_LEVELS.size() - 1)
	values.antialiasing = clampi(values.antialiasing, 0, 2)
	values.resolution = clampf(values.resolution, MIN_RESOLUTION, 1.0)
	values.grass = clampf(values.grass, 0.0, 1.0)
