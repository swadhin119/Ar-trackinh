class_name SettingsMenu
extends CanvasLayer
## Gear button, FPS counter and the graphics settings panel. Pauses the game while open.

var _gear := Button.new()
var _fps := Label.new()
var _panel := PanelContainer.new()
var _shade := ColorRect.new()
var _controls := PanelContainer.new()
var _edit_bar := PanelContainer.new()
var _edit_mode := "walk"
var _refresh: Array[Callable] = []
var _note_time := 0.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 11  # above the small map
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Graphics.changed.connect(_update)
	_update()


func _process(_delta: float) -> void:
	_note_time -= _delta
	if _note_time > 0.0:
		return
	if _fps.visible and Graphics.show_fps == 0:
		_fps.visible = false
	if _fps.visible:
		_note_time = 0.25
		_fps.text = Graphics.report() if Graphics.show_fps == 2 else "%d FPS" % Engine.get_frames_per_second()


func _unhandled_input(event: InputEvent) -> void:
	if (_panel.visible or _controls.visible or _edit_bar.visible) and event.is_action_pressed(&"ui_cancel"):
		if _edit_bar.visible:
			_end_edit()
		else:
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
	_controls.visible = false
	_edit_bar.visible = false
	_shade.visible = on
	_gear.visible = not on
	Session.hold(get_tree(), on)


func _update() -> void:
	_fps.visible = Graphics.show_fps > 0
	for refresh in _refresh:
		refresh.call()


func _build() -> void:
	_fps.position = Vector2(232, 16)  # beside the mini map
	_fps.add_theme_font_size_override(&"font_size", 22)
	_fps.add_theme_constant_override(&"outline_size", 6)
	_fps.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	add_child(_fps)

	dress_top_button(_gear, "gear", -78.0, -24.0)
	_gear.pressed.connect(open)
	add_child(_gear)

	_shade.color = Color(0, 0, 0, 0.45)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.12, 0.94)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(20)
	style.content_margin_top = 10
	style.content_margin_bottom = 8
	_panel.add_theme_stylebox_override(&"panel", style)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	_build_controls(style)
	Graphics.gave_up.connect(func() -> void:
		_fps.visible = true
		_fps.text = "Too heavy for this phone: quality is automatic now"
		_note_time = 5.0)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 1)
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
	var fingers := _button("Controls")
	fingers.custom_minimum_size.x = 140
	fingers.pressed.connect(func() -> void:
		_panel.visible = false
		_controls.visible = true)
	title.add_child(fingers)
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
	_value_row(rows, "Resolution", &"resolution", ["50 %", "60 %", "75 %", "90 %", "100 %"], [0.5, 0.6, 0.75, 0.9, 1.0])
	_value_row(rows, "Shadows", &"shadows", ["Off", "Low", "Medium", "High"], [0, 1, 2, 3])
	_value_row(rows, "Grass", &"grass", ["Off", "Low", "Medium", "High"], [0.0, 0.4, 0.75, 1.0])
	_value_row(rows, "Trees and far view", &"detail", ["Low", "Medium", "High", "Ultra"], [0, 1, 2, 3])
	_value_row(rows, "Smooth edges", &"antialiasing", ["Off", "2x", "4x"], [0, 1, 2])
	_value_row(rows, "Glow effects", &"effects", ["Off", "On"], [false, true])
	_row(rows, "Super resolution (like DLSS)", ["Auto", "On", "Off"], [0, 1, 2], func() -> int: return Graphics.upscaler, Graphics.set_upscaler)
	_row(rows, "FPS limit", ["30", "45", "60", "90", "120", "No limit"], [30, 45, 60, 90, 120, 0],
			func() -> int: return Graphics.fps_limit, Graphics.set_fps_limit)
	_row(rows, "Keep the FPS up", ["Off", "On"], [false, true], func() -> bool: return Graphics.guard, Graphics.set_guard)
	_row(rows, "Sound", ["Off", "25 %", "50 %", "75 %", "100 %"], [0.0, 0.25, 0.5, 0.75, 1.0],
			Sounds.get_volume, func(value: float) -> void:
				Sounds.set_volume(value)
				_update())
	_row(rows, "Show FPS", ["Off", "On", "Details"], [0, 1, 2], func() -> int: return Graphics.show_fps, Graphics.set_show_fps)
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


