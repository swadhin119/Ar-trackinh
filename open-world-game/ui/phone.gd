class_name Phone
extends CanvasLayer
## The mobile phone everybody has (key T): calls to friends, work, help, money, the camera, the map.
## The game goes on while it is in his hand. A call that comes in or goes on is shown beside it, so that one can
## drive meanwhile.

const SIZE := Vector2(372, 676)
const APPS: Array[Array] = [["Calls", "calls", Color(0.2, 0.72, 0.32)], ["Jobs", "jobs", Color(0.95, 0.55, 0.1)], ["Help", "help", Color(0.85, 0.25, 0.25)],
		["Bank", "bank", Color(0.15, 0.5, 0.85)], ["Camera", "camera", Color(0.35, 0.38, 0.45)], ["Map", "map", Color(0.25, 0.6, 0.5)],
		["Shops", "shops", Color(0.65, 0.3, 0.85)], ["My car", "car", Color(0.2, 0.3, 0.55)], ["Friends", "friends", Color(0.85, 0.4, 0.65)]]
const PHOTO_DIR := "OpenWorldGame"
const GIFTS: Array[int] = [100, 500, 2000, 10000]
const MECHANIC := 300
const DOCTOR := 120
const LAWYER := 1500  # for every star
const TAXI_LEAST := 40

@export var hero: Hero
@export var garage: Garage
@export var life: Life
@export var party: Party
@export var calls: Calls
@export var jobs: Jobs

var is_open := false
var page := "home"
var is_camera := false

var _button := Button.new()
var _front := CanvasLayer.new()  # what lies over everything else
var _body := PanelContainer.new()
var _case := StyleBoxFlat.new()
var _wall := TextureRect.new()
var _head := Label.new()
var _clock := Label.new()
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _call_box := PanelContainer.new()
var _call_text := Label.new()
var _call_buttons := HBoxContainer.new()
var _shutter := HBoxContainer.new()
var _hidden: Array[CanvasLayer] = []
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _next := 0.0
var _day: DayNight
var _note := ""


func _ready() -> void:
	add_to_group(&"phone")
	layer = 9
	_front.layer = 13
	add_child(_front)
	process_mode = PROCESS_MODE_ALWAYS
	_day = get_tree().get_first_node_in_group(&"day_night")
	SettingsMenu.dress_top_button(_button, "phone", -420.0, -366.0)
	_button.pressed.connect(func() -> void: close() if is_open else open())
	add_child(_button)
	_build()
	_build_call_box()
	calls.changed.connect(_show_call)
	party.changed.connect(func() -> void:
		if is_open and page in ["calls", "bank"]:
			_fill())
	life.changed.connect(func() -> void:
		if is_open and page == "bank":
			_fill.call_deferred())


func _process(delta: float) -> void:
	if (is_open or is_camera) and life.is_down:
		_close_camera()
		close()
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.5
	if is_open:
		_clock.text = "%s      %s" % [_day.clock_text(), Goods.my_phone().title]
	if calls.state == Calls.State.TALKING:
		_say_call()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"phone") and (is_open or not Session.is_held(get_tree())):
		close() if is_open else open()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel") and (is_open or is_camera):
		if is_camera:
			_close_camera()
		elif page == "home":
			close()
		else:
			go("home")
		get_viewport().set_input_as_handled()


func open(at := "home") -> void:
	if is_open or is_camera or life.is_down or Session.is_held(get_tree()):
		return
	is_open = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Session.read(true)
	_body.visible = true
	_next = 0.0
	go(at)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_body.visible = false
	Input.mouse_mode = _mouse_mode
	Session.read(false)


func go(to: String) -> void:
	page = to
	_note = ""
	_scroll.scroll_vertical = 0
	_fill()


# ---------------------------------------------------------------- the thing itself

