class_name TouchControls
extends Control
## On-screen controls, shown only on touchscreens.
## Left side: floating joystick. Right side: drag to look, pinch to zoom. Buttons: jump and run.
## In a car: a steering wheel that is turned with the thumb, GAS and BRAKE (then reverse), DRIFT
## (handbrake), HORN and OUT. With a weapon: FIRE (dragging the finger on it also looks around), AIM, RELOAD, BOMB. In the helicopter: joystick leans it, UP, DOWN, TURN and OUT.
## It presses the same input actions as the keyboard and gamepad, so the hero needs no touch code
## apart from look() and zoom().

const STICK_RADIUS := 95.0
const WHEEL_RADIUS := 132.0
const WHEEL_LOCK := 1.9  # radians from straight ahead to full lock
const WHEEL_HUB := 40.0  # closer to the middle the angle of a finger means nothing
const BUTTON_RADIUS := 58.0
const LOOK_SPEED := 0.0052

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
## What the buttons were last drawn for: "walk", "near" (a car or helicopter), "car" or "fly".
var _mode := "walk"
var _arms: HeroArms
var _offers: Offers
## A ride that can shoot, a weapon in his hands, what can be done here (see Offers).
var _extra := [false, false, ""]
var _aiming := false


func _ready() -> void:
	visible = DisplayServer.is_touchscreen_available()
	set_process_input(visible)
	if hero == null:
		hero = get_tree().get_first_node_in_group(&"player")


func _process(delta: float) -> void:
	if Session.reading != _was_reading:
		_was_reading = Session.reading
		_release_all()
	var mode := "walk"
	if garage == null:
		garage = get_tree().get_first_node_in_group(&"garage")
	if garage:
		mode = "car" if garage.driven else ("fly" if garage.flown else ("near" if garage.car_in_reach() or garage.aircraft_in_reach() else "walk"))
	if _arms == null and hero:
		_arms = hero.arms
		_offers = get_tree().get_first_node_in_group(&"offers")
	var ride := garage.ride() if garage else null
	var extra := [ride != null and ride.has_method(&"fire"), _arms != null and _arms.current >= 0, _offers.text if _offers else ""]
	if extra != _extra:
		_extra = extra
		if _aiming and not extra[1]:
			_set_aiming(false)
		queue_redraw()
	if mode != _mode:
		if mode in ["car", "fly"] or _mode in ["car", "fly"]:
			_release_all()
		_mode = mode
		queue_redraw()
	if _wheel and _stick_finger < 0:  # the wheels straighten it
		_turn_wheel(move_toward(_wheel, 0.0, (2.5 + absf(_wheel) * 7.0) * delta))


## Buttons on the screen now: name -> {at, radius}
func _buttons() -> Dictionary:
	if _mode == "car":
		return _with_fire(Vector2(330, 370), {
			&"GAS": {at = size - Vector2(125, 150), radius = 78.0},
			&"BRAKE": {at = size - Vector2(295, 105), radius = 64.0},
			&"HORN": {at = size - Vector2(90, 305), radius = 44.0},
			&"OUT": {at = size - Vector2(205, 300), radius = 44.0},
			&"DRIFT": {at = size - Vector2(345, 245), radius = 50.0},
		})
	if _mode == "fly":
		var plane := garage.flown is Airplane
		return _with_fire(Vector2(400, 275), {
			&"PWR+" if plane else &"UP": {at = size - Vector2(125, 265), radius = 70.0},
			&"PWR-" if plane else &"DOWN": {at = size - Vector2(125, 100), radius = 70.0},
			&"TURN L": {at = size - Vector2(390, 130), radius = 58.0},
			&"TURN R": {at = size - Vector2(258, 130), radius = 58.0},
			&"OUT": {at = size - Vector2(255, 270), radius = 44.0},
		})
	var buttons := {
		&"JUMP": {at = _jump_position(), radius = BUTTON_RADIUS},
		&"RUN": {at = _run_position(), radius = BUTTON_RADIUS},
	}
	buttons[&"GUN"] = {at = size - Vector2(345, 310), radius = 42.0}
	if _extra[1]:
		buttons[&"FIRE"] = {at = size - Vector2(110, 262), radius = 68.0}
		buttons[&"AIM"] = {at = size - Vector2(262, 222), radius = 48.0}
		buttons[&"RELOAD"] = {at = size - Vector2(235, 335), radius = 42.0}
		buttons[&"BOMB"] = {at = size - Vector2(110, 385), radius = 42.0}
	if _extra[2]:
		buttons[StringName(_extra[2])] = {at = size - Vector2(510, 110), radius = 50.0}
	if _mode == "near":
		buttons[&"FLY" if garage.aircraft_in_reach() else &"DRIVE"] = {at = size - (Vector2(400, 150) if _extra[1] else Vector2(215, 245)), radius = 60.0 if _extra[1] else 66.0}
	return buttons


## The tank, the rocket truck and the helicopter can shoot.
func _with_fire(at: Vector2, buttons: Dictionary) -> Dictionary:
	if _extra[0]:
		buttons[&"FIRE"] = {at = size - at, radius = 58.0}
	return buttons


func _notification(what: int) -> void:
	# Lifted fingers go unnoticed while the app is in the background or the game is paused.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_PAUSED:
		_release_all()


func _jump_position() -> Vector2:
	return size - Vector2(120, 120)


func _run_position() -> Vector2:
	return size - Vector2(265, 95)


func _stick_rest() -> Vector2:
	return Vector2(170, size.y - 165)


