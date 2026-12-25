class_name ShopMenu
extends CanvasLayer
## What the village shops sell: weapons, ammunition, grenades, first aid.

const REACH := 6.0  # metres from the middle of the shop
const FIRST_AID := 80

@export var life: Life
@export var garage: Garage

var _panel := PanelContainer.new()
var _shade := ColorRect.new()
var _rows := VBoxContainer.new()
var _title := Label.new()
var _hint := Label.new()
var _near := false
var _next := 0.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	add_to_group(&"shop_menu")
	layer = 12
	process_mode = PROCESS_MODE_ALWAYS
	_shade.color = Color(0, 0, 0, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_top = 24
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	var margin := MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 10)
	margin.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	_title.add_theme_font_size_override(&"font_size", 28)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(_button("Close", close))
	_rows.add_theme_constant_override(&"separation", 8)
	column.add_child(_rows)
	_hint.add_theme_font_size_override(&"font_size", 22)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -120
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.text = "B: shop"
	add_child(_hint)
	_show(false)
	_hint.visible = false


func is_near() -> bool:
	return _near and not life.is_down


func _process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.3
	_near = false
	if garage.ride() == null:
		var here := life.hero.global_position
		for village: Village in get_tree().get_nodes_in_group(&"village"):
			if not village.visible:
				continue
			for i in range(0, village.places.size(), Village.FLOATS):
				if village.places[i + 4] == 3.0 and here.distance_squared_to(Vector3(village.places[i], village.places[i + 1], village.places[i + 2])) < REACH * REACH:
					_near = true
	_hint.visible = _near and not _panel.visible and not DisplayServer.is_touchscreen_available()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"shop")):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"shop") and is_near() and not Session.is_held(get_tree()):
		open()


func open() -> void:
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fill()
	_show(true)
	Session.hold(get_tree(), true)


func close() -> void:
	Input.mouse_mode = _mouse_mode
	_show(false)
	Session.hold(get_tree(), false)


func _show(on: bool) -> void:
	_panel.visible = on
	_shade.visible = on
	_hint.visible = false


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 20)
	button.custom_minimum_size = Vector2(170, 50)
	button.pressed.connect(action)
	return button


func _row(text: String, note: String, label: String, price: int, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	var name := Label.new()
	name.text = text
	name.add_theme_font_size_override(&"font_size", 22)
	name.custom_minimum_size.x = 210
	row.add_child(name)
	var about := Label.new()
	about.text = note
	about.add_theme_font_size_override(&"font_size", 18)
	about.modulate.a = 0.7
	about.custom_minimum_size.x = 300
	row.add_child(about)
	var button := _button("%s  Rs %d" % [label, price], func() -> void:
		if life.pay(price):
			action.call()
			life.touch()
		_fill())
	button.disabled = life.money < price
	button.custom_minimum_size.x = 230
	row.add_child(button)
	_rows.add_child(row)


func _fill() -> void:
	_title.text = "SHOP      Rs %d" % life.money
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for data in Weapon.ALL:
		if life.owns(data.id):
			_row(data.title, "%d rounds" % (life.ammo[data.id] + life.loaded[data.id]), "+%d ammo" % data.pack, data.pack_price, life.give_ammo.bind(data.id, data.pack))
		else:
			_row(data.title, "damage %d   %d rounds" % [data.damage, data.magazine], "Buy", data.price, life.give_weapon.bind(data.id))
	if life.grenades < Weapon.GRENADE.most:
		_row("Grenade", "you have %d" % life.grenades, "Buy", Weapon.GRENADE.price, func() -> void: life.grenades += 1)
	if life.health < Life.MOST:
		_row("First aid", "health %d" % life.health, "Use", FIRST_AID, life.heal.bind(Life.MOST))
