class_name Helicopter
extends RigidBody3D
## The helicopter of the military base, a real rigid body: the rotor pushes along its own axis, so it
## must lean to travel, has inertia, drag, lift that needs a turning rotor and more of it near the
## ground. A flight computer, as real ones have, holds attitude and height, so that it can be flown
## with one thumb: let go of everything and it slows down and hovers. The front is +Z.

## Something to tell the player.
signal message(text: String)

const LAYER := 2  # like cars: solid for everybody, ignored by the hero's camera
const GRAVITY := 9.8
const WEIGHT := 5200.0
const SPIN_UP := 4.0  # seconds
const SPIN_DOWN := 9.0
const FLIES_FROM := 0.85  # of the full speed of the rotor
const CLIMB := 9.0  # m/s
const SINK := 7.0
const LEAN_FORWARD := 0.44  # radians
const LEAN_BACK := 0.28
const LEAN_SIDE := 0.58
const TURN := 1.3  # radians per second
const DRAG := Vector3(0.009, 0.002, 0.0009)  # across, up, along; times speed squared
const CEILING := 320.0
## Outside of this (x, z) the wind pushes it back into the world.
const EDGE := Rect2(-455.0, -967.0, 3982.0, 1934.0)
const HARD := 7.0  # m/s lost at once that break it
const REPAIR := 6.0  # seconds
const VISIBLE_DISTANCE := 480.0
const SHOWN_SPIN := 19.0  # radians per second; faster ones look as if they stood still
const BODY := AABB(Vector3(-1.15, 0.45, -3.4), Vector3(2.3, 2.7, 10.0))

const ROCKETS := 14
const RELOAD := 9.0

var driver: Hero
var rockets := ROCKETS
var reload_left := 0.0
## Flown by a friend on his own device, moved by follow().
var puppet := false
## Metres per second along its nose.
var speed := 0.0
## 0 to 1, how fast the rotor turns.
var rotor := 0.0
## Metres below the wheels.
var height := 0.0
var broken := false
## 0 by day, 1 at night.
var night := 0.0

var _home := Transform3D.IDENTITY
var _model: Node3D
var _blades: Node3D
var _tail: Node3D
var _disc: MeshInstance3D
var _disc_paint := StandardMaterial3D.new()
var _angle := 0.0
var _stick := Vector2.ZERO  # smoothed: x to the right, y forward
var _lever := 0.0  # up and down
var _pedal := 0.0
var _last_velocity := Vector3.ZERO
var _placed := 0
var _repair := 0.0
var _fallen := 0.0
var _idle := 0.0
var _follow_speed := Vector3.ZERO
var _light := SpotLight3D.new()
var _sound: AudioStreamPlayer3D
var _hit: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _pivot := Node3D.new()
var _arm := SpringArm3D.new()
var _camera := Camera3D.new()
var _yaw := 0.0
var _pitch := -0.22
var _zoom := 1.0
var _look_time := 10.0
var _shake := 0.0
var _rocket_cool := 0.0


func _ready() -> void:
	add_to_group(&"helicopters")
	add_to_group(&"night_lights")
	collision_layer = 1 << (LAYER - 1)
	collision_mask = 3
	mass = WEIGHT
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 1.5, 0.2)
	inertia = Vector3(34000.0, 38000.0, 12000.0)
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.3
	continuous_cd = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.8
	_add_box(BODY)
	_add_box(AABB(Vector3(-0.35, 1.6, -9.6), Vector3(0.7, 1.0, 6.2)))  # tail
	_add_box(AABB(Vector3(-0.2, 1.6, -10.4), Vector3(0.4, 2.8, 1.4)))  # fin
	_add_box(AABB(Vector3(-2.9, 1.1, -0.7), Vector3(5.8, 0.7, 1.3)))  # stub wings
	for wheel: Vector3 in [Vector3(1.12, 0.3, 1.9), Vector3(-1.12, 0.3, 1.9), Vector3(0.0, 0.3, -7.56)]:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.shape.radius = 0.3
		shape.position = wheel
		add_child(shape)
	_add_model()
	_add_camera()
	var shadow := BlobShadow.new()
	shadow.size = Vector2(4.5, 13.0)
	add_child(shadow)
	_sound = Sounds.add(self, "rotor", Vector3(0.0, 3.0, 0.0), 320.0, Sounds.SILENT)
	_sound.unit_size = 14.0
	_hit = Sounds.add(self, "bump", Vector3(0.0, 1.5, 0.0), 160.0)
	_wind = Sounds.add(self, "wind", Vector3(0.0, 1.5, 4.0), 40.0, Sounds.SILENT)
	_home = Transform3D(Basis(Vector3.UP, -PI / 2.0), MilitaryBase.helipad())
	place(_home)