func _input(event: InputEvent) -> void:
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
	for name: StringName in buttons:
		if pos.distance_to(buttons[name].at) < buttons[name].radius * 1.18:
			_press(name, finger)
			if name == &"FIRE":
				_look_fingers[finger] = pos
			return
	if pos.x < size.x * 0.42 and _stick_finger < 0:
		_stick_finger = finger
		_stick_center = pos
		_wheel_from = pos
		_set_stick(Vector2.ZERO)
	else:
		_look_fingers[finger] = pos


func _press(name: StringName, finger: int) -> void:
	if _extra[2] and name == StringName(_extra[2]):
		_offers.use()
		return
	match name:
		&"RUN":
			_set_running(not _running)
		&"DRIVE", &"FLY", &"OUT":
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
	return {&"FIRE": &"fire", &"JUMP": &"jump", &"GAS": &"move_forward", &"BRAKE": &"move_back", &"HORN": &"horn", &"DRIFT": &"jump",
			&"UP": &"jump", &"DOWN": &"sprint", &"PWR+": &"jump", &"PWR-": &"sprint", &"TURN L": &"fly_left", &"TURN R": &"fly_right"}[name]


func _touch_up(finger: int) -> void:
	_look_fingers.erase(finger)
	for name: StringName in _held.keys():
		if _held[name] == finger:
			_held.erase(name)
			Input.action_release(_action(name))
	if finger == _stick_finger:
		_stick_finger = -1
		_set_stick(Vector2.ZERO)


func _drag(finger: int, pos: Vector2) -> void:
	if finger == _stick_finger and _mode == "car":
		_turn_wheel(_wheel + _wheel_turn(_wheel_from - _wheel_rest(), pos - _wheel_rest()))
		_wheel_from = pos
	elif finger == _stick_finger:
		var offset := pos - _stick_center
		if offset.length() > STICK_RADIUS:  # the joystick follows a finger that slides away
			_stick_center = pos - offset.limit_length(STICK_RADIUS)
		_set_stick((pos - _stick_center) / STICK_RADIUS)
		queue_redraw()
	elif _look_fingers.has(finger):
		var before: Vector2 = _look_fingers[finger]
		if _look_fingers.size() == 1:
			_viewer().look((pos - before) * LOOK_SPEED)
		else:
			for other: int in _look_fingers:
				if other != finger:
					var apart: float = before.distance_to(_look_fingers[other])
					_viewer().zoom(apart / maxf(pos.distance_to(_look_fingers[other]), 1.0))
					break
		_look_fingers[finger] = pos


## Whoever has the camera.
func _viewer() -> Node3D:
	return garage.ride() if garage and garage.ride() else hero


func _wheel_rest() -> Vector2:
	return Vector2(190, size.y - 175)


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
	_stick = value.limit_length()
	_set_axis(&"move_left", -_stick.x)
	_set_axis(&"move_right", _stick.x)
	_set_axis(&"move_forward", -_stick.y)
	_set_axis(&"move_back", _stick.y)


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


func _draw() -> void:
	if _mode == "car":
		_draw_wheel()
	else:
		_draw_stick()
	var buttons := _buttons()
	for name: StringName in buttons:
		_button(buttons[name].at, buttons[name].radius, name, _held.has(name) or name == &"RUN" and _running or name == &"AIM" and _aiming)


func _draw_wheel() -> void:
	var center := _wheel_rest()
	var strong := 0.75 if _stick_finger >= 0 else 0.5
	draw_arc(center, WHEEL_RADIUS, 0, TAU, 72, Color(0.04, 0.05, 0.06, strong * 0.8), 30.0, true)
	draw_arc(center, WHEEL_RADIUS + 13.0, 0, TAU, 72, Color(1, 1, 1, strong * 0.7), 3.0, true)
	draw_arc(center, WHEEL_RADIUS - 13.0, 0, TAU, 72, Color(1, 1, 1, strong * 0.5), 2.0, true)
	for angle: float in [0.0, PI, PI / 2.0]:  # spokes
		var out := Vector2.from_angle(_wheel + angle)
		draw_line(center + out * 30.0, center + out * (WHEEL_RADIUS - 14.0), Color(0.04, 0.05, 0.06, strong * 0.85), 24.0, true)
		draw_line(center + out * 38.0, center + out * (WHEEL_RADIUS - 18.0), Color(1, 1, 1, strong * 0.3), 3.0, true)
	draw_circle(center, 38.0, Color(0.04, 0.05, 0.06, strong))
	draw_arc(center, 38.0, 0, TAU, 40, Color(1, 1, 1, strong * 0.6), 2.5, true)
	draw_arc(center, WHEEL_RADIUS, _wheel - PI / 2.0 - 0.09, _wheel - PI / 2.0 + 0.09, 8, Color(1.0, 0.25, 0.2, 0.95), 26.0, true)


func _draw_stick() -> void:
	var idle := _stick_finger < 0
	var center := _stick_rest() if idle else _stick_center
	draw_circle(center, STICK_RADIUS, Color(1, 1, 1, 0.08 if idle else 0.14))
	draw_arc(center, STICK_RADIUS, 0, TAU, 64, Color(1, 1, 1, 0.35), 3.0, true)
	draw_circle(center + _stick * STICK_RADIUS, 40.0, Color(1, 1, 1, 0.35 if idle else 0.6))


func _button(center: Vector2, radius: float, text: String, on: bool) -> void:
	draw_circle(center, radius, Color(1, 1, 1, 0.4 if on else 0.12))
	draw_arc(center, radius, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)
	var font := get_theme_default_font()
	var letters := 22 if radius > 43.0 else 18
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	draw_string(font, center + Vector2(-width / 2.0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(1, 1, 1, 0.9))
