class_name SettingsMenu
extends CanvasLayer
## Gear button, FPS counter and the graphics settings panel. Pauses the game while open.

var _gear := Button.new()
var _fps := Label.new()
var _panel := PanelContainer.new()
var _shade := ColorRect.new()
var _refresh: Array[Callable] = []
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Graphics.changed.connect(_update)
	_update()


func _process(_delta: float) -> void:
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_panel(true)


func close() -> void:
	Input.mouse_mode = _mouse_mode
	_show_panel(false)


func _show_panel(on: bool) -> void:
	_panel.visible = on
	_shade.visible = on
	_gear.visible = not on
	Session.hold(get_tree(), on)


func _update() -> void:
	_fps.visible = Graphics.show_fps
	for refresh in _refresh:
		refresh.call()


func _build() -> void:
	_fps.position = Vector2(232, 16)  # beside the mini map
	_fps.add_theme_font_size_override(&"font_size", 22)
	_fps.add_theme_constant_override(&"outline_size", 6)
	_fps.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	add_child(_fps)

	_gear.text = "SETTINGS"
	_gear.focus_mode = Control.FOCUS_NONE
	_gear.add_theme_font_size_override(&"font_size", 20)
	_gear.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_gear.offset_left = -164
	_gear.offset_right = -24
	_gear.offset_top = 16
	_gear.offset_bottom = 68
	_gear.modulate.a = 0.75
	_gear.pressed.connect(open)
	add_child(_gear)

	_shade.color = Color(0, 0, 0, 0.45)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.12, 0.94)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override(&"panel", style)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 3)
	_panel.add_child(rows)

	var title := HBoxContainer.new()
	title.add_child(_label("Settings", 28, true))
	title.add_theme_constant_override(&"separation", 8)
	if get_tree().get_first_node_in_group(&"studio"):
		var dress := _button("Character")
		dress.custom_minimum_size.x = 150
		dress.pressed.connect(func() -> void:
			close()
			(get_tree().get_first_node_in_group(&"studio") as Studio).open_hero())
		title.add_child(dress)
		var out := _button("Lobby")
		out.custom_minimum_size.x = 120
		out.pressed.connect(func() -> void:
			close()
			Lobby.go_back(get_tree()))
		title.add_child(out)
	var done := _button("Close")
	done.custom_minimum_size.x = 130
	done.pressed.connect(close)
	title.add_child(done)
	rows.add_child(title)

	_row(rows, "Quality", ["Auto", "Low", "Medium", "High", "Ultra", "Custom"], [-1, 0, 1, 2, 3, Graphics.CUSTOM],
			func() -> int: return -1 if Graphics.auto else Graphics.preset,
			func(value: int) -> void:
				if value < 0:
					Graphics.set_auto()
				else:
					Graphics.set_preset(value),
			1)
	_value_row(rows, "Resolution", &"resolution", ["40 %", "50 %", "60 %", "75 %", "90 %", "100 %"], [0.4, 0.5, 0.6, 0.75, 0.9, 1.0])
	_value_row(rows, "Shadows", &"shadows", ["Off", "Low", "Medium", "High"], [0, 1, 2, 3])
	_value_row(rows, "Grass", &"grass", ["Off", "Low", "Medium", "High"], [0.0, 0.4, 0.75, 1.0])
	_value_row(rows, "Trees and far view", &"detail", ["Low", "Medium", "High", "Ultra"], [0, 1, 2, 3])
	_value_row(rows, "Smooth edges", &"antialiasing", ["Off", "2x", "4x"], [0, 1, 2])
	_value_row(rows, "Glow effects", &"effects", ["Off", "On"], [false, true])
	_row(rows, "FPS limit", ["30", "45", "60", "90", "120", "No limit"], [30, 45, 60, 90, 120, 0],
			func() -> int: return Graphics.fps_limit, Graphics.set_fps_limit)
	_row(rows, "Sound", ["Off", "25 %", "50 %", "75 %", "100 %"], [0.0, 0.25, 0.5, 0.75, 1.0],
			Sounds.get_volume, func(value: float) -> void:
				Sounds.set_volume(value)
				_update())
	_row(rows, "Show FPS", ["Off", "On"], [false, true], func() -> bool: return Graphics.show_fps, Graphics.set_show_fps)
	_row(rows, "Old phone mode (OpenGL)", ["Off", "On"], [false, true],
			Graphics.is_compatibility_mode_chosen, Graphics.set_compatibility_mode)
	var note := _label("", 18, false)
	note.modulate = Color(1, 0.8, 0.4)
	_refresh.append(func() -> void:
		var restart := Graphics.is_compatibility_mode_chosen() and not Graphics.is_compatibility_mode_running()
		note.text = "Close the game and open it again to use OpenGL." if restart else "If the picture is broken or the game crashes, turn on old phone mode.")
	rows.add_child(note)
	_panel.visible = false
	_shade.visible = false


func _value_row(rows: Control, title: String, key: StringName, names: Array, options: Array) -> void:
	_row(rows, title, names, options, func() -> Variant: return Graphics.values[key],
			func(value: Variant) -> void: Graphics.set_value(key, value))


## "Title   <  value  >". The last `hidden` options can be shown but not picked.
func _row(rows: Control, title: String, names: Array, options: Array, read: Callable, write: Callable, hidden := 0) -> void:
	var row := HBoxContainer.new()
	row.add_child(_label(title, 22, true))
	var value := _label("", 22, false)
	value.custom_minimum_size.x = 130
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pickable := options.size() - hidden
	# Automatic resolution can lie between the options, so look for the closest one.
	var current := func() -> int:
		var now: Variant = read.call()
		var best := 0
		for i in options.size():
			if absf(float(options[i]) - float(now)) < absf(float(options[best]) - float(now)):
				best = i
		return best
	for step: int in [-1, 1]:
		var button := _button("<" if step < 0 else ">")
		button.pressed.connect(func() -> void:
			write.call(options[posmod(mini(current.call(), pickable if step < 0 else pickable - 1) + step, pickable)]))
		row.add_child(button)
		if step < 0:
			row.add_child(value)
	rows.add_child(row)
	_refresh.append(func() -> void: value.text = names[current.call()])


func _label(text: String, font_size: int, expand: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size.x = 330
	return label


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(72, 46)
	button.add_theme_font_size_override(&"font_size", 24)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.12)
	style.set_corner_radius_all(8)
	button.add_theme_stylebox_override(&"normal", style)
	button.add_theme_stylebox_override(&"hover", style)
	return button
