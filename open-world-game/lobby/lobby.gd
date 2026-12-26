class_name Lobby
extends Node3D
## The start of the game: the player's character and car on a stage, both of which he can change here, and PLAY.
## The world is loaded in the background meanwhile.

const WORLD := "res://world/home.tscn"
const VIEWS: Dictionary[StringName, Array] = {
	main = [Vector3(-0.6, 1.55, 6.6), Vector3(-0.35, 1.0, 0.0), 40.0],
	hero = [Vector3(-0.35, 1.45, 3.75), Vector3(0.0, 0.98, 0.7), 40.0],
	car = [Vector3(-0.2, 1.75, 6.9), Vector3(2.0, 0.55, -1.7), 44.0],
}

## The friends panel shall open as soon as the world is there.
static var wants_friends := false

var _camera := Camera3D.new()
var _view: StringName = &"main"
var _hero: Node3D
var _car: Car
var _cars: Array[String] = []
var _chosen := 0
var _save := ConfigFile.new()
var _panel := ChoicePanel.new()
var _menu := Control.new()
var _car_name := Label.new()
var _purse := Label.new()
var _cover := ColorRect.new()
var _bar := ProgressBar.new()
var _settings: CanvasLayer
var _thread: Thread
var _building := ""  # path of the car in the thread
var _built := {}
var _note := Label.new()
var _doing := ""
var _was := {}
var _turn := 0.0
var _going := false


## From the world back to here.
static func go_back(tree: SceneTree) -> void:
	Session.hold(tree, false)
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.change_scene_to_file("res://lobby/lobby.tscn")


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_save.load(Garage.SAVE_PATH)
	DirAccess.make_dir_recursive_absolute(Garage.USER_DIR)
	Garage.note_crash(_save)
	for path in Garage.list():
		if Garage.is_own(path) and not _save.get_value(path, "broken", false) or ResourceLoader.exists(path.get_basename() + ".res"):
			_cars.append(path)
	get_window().files_dropped.connect(_on_files_dropped)
	_cars.sort_custom(func(a: String, b: String) -> bool: return _save.get_value(a, "used", 0) > _save.get_value(b, "used", 0))
	_build_stage()
	_hero = (load("res://characters/hero/hero.glb") as PackedScene).instantiate()
	add_child(_hero)
	_hero.position = Vector3(-0.35, 0.2, 1.1)
	_hero.rotation.y = -0.1
	HeroLook.apply(_hero, HeroLook.load_saved())
	var player: AnimationPlayer = _hero.find_children("*", "AnimationPlayer", true, false)[0]
	player.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	player.play("idle")
	_show_car(0)
	add_child(_camera)
	_camera.make_current()
	_place_camera(1.0)
	_build_menu()
	Graphics.apply()
	ResourceLoader.load_threaded_request(WORLD)


func _exit_tree() -> void:
	if _thread:
		while _thread.is_alive():
			RenderingServer.force_sync()  # the thread may be waiting for the renderer
			OS.delay_msec(5)
		_thread.wait_to_finish()
		_thread = null
		_note_building("")


func _process(delta: float) -> void:
	if _thread and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null
		_note_building("")
		_finish_car()
	_place_camera(1.0 - exp(-5.0 * delta))
	if _going:
		var progress := []
		var state := ResourceLoader.load_threaded_get_status(WORLD, progress)
		_bar.value = progress[0] * 100.0
		if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_going = false
			_enter()


func _enter() -> void:
	_bar.value = 100.0
	for i in 2:  # until the full bar is on the screen; it stays there while the world is put together
		await get_tree().process_frame
	var world: PackedScene = ResourceLoader.load_threaded_get(WORLD)
	get_tree().change_scene_to_packed(world if world else load(WORLD))


func play(with_friends := false) -> void:
	if _going or _cover.visible:
		return
	wants_friends = with_friends
	if _cars:
		_save.set_value(_cars[_chosen], "used", int(Time.get_unix_time_from_system()))
		_save.save(Garage.SAVE_PATH)
	_cover.visible = true
	_going = true


# ---------------------------------------------------------------- the stage