func _add_box(box: AABB) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size
	shape.position = box.get_center()
	add_child(shape)


func _add_model() -> void:
	_model = (load("res://vehicles/helicopter/aw249.glb") as PackedScene).instantiate()
	add_child(_model)
	_blades = _model.find_child("rotor", true, false)
	_tail = _model.find_child("tail_rotor", true, false)
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = VISIBLE_DISTANCE
	# The blur of the turning blades.
	var fade := Gradient.new()
	fade.set_color(0, Color(0.05, 0.05, 0.06, 0.1))
	fade.set_color(1, Color(0.05, 0.05, 0.06, 0.0))
	fade.add_point(0.93, Color(0.05, 0.05, 0.06, 0.3))
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(1.0, 0.5)
	_disc_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_disc_paint.albedo_texture = picture
	_disc = MeshInstance3D.new()
	_disc.mesh = PlaneMesh.new()
	_disc.mesh.size = Vector2(13.6, 13.6)
	_disc.material_override = _disc_paint
	_disc.position = Vector3(0.0, 3.95, 0.0)
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc.visible = false
	add_child(_disc)
	_light.position = Vector3(0.0, 0.5, 6.0)
	_light.rotation = Vector3(-0.55, PI, 0.0)
	_light.spot_range = 90.0
	_light.spot_angle = 26.0
	_light.spot_attenuation = 0.7
	_light.spot_angle_attenuation = 1.8
	_light.light_color = Color(0.92, 0.95, 1.0)
	_light.light_energy = 160.0
	_light.visible = false
	add_child(_light)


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
	_pitch = -0.22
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
	_light.visible = false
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
	for offset: Vector3 in [Vector3(2.2, 0, 4.0), Vector3(-2.2, 0, 4.0), Vector3(3.6, 0, 0), Vector3(-3.6, 0, 0), Vector3(2.0, 0, -4), Vector3(-2.0, 0, -4), Vector3(0, 0, 8.5)]:
		var spot := global_position + turn * offset
		var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, spot + Vector3.DOWN * 5.0, 3, [get_rid()])
		var ground := space.intersect_ray(ray)
		if ground:
			query.transform = Transform3D(Basis.IDENTITY, ground.position + Vector3.UP * 0.95)
			if space.intersect_shape(query, 1).is_empty():
				return ground.position + Vector3.UP * 0.05
	return global_position + Vector3.UP * 5.0


## Metres from a place to its outline.
func gap(where: Vector3) -> float:
	var local := global_transform.affine_inverse() * where
	if absf(local.y) > 3.0:
		return INF
	var box := BODY.grow(0.1)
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


# ---------------------------------------------------------------- flying

func _heading() -> float:
	return atan2(global_basis.z.x, global_basis.z.z)


func _physics_process(delta: float) -> void:
	if puppet:
		return
	_rocket_cool = maxf(_rocket_cool - delta, 0.0)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			rockets = ROCKETS
	rotor = move_toward(rotor, 1.0 if driver and not broken else 0.0, delta / (SPIN_UP if driver and not broken else (SPIN_DOWN if height < 1.0 else 3.5 * SPIN_DOWN)))
	if freeze:
		return
	_measure_height()
	_idle = _idle + delta if driver == null and rotor == 0.0 and linear_velocity.length() < 0.1 else 0.0
	if _idle > 1.5 and not broken:
		freeze = true  # costs nothing while it is parked
	speed = linear_velocity.dot(global_basis.z)
	_feel_hit(delta)
	_recover(delta)
	if driver:
		driver.global_position = global_position


func ammo_text() -> String:
	return "ROCKETS  loading" if rockets == 0 else "ROCKETS  %d" % rockets


## One rocket, left and right in turn, to what is in the middle of the screen.
func fire() -> void:
	if rockets == 0 or _rocket_cool > 0.0 or broken:
		return
	rockets -= 1
	_rocket_cool = 0.3
	if rockets == 0:
		reload_left = RELOAD
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	var from := global_transform * Vector3(2.4 if rockets % 2 else -2.4, 1.1, 1.6)
	var target := Car.sight(self, _camera, 400.0)
	combat.launch("rocket", from, (target - from).normalized() * 110.0, self, 220.0, 7.0, 0.0)
	combat.play("explosion", from, -5.0, 2.0)


