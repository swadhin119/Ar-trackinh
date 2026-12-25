class_name PartyMenu
extends CanvasLayer
## FRIENDS button and the panel for playing together: name, host, games nearby, address.

@export var party: Party

var _open := Button.new()
var _panel := PanelContainer.new()
var _shade := ColorRect.new()
var _name := LineEdit.new()
var _address := LineEdit.new()
var _alone := VBoxContainer.new()
var _together := VBoxContainer.new()
var _games := VBoxContainer.new()
var _players := Label.new()
var _status := Label.new()
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _shown_games := "-"


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	party.changed.connect(_fill)
	party.message.connect(func(text: String) -> void: _status.text = text)
	_fill()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _panel.visible and not Session.online and str(party.finder.games.keys()) + str(party.joining) != _shown_games:
		_list_games()


func open() -> void:
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_status.text = ""
	_name.text = party.player_name
	_show_panel(true)
	_fill()


func close() -> void:
	party.set_player_name(_name.text)
	if party.finder.is_searching():
		party.finder.stop()
	Input.mouse_mode = _mouse_mode
	_show_panel(false)


func _show_panel(on: bool) -> void:
	_panel.visible = on
	_shade.visible = on
	_open.visible = not on
	Session.hold(get_tree(), on)


func _fill() -> void:
	_open.text = "FRIENDS" if not Session.online else "FRIENDS (%d)" % party.friends.size()
	_alone.visible = not Session.online
	_together.visible = Session.online
	if not _panel.visible:
		return
	if Session.online:
		var text := "Players:\n   %s (you)" % party.player_name
		for friend: Friend in party.friends.values():
			text += "\n   " + friend.title
		if party.is_host():
			text += "\n\nFriends in the same Wi-Fi or on your hotspot see your game under FRIENDS.\nIf not, they can type this address:   " + "   or   ".join(Finder.addresses().slice(0, 3))
		_players.text = text
	else:
		if not party.finder.is_searching() and not party.joining:
			party.finder.search()
		_list_games()


func _list_games() -> void:
	_shown_games = str(party.finder.games.keys()) + str(party.joining)
	for row in _games.get_children():
		row.queue_free()
	if party.joining:
		_games.add_child(_label("Joining...", 22))
	elif party.finder.games.is_empty():
		_games.add_child(_label("Searching... One of you taps HOST A GAME, the others wait here.", 20))
	for address: String in party.finder.games:
		if party.joining:
			break
		var game: Dictionary = party.finder.games[address]
		var row := HBoxContainer.new()
		var text := _label("%s's game   (%d of %d players)" % [game.name, game.players, Party.MAX_PLAYERS], 22)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		if game.version != Party.VERSION:
			row.add_child(_label("other version", 20))
		else:
			row.add_child(_button("JOIN", _join.bind(address, game.port), Color(0.2, 0.45, 0.8, 0.8)))
		_games.add_child(row)


func _host() -> void:
	party.set_player_name(_name.text)
	party.host()


func _join(address: String, port := Party.PORT) -> void:
	party.set_player_name(_name.text)
	_status.text = ""
	party.join(address, port)


func _build() -> void:
	_open.focus_mode = Control.FOCUS_NONE
	_open.add_theme_font_size_override(&"font_size", 20)
	_open.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_open.offset_left = -566
	_open.offset_right = -424
	_open.offset_top = 16
	_open.offset_bottom = 68
	_open.modulate.a = 0.75
	_open.pressed.connect(open)
	add_child(_open)
	_shade.color = Color(0, 0, 0, 0.45)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	add_child(_shade)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.12, 0.94)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override(&"panel", style)
	# At the top, clear of the keyboard of the phone.
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_top = 24
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.visible = false
	add_child(_panel)
	var all := VBoxContainer.new()
	all.custom_minimum_size.x = 860
	all.add_theme_constant_override(&"separation", 14)
	_panel.add_child(all)
	var top := HBoxContainer.new()
	var title := _label("Play with friends", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_button("Close", close))
	all.add_child(top)

	_alone.add_theme_constant_override(&"separation", 14)
	all.add_child(_alone)
	var me := _row("Your name")
	_field(_name, "Name")
	_name.max_length = Party.NAME_LENGTH
	me.add_child(_name)
	me.add_child(_button("HOST A GAME", _host, Color(0.2, 0.6, 0.3, 0.8)))
	_alone.add_child(me)
	var by_address := _row("Address")
	_field(_address, "192.168. ...")
	by_address.add_child(_address)
	by_address.add_child(_button("JOIN", func() -> void: _join(_address.text), Color(0.2, 0.45, 0.8, 0.8)))
	_alone.add_child(by_address)
	_alone.add_child(_label("Games nearby", 24))
	_games.custom_minimum_size.y = 120
	_games.add_theme_constant_override(&"separation", 8)
	_alone.add_child(_games)

	_together.add_theme_constant_override(&"separation", 14)
	all.add_child(_together)
	_players.add_theme_font_size_override(&"font_size", 22)
	_players.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_together.add_child(_players)
	_together.add_child(_button("Leave the game", func() -> void: party.leave(), Color(0.7, 0.2, 0.2, 0.7)))
	_status.add_theme_font_size_override(&"font_size", 20)
	_status.modulate = Color(1, 0.8, 0.4)
	all.add_child(_status)


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	var label := _label(text, 22)
	label.custom_minimum_size.x = 130
	row.add_child(label)
	return row


func _field(field: LineEdit, hint: String) -> void:
	field.placeholder_text = hint
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = 52
	field.add_theme_font_size_override(&"font_size", 22)


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


func _button(text: String, action: Callable, color := Color(1, 1, 1, 0.12)) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(150, 52)
	button.add_theme_font_size_override(&"font_size", 21)
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	for state: StringName in [&"normal", &"hover"]:
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(action)
	return button
