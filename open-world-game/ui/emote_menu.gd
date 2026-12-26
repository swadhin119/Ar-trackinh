class_name EmoteMenu
extends CanvasLayer
## A button in the upper corner (key N): everything he can dance or show, one tap away.

@export var hero: Hero
@export var garage: Garage
@export var life: Life

var is_open := false

var _button := Button.new()
var _panel := PanelContainer.new()
var _grid := GridContainer.new()
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 9
	SettingsMenu.dress_top_button(_button, "dance", -484.0, -430.0)
	_button.pressed.connect(func() -> void: close() if is_open else open())
	add_child(_button)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.8)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override(&"panel", style)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_top = 80.0
	_panel.offset_right = -20.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.visible = false
	add_child(_panel)
	_grid.columns = 4
	_grid.add_theme_constant_override(&"h_separation", 8)
	_grid.add_theme_constant_override(&"v_separation", 8)
	_panel.add_child(_grid)


func _process(_delta: float) -> void:
	if is_open and (life.is_down or garage.ride()):
		close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"dance") and (is_open or not Session.is_held(get_tree())):
		close() if is_open else open()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if garage.ride() or life.is_down or Session.is_held(get_tree()):
		return
	is_open = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for emote in Emotes.mine():
		_add(emote.title, func() -> void:
			close()
			hero.perform(emote.id), Color(0.4, 0.2, 0.7, 0.9))
	if hero.emote:
		_add("Stop", func() -> void:
			close()
			hero.perform(""), Color(0.7, 0.2, 0.2, 0.9))
	if Emotes.mine().size() < 20:
		_add("More: in the\ndance studio", func() -> void:
			close()
			(get_tree().get_first_node_in_group(&"phone") as Phone).show_way("dance"), Color(1, 1, 1, 0.13), 16)
	_panel.visible = true
	Session.read(true)


func _add(text: String, action: Callable, color: Color, letters := 19) -> void:
	var button := ChoicePanel.button(text, action, color, letters)
	button.custom_minimum_size = Vector2(150, 56)
	_grid.add_child(button)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_panel.visible = false
	Input.mouse_mode = _mouse_mode
	Session.read(false)