func _measure_height() -> void:
	var from := global_position + global_basis.y * 0.6
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 300.0, 3, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	height = maxf(from.y - 0.6 - hit.position.y, 0.0) if hit else 300.0


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if puppet or freeze:
		return
	var delta := state.step
	var wants := Vector2.ZERO
	var lift := 0.0
	var turn := 0.0
	if driver and not Session.reading and not broken:
		wants = Vector2(Input.get_axis(&"move_left", &"move_right"), Input.get_axis(&"move_back", &"move_forward")).limit_length()
		lift = Input.get_axis(&"sprint", &"jump")
		turn = Input.get_axis(&"fly_right", &"fly_left")
	_stick = _stick.lerp(wants, 1.0 - exp(-5.0 * delta))
	_lever = move_toward(_lever, lift, delta * 2.6)
	_pedal = move_toward(_pedal, turn, delta * 6.0)

	var basis_ := state.transform.basis
	var up := basis_.y
	var velocity := state.linear_velocity
	var local := basis_.inverse() * velocity
	# Air: it slips easily along its nose, hardly sideways.
	var air := Vector3(local.x * (0.05 + DRAG.x * absf(local.x)), local.y * (0.03 + DRAG.y * absf(local.y)), local.z * (0.015 + DRAG.z * absf(local.z)))
	state.linear_velocity -= basis_ * air * delta
	_hold_in_world(state, delta)

	var power := smoothstep(0.25, FLIES_FROM, rotor)
	var on_ground := height < 0.3
	if on_ground and _lever <= 0.05:  # the wheels carry it, the brakes are on
		state.linear_velocity.x *= exp(-2.5 * delta)
		state.linear_velocity.z *= exp(-2.5 * delta)
		return
	if power <= 0.0:
		return

	# ---- height: the lever asks for a speed, the computer finds the pitch of the blades.
	var climb := _lever * (CLIMB if _lever > 0.0 else SINK)
	climb = minf(climb, (CEILING - state.transform.origin.y) * 0.25)
	if climb < 0.0:  # the cushion of air above the ground, and a careful pilot
		climb = maxf(climb, -0.9 - height * 0.42)
	if driver == null or broken:
		climb = -4.0
	var push := clampf(GRAVITY + (climb - velocity.y) * 1.9, 0.15 * GRAVITY, 2.1 * GRAVITY) / maxf(up.y, 0.55)
	push = minf(push, 2.1 * GRAVITY) * power * power
	push *= 1.0 + 0.12 * smoothstep(7.0, 0.0, height)  # ground effect
	if broken:
		push *= 0.35
	state.linear_velocity += up * push * delta

	# ---- attitude: lean where the stick points; without it, against the motion until it hovers.
	var flat := basis_.z
	flat.y = 0.0
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.BACK
	var right := flat.cross(Vector3.UP)
	var ahead := velocity.dot(flat)
	var across := velocity.dot(right)
	var nose := _stick.y * (LEAN_FORWARD if _stick.y > 0.0 else LEAN_BACK)
	var bank := _stick.x * LEAN_SIDE
	var idle := 1.0 - smoothstep(0.0, 0.35, _stick.length())
	nose += clampf(-ahead * 0.035, -LEAN_BACK, LEAN_BACK) * idle
	bank += clampf(-across * 0.045, -0.3, 0.3) * (1.0 - smoothstep(0.0, 0.3, absf(_stick.x)))
	var low := smoothstep(0.2, 2.5, height)  # not into the ground
	nose = clampf(nose, -LEAN_BACK * low, LEAN_FORWARD * maxf(low, 0.15))
	bank *= low

	# ---- heading: pedals when slow, in a bend at speed the nose follows by itself.
	var fast := smoothstep(6.0, 16.0, ahead)
	var yaw_rate := _pedal * TURN * lerpf(1.0, 0.6, fast)
	yaw_rate -= fast * GRAVITY * tan(bank) / maxf(ahead, 6.0) * 2.6
	yaw_rate = clampf(yaw_rate, -1.4, 1.4)

	var wanted := Basis(Vector3.UP, atan2(flat.x, flat.z)) * Basis(Vector3.RIGHT, nose) * Basis(Vector3.BACK, bank)
	var error := basis_.orthonormalized().get_rotation_quaternion().inverse() * wanted.get_rotation_quaternion()
	if error.w < 0.0:
		error = -error
	var spin := basis_ * (Vector3(error.x, 0.0, error.z) * 2.0 * 2.6).limit_length(1.3) + Vector3.UP * yaw_rate
	var change := (spin - state.angular_velocity) * 4.5
	# Never quite still in the air.
	var time := Time.get_ticks_msec() * 0.001
	change += basis_ * Vector3(sin(time * 1.7), 0.4 * sin(time * 1.1 + 2.0), sin(time * 1.3 + 1.0)) * 0.05 * low
	var authority := power * (0.15 if broken else 1.0)
	state.angular_velocity += change.limit_length(4.0) * authority * delta


