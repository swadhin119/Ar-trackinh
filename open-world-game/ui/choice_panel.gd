class_name ChoicePanel
extends PanelContainer
## A list of things one can choose, each with arrows or coloured dots: used for clothes, cars and houses.
## What is chosen is shown at once and only kept when the player accepts (and pays).

signal changed(now: Dictionary)
## `now` is empty if he did not want it.
signal done(now: Dictionary)

const WIDTH := 500.0

var was := {}
var now := {}
## Dictionary, Dictionary -> Rs
var price := Callable()
## () -> Rs
var money := Callable()
var word := "SAVE"
## If set, nothing can be bought here, and this tells where.
var closed := ""

var _title := Label.new()
var _purse := Label.new()
var _rows := VBoxContainer.new()
var _accept: Button
var _refresh: Array[Callable] = []
var _line: LineEdit


func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.86)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", style)
	var all := VBoxContainer.new()
	all.add_theme_constant_override(&"separation", 10)
	add_child(all)
	var top := HBoxContainer.new()
	_title.add_theme_font_size_override(&"font_size", 27)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	top.add_child(_title)
	_purse.add_theme_font_size_override(&"font_size", 22)
	_purse.add_theme_color_override(&"font_color", Color(0.6, 1.0, 0.55))
	top.add_child(_purse)
	all.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", 7)
	scroll.add_child(_rows)
	all.add_child(scroll)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override(&"separation", 10)
	var back := button("BACK", func() -> void: done.emit({}))
	back.custom_minimum_size = Vector2(130, 58)
	bottom.add_child(back)
	_accept = button("SAVE", _take, Color(0.95, 0.62, 0.1))
	_accept.custom_minimum_size.y = 58
	_accept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_accept)
	all.add_child(bottom)


## Moves up while the keyboard of the phone covers the line one types in.
func _process(_delta: float) -> void:
	var up := 0.0
	if is_visible_in_tree() and is_instance_valid(_line) and _line.has_focus():
		var keyboard := DisplayServer.virtual_keyboard_get_height()
		if keyboard > 0:
			var screen := get_viewport_rect().size.y
			var free := screen * (1.0 - keyboard / maxf(get_window().size.y, 1.0))
			up = maxf(_line.global_position.y - (position.y - 20.0) + _line.size.y + 12.0 - free, 0.0)
	if absf(position.y - (20.0 - up)) > 1.0:
		position.y = 20.0 - up


## On the right side of the screen.
func dock() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -WIDTH - 20.0
	offset_right = -20.0
	offset_top = 20.0
	offset_bottom = -20.0


## `keys`: what can be chosen; `about` has the functions count, swatch and name_of.
func fill(title: String, keys: Array, titles: Dictionary, about: Script, from: Dictionary) -> void:
	_title.text = title
	was = from.duplicate()
	now = from.duplicate()
	_refresh.clear()
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for key: String in keys:
		_add_row(key, titles[key], about)
	refresh()


## A line to type in.
func add_text(key: String, title: String, most: int, tidy: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(_name(title))
	var line := LineEdit.new()
	line.max_length = most
	line.text = now[key]
	line.placeholder_text = "tap to type"
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.custom_minimum_size.y = 46
	line.add_theme_font_size_override(&"font_size", 21)
	line.text_changed.connect(func(text: String) -> void:
		now[key] = tidy.call(text)
		refresh()
		changed.emit(now))
	row.add_child(line)
	_line = line
	_rows.add_child(row)


func refresh() -> void:
	for each in _refresh:
		each.call()
	var cost: int = price.call(was, now) if price.is_valid() else 0
	var purse: int = money.call() if money.is_valid() else 0
	_purse.text = "Rs %d" % purse if money.is_valid() else ""
	_accept.text = "%s   Rs %d" % [word, cost] if cost else word
	_accept.disabled = cost > purse or cost > 0 and closed != ""
	if cost and closed:
		_accept.text = closed


func _take() -> void:
	done.emit(now.duplicate())


func _name(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", 20)
	label.custom_minimum_size.x = 142
	return label


func _set_value(key: String, value: int) -> void:
	now[key] = value
	refresh()
	changed.emit(now)


func _add_row(key: String, title: String, about: Script) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	row.add_child(_name(title))
	var count: int = about.count(key)
	if about.swatch(key, 0) != null:
		var dots := HFlowContainer.new()
		dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dots.add_theme_constant_override(&"h_separation", 5)
		dots.add_theme_constant_override(&"v_separation", 6)
		for value in count:
			var color: Color = about.swatch(key, value)
			var dot := Button.new()
			dot.focus_mode = Control.FOCUS_NONE
			dot.custom_minimum_size = Vector2(33, 33)
			dot.text = "" if color.a > 0.0 else "x"
			dot.pressed.connect(_set_value.bind(key, value))
			dots.add_child(dot)
			_refresh.append(func() -> void:
				var look := StyleBoxFlat.new()
				look.bg_color = Color(color.r, color.g, color.b) if color.a > 0.0 else Color(0.25, 0.27, 0.3)
				look.set_corner_radius_all(17)
				look.set_border_width_all(4 if now[key] == value else 1)
				look.border_color = Color(1.0, 0.75, 0.2) if now[key] == value else Color(1, 1, 1, 0.35)
				for state: StringName in [&"normal", &"hover", &"pressed"]:
					dot.add_theme_stylebox_override(state, look))
		row.add_child(dots)
	else:
		var value := Label.new()
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_theme_font_size_override(&"font_size", 21)
		for step: int in [-1, 1]:
			var arrow := button("<" if step < 0 else ">", func() -> void: _set_value(key, posmod(int(now[key]) + step, count)))
			arrow.custom_minimum_size = Vector2(58, 46)
			row.add_child(arrow)
			if step < 0:
				row.add_child(value)
		_refresh.append(func() -> void: value.text = about.name_of(key, now[key]))
	_rows.add_child(row)


static func button(text: String, action: Callable, color := Color(1, 1, 1, 0.13), size := 22) -> Button:
	var made := Button.new()
	made.text = text
	made.focus_mode = Control.FOCUS_NONE
	made.add_theme_font_size_override(&"font_size", size)
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color.lightened(0.12) if state == &"hover" else (color.darkened(0.2) if state == &"pressed" else (Color(0.3, 0.3, 0.3, 0.5) if state == &"disabled" else color))
		style.set_corner_radius_all(10)
		style.set_content_margin_all(8)
		made.add_theme_stylebox_override(state, style)
	made.pressed.connect(action)
	return made
