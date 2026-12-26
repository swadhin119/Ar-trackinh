class_name TouchControls
extends Control
## On-screen controls, shown only on touchscreens.
## Left: floating joystick; pushed far up it runs, and let go up there it keeps running. Right: drag to look, pinch to
## zoom, and the buttons. In a car: steering wheel, arrows or tilting the phone (see ControlSettings), pedals between
## which a finger can slide, handbrake, horn. Dragging the finger on FIRE also looks around.
## Every button can be moved and resized: edit().
## It presses the same input actions as the keyboard and gamepad, so the hero needs no touch code
## apart from look() and zoom().

const STICK_RADIUS := 95.0
const WHEEL_RADIUS := 132.0
const WHEEL_LOCK := 1.9  # radians from straight ahead to full lock
const WHEEL_HUB := 40.0  # closer to the middle the angle of a finger means nothing
const BUTTON_RADIUS := 58.0
const LOOK_SPEED := 0.0052
const DEAD := 0.1  # of the joystick
const RUN_FROM := 1.3  # joystick radii that the finger is above the middle
const LOCK_FROM := 1.9
const TILT := 0.45  # sine of the angle for full lock
const TOP := 250.0  # the map is above this
## Buttons between which a finger may slide without being lifted.
const PEDALS: Array[StringName] = [&"GAS", &"BRAKE", &"LEFT", &"RIGHT"]
const ICONS := {&"FIRE": "fire", &"FIRE 2": "fire", &"AIM": "aim", &"RELOAD": "reload", &"BOMB": "grenade", &"JUMP": "jump", &"RUN": "run", &"GUN": "gun",
		&"DRIVE": "drive", &"FLY": "fly", &"RIDE": "friends", &"OUT": "out", &"GAS": "gas", &"BRAKE": "brake", &"DRIFT": "drift", &"HORN": "horn", &"LEFT": "left", &"RIGHT": "right",
		&"UP": "up", &"DOWN": "down", &"PWR+": "up", &"PWR-": "down", &"TURN L": "turn_l", &"TURN R": "turn_r"}
## Drawn below the picture where that alone does not say enough.
const WORDS := {&"DRIVE": "DRIVE", &"FLY": "FLY", &"RIDE": "GET IN", &"PWR+": "POWER", &"PWR-": "POWER"}

## These take the place of others, so they are moved with them.
const SAME_PLACE := {&"RIDE": &"DRIVE", &"FLY": &"DRIVE", &"PWR+": &"UP", &"PWR-": &"DOWN"}

static var _pictures := {}

@export var hero: Hero
@export var garage: Garage

var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick := Vector2.ZERO
## How far the steering wheel is turned, clockwise.
var _wheel := 0.0
var _wheel_from := Vector2.ZERO
var _look_fingers := {}  # finger -> position
## Buttons held down: name -> finger
var _held := {}
var _running := false
var _was_reading := false
## What the buttons were last drawn for: "walk", "near" (a car or helicopter), "car", "fly" or "guest" (in a friend's car).
var _mode := "walk"
var _arms: HeroArms
var _offers: Offers
## A ride that can shoot, a weapon in his hands, what can be done here (see Offers).
var _extra := [false, false, "", -1, false]
var _aiming := false
## The joystick made him run, or was let go while running.
var _stick_runs := false
var _locked := false
var _life: Life
## While the player moves the buttons: for which mode, and the one he touched last.
var _editing := ""
var _edited := &""


func _ready() -> void:
	visible = DisplayServer.is_touchscreen_available()
	set_process_input(visible)
	add_to_group(&"touch_controls")
	if hero == null:
		hero = get_tree().get_first_node_in_group(&"player")


static func picture(name: String) -> Texture2D:
	if not _pictures.has(name):
		_pictures[name] = load("res://ui/icons/%s.svg" % name)
	return _pictures[name]


