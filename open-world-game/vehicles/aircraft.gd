class_name Aircraft
extends RigidBody3D
## What the helicopter and the aeroplanes have in common: getting in and out, the camera, standing still,
## being flown by a friend. The front is +Z.

## Something to tell the player.
signal message(text: String)

const LAYER := 2  # like cars: solid for everybody, ignored by the hero's camera
const GRAVITY := 9.8
## Outside of this (x, z) it is brought back into the world.
const EDGE := Rect2(-455.0, -967.0, 3982.0, 3982.0)

var driver: Hero
## Flown by a friend on his own device, moved by follow().
var puppet := false
## Metres per second along its nose.
var speed := 0.0
## 0 to 1, how fast the rotor or the turbines turn.
var rotor := 0.0
## Metres below the wheels.
var height := 0.0
var broken := false
## 0 by day, 1 at night.
var night := 0.0
## The part one gets in at, for gap().
var hull := AABB(Vector3.ONE * -1.0, Vector3.ONE * 2.0)
## Where one can stand after getting out.
var exits: Array[Vector3] = [Vector3(3.0, 0, 0), Vector3(-3.0, 0, 0)]
var rest_pitch := -0.22

var _last_velocity := Vector3.ZERO
var _placed := 0
var _idle := 0.0
var _follow_speed := Vector3.ZERO
var _pivot := Node3D.new()
var _arm := SpringArm3D.new()
var _camera := Camera3D.new()
var _yaw := 0.0
var _pitch := -0.22
var _zoom := 1.0
var _look_time := 10.0
var _shake := 0.0


func _add_box(box: AABB) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size
	shape.position = box.get_center()
	add_child(shape)


func _add_camera() -> void:
	_pivot.top_level = true
	_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arm.shape = SphereShape3D.new()
	_arm.shape.radius = 0.3
	_arm.add_excluded_object(get_rid())
	_camera.near = 0.1
	_camera.fov = 65.0
	_arm.add_child(_camera)
	_pivot.add_child(_arm)
	add_child(_pivot)


# ---------------------------------------------------------------- getting in and out

func enter(hero: Hero) -> void:
	driver = hero
	hero.sit_in(self)
	_wake()
	_yaw = global_rotation.y + PI
	_pitch = rest_pitch
	_look_time = 10.0
	_place_camera(1.0)
	_camera.make_current()


func can_leave() -> bool:
	return (is_landed() and linear_velocity.length() < 2.0) or broken and linear_velocity.length() < 2.0


func is_landed() -> bool:
	return height < 0.35


func leave() -> void:
	var hero := driver
	driver = null
	hero.stand_up(_free_spot(), _yaw)


func _free_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 3
	var turn := Basis(Vector3.UP, _heading())
	for offset: Vector3 in exits:
		var spot := global_position + turn * offset
		var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, spot + Vector3.DOWN * 7.0, 3, [get_rid()])
		var ground := space.intersect_ray(ray)
		if ground:
			query.transform = Transform3D(Basis.IDENTITY, ground.position + Vector3.UP * 0.95)
			if space.intersect_shape(query, 1).is_empty():
				return ground.position + Vector3.UP * 0.05
	return global_position + Vector3.UP * 5.0


## Metres from a place to its outline.
func gap(where: Vector3) -> float:
	var local := global_transform.affine_inverse() * where
	if local.y < -3.0 or local.y > 6.0:
		return INF
	var box := hull.grow(0.1)
	return Vector2(maxf(maxf(box.position.x - local.x, local.x - box.end.x), 0.0), maxf(maxf(box.position.z - local.z, local.z - box.end.z), 0.0)).length()


## Standing still at a place, without anybody in it.
func place(there: Transform3D) -> void:
	global_transform = there
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, there)
	_stop()
	_wake()
	reset_physics_interpolation()


func _stop() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_placed = 0


func _wake() -> void:
	freeze_mode = FREEZE_MODE_STATIC
	freeze = false
	sleeping = false
	_idle = 0.0


# ---------------------------------------------------------------- flown by a friend

func follow(there: Transform3D, turning: float, delta: float) -> void:
	if not puppet:
		puppet = true
		freeze_mode = FREEZE_MODE_KINEMATIC
		freeze = true
	var jumped := global_position.distance_to(there.origin) > 15.0
	_follow_speed = Vector3.ZERO if jumped else (there.origin - global_position) / delta
	speed = _follow_speed.dot(there.basis.z)
	global_transform = there
	rotor = clampf(turning, 0.0, 1.0)
	if jumped:
		reset_physics_interpolation()


## He has got out, or has left the game.
func release() -> void:
	if puppet:
		puppet = false
		_wake()
		linear_velocity = _follow_speed.limit_length(40.0)
		_last_velocity = linear_velocity
		_placed = 0


func _heading() -> float:
	return atan2(global_basis.z.x, global_basis.z.z)


func _measure_height() -> void:
	var from := global_position + global_basis.y * 0.6
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 300.0, 3, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	height = maxf(from.y - 0.6 - hit.position.y, 0.0) if hit else 300.0


func _place_camera(_delta: float) -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if driver == null or Session.reading:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * driver.mouse_sensitivity)
	elif event.is_action_pressed(&"zoom_in"):
		zoom(0.88)
	elif event.is_action_pressed(&"zoom_out"):
		zoom(1.0 / 0.88)


## Turns the camera by the given angles in radians (x: right, y: down).
func look(angles: Vector2) -> void:
	if angles != Vector2.ZERO:
		_look_time = 0.0
	_yaw -= angles.x
	_pitch = clampf(_pitch - angles.y, -1.35, 0.5)


## Multiplies the camera distance.
func zoom(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 0.7, 2.0)


## Direction of the view around y; 0 looks along -Z.
func view_yaw() -> float:
	return _yaw