func _build() -> void:
	_case.set_corner_radius_all(38)
	_case.set_border_width_all(9)
	_case.set_content_margin_all(12)
	_case.shadow_size = 14
	_case.shadow_color = Color(0, 0, 0, 0.4)
	_body.add_theme_stylebox_override(&"panel", _case)
	_body.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_body.offset_left = -SIZE.x - 34.0
	_body.offset_right = -34.0
	_body.offset_top = -SIZE.y / 2.0
	_body.offset_bottom = SIZE.y / 2.0
	_body.visible = false
	_front.add_child(_body)
	var mask := PanelContainer.new()
	var round_ := StyleBoxFlat.new()
	round_.set_corner_radius_all(28)
	round_.bg_color = Color.BLACK
	mask.add_theme_stylebox_override(&"panel", round_)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_body.add_child(mask)
	_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wall.stretch_mode = TextureRect.STRETCH_SCALE
	mask.add_child(_wall)
	var edge := MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		edge.add_theme_constant_override(side, 16)
	_body.add_child(edge)
	var all := VBoxContainer.new()
	all.add_theme_constant_override(&"separation", 10)
	edge.add_child(all)
	_clock.add_theme_font_size_override(&"font_size", 17)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	all.add_child(_clock)
	_head.add_theme_font_size_override(&"font_size", 27)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	all.add_child(_head)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", 9)
	_scroll.add_child(_rows)
	all.add_child(_scroll)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override(&"separation", 10)
	for each: Array in [["Back", func() -> void: close() if page == "home" else go("home")], ["Put away", close]]:
		var button := ChoicePanel.button(each[0], each[1], Color(1, 1, 1, 0.18), 19)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 50
		bottom.add_child(button)
	all.add_child(bottom)

	_shutter.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_shutter.offset_top = -92.0
	_shutter.offset_bottom = -20.0
	_shutter.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_shutter.add_theme_constant_override(&"separation", 14)
	for each: Array in [["Selfie", _selfie, Color(0.1, 0.1, 0.12, 0.7)], ["TAKE PICTURE", _take_picture, Color(0.85, 0.2, 0.2, 0.85)], ["Close", _close_camera, Color(0.1, 0.1, 0.12, 0.7)]]:
		var button := ChoicePanel.button(each[0], each[1], each[2], 22)
		button.custom_minimum_size = Vector2(170, 66)
		_shutter.add_child(button)
	_shutter.visible = false
	_front.add_child(_shutter)


func _fill() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	var phone := Goods.my_phone()
	_case.bg_color = Color.BLACK
	_case.border_color = phone.body
	var gradient := Gradient.new()
	gradient.set_color(0, phone.wall[0])
	gradient.set_color(1, phone.wall[1])
	var picture := GradientTexture2D.new()
	picture.gradient = gradient
	picture.fill_to = Vector2(0.3, 1.0)
	picture.width = 32
	picture.height = 64
	_wall.texture = picture
	_head.text = {home = "", calls = "Calls", jobs = "Jobs", help = "Help", bank = "Bank", shops = "Shops"}.get(page, "")
	_head.visible = _head.text != ""
	match page:
		"home": _fill_home()
		"calls": _fill_calls()
		"jobs": _fill_jobs()
		"help": _fill_help()
		"bank": _fill_bank()
		"shops": _fill_shops()
	if _note:
		_text(_note, 18, Color(1.0, 0.9, 0.5))


func _text(words: String, letters := 18, color := Color(1, 1, 1, 0.85)) -> void:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", letters)
	label.add_theme_color_override(&"font_color", color)
	_rows.add_child(label)


## A wide button with a few words below its title.
func _entry(title: String, note: String, action: Callable, color := Color(1, 1, 1, 0.16), on := true) -> void:
	var button := ChoicePanel.button("", action, color)
	button.disabled = not on
	button.custom_minimum_size.y = 64.0 if note.length() < 34 else 82.0
	var words := VBoxContainer.new()
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 12.0
	words.offset_right = -12.0
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override(&"separation", -1)
	for each: Array in [[title, 21, 1.0], [note, 16, 0.75]]:
		if each[0]:
			var label := Label.new()
			label.text = each[0]
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_size_override(&"font_size", each[1])
			label.modulate.a = each[2] * (1.0 if on else 0.5)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			words.add_child(label)
	button.add_child(words)
	_rows.add_child(button)