## The world ends somewhere: a growing wind keeps it inside.
func _hold_in_world(state: PhysicsDirectBodyState3D, delta: float) -> void:
	for axis: int in [0, 2]:
		var at := state.transform.origin[axis]
		var low := EDGE.position.x if axis == 0 else EDGE.position.y
		var high := EDGE.end.x if axis == 0 else EDGE.end.y
		if axis == 2 and state.transform.origin.x < Terrain.HALF:  # the valley is narrower
			low = -455.0
			high = 455.0
		var out := maxf(low - at, at - high)
		if out > 0.0:
			var outward := 1.0 if at > high else -1.0
			state.linear_velocity[axis] -= outward * out * 0.9 * delta
			if state.linear_velocity[axis] * outward > 0.0:
				state.linear_velocity[axis] *= exp(-0.12 * out * delta)


func _feel_hit(delta: float) -> void:
	var change := (linear_velocity - _last_velocity).length()
	_last_velocity = linear_velocity
	_placed += 1
	_repair -= delta
	if _placed > 40 and change > 2.2:
		_hit.stream = Sounds.stream("bump" if change < 4.5 else "crash_%d" % randi_range(1, 2))
		_hit.volume_db = lerpf(-4.0, 8.0, clampf(change / 14.0, 0.0, 1.0))
		_hit.play()
		_shake = clampf(change / 12.0, _shake, 1.0)
		if change > HARD and not broken:
			broken = true
			_repair = REPAIR
			if driver:
				message.emit("The helicopter is damaged. It is being repaired...")
	if broken and _repair < 0.0 and linear_velocity.length() < 1.5:
		broken = false
		if driver:
			message.emit("The helicopter is ready again.")


## Puts it back on its wheels, and lifts it out if it got below the ground.
func _recover(delta: float) -> void:
	var lies := global_basis.y.y < 0.75 and linear_velocity.length() < 1.5 and height < 4.0
	_fallen = _fallen + delta if lies else 0.0
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	var ground := terrain.height_at(global_position.x, global_position.z) if terrain else -INF
	if _fallen > 2.0 or global_position.y < ground - 2.5:
		_fallen = 0.0
		place(Transform3D(Basis(Vector3.UP, _heading()), Vector3(global_position.x, maxf(global_position.y, ground) + 0.8, global_position.z)))


# ---------------------------------------------------------------- what one sees and hears

func _process(delta: float) -> void:
	if rotor > 0.0:
		_angle = fposmod(_angle + SHOWN_SPIN * rotor * delta, TAU)
		_blades.rotation.y = _angle
		_tail.rotation.x = _angle * 2.0
	var blur := smoothstep(0.35, 0.95, rotor)
	_disc.visible = blur > 0.0
	_disc_paint.albedo_color.a = blur
	_sound.pitch_scale = 0.35 + 0.65 * rotor + 0.05 * absf(_lever)
	Sounds.fade(_sound, smoothstep(0.02, 0.7, rotor), 2.0 if driver == null else -3.0, delta)
	if driver == null:
		if _wind.playing:
			Sounds.fade(_wind, 0.0, -6.0, delta)
		return
	Sounds.fade(_wind, clampf((linear_velocity.length() - 10.0) / 35.0, 0.0, 1.0), -6.0, delta)
	_light.visible = night > 0.3 and rotor > 0.3
	look(Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down") * 2.4 * delta)
	_look_time += delta
	_place_camera(delta)


func _place_camera(delta: float) -> void:
	var here := get_global_transform_interpolated()
	if _look_time > 1.8 and rotor > 0.8 and height > 1.0:
		_yaw = lerp_angle(_yaw, atan2(here.basis.z.x, here.basis.z.z) + PI, 1.0 - exp(-2.4 * delta))
		_pitch = lerpf(_pitch, -0.22, 1.0 - exp(-1.2 * delta))
	_pivot.global_position = here.origin + Vector3.UP * 3.0
	_shake = move_toward(_shake, 0.0, delta * 1.6)
	var shaken := _shake * _shake * 0.06
	_pivot.rotation = Vector3(_pitch + randf_range(-shaken, shaken), _yaw + randf_range(-shaken, shaken), 0.0)
	var fast := clampf(linear_velocity.length() / 45.0, 0.0, 1.0)
	_camera.fov = lerpf(_camera.fov, lerpf(65.0, 76.0, fast), 1.0 - exp(-2.0 * delta))
	_arm.spring_length = (15.0 + 3.0 * fast) * _zoom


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