func _process(delta: float) -> void:
	if _editing:
		return
	if Session.reading != _was_reading:
		_was_reading = Session.reading
		_release_all()
	var mode := "walk"
	if garage == null:
		garage = get_tree().get_first_node_in_group(&"garage")
	if garage:
		mode = "guest" if garage.host else "car" if garage.driven else ("fly" if garage.flown else ("near" if garage.car_in_reach() or garage.aircraft_in_reach() or garage.friend_in_reach() else "walk"))
	if _arms == null and hero:
		_arms = hero.arms
		_offers = get_tree().get_first_node_in_group(&"offers")
	var ride := garage.ride() if garage else null
	var extra := [ride != null and ride.has_method(&"fire"), _arms != null and _arms.current >= 0, _offers.text if _offers else "", _arms.current if _arms else -1, _arms != null and _arms.reload_left > 0.0]
	if extra != _extra:
		_extra = extra
		if _aiming and not extra[1]:
			_set_aiming(false)
		queue_redraw()
	if mode != _mode:
		if mode in ["car", "fly", "guest"] or _mode in ["car", "fly", "guest"]:
			_release_all()
		_mode = mode
		queue_redraw()
	if _life == null and hero:
		_life = get_tree().get_first_node_in_group(&"life")
		if _life:
			_life.changed.connect(queue_redraw)
	if _mode == "car" and ControlSettings.value(&"steering") == ControlSettings.TILT and not Session.is_held(get_tree()):
		var down := Input.get_gravity()
		if down == Vector3.ZERO:
			down = Input.get_accelerometer()
		var lean := clampf(down.x / 9.8 / TILT, -1.0, 1.0)
		lean = signf(lean) * maxf(absf(lean) - 0.06, 0.0) / 0.94
		if absf(lean * WHEEL_LOCK - _wheel) > 0.01:
			_turn_wheel(lerpf(_wheel, lean * WHEEL_LOCK, 1.0 - exp(-14.0 * delta)))
	elif _wheel and _stick_finger < 0:  # the wheels straighten it
		_turn_wheel(move_toward(_wheel, 0.0, (2.5 + absf(_wheel) * 7.0) * delta))


## Buttons on the screen now: name -> {at, radius}, `wide`: half its width if it is not round.
func _buttons() -> Dictionary:
	var buttons := _usual_buttons()
	for name: StringName in buttons:
		var spot := ControlSettings.place(SAME_PLACE.get(name, name))
		buttons[name].at = (buttons[name].at + Vector2(spot[0], spot[1])).clamp(Vector2(40, 40), size - Vector2(40, 40))
		buttons[name].radius *= spot[2] * ControlSettings.value(&"size")
	return buttons


func _usual_buttons() -> Dictionary:
	var mode := _editing if _editing else _mode
	if mode == "car":
		var steer := {}
		if ControlSettings.value(&"steering") == ControlSettings.ARROWS:
			steer = {
				&"LEFT": {at = Vector2(120, size.y - 140), radius = 74.0},
				&"RIGHT": {at = Vector2(300, size.y - 140), radius = 74.0},
			}
		return _with_fire(Vector2(405, 230), {
			&"GAS": {at = size - Vector2(120, 165), radius = 80.0},
			&"BRAKE": {at = size - Vector2(290, 110), radius = 64.0},
			&"DRIFT": {at = size - Vector2(262, 258), radius = 50.0},
			&"HORN": {at = size - Vector2(92, 320), radius = 42.0},
			&"OUT": {at = size - Vector2(92, 425), radius = 42.0},
		}.merged(steer))
	if mode == "guest":
		return {&"OUT": {at = size - Vector2(92, 425), radius = 42.0}}
	if mode == "fly":
		var plane := not _editing and garage != null and garage.flown is Airplane
		return _with_fire(Vector2(400, 275), {
			&"PWR+" if plane else &"UP": {at = size - Vector2(115, 270), radius = 68.0},
			&"PWR-" if plane else &"DOWN": {at = size - Vector2(115, 110), radius = 68.0},
			&"TURN L": {at = size - Vector2(395, 120), radius = 56.0},
			&"TURN R": {at = size - Vector2(258, 120), radius = 56.0},
			&"OUT": {at = size - Vector2(92, 425), radius = 42.0},
		})
	var armed: bool = _extra[1] or _editing
	var buttons := {
		&"JUMP": {at = size - (Vector2(85, 252) if armed else Vector2(120, 135)), radius = 48.0 if armed else BUTTON_RADIUS},
		&"RUN": {at = size - (Vector2(85, 125) if armed else Vector2(265, 95)), radius = 46.0},
	}
	buttons[&"GUN"] = {at = Vector2(size.x / 2.0, size.y - 46.0), radius = 34.0, wide = 118.0}
	if armed:
		buttons[&"FIRE"] = {at = size - Vector2(215, 205), radius = 72.0}
		buttons[&"AIM"] = {at = size - Vector2(95, 372), radius = 48.0}
		buttons[&"RELOAD"] = {at = size - Vector2(215, 72), radius = 40.0}
		buttons[&"BOMB"] = {at = size - Vector2(345, 105), radius = 42.0}
		if ControlSettings.value(&"left_fire"):
			buttons[&"FIRE 2"] = {at = Vector2(95, size.y - 385), radius = 50.0}
	if _extra[2]:
		buttons[StringName(_extra[2])] = {at = size - Vector2(480, 215), radius = 50.0}
	if mode == "near" or _editing:
		buttons[&"DRIVE" if _editing or not (garage.aircraft_in_reach() or garage.friend_in_reach()) else (&"RIDE" if garage.friend_in_reach() else &"FLY")] = {at = size - (Vector2(350, 300) if armed else Vector2(230, 250)), radius = 60.0}
	return buttons