func _fill_home() -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 9)
	grid.add_theme_constant_override(&"v_separation", 12)
	for app in APPS:
		var button := ChoicePanel.button(app[0], _open_app.bind(app[1]), app[2], 19)
		button.custom_minimum_size = Vector2(94, 94)
		if app[1] == "camera" and not Goods.my_phone().camera:
			button.modulate.a = 0.5
		grid.add_child(button)
	_rows.add_child(grid)
	_text("Rs %d" % life.money, 26, Color(0.6, 1.0, 0.55))
	if Goods.gift():
		_text("The bank has a present for you today!", 17, Color(1.0, 0.9, 0.5))
	if jobs.running:
		_text("You work: %s" % jobs.running.title, 17)


func _open_app(app: String) -> void:
	match app:
		"map":
			close()
			(get_parent().get_node(^"MiniMap") as MiniMap).open()
		"friends":
			close()
			(get_parent().get_node(^"PartyMenu") as PartyMenu).open()
		"car":
			_bring_car()
		"camera":
			if Goods.my_phone().camera:
				_open_camera()
			else:
				_note = "This phone has no camera. Better ones are in the mobile store."
				_fill()
		_:
			go(app)


# ---------------------------------------------------------------- calls

func _fill_calls() -> void:
	if party.friends.is_empty():
		_text("Your friends are listed here while you play together.")
		_entry("Play with friends", "in the same Wi-Fi or over the internet", _open_app.bind("friends"), Color(0.85, 0.4, 0.65, 0.8))
	for friend: Friend in party.friends.values():
		_entry(friend.title, "call", func() -> void:
			if calls.call_friend(friend.peer):
				close(), Color(friend.color.darkened(0.45), 0.9), calls.state == Calls.State.NONE)
	_text("Numbers", 20)
	_entry("Mechanic, doctor, taxi, lawyer", "they come to you", go.bind("help"), Color(0.85, 0.25, 0.25, 0.7))
	_entry("Work", "who needs somebody", go.bind("jobs"), Color(0.95, 0.55, 0.1, 0.7))