func _build_stage() -> void:
	var world := WorldEnvironment.new()
	var air := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.03, 0.05, 0.11)
	sky.sky_horizon_color = Color(0.32, 0.3, 0.42)
	sky.ground_horizon_color = Color(0.2, 0.18, 0.24)
	sky.ground_bottom_color = Color(0.02, 0.02, 0.03)
	air.sky = Sky.new()
	air.sky.sky_material = sky
	air.background_mode = Environment.BG_SKY
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.ambient_light_energy = 1.1
	air.tonemap_mode = Environment.TONE_MAPPER_ACES
	air.glow_enabled = true
	world.environment = air
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.5, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.84)
	sun.light_energy = 1.5
	sun.add_to_group(&"sun")
	sun.shadow_enabled = Graphics.values.shadows > 0
	add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation = Vector3(-0.35, 2.6, 0.0)
	back.light_color = Color(0.45, 0.65, 1.0)
	back.light_energy = 0.5
	back.light_specular = 0.15
	add_child(back)

	var b := Blocks.new()
	b.box(&"tiles", Vector3(40.0, 0.1, 24.0), Vector3(0.0, -0.05, -3.0), Color(0.16, 0.17, 0.2), false)
	b.pillar(&"shiny", 3.6, 0.2, Vector3(2.35, 0.0, -1.7), Color(0.16, 0.17, 0.2), false, 48)
	b.pillar(&"glow", 3.64, 0.04, Vector3(2.35, 0.1, -1.7), Color(1.0, 0.55, 0.12), false, 48)
	b.pillar(&"shiny", 0.85, 0.2, Vector3(-0.35, 0.0, 1.1), Color(0.2, 0.21, 0.25), false, 40)
	b.pillar(&"glow", 0.87, 0.03, Vector3(-0.35, 0.1, 1.1), Color(0.15, 0.7, 1.0), false, 40)
	for disc: Array in [[3.6, Vector3(2.35, 0.2, -1.7), Color(0.2, 0.21, 0.24)], [0.85, Vector3(-0.35, 0.2, 1.1), Color(0.26, 0.27, 0.31)]]:
		for i in 48:
			var a := Vector3.BACK.rotated(Vector3.UP, i * TAU / 48.0) * float(disc[0])
			var c := Vector3.BACK.rotated(Vector3.UP, (i + 1) * TAU / 48.0) * float(disc[0])
			b.plate(&"tiles", [disc[1], disc[1] + c, disc[1] + a] as Array[Vector3], disc[2])
	# A row of houses with lit windows far behind, as a picture made of boxes.
	var dice := RandomNumberGenerator.new()
	dice.seed = 12
	for i in 34:
		var wide := dice.randf_range(2.2, 4.4)
		var high := dice.randf_range(4.0, 15.0)
		var at := Vector3(-36.0 + i * 2.2, high / 2.0 - 0.3, -24.0 - dice.randf_range(0.0, 9.0))
		b.box(&"plain", Vector3(wide, high, 3.0), at, Color(0.075, 0.085, 0.13), false)
		for k in 9:
			if dice.randf() < 0.75:
				var there := at + Vector3((dice.randi() % 4 - 1.5) * wide * 0.22, (dice.randf() - 0.5) * high * 0.85, 1.52)
				b.box(&"glow", Vector3(0.3, 0.36, 0.02), there, [Color(1.0, 0.78, 0.4), Color(0.45, 0.75, 1.0), Color(1.0, 0.6, 0.75)][dice.randi() % 3] * dice.randf_range(0.4, 0.9), false)
	b.box(&"plain", Vector3(80.0, 0.4, 0.5), Vector3(0.0, 0.0, -14.6), Color(0.1, 0.1, 0.13), false)
	b.box(&"glow", Vector3(80.0, 0.05, 0.05), Vector3(0.0, 0.24, -14.3), Color(1.0, 0.45, 0.1), false)
	add_child(b.finish(0.0))


func _place_camera(share: float) -> void:
	var view := VIEWS[_view]
	_camera.position = _camera.position.lerp(view[0], share)
	var look := Transform3D(Basis(), _camera.position).looking_at(view[1])
	# With the list beside it the thing itself stands farther left.
	if _doing:
		look = look.rotated_local(Vector3.UP, -deg_to_rad(12.0))
	_camera.basis = Basis(_camera.basis.get_rotation_quaternion().slerp(look.basis.get_rotation_quaternion(), share))
	_camera.fov = lerpf(_camera.fov, view[2], share)