## The tank, the rocket truck and the helicopter can shoot.
func _with_fire(at: Vector2, buttons: Dictionary) -> Dictionary:
	if _extra[0] or _editing:
		buttons[&"FIRE"] = {at = size - at, radius = 58.0}
	return buttons


func _notification(what: int) -> void:
	# Lifted fingers go unnoticed while the app is in the background or the game is paused.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_PAUSED:
		_release_all()


func _jump_position() -> Vector2:
	return _buttons()[&"JUMP"].at


func _run_position() -> Vector2:
	return _buttons()[&"RUN"].at


func _stick_rest() -> Vector2:
	var spot := ControlSettings.place(&"STICK")
	return Vector2(170 + spot[0], size.y - 165 + spot[1])


static func _is_on(button: Dictionary, pos: Vector2, more := 1.18) -> bool:
	if button.has("wide"):
		return absf(pos.x - button.at.x) < button.wide and absf(pos.y - button.at.y) < button.radius * more
	return pos.distance_to(button.at) < button.radius * more


func _input(event: InputEvent) -> void:
	if _editing:
		_edit_input(event)
		return
	if Session.reading:
		return
	if event is InputEventScreenTouch:
		var pos: Vector2 = make_input_local(event).position
		if event.pressed:
			_touch_down(event.index, pos)
		else:
			_touch_up(event.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		_drag(event.index, make_input_local(event).position)


func _touch_down(finger: int, pos: Vector2) -> void:
	var buttons := _buttons()
	# Of buttons side by side the one whose middle is closer counts.
	var hit := &""
	for name: StringName in buttons:
		if _is_on(buttons[name], pos) and (hit.is_empty() or pos.distance_to(buttons[name].at) < pos.distance_to(buttons[hit].at)):
			hit = name
	if hit:
		_buzz()
		_press(hit, finger)
		if hit in [&"FIRE", &"FIRE 2"]:
			_look_fingers[finger] = pos
	elif pos.x < size.x * 0.42 and pos.y > TOP and _stick_finger < 0 and _mode != "guest" and (_mode != "car" or ControlSettings.value(&"steering") == ControlSettings.WHEEL):
		_locked = false
		_stick_finger = finger
		_stick_center = pos
		_wheel_from = pos
		_set_stick(Vector2.ZERO)
	else:
		_look_fingers[finger] = pos


func _buzz() -> void:
	if ControlSettings.value(&"buzz") and OS.has_feature("mobile"):
		Input.vibrate_handheld(12, 0.35)


func _press(name: StringName, finger: int) -> void:
	if _extra[2] and name == StringName(_extra[2]):
		_offers.use()
		return
	match name:
		&"RUN":
			_set_running(not _running)
		&"DRIVE", &"FLY", &"RIDE", &"OUT":
			garage.use()
		&"GUN":
			if _arms.is_free():
				_arms.next()
		&"AIM":
			_set_aiming(not _aiming)
		&"RELOAD":
			_arms.reload()
		&"BOMB":
			if _arms.is_free():
				_arms.throw_grenade()
		_:
			_held[name] = finger
			Input.action_press(_action(name))
			if name == &"HORN":  # the car waits for an event
				var event := InputEventAction.new()
				event.action = &"horn"
				event.pressed = true
				Input.parse_input_event(event)


func _action(name: StringName) -> StringName:
	return {&"FIRE": &"fire", &"FIRE 2": &"fire", &"LEFT": &"move_left", &"RIGHT": &"move_right", &"JUMP": &"jump", &"GAS": &"move_forward", &"BRAKE": &"move_back", &"HORN": &"horn", &"DRIFT": &"jump",
			&"UP": &"jump", &"DOWN": &"sprint", &"PWR+": &"jump", &"PWR-": &"sprint", &"TURN L": &"fly_left", &"TURN R": &"fly_right"}[name]


func _touch_up(finger: int) -> void:
	_look_fingers.erase(finger)
	for name: StringName in _held.keys():
		if _held[name] == finger:
			_let_go(name)
	if finger == _stick_finger:
		_stick_finger = -1
		if _locked:
			_set_stick(Vector2.UP)
			return
		_set_stick(Vector2.ZERO)
		if _stick_runs:
			_stick_runs = false
			_set_running(false)


func _let_go(name: StringName) -> void:
	_held.erase(name)
	if _held.keys().all(func(other: StringName) -> bool: return _action(other) != _action(name)):
		Input.action_release(_action(name))


func _drag(finger: int, pos: Vector2) -> void:
	if finger == _stick_finger and _mode == "car":
		_turn_wheel(_wheel + _wheel_turn(_wheel_from - _wheel_rest(), pos - _wheel_rest()))
		_wheel_from = pos
	elif finger == _stick_finger:
		_drag_stick(pos)
	elif PEDALS.any(func(name: StringName) -> bool: return _held.get(name, -1) == finger):
		var buttons := _buttons()
		for name in PEDALS:
			if buttons.has(name) and not _held.has(name) and _is_on(buttons[name], pos, 1.0):
				for other: StringName in _held.keys():
					if _held[other] == finger:
						_let_go(other)
				_press(name, finger)
				queue_redraw()
				break
	elif _look_fingers.has(finger):
		var before: Vector2 = _look_fingers[finger]
		if _look_fingers.size() == 1:
			_viewer().look((pos - before) * LOOK_SPEED * _look_factor())
		else:
			for other: int in _look_fingers:
				if other != finger:
					var apart: float = before.distance_to(_look_fingers[other])
					_viewer().zoom(apart / maxf(pos.distance_to(_look_fingers[other]), 1.0))
					break
		_look_fingers[finger] = pos


func _look_factor() -> float:
	var factor: float = ControlSettings.value(&"look")
	if _aiming and _mode in ["walk", "near"]:
		factor *= ControlSettings.value(&"aim")
		if _arms and _arms.scoped:  # through the telescope everything is larger
			factor *= 0.4
	return factor


func _drag_stick(pos: Vector2) -> void:
	var offset := pos - _stick_center
	var up := -offset.y / STICK_RADIUS if absf(offset.x) < -offset.y * 0.75 else 0.0
	# It follows a finger that slides away, but not upwards: there it runs.
	if offset.length() > STICK_RADIUS and (up < 1.0 or _mode not in ["walk", "near"]):
		_stick_center = pos - offset.limit_length(STICK_RADIUS)
	_set_stick((pos - _stick_center) / STICK_RADIUS)
	if _mode in ["walk", "near"]:
		if up > RUN_FROM and not _running:
			_stick_runs = true
			_set_running(true)
		elif up < 0.9 and _stick_runs:
			_stick_runs = false
			_set_running(false)
		var lock := up > LOCK_FROM and _running
		if lock and not _locked:
			_buzz()
		_locked = lock
	queue_redraw()


## Whoever has the camera.
func _viewer() -> Node3D:
	return garage.ride() if garage and garage.ride() else hero


func _wheel_rest() -> Vector2:
	var spot := ControlSettings.place(&"WHEEL")
	return Vector2(190 + spot[0], size.y - 175 + spot[1])


## How far a finger that moves from one place to another (seen from the middle) turns the wheel.
static func _wheel_turn(from: Vector2, to: Vector2) -> float:
	if minf(from.length(), to.length()) < WHEEL_HUB:
		return (to.x - from.x) / WHEEL_RADIUS
	return from.angle_to(to)


func _turn_wheel(angle: float) -> void:
	_wheel = clampf(angle, -WHEEL_LOCK, WHEEL_LOCK)
	_set_axis(&"move_left", -_wheel / WHEEL_LOCK)
	_set_axis(&"move_right", _wheel / WHEEL_LOCK)
	queue_redraw()


func _set_stick(value: Vector2) -> void:
	if _mode == "car":
		return
	value = value.limit_length()
	_stick = value
	value = value.normalized() * maxf(value.length() - DEAD, 0.0) / (1.0 - DEAD)
	_set_axis(&"move_left", -value.x)
	_set_axis(&"move_right", value.x)
	_set_axis(&"move_forward", -value.y)
	_set_axis(&"move_back", value.y)


func _set_axis(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _set_running(on: bool) -> void:
	_running = on
	if on:
		Input.action_press(&"sprint")
	else:
		Input.action_release(&"sprint")


func _set_aiming(on: bool) -> void:
	_aiming = on
	if on:
		Input.action_press(&"aim")
	else:
		Input.action_release(&"aim")


func _release_all() -> void:
	if _locked:
		_locked = false
		_set_stick(Vector2.ZERO)
	_stick_runs = false
	for finger: int in [_stick_finger] + _held.values():
		if finger >= 0:
			_touch_up(finger)
	_look_fingers.clear()
	if _wheel:
		_turn_wheel(0.0)
	if _running:
		_set_running(false)
	if _aiming:
		_set_aiming(false)
	queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var opacity: float = ControlSettings.value(&"opacity")
	var mode := _editing if _editing else _mode
	if mode == "car":
		if ControlSettings.value(&"steering") == ControlSettings.WHEEL:
			draw_set_transform(_wheel_rest(), _wheel)
			_picture("wheel", Vector2.ZERO, WHEEL_RADIUS + 15.0, opacity if _stick_finger >= 0 or _editing else opacity * 0.8)
			draw_set_transform(Vector2.ZERO)
	elif mode != "guest":
		_draw_stick(opacity)
	var buttons := _buttons()
	for name: StringName in buttons:
		_button(buttons[name], name, _held.has(name) or name == &"RUN" and _running or name == &"AIM" and _aiming or name == _edited and _editing != "", opacity)


func _picture(name: String, at: Vector2, radius: float, strong: float) -> void:
	draw_texture_rect(picture(name), Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, Color(1, 1, 1, strong))


func _draw_stick(opacity: float) -> void:
	var idle := _stick_finger < 0
	var center := _stick_rest() if idle else _stick_center
	_picture("stick", center, STICK_RADIUS + 6.0, opacity * (0.6 if idle else 0.95))
	_picture("knob", center + _stick * STICK_RADIUS, 40.0, opacity * (0.6 if idle and not _locked else 1.0))
	if _locked or _stick_runs:
		_picture("disc_on" if _locked else "disc", center + Vector2.UP * STICK_RADIUS * 1.9, 30.0, opacity)
		_picture("lock" if _locked and idle else "run", center + Vector2.UP * STICK_RADIUS * 1.9, 17.0, opacity)


func _button(button: Dictionary, name: StringName, on: bool, opacity: float) -> void:
	var at: Vector2 = button.at
	var radius: float = button.radius
	if button.has("wide"):
		_weapon_slot(at, Vector2(button.wide, radius), on, opacity)
		return
	_picture("disc_on" if on else ("disc_fire" if name in [&"FIRE", &"FIRE 2"] else "disc"), at, radius * (0.95 if on else 1.0), opacity)
	var icon: String = ICONS.get(name, "use")
	var word: String = WORDS.get(name, "" if ICONS.has(name) else String(name))
	_picture(icon, at + (Vector2(0, -radius * 0.14) if word else Vector2.ZERO), radius * (0.42 if word else 0.52), minf(opacity * 1.25, 1.0))
	if word:
		_say(word, at + Vector2(0, radius * 0.62), 15 if radius > 45.0 else 13, opacity)
	if name == &"BOMB" and _life:
		_say(str(_life.grenades), at + Vector2(radius * 0.62, radius * 0.75), 18, opacity)


func _say(text: String, at: Vector2, letters: int, opacity: float, color := Color.WHITE) -> void:
	var font := get_theme_default_font()
	at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x / 2.0
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, 5, Color(0, 0, 0, 0.7 * opacity))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(color, minf(opacity * 1.25, 1.0)))