func _build_call_box() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.16, 0.09, 0.92)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(12)
	_call_box.add_theme_stylebox_override(&"panel", style)
	_call_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_call_box.offset_top = 128.0
	_call_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_call_box.visible = false
	_front.add_child(_call_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	_call_box.add_child(row)
	_call_text.add_theme_font_size_override(&"font_size", 21)
	_call_text.custom_minimum_size.x = 210
	row.add_child(_call_text)
	_call_buttons.add_theme_constant_override(&"separation", 10)
	row.add_child(_call_buttons)


func _show_call() -> void:
	_call_box.visible = calls.state != Calls.State.NONE
	for button in _call_buttons.get_children():
		_call_buttons.remove_child(button)
		button.queue_free()
	if calls.state == Calls.State.RINGING:
		_call_button("ANSWER", calls.answer, Color(0.15, 0.65, 0.25))
	if calls.state == Calls.State.TALKING:
		_call_button("UNMUTE" if calls.muted else "MUTE", func() -> void:
			calls.muted = not calls.muted
			_show_call(), Color(1, 1, 1, 0.16))
	_call_button("HANG UP" if calls.state != Calls.State.RINGING else "NO", calls.hang_up, Color(0.8, 0.18, 0.15))
	_say_call()
	if is_open and page == "calls":
		_fill()


func _call_button(text: String, action: Callable, color: Color) -> void:
	var button := ChoicePanel.button(text, action, color, 20)
	button.custom_minimum_size = Vector2(120, 56)
	_call_buttons.add_child(button)


func _say_call() -> void:
	var name := calls.name_of_other()
	match calls.state:
		Calls.State.CALLING:
			_call_text.text = "Calling %s..." % name
		Calls.State.RINGING:
			_call_text.text = "%s is calling" % name
		Calls.State.TALKING:
			_call_text.text = "%s   %d:%02d" % [name, int(calls.seconds) / 60, int(calls.seconds) % 60] + ("" if calls.has_mic else "\nmicrophone is off")


# ---------------------------------------------------------------- work, shops, money

func _fill_jobs() -> void:
	if jobs.running:
		_text(jobs.text(), 18)
		_entry("Give up this job", "", func() -> void:
			jobs.stop("You gave up the job.")
			_fill(), Color(0.7, 0.2, 0.2, 0.85))
		return
	var extra: float = Goods.my_phone().extra
	if extra > 0.0:
		_text("Your phone finds better customers: +%d %%" % roundi(extra * 100.0), 16, Color(0.6, 1.0, 0.55))
	for kind in Jobs.KINDS:
		_entry(kind.title, kind.note, func() -> void:
			close()
			jobs.start(kind.id), Color((kind.color as Color).darkened(0.45), 0.9))


func _fill_shops() -> void:
	_text("Tap a shop: the map shows the way.")
	for shop in Bazaar.SHOPS:
		_entry((shop.title as String).capitalize(), {dance = "20 dances and gestures", clothes = "patterns, hats, glasses", phone = "six phones", pizza = "eat or deliver"}[shop.id], show_way.bind(shop.id), Color((shop.color as Color).darkened(0.4), 0.9))


## Puts the marker of the map on the closest shop of a kind.
func show_way(shop: String) -> void:
	close()
	var bazaar: Bazaar = get_tree().get_first_node_in_group(&"bazaar")
	for i in Bazaar.SHOPS.size():
		if Bazaar.SHOPS[i].id == shop:
			var at := Bazaar.customer(bazaar.nearest(hero.global_position), i)
			(get_parent().get_node(^"MiniMap") as MiniMap).marker = Road.flat(at)
			life.message.emit("The marker on the map shows the way (%d m)." % roundi(at.distance_to(hero.global_position)))


func _fill_bank() -> void:
	_text("Rs %d" % life.money, 34, Color(0.6, 1.0, 0.55))
	var gift := Goods.gift()
	_entry("Present of the day", "Rs %d" % gift if gift else "come back tomorrow, it grows every day", func() -> void:
		var amount := Goods.take_gift()
		if amount:
			life.earn(amount, "Rs %d from the bank. Come again tomorrow!" % amount)
		_fill(), Color(0.8, 0.6, 0.1, 0.85), gift > 0)
	if party.friends.is_empty():
		_text("When you play with friends you can send them money here.")
	for friend: Friend in party.friends.values():
		_text("Send to %s" % friend.title, 19, friend.color)
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		for amount in GIFTS:
			var button := ChoicePanel.button(str(amount), func() -> void:
				party.send_money(friend, amount)
				_fill(), Color(0.15, 0.5, 0.85, 0.8), 18)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size.y = 50
			button.disabled = life.money < amount
			row.add_child(button)
		_rows.add_child(row)


# ---------------------------------------------------------------- help

func _price(usual: int) -> int:
	return maxi(int(usual * Goods.my_phone().cheap), 1)


func _fill_help() -> void:
	var wanted: Wanted = get_tree().get_first_node_in_group(&"wanted")
	var car := _car_to_mend()
	_entry("Bring my car", "free", _bring_car, Color(0.2, 0.3, 0.55, 0.9), garage.ride() == null)
	_entry("Mechanic", "Rs %d, mends your car" % _price(MECHANIC) if car else "no car of yours is broken here", _mend, Color(0.45, 0.45, 0.5, 0.85), car != null and life.money >= _price(MECHANIC))
	_entry("Doctor", "Rs %d" % _price(DOCTOR) if life.health < Life.MOST else "you are healthy", func() -> void:
		if life.pay(_price(DOCTOR)):
			life.heal(Life.MOST)
		_fill(), Color(0.85, 0.25, 0.25, 0.85), life.health < Life.MOST and life.money >= _price(DOCTOR))
	var fee := _price(LAWYER * wanted.stars)
	_entry("Lawyer", "Rs %d, the police forget you" % fee if wanted.stars else "nobody is looking for you", func() -> void:
		if wanted.loot:
			_note = "He does not help bank robbers who still have the money."
		elif life.pay(fee):
			wanted.forget()
		_fill(), Color(0.3, 0.25, 0.45, 0.9), wanted.stars > 0 and life.money >= fee)
	_text("Taxi: you are there at once", 19)
	var map: MiniMap = get_parent().get_node(^"MiniMap")
	var places: Array[Array] = [["Home", Vector2(-2.0, 5.0)], ["Airport", Vector2(1300.0, 672.0)], ["Madrid", Vector2(1190.0, -440.0)], ["Kata Nagar", Vector2(0.0, -200.0)], ["Jungle village", Vector2(2465.0, 612.0)], ["Sagar City", Vector2(1820.0, 2300.0)], ["Snow mountain", Vector2(2330.0, 1225.0)]]
	if map.marker.is_finite():
		places.push_front(["To the marker", map.marker])
	for place in places:
		var cost := _price(TAXI_LEAST + int(Road.flat(hero.global_position).distance_to(place[1]) * 0.15))
		_entry(place[0], "Rs %d" % cost, _take_taxi.bind(place[1], cost), Color(0.75, 0.55, 0.05, 0.85), life.money >= cost and garage.ride() == null and wanted.stars == 0 and jobs.running.is_empty())


func _bring_car() -> void:
	if garage.ride():
		_note = "You sit in one already."
		return _fill()
	var path := ""
	if is_instance_valid(garage.latest) and garage.cars.find_key(garage.latest):
		path = garage.cars.find_key(garage.latest)
	elif Garage.list():
		path = Garage.list()[0]
	if path:
		close()
		garage.bring(path)
		life.message.emit("Your car is here.")


## The one he sits in or the closest of his own.
func _car_to_mend() -> Car:
	var all: Array = garage.cars.values()
	if garage.driven:
		all = [garage.driven]
	for car: Car in all:
		if not car.is_wrecked and (car.health < car.most_health or car.is_drowned) and car.global_position.distance_to(hero.global_position) < 40.0:
			return car
	return null


func _mend() -> void:
	var car := _car_to_mend()
	if car and life.pay(_price(MECHANIC)):
		car.mend()
		life.message.emit("Your car is as good as new.")
	_fill()


## Beside the road closest to where he wants to go.
func _take_taxi(where: Vector2, cost: int) -> void:
	if garage.ride() or not life.pay(cost):
		return
	close()
	hero.perform("")
	var there := Vector3(where.x, 0.0, where.y)
	var s := Road.nearest_s(there)
	var right := Road.heading(s).cross(Vector3.UP)
	var at := Road.at(s, 4.6 * (1.0 if right.dot(there - Road.point(s)) >= 0.0 else -1.0))
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	at.y = maxf(terrain.height_at(at.x, at.z), at.y - 0.5) + 0.3
	hero.stand_up(at, hero.view_yaw())
	life.message.emit("Here you are. Thank you for riding with us!")


# ---------------------------------------------------------------- the camera

func _open_camera() -> void:
	close()
	is_camera = true
	for other in get_parent().get_children():
		if other is CanvasLayer and other != self and other.visible:
			other.visible = false
			_hidden.append(other)
	_button.visible = false
	_shutter.visible = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Session.read(true)


func _close_camera() -> void:
	if not is_camera:
		return
	is_camera = false
	for other in _hidden:
		if is_instance_valid(other):
			other.visible = true
	_hidden.clear()
	_button.visible = true
	_shutter.visible = false
	Input.mouse_mode = _mouse_mode
	Session.read(false)


func _selfie() -> void:
	if garage.ride() == null:
		hero.show_front()


func _input(event: InputEvent) -> void:
	# A finger on the picture turns the camera.
	if not is_camera:
		return
	var who: Node3D = garage.ride() if garage.ride() else hero
	if event is InputEventScreenDrag:
		who.look(event.relative * 0.004)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		who.look(event.relative * 0.004)


func _take_picture() -> void:
	_front.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	_front.visible = true
	var name := "game_%s.jpg" % Time.get_datetime_string_from_system().replace(":", "-")
	life.message.emit(_keep(picture, name))
	var click := AudioStreamPlayer.new()
	click.stream = Sounds.stream("click")
	click.finished.connect(click.queue_free)
	add_child(click)
	click.play()
	_close_camera()


## In the pictures of the phone, or if that is not allowed, in the folder of the game.
static func _keep(picture: Image, name: String) -> String:
	if picture == null or picture.is_empty():
		return "The picture did not work."
	for dir: String in [OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(PHOTO_DIR), OS.get_user_data_dir().path_join("photos")]:
		if dir.begins_with(PHOTO_DIR):  # there is no folder for pictures
			continue
		DirAccess.make_dir_recursive_absolute(dir)
		if picture.save_jpg(dir.path_join(name), 0.9) == OK:
			return "Saved in your pictures, folder %s." % PHOTO_DIR if not dir.ends_with("photos") else "The picture was saved in the game."
	return "The picture could not be saved."