## A small round button in the upper right corner.
static func dress_top_button(button: Button, icon: String, left: float, right: float) -> void:
	if icon:
		button.icon = TouchControls.picture(icon)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 19)
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = left
	button.offset_right = right
	button.offset_top = 14
	button.offset_bottom = 68
	for state: StringName in [&"normal", &"hover", &"pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.04, 0.055, 0.08, 0.55) if state != &"pressed" else Color(1.0, 0.6, 0.12, 0.75)
		style.set_corner_radius_all(27)
		style.set_border_width_all(2)
		style.border_color = Color(1, 1, 1, 0.4)
		style.set_content_margin_all(12)
		button.add_theme_stylebox_override(state, style)


# ---------------------------------------------------------------- controls

func _build_controls(style: StyleBox) -> void:
	for panel: PanelContainer in [_controls, _edit_bar]:
		panel.add_theme_stylebox_override(&"panel", style)
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER if panel == _controls else Control.PRESET_CENTER_TOP)
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BOTH if panel == _controls else Control.GROW_DIRECTION_END
		panel.visible = false
		add_child(panel)
	_edit_bar.offset_top = 76
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 6)
	_controls.add_child(rows)
	var title := HBoxContainer.new()
	title.add_theme_constant_override(&"separation", 8)
	title.add_child(_label("Controls", 28, true))
	var back := _button("Back")
	back.custom_minimum_size.x = 120
	back.pressed.connect(func() -> void:
		_controls.visible = false
		_panel.visible = true)
	title.add_child(back)
	var done := _button("Close")
	done.custom_minimum_size.x = 120
	done.pressed.connect(close)
	title.add_child(done)
	rows.add_child(title)
	_control_row(rows, "Camera speed", &"look", ["40 %", "60 %", "80 %", "100 %", "125 %", "150 %", "200 %"], [0.4, 0.6, 0.8, 1.0, 1.25, 1.5, 2.0])
	_control_row(rows, "Camera speed while aiming", &"aim", ["30 %", "45 %", "60 %", "80 %", "100 %"], [0.3, 0.45, 0.6, 0.8, 1.0])
	_control_row(rows, "Steering", &"steering", ["Wheel", "Arrows", "Tilt phone"], [0, 1, 2])
	_control_row(rows, "Size of the buttons", &"size", ["80 %", "90 %", "100 %", "110 %", "120 %", "130 %"], [0.8, 0.9, 1.0, 1.1, 1.2, 1.3])
	_control_row(rows, "Visibility", &"opacity", ["30 %", "50 %", "65 %", "80 %", "100 %"], [0.3, 0.5, 0.65, 0.8, 1.0])
	_control_row(rows, "Fire button on the left too", &"left_fire", ["Off", "On"], [false, true])
	_control_row(rows, "Vibration", &"buzz", ["Off", "On"], [false, true])
	var move := _button("Move the buttons")
	move.custom_minimum_size.y = 52
	move.pressed.connect(_start_edit)
	move.visible = _pad() != null or get_parent().has_node(^"TouchControls")
	rows.add_child(move)
	var hint := _label("Push the joystick far up to run; let go up there and he keeps running.", 18, false)
	hint.modulate = Color(1, 0.8, 0.4)
	rows.add_child(hint)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 8)
	_edit_bar.add_child(bar)
	for mode: Array in [["On foot", "walk"], ["Car", "car"], ["Aircraft", "fly"]]:
		var tab := _button(mode[0])
		tab.custom_minimum_size.x = 118
		tab.pressed.connect(func() -> void:
			_edit_mode = mode[1]
			_pad().edit(_edit_mode))
		bar.add_child(tab)
	for size: Array in [["Smaller", -0.1], ["Larger", 0.1]]:
		var button := _button(size[0])
		button.custom_minimum_size.x = 118
		button.pressed.connect(func() -> void: _pad().resize_edited(size[1]))
		bar.add_child(button)
	var reset := _button("Reset")
	reset.custom_minimum_size.x = 100
	reset.pressed.connect(func() -> void:
		ControlSettings.reset_places()
		_pad().queue_redraw())
	bar.add_child(reset)
	var finish := _button("Done")
	finish.custom_minimum_size.x = 100
	finish.pressed.connect(_end_edit)
	bar.add_child(finish)


func _pad() -> TouchControls:
	return get_tree().get_first_node_in_group(&"touch_controls")


func _control_row(rows: Control, title: String, key: StringName, names: Array, options: Array) -> void:
	_row(rows, title, names, options, func() -> Variant: return ControlSettings.value(key),
			func(value: Variant) -> void:
				ControlSettings.change(key, value)
				if _pad():
					_pad().queue_redraw()
				_update())


func _start_edit() -> void:
	_controls.visible = false
	_shade.visible = false
	_edit_bar.visible = true
	_pad().edit(_edit_mode)


func _end_edit() -> void:
	_pad().edit("")
	_edit_bar.visible = false
	_shade.visible = true
	_controls.visible = true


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