func _show_car(step: int) -> void:
	if _cars.is_empty():
		return
	_chosen = posmod(_chosen + step, _cars.size())
	if _car:
		_car.queue_free()
		_car = null
	var path := _cars[_chosen]
	_car_name.text = Garage.title(path)
	_note.text = ""
	if Garage.is_own(path) or _save.get_value(path, "flip", false) or _save.get_value(path, "size", 1.0) != 1.0:
		_note.text = "Building the car..."
		_start_building()
	else:
		_put_on_stage(CarModel.ready_made(path))


## The player's own cars are built of their GLB files in a thread, like in the garage.
func _start_building() -> void:
	if _thread:
		return  # the next one follows when this one is ready
	_building = _cars[_chosen]
	_note_building(_building)
	_thread = Thread.new()
	_thread.start(_build_car.bind(_building, _save.get_value(_building, "flip", false), _save.get_value(_building, "size", 1.0),
			1024 if Graphics.values.detail >= 1 else 512), Thread.PRIORITY_LOW)


func _build_car(path: String, flip: bool, size: float, texture_size: int) -> void:
	_built = Garage.read_model(path, flip, size, texture_size)


## If building a file ends the game, the garage must know which one it was.
func _note_building(path: String) -> void:
	_save.set_value("state", "building", path)
	_save.save(Garage.SAVE_PATH)


func _finish_car() -> void:
	var path := _building
	_building = ""
	if _built.model == null:
		_save.set_value(path, "broken", true)
		_save.save(Garage.SAVE_PATH)
		var at := _cars.find(path)
		_cars.erase(path)
		if at < _chosen:
			_chosen -= 1
		if _car == null:
			_show_car(0)
		_note.text = "%s: %s" % [Garage.title(path), _built.error]
		return
	if _cars[_chosen] == path:
		_note.text = ""
		_put_on_stage(_built.model)
	elif _car == null:
		_start_building()


func _add_car() -> void:
	if not Garage.ask_for_files(_take_file):
		_note.text = "Drag a GLB file onto the game window."


func _on_files_dropped(files: PackedStringArray) -> void:
	for file in files:
		_take_file(file)


func _take_file(from: String) -> void:
	if _doing or _going:
		return
	var got := Garage.import_file(from)
	if got.path.is_empty():
		_note.text = got.error
		return
	_cars.append(got.path)
	_chosen = _cars.size() - 1
	_show_car(0)


func _put_on_stage(model: CarModel) -> void:
	var path := _cars[_chosen]
	_car = Car.create(model)
	_car.source = path
	_car.freeze = true
	_car.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_car)
	_car.position = Vector3(2.35, 0.2, -1.7)
	# The bus is too long for the stage.
	_car.scale = Vector3.ONE
	if _car.model.size.z > 7.0:
		_car.position.z -= 6.5
	_car.rotation.y = -0.62 + _turn
	CarTuning.apply(_car, _tuning())


func _tuning() -> Dictionary:
	return CarTuning.read(_save.get_value(_cars[_chosen], "tuning", {}))


# ---------------------------------------------------------------- the menu

