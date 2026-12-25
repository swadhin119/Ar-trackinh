class_name TouchControls
extends Control
## On-screen controls, shown only on touchscreens.
## Left side: floating joystick. Right side: drag to look, pinch to zoom. Buttons: jump and run.
## In a car: joystick steers, GAS and BRAKE (then reverse), DRIFT (handbrake), HORN and OUT.
## It presses the same input actions as the keyboard and gamepad, so the hero needs no touch code
## apart from look() and zoom().

const STICK_RADIUS := 95.0
const BUTTON_RADIUS := 58.0
const LOOK_SPEED := 0.0052

@export var hero: Hero
@export var garage: Garage

var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick := Vector2.ZERO
var _look_fingers := {}  # finger -> position
## Buttons held down: name -> finger
var _held := {}
var _running := false
var _was_reading := false
## What the buttons were last drawn for: "walk", "near" (a car) or "car".
var _mode := "walk"


func _ready() -> void:
	visible = DisplayServer.is_touchscreen_available()
	set_process_input(visible)
	if hero == null:
		hero = get_tree().get_first_node_in_group(&"player")


func _process(_delta: float) -> void:
	if Session.reading != _was_reading:
		_was_reading = Session.reading
		_release_all()
	var mode := "walk"
	if garage == null:
		garage = get_tree().get_first_node_in_group(&"garage")
	if garage:
		mode = "car" if garage.driven else ("near" if garage.car_in_reach() else "walk")
	if mode != _mode:
		if (mode == "car") != (_mode == "car"):
			_release_all()
		_mode = mode
		queue_redraw()


## Buttons on the screen now: name -> {at, radius}
func _buttons() -> Dictionary:
	if _mode == "car":
		return {
			&"GAS": {at = size - Vector2(125, 150), radius = 78.0},
			&"BRAKE": {at = size - Vector2(295, 105), radius = 64.0},
			&"HORN": {at = size - Vector2(90, 305), radius = 44.0},
			&"OUT": {at = size - Vector2(205, 300), radius = 44.0},
			&"DRIFT": {at = size - Vector2(345, 245), radius = 50.0},
		}
	var buttons := {
		&"JUMP": {at = _jump_position(), radius = BUTTON_RADIUS},
		&"RUN": {at = _run_position(), radius = BUTTON_RADIUS},
	}
	if _mode == "near":
		buttons[&"DRIVE"] = {at = size - Vector2(215, 245), radius = 66.0}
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
			return
	if pos.x < size.x * 0.42 and _stick_finger < 0:
		_stick_finger = finger
		_stick_center = pos
		_set_stick(Vector2.ZERO)
	else:
		_look_fingers[finger] = pos


func _press(name: StringName, finger: int) -> void:
	match name:
		&"RUN":
			_set_running(not _running)
		&"DRIVE", &"OUT":
			garage.use()
		_:
			_held[name] = finger
			Input.action_press(_action(name))
			if name == &"HORN":  # the car waits for an event
				var event := InputEventAction.new()
				event.action = &"horn"
				event.pressed = true
				Input.parse_input_event(event)


func _action(name: StringName) -> StringName:
	return {&"JUMP": &"jump", &"GAS": &"move_forward", &"BRAKE": &"move_back", &"HORN": &"horn", &"DRIFT": &"jump"}[name]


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
	if finger == _stick_finger:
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
	return garage.driven if garage and garage.driven else hero


func _set_stick(value: Vector2) -> void:
	_stick = value.limit_length()
	_set_axis(&"move_left", -_stick.x)
	_set_axis(&"move_right", _stick.x)
	if _mode != "car":  # there the pedals do this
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


func _release_all() -> void:
	for finger: int in [_stick_finger] + _held.values():
		if finger >= 0:
			_touch_up(finger)
	_look_fingers.clear()
	if _running:
		_set_running(false)
	queue_redraw()


func _draw() -> void:
	var idle := _stick_finger < 0
	var center := _stick_rest() if idle else _stick_center
	draw_circle(center, STICK_RADIUS, Color(1, 1, 1, 0.08 if idle else 0.14))
	draw_arc(center, STICK_RADIUS, 0, TAU, 64, Color(1, 1, 1, 0.35), 3.0, true)
	draw_circle(center + _stick * STICK_RADIUS, 40.0, Color(1, 1, 1, 0.35 if idle else 0.6))
	var buttons := _buttons()
	for name: StringName in buttons:
		_button(buttons[name].at, buttons[name].radius, name, _held.has(name) or name == &"RUN" and _running)


func _button(center: Vector2, radius: float, text: String, on: bool) -> void:
	draw_circle(center, radius, Color(1, 1, 1, 0.4 if on else 0.12))
	draw_arc(center, radius, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string(font, center + Vector2(-width / 2.0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.9))
