class_name Hero
extends CharacterBody3D
## Third-person player character: movement, camera and animation.

## Ground speeds in m/s.
@export var walk_speed := 1.5
@export var jog_speed := 3.4
@export var sprint_speed := 5.0
@export var acceleration := 9.0
@export var air_acceleration := 2.5
## How quickly the body turns towards the movement direction.
@export var turn_speed := 9.0
@export var jump_height := 0.75

@export_group("Camera")
@export var mouse_sensitivity := 0.0025
@export var stick_sensitivity := 2.6
@export var min_zoom := 0.7
@export var max_zoom := 5.0

## The speed (m/s) and stride (metres per animation cycle) of each captured gait.
## Printed by tools/build_hero.py into gaits.json; they keep the feet from sliding.
const GAITS := {
	&"walk": {speed = 1.318, stride = 1.482},
	&"jog": {speed = 3.254, stride = 2.468},
	&"sprint": {speed = 4.37, stride = 2.95},
}

## A friend's character: shown by pose(), without input, camera and collisions.
var puppet := false

@onready var model: Node3D = $Model
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D

var _anim := AnimationTree.new()
var _state := &"ground"
var _land_time := 0.0
var _yaw := 0.0
var _pitch := -0.12
var _zoom := 2.8
var _lean := 0.0
var _blink_wait := 2.0
var _faces: Array[MeshInstance3D] = []
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group(&"people")
	if puppet:
		_become_puppet()
	else:
		add_to_group(&"player")
	spring_arm.add_excluded_object(get_rid())
	spring_arm.spring_length = _zoom
	# The model looks along +Z; start it, and the camera, along the scene's forward (-Z).
	_yaw = rotation.y
	model.rotation.y = _yaw + PI
	rotation.y = 0.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.find_blend_shape_by_name(&"blink_L") >= 0:
			_faces.append(mesh)
	_build_animation_tree()
	if not puppet and DisplayServer.get_name() != "headless" and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if Session.reading:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * mouse_sensitivity)
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and not DisplayServer.is_touchscreen_available() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"zoom_in"):
		zoom(0.88)
	elif event.is_action_pressed(&"zoom_out"):
		zoom(1.0 / 0.88)


## Turns the camera by the given angles in radians (x: right, y: down).
func look(angles: Vector2) -> void:
	_yaw -= angles.x
	_pitch = clampf(_pitch - angles.y, -1.2, 0.9)


## Multiplies the camera distance.
func zoom(factor: float) -> void:
	_zoom = clampf(_zoom * factor, min_zoom, max_zoom)


## Direction of the view around y; 0 looks along -Z.
func view_yaw() -> float:
	return _yaw


## Disappears into a car or the helicopter, which takes over camera and controls and carries the hero along.
func sit_in(_vehicle: Node3D) -> void:
	_set_present(false)


## Comes back next to the car.
func stand_up(where: Vector3, yaw: float) -> void:
	global_position = where
	velocity = Vector3.ZERO
	_yaw = yaw
	_pitch = -0.12
	model.rotation.y = yaw + PI
	_set_present(true)
	reset_physics_interpolation()
	($CameraPivot/SpringArm3D/Camera3D as Camera3D).make_current()


# ---------------------------------------------------------------- playing with friends

func _become_puppet() -> void:
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	set_process_unhandled_input(false)
	($CameraPivot/SpringArm3D/Camera3D as Camera3D).current = false
	camera_pivot.process_mode = PROCESS_MODE_DISABLED


## Shows a puppet the way his player sent it.
func pose(there: Vector3, yaw: float, speed: float, lean: float, shown: StringName, delta: float) -> void:
	velocity = (there - global_position) / delta
	global_position = there
	model.visible = visible
	model.rotation = Vector3(0.0, yaw, lean)
	if visible:
		_show_gait(speed, delta)
		_travel(shown)


## What pose() of the others needs.
func shown_speed() -> float:
	var real := get_real_velocity()
	return Vector2(real.x, real.z).length() if model.visible else 0.0