func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_menu)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 56.0
	column.offset_right = 356.0
	column.offset_top = 48.0
	column.offset_bottom = -40.0
	column.add_theme_constant_override(&"separation", 14)
	_menu.add_child(column)
	column.add_child(_label("OPEN WORLD", 52, Color(1.0, 0.98, 0.94)))
	_purse = _label("", 25, Color(0.6, 1.0, 0.55))
	column.add_child(_purse)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(space)
	var start := ChoicePanel.button("PLAY", play, Color(0.95, 0.55, 0.08), 38)
	start.custom_minimum_size.y = 92
	column.add_child(start)
	for entry: Array in [["CHARACTER", _open_hero], ["CAR", _open_car], ["ADD YOUR CAR (GLB)", _add_car], ["FRIENDS", play.bind(true)]]:
		var made := ChoicePanel.button(entry[0], entry[1], Color(0.08, 0.1, 0.14, 0.82), 25)
		made.custom_minimum_size.y = 58
		column.add_child(made)
	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom.offset_left = -560.0
	bottom.offset_top = -98.0
	bottom.offset_right = -50.0
	bottom.offset_bottom = -34.0
	bottom.add_theme_constant_override(&"separation", 12)
	_menu.add_child(bottom)
	for step: int in [-1, 1]:
		var arrow := ChoicePanel.button("<" if step < 0 else ">", _show_car.bind(step), Color(0.08, 0.1, 0.14, 0.82), 28)
		arrow.custom_minimum_size.x = 74
		bottom.add_child(arrow)
		if step < 0:
			_car_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_car_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_car_name.add_theme_font_size_override(&"font_size", 25)
			bottom.add_child(_car_name)
	_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_note.offset_left = -640.0
	_note.offset_right = -50.0
	_note.offset_top = -190.0
	_note.offset_bottom = -110.0
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override(&"font_size", 23)
	_note.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_note.add_theme_constant_override(&"outline_size", 6)
	_menu.add_child(_note)
	layer.add_child(_panel)
	_panel.dock()
	_panel.visible = false
	_panel.changed.connect(_try)
	_panel.done.connect(_done)
	_settings = (load("res://ui/settings_menu.tscn") as PackedScene).instantiate()
	add_child(_settings)
	_cover.color = Color(0.02, 0.025, 0.04)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.visible = false
	var above := CanvasLayer.new()
	above.layer = 40
	add_child(above)
	above.add_child(_cover)
	var middle := VBoxContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	middle.offset_left = -260.0
	middle.offset_right = 260.0
	middle.offset_top = -50.0
	middle.add_theme_constant_override(&"separation", 18)
	var text := _label("LOADING THE WORLD", 32, Color(1, 1, 1))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(text)
	_bar.custom_minimum_size.y = 16
	_bar.show_percentage = false
	middle.add_child(_bar)
	_cover.add_child(middle)
	_count_money()


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	return label


func _count_money() -> void:
	_purse.text = "Rs %d" % Life.saved_money()


func _open_hero() -> void:
	_was = HeroLook.load_saved()
	_panel.word = "WEAR"
	_panel.closed = "ONLY IN THE CLOTHES SHOP"
	_panel.price = HeroLook.price
	_panel.money = Life.saved_money
	_panel.fill("Your character", HeroLook.KEYS, HeroLook.TITLES, HeroLook, _was)
	_open(&"hero")


func _open_car() -> void:
	if _car == null:
		return
	_was = _tuning()
	_panel.word = "BUY"
	_panel.closed = ""
	_panel.price = CarTuning.price
	_panel.money = Life.saved_money
	_panel.fill(Garage.title(_cars[_chosen]), CarTuning.KEYS, CarTuning.TITLES, CarTuning, _was)
	_panel.add_text("plate", CarTuning.TITLES.plate, CarTuning.PLATE, CarTuning.clean)
	_open(&"car")


func _open(what: StringName) -> void:
	_doing = what
	_view = what
	_menu.visible = false
	_settings.visible = false
	_panel.visible = true


func _try(now: Dictionary) -> void:
	if _doing == "car":
		CarTuning.apply(_car, now)
	else:
		HeroLook.apply(_hero, now)


func _done(now: Dictionary) -> void:
	if _doing == "car":
		var cost := CarTuning.price(_was, now) if now else 0
		if now and Life.saved_money() >= cost:
			Life.save_money(Life.saved_money() - cost)
			_save.set_value(_cars[_chosen], "tuning", now)
			_save.save(Garage.SAVE_PATH)
			_count_money()
		else:
			CarTuning.apply(_car, _was)
	else:
		if now and HeroLook.price(_was, now):
			now = {}
		if now:
			HeroLook.save(now)
		HeroLook.apply(_hero, now if now else _was)
	_doing = ""
	_view = &"main"
	_menu.visible = true
	_settings.visible = true
	_panel.visible = false


## Turns the one or the other.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if _doing == "hero":
			_hero.rotation.y += event.relative.x * 0.01
		elif _car:
			_turn += event.relative.x * 0.008
			_car.rotation.y = -0.62 + _turn
	elif event.is_action_pressed(&"ui_cancel") and _doing:
		_done({})
		get_viewport().set_input_as_handled()
