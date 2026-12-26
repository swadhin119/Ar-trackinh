class_name CarMenu
extends CanvasLayer
## CARS button, the list of cars with everything one can do to them, messages and the speedometer.

@export var garage: Garage

var _open := Button.new()
var _panel := PanelContainer.new()
var _shade := ColorRect.new()
var _rows := VBoxContainer.new()
var _note := Label.new()
var _hint := Label.new()
var _speed := Label.new()
var _note_time := 0.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
## The car whose deletion must be confirmed by a second tap.
var _doomed := ""


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	garage.changed.connect(_fill)
	garage.message.connect(_say)
	for helicopter: Helicopter in get_tree().get_nodes_in_group(&"helicopters"):
		helicopter.message.connect(_say)
	var life: Life = get_tree().get_first_node_in_group(&"life")
	if life:
		life.message.connect(_say)
	var party: Party = get_tree().get_first_node_in_group(&"party")
	if party:
		party.message.connect(_say)


func _process(delta: float) -> void:
	_note_time -= delta
	_note.offset_top = 668 if _panel.visible else 84
	_note.modulate.a = clampf(_note_time, 0.0, 1.0)
	_speed.visible = garage.ride() != null and not _panel.visible
	if garage.flown:
		_speed.text = (garage.flown as Airplane).state_text() if garage.flown is Airplane else "%d km/h   %d m" % [roundi(garage.flown.linear_velocity.length() * 3.6), roundi(garage.flown.height)]
	if garage.driven:
		_speed.text = "%d km/h   %s" % [roundi(absf(garage.driven.speed) * 3.6), "R" if garage.driven.drive.gear < 0 else str(garage.driven.drive.gear)]
	_hint.visible = (garage.car_in_reach() != null or garage.aircraft_in_reach() != null) and not DisplayServer.is_touchscreen_available()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"cars") and not Session.is_held(get_tree()):
		open()


func open() -> void:
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_doomed = ""
	_fill()
	_show_panel(true)


func close() -> void:
	Input.mouse_mode = _mouse_mode
	_show_panel(false)


func _show_panel(on: bool) -> void:
	_panel.visible = on
	_shade.visible = on
	_open.visible = not on
	Session.hold(get_tree(), on)


func _say(text: String) -> void:
	_note.text = text
	_note_time = 5.0


func _build() -> void:
	_open.text = "CARS"
	_open.focus_mode = Control.FOCUS_NONE
	_open.add_theme_font_size_override(&"font_size", 20)
	_open.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_open.offset_left = -414
	_open.offset_right = -314
	_open.offset_top = 16
	_open.offset_bottom = 68
	_open.modulate.a = 0.75
	_open.pressed.connect(open)
	add_child(_open)

	_speed.add_theme_font_size_override(&"font_size", 34)
	_speed.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_speed.offset_top = -64
	_speed.offset_bottom = -20
	_speed.offset_left = -300
	_speed.offset_right = 300
	_hint.text = "E - get in"
	_hint.add_theme_font_size_override(&"font_size", 24)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -120
	_hint.offset_bottom = -80
	_hint.offset_left = -200
	_hint.offset_right = 200

	_shade.color = Color(0, 0, 0, 0.45)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	for label: Label in [_speed, _hint]:
		_outline(label)
		add_child(label)
	add_child(_shade)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.12, 0.94)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override(&"panel", style)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.visible = false
	add_child(_panel)
	var all := VBoxContainer.new()
	all.add_theme_constant_override(&"separation", 12)
	_panel.add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 10)
	var title := _label("Cars", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_button("+ Add GLB file", func() -> void:
		close()
		garage.pick_file(), Color(0.2, 0.6, 0.3, 0.8)))
	top.add_child(_button("Close", close))
	all.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1080, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", 8)
	scroll.add_child(_rows)
	all.add_child(scroll)
	var help := _label("Any car model works: wheels, size and front are found by themselves. Does it drive backwards? Tap Turn.", 18)
	help.modulate = Color(1, 1, 1, 0.65)
	all.add_child(help)

	_note.add_theme_font_size_override(&"font_size", 24)
	_outline(_note)
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_note.offset_top = 84
	_note.offset_left = -500
	_note.offset_right = 500
	add_child(_note)


func _fill() -> void:
	for row in _rows.get_children():
		row.queue_free()
	for path in garage.list():
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 8)
		var state := ""
		if path in garage.busy:
			state = "  (building...)"
		elif garage.get_value(path, "broken", false):
			state = "  (does not work)"
		var name := _label(garage.title(path) + state, 22)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.clip_text = true
		row.add_child(name)
		row.add_child(_button("Bring here", func() -> void:
			garage.bring(path)
			close(), Color(0.2, 0.45, 0.8, 0.8)))
		var out: bool = garage.cars.has(path)
		row.add_child(_button("Customize", func() -> void:
			close()
			(get_tree().get_first_node_in_group(&"studio") as Studio).open_car(path), Color(0.85, 0.5, 0.1, 0.8), not out))
		row.add_child(_button("Turn", garage.turn_around.bind(path), Color.TRANSPARENT, not out))
		row.add_child(_button("-", garage.resize.bind(path, -1), Color.TRANSPARENT, not out))
		var size := _label("%d %%" % roundi(garage.get_value(path, "size", 1.0) * 100.0), 20)
		size.custom_minimum_size.x = 70
		size.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(size)
		row.add_child(_button("+", garage.resize.bind(path, 1), Color.TRANSPARENT, not out))
		if garage.is_own(path):
			row.add_child(_button("Sure?" if _doomed == path else "Delete", _delete.bind(path), Color(0.7, 0.2, 0.2, 0.7)))
		else:
			var gap := Control.new()
			gap.custom_minimum_size.x = 110
			row.add_child(gap)
		_rows.add_child(row)


func _delete(path: String) -> void:
	if _doomed == path:
		_doomed = ""
		garage.remove(path)
	else:
		_doomed = path
		_fill()


func _outline(label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override(&"outline_size", 8)
	label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.65))


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


func _button(text: String, action: Callable, color := Color.TRANSPARENT, disabled := false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(110 if text.length() > 2 else 60, 52)
	button.add_theme_font_size_override(&"font_size", 21)
	var style := StyleBoxFlat.new()
	style.bg_color = color if color != Color.TRANSPARENT else Color(1, 1, 1, 0.12)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	for state: StringName in [&"normal", &"hover"]:
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(action)
	return button