## Metres per two steps at the present speed.
func stride() -> float:
	return _stride_at(shown_speed())


func state() -> StringName:
	return _state


## Gives the clothes a tint, to tell friends apart.
func dress(color: Color) -> void:
	for outfit: MeshInstance3D in model.find_children("Outfit*", "MeshInstance3D", true, false):
		for i in outfit.mesh.get_surface_count():
			var cloth: StandardMaterial3D = outfit.mesh.surface_get_material(i).duplicate()
			cloth.albedo_color = Color.WHITE.lerp(color, 0.8) * 1.9  # the cloth is dark
			outfit.set_surface_override_material(i, cloth)


func _set_present(on: bool) -> void:
	model.visible = on
	$BlobShadow.process_mode = PROCESS_MODE_INHERIT if on else PROCESS_MODE_DISABLED
	$BlobShadow.transparency = 0.0 if on else 1.0
	$CollisionShape3D.disabled = not on
	_anim.active = on
	set_process(on)
	set_physics_process(on)
	set_process_unhandled_input(on)


func _process(delta: float) -> void:
	if puppet:
		_blink(delta)
		return
	look(Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down") * stick_sensitivity * delta)
	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, _zoom, 1.0 - exp(-10.0 * delta))
	_blink(delta)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO if Session.reading else Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _yaw)
	var top_speed := jog_speed
	if Input.is_action_pressed(&"walk"):
		top_speed = walk_speed
	elif Input.is_action_pressed(&"sprint"):
		top_speed = sprint_speed

	var on_floor := is_on_floor()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	flat = flat.move_toward(direction * top_speed, (acceleration if on_floor else air_acceleration) * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if not on_floor:
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed(&"jump") and not Session.reading:
		velocity.y = sqrt(2.0 * _gravity * jump_height)
	var fall_speed := -velocity.y
	move_and_slide()

	_turn(direction, delta)
	_animate(delta, fall_speed)


## Faces the movement direction and leans into the turn.
func _turn(direction: Vector3, delta: float) -> void:
	var turned := 0.0
	if direction.length_squared() > 0.01:
		var before := model.rotation.y
		model.rotation.y = lerp_angle(before, atan2(direction.x, direction.z), 1.0 - exp(-turn_speed * delta))
		turned = angle_difference(before, model.rotation.y) / delta
	var speed := Vector2(velocity.x, velocity.z).length()
	_lean = lerpf(_lean, clampf(-turned * speed * 0.012, -0.16, 0.16), 1.0 - exp(-7.0 * delta))
	model.rotation.z = _lean


func _animate(delta: float, fall_speed: float) -> void:
	# get_real_velocity() so that running into a wall does not animate as running.
	var real := get_real_velocity()
	var speed := Vector2(real.x, real.z).length()
	_show_gait(speed, delta)

	_land_time = maxf(_land_time - delta, 0.0)
	if is_on_floor():
		if _state == &"jump" or _state == &"fall":
			# Only a landing on the spot plays the crouch; when moving, the run just carries on.
			_land_time = 0.4 if fall_speed > 2.5 and speed < 1.0 else 0.0
			_travel(&"land" if _land_time > 0.0 else &"ground")
		elif _state == &"land" and (_land_time == 0.0 or speed > 1.0):
			_travel(&"ground")
	elif velocity.y > 0.5:
		_travel(&"jump")
	elif velocity.y < -2.0:  # not on small steps
		_travel(&"fall")


func _show_gait(speed: float, delta: float) -> void:
	_anim.set(&"parameters/gait/blend_position", speed)
	_anim.set(&"parameters/rate/scale", maxf(speed, 0.6) / _stride_at(speed))
	var moving: float = _anim.get(&"parameters/moving/blend_amount")
	_anim.set(&"parameters/moving/blend_amount",
			move_toward(moving, smoothstep(0.1, 1.1, speed), 6.0 * delta))


func _travel(state: StringName) -> void:
	if state != _state:
		_state = state
		_anim.set(&"parameters/state/transition_request", state)


func _stride_at(speed: float) -> float:
	var walk: Dictionary = GAITS[&"walk"]
	var jog: Dictionary = GAITS[&"jog"]
	var sprint: Dictionary = GAITS[&"sprint"]
	if speed < jog.speed:
		return remap(clampf(speed, walk.speed, jog.speed), walk.speed, jog.speed, walk.stride, jog.stride)
	return remap(minf(speed, sprint.speed), jog.speed, sprint.speed, jog.stride, sprint.stride)


## gait (walk/jog/sprint by speed) -> rate -> blended with idle -> state (ground/jump/fall/land).
## All gait clips are one second long and start on the same foot, so they blend in step.
func _build_animation_tree() -> void:
	var tree := AnimationNodeBlendTree.new()
	var clip := func(anim: StringName) -> AnimationNodeAnimation:
		var node := AnimationNodeAnimation.new()
		node.animation = anim
		return node

	var gait := AnimationNodeBlendSpace1D.new()
	gait.max_space = 10.0
	gait.min_space = 0.0
	gait.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_INDEPENDENT
	for anim: StringName in GAITS:
		gait.add_blend_point(clip.call(anim), GAITS[anim].speed, -1, anim)
	var moving := AnimationNodeBlend2.new()
	moving.sync = true
	var state := AnimationNodeTransition.new()
	state.xfade_time = 0.16
	# Not add_input(): that leaves the node without an initial state, and nothing would play.
	state.input_count = 4
	for i in 4:
		state.set_input_name(i, ["ground", "jump", "fall", "land"][i])
	state.set_input_reset(0, false)

	tree.add_node(&"gait", gait)
	tree.add_node(&"rate", AnimationNodeTimeScale.new())
	# Only the calm middle of the recording, forth and back: at its ends he shifts his weight so far
	# that he seems to tip over.
	var idle: AnimationNodeAnimation = clip.call(&"idle")
	idle.use_custom_timeline = true
	idle.stretch_time_scale = false
	idle.start_offset = 2.7
	idle.timeline_length = 1.5
	idle.loop_mode = Animation.LOOP_PINGPONG
	tree.add_node(&"idle", idle)
	tree.add_node(&"moving", moving)
	tree.add_node(&"state", state)
	tree.connect_node(&"rate", 0, &"gait")
	tree.connect_node(&"moving", 0, &"idle")
	tree.connect_node(&"moving", 1, &"rate")
	tree.connect_node(&"state", 0, &"moving")
	var index := 1
	for anim: StringName in [&"jump", &"fall", &"land"]:
		var clip_name := StringName(anim + "_clip")
		tree.add_node(clip_name, clip.call(anim))
		tree.connect_node(&"state", index, clip_name)
		index += 1
	tree.connect_node(&"output", 0, &"state")

	_anim.name = "AnimationTree"
	_anim.tree_root = tree
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	model.add_child(_anim)
	_anim.anim_player = _anim.get_path_to(model.get_node(^"AnimationPlayer"))
	_anim.active = true


func _blink(delta: float) -> void:
	_blink_wait -= delta
	if _blink_wait < -0.18:
		_blink_wait = randf_range(1.8, 5.5)
	set_expression(&"blink_L", clampf(sin(-_blink_wait / 0.18 * PI), 0.0, 1.0) if _blink_wait < 0.0 else 0.0)
	set_expression(&"blink_R", clampf(sin(-_blink_wait / 0.18 * PI), 0.0, 1.0) if _blink_wait < 0.0 else 0.0)


## Expressions: blink_L, blink_R, smile, mouth_open, brows_up, brows_down. Amount is 0 to 1.
func set_expression(expression: StringName, amount: float) -> void:
	for mesh in _faces:
		var index := mesh.find_blend_shape_by_name(expression)
		if index >= 0:
			mesh.set_blend_shape_value(index, amount)
