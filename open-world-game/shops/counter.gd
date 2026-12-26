class_name Counter
extends CanvasLayer
## What one sees when buying dances, a phone or a pizza. The game goes on meanwhile, so that he can show a dance
## before it is paid.

const FILLING := 60  # Rs for a pizza that makes him healthy again

@export var life: Life

var is_open := false
var _kind := ""
var _panel := PanelContainer.new()
var _title := Label.new()
var _purse := Label.new()
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	add_to_group(&"counter")
	layer = 13
	process_mode = PROCESS_MODE_ALWAYS
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.88)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(18)
	_panel.add_theme_stylebox_override(&"panel", style)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -580.0
	_panel.offset_right = -20.0
	_panel.offset_top = 20.0
	_panel.offset_bottom = -20.0
	_panel.visible = false
	add_child(_panel)
	var all := VBoxContainer.new()
	all.add_theme_constant_override(&"separation", 12)
	_panel.add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 14)
	_title.add_theme_font_size_override(&"font_size", 27)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_purse.add_theme_font_size_override(&"font_size", 22)
	_purse.add_theme_color_override(&"font_color", Color(0.6, 1.0, 0.55))
	top.add_child(_purse)
	var out := ChoicePanel.button("Close", close)
	out.custom_minimum_size = Vector2(110, 52)
	top.add_child(out)
	all.add_child(top)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", 9)
	_scroll.add_child(_rows)
	all.add_child(_scroll)


func _process(_delta: float) -> void:
	if is_open and life.is_down:
		close()


func open(kind: String) -> void:
	if is_open or Session.is_held(get_tree()):
		return
	_kind = kind
	is_open = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Session.read(true)
	_panel.visible = true
	_scroll.scroll_vertical = 0
	life.hero.show_front()
	_fill()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_panel.visible = false
	Input.mouse_mode = _mouse_mode
	Session.read(false)


func _unhandled_input(event: InputEvent) -> void:
	if is_open and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"shop")):
		close()
		get_viewport().set_input_as_handled()


func _fill() -> void:
	_purse.text = "Rs %d" % life.money
	_title.text = {dance = "Dances", phone = "Mobile store", pizza = "Pizza"}[_kind]
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	match _kind:
		"dance":
			for emote in Emotes.ALL:
				if emote.price < 0:
					continue
				var row := _row(emote.title, "yours" if Emotes.owns(emote.id) else "", Color.TRANSPARENT)
				_put(row, "SHOW", life.hero.perform.bind(emote.id), true, Color(0.45, 0.2, 0.75))
				if not Emotes.owns(emote.id):
					_put(row, "Rs %d" % emote.price, _buy.bind(emote.price, func() -> void:
						Goods.add("emote:" + emote.id)
						life.hero.perform(emote.id)), life.money >= emote.price)
		"phone":
			for i in Goods.PHONES.size():
				var phone := Goods.PHONES[i]
				var row := _row(phone.title, phone.note, phone.body)
				if Goods.phone == i:
					_put(row, "IN USE", Callable(), false)
				elif Goods.has_phone(i):
					_put(row, "USE", _take_phone.bind(i), true, Color(0.2, 0.45, 0.8))
				else:
					_put(row, "Rs %d" % phone.price, _buy.bind(phone.price, func() -> void:
						Goods.add("phone:%d" % i)
						_take_phone(i)), life.money >= phone.price)
		"pizza":
			_put(_row("Eat a pizza", "makes you healthy again", Color.TRANSPARENT), "Rs %d" % FILLING, _buy.bind(FILLING, func() -> void: life.heal(Life.MOST)), life.money >= FILLING and life.health < Life.MOST)
			var jobs: Jobs = get_tree().get_first_node_in_group(&"jobs")
			_put(_row("Deliver pizza", "three customers, tips for the quick ones", Color.TRANSPARENT), "START", func() -> void:
				close()
				jobs.start("pizza"), jobs.running.is_empty(), Color(0.2, 0.6, 0.3))


func _take_phone(index: int) -> void:
	Goods.take_phone(index)
	life.hero.new_phone()
	_fill()


func _buy(price: int, take: Callable) -> void:
	if life.pay(price):
		take.call()
	_fill()


func _row(text: String, note: String, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	if color.a > 0.0:
		var sample := Panel.new()
		var look := StyleBoxFlat.new()
		look.bg_color = color
		look.set_corner_radius_all(6)
		look.set_border_width_all(2)
		look.border_color = Color(1, 1, 1, 0.5)
		sample.add_theme_stylebox_override(&"panel", look)
		sample.custom_minimum_size = Vector2(30, 54)
		row.add_child(sample)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", -2)
	for each: Array in [[text, 22, 1.0], [note, 16, 0.65]]:
		if each[0]:
			var label := Label.new()
			label.text = each[0]
			label.add_theme_font_size_override(&"font_size", each[1])
			label.modulate.a = each[2]
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			words.add_child(label)
	row.add_child(words)
	_rows.add_child(row)
	return row


func _put(row: HBoxContainer, text: String, action: Callable, on: bool, color := Color(0.85, 0.52, 0.08)) -> void:
	var button := ChoicePanel.button(text, action if action.is_valid() else func() -> void: pass, color, 20)
	button.custom_minimum_size = Vector2(118, 54)
	button.disabled = not on
	row.add_child(button)