## What he holds and how much is left; a tap takes the next one.
func _weapon_slot(at: Vector2, half: Vector2, on: bool, opacity: float) -> void:
	draw_rect(Rect2(at - half, half * 2.0), Color(0.04, 0.055, 0.08, 0.55 * opacity))
	draw_rect(Rect2(at - half, half * 2.0), Color(1, 0.6, 0.12, opacity) if on else Color(1, 1, 1, 0.6 * opacity), false, 2.0)
	_picture("gun", at + Vector2(-half.x + 34.0, 0.0), 21.0, opacity)
	var data := _arms.weapon() if _arms else {}
	if data.is_empty() or _life == null:
		_say("NO WEAPON" if not _editing else "WEAPON", at + Vector2(24, 7), 18, opacity)
		return
	_say(data.title.to_upper(), at + Vector2(24, -6), 15, opacity)
	var left: int = _life.loaded[data.id]
	_say("%d / %d" % [left, _life.ammo[data.id]] if _arms.reload_left <= 0.0 else "RELOADING", at + Vector2(24, 20), 22, opacity, Color.WHITE if left > data.magazine / 4 else Color(1.0, 0.5, 0.35))


# ---------------------------------------------------------------- moving the buttons

## Lets the player put the buttons where he wants them. ControlsMenu shows what goes with it.
func edit(mode: String) -> void:
	_release_all()
	_editing = mode
	_edited = &""
	process_mode = PROCESS_MODE_ALWAYS if mode else PROCESS_MODE_INHERIT
	if mode.is_empty():
		ControlSettings.save()
	queue_redraw()


## Makes the button touched last larger or smaller.
func resize_edited(by: float) -> void:
	if _edited and _edited not in [&"STICK", &"WHEEL"]:
		var spot := ControlSettings.place(_edited)
		ControlSettings.move(_edited, Vector2(spot[0], spot[1]), spot[2] + by)
		queue_redraw()


func _edit_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		var pos: Vector2 = make_input_local(event).position
		var buttons := _buttons()
		if _editing != "car":
			buttons[&"STICK"] = {at = _stick_rest(), radius = STICK_RADIUS}
		elif ControlSettings.value(&"steering") == ControlSettings.WHEEL:
			buttons[&"WHEEL"] = {at = _wheel_rest(), radius = WHEEL_RADIUS}
		_wheel_from = Vector2.INF
		for name: StringName in buttons:
			if _is_on(buttons[name], pos, 1.0):
				_edited = name
				_wheel_from = pos
	elif event is InputEventScreenDrag and _edited and _wheel_from.is_finite():
		var pos: Vector2 = make_input_local(event).position
		var spot := ControlSettings.place(_edited)
		ControlSettings.move(_edited, Vector2(spot[0], spot[1]) + pos - _wheel_from, spot[2])
		_wheel_from = pos
	queue_redraw()
