class_name Car
extends VehicleBody3D
## A drivable car made from a CarModel. The front is +Z. Handling follows from size and weight,
## so every model drives sensibly without settings.

signal honked

const LAYER := 2  # solid for everybody, ignored by the hero's camera
const TOP_SPEED := 36.0
const REVERSE_SPEED := 9.0
const ACCELERATION := 6.5
const MAX_CORNERING := 8.0  # sideways m/s2
const SAG := 0.06  # how far the springs give under the weight
const REST := 0.16
const VISIBLE_DISTANCE := 260.0
## Fastest turning of a wheel that is shown, in radians per second. Really they turn up to five times
## as fast, but on a screen that looks like standing still or going backwards.
const SHOWN_SPIN := 11.0
const SHOWN_STEER := 0.5  # at speed the real angle is too small to see

static var _shadow_material: StandardMaterial3D

var model: CarModel
var driver: Hero
## True while the traffic moves this car along the road; the car itself does nothing then.
var autopilot := false
## A friend's car, moved by follow() as he drives it on his own device.
var puppet := false
## What it was made from, so that friends can make the same: file, front turned, size, colour of the traffic or -1.
var source := ""
var flipped := false
var size_factor := 1.0
var tint := -1
## Metres per second, negative when reversing.
var speed := 0.0
## 0 by day, 1 at night.
var night := 0.0

var _wheels: Array[VehicleWheel3D] = []
var _steer := 0.0
var _yaw := 0.0
var _pitch := -0.2
var _zoom := 1.0
var _look_time := 10.0
var _upside_down := 0.0
var _idle := 0.0
# Made when somebody gets in: most cars never need a camera.
var _pivot: Node3D
var _arm: SpringArm3D
var _camera: Camera3D
var _body: MeshInstance3D
var _roll := 0.0
var _shown_steer := 0.0
var _rims: Array[Node3D] = []  # what one sees of the wheels
var _headlight := SpotLight3D.new()
var _glow := {}  # &"front" / &"rear" -> material
var _lamps := {&"front": [], &"rear": []}  # the meshes
var _engine := AudioStreamPlayer3D.new()
var _horn := AudioStreamPlayer3D.new()


static func create(from: CarModel) -> Car:
	var car := Car.new()
	car.model = from
	car._build()
	return car


func _build() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	freeze_mode = FREEZE_MODE_STATIC
	add_to_group(&"cars")
	add_to_group(&"night_lights")
	collision_layer = 1 << (LAYER - 1)
	collision_mask = 3
	mass = clampf(model.size.x * model.size.y * model.size.z * 120.0, 700.0, 9000.0)
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, model.wheel_radii[0] * 0.4, _axle_middle())
	angular_damp = 0.4
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.35

	var shape := CollisionShape3D.new()
	shape.shape = ConvexPolygonShape3D.new()
	shape.shape.points = model.hull
	add_child(shape)
	_body = _add_mesh(self, model.body)

	for i in model.wheel_positions.size():
		var wheel := VehicleWheel3D.new()
		wheel.position = model.wheel_positions[i] + Vector3.UP * (REST - SAG - 0.04)
		wheel.wheel_radius = model.wheel_radii[i]
		wheel.wheel_rest_length = REST
		wheel.suspension_travel = 0.25
		wheel.suspension_stiffness = 9.8 / (SAG * model.wheel_positions.size())
		wheel.suspension_max_force = mass * 40.0
		wheel.damping_compression = 0.45 * 2.0 * sqrt(wheel.suspension_stiffness)
		wheel.damping_relaxation = 0.6 * 2.0 * sqrt(wheel.suspension_stiffness)
		wheel.wheel_friction_slip = 2.6
		wheel.wheel_roll_influence = 0.03
		wheel.use_as_traction = true
		wheel.use_as_steering = model.wheel_steers[i] == 1
		add_child(wheel)
		_wheels.append(wheel)
		var rim := Node3D.new()
		rim.position = model.wheel_positions[i]
		if model.wheel_meshes[i]:
			_add_mesh(rim, model.wheel_meshes[i])
		add_child(rim)
		_rims.append(rim)

	var shadow := BlobShadow.new()
	shadow.size = Vector2(model.size.x * 1.35, model.size.z * 1.2)
	shadow.visible = false
	add_child(shadow)
	_add_lights()
	_engine.stream = CarSounds.engine()
	_horn.stream = CarSounds.horn()
	for sound: AudioStreamPlayer3D in [_engine, _horn]:
		sound.position = Vector3(0.0, 0.7, model.size.z * 0.3)
		sound.unit_size = 6.0
		sound.max_distance = 90.0
		add_child(sound)


func _axle_middle() -> float:
	return (model.wheel_positions[0].z + model.wheel_positions[-1].z) / 2.0


func _add_mesh(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.visibility_range_end = VISIBLE_DISTANCE
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	# The shadow comes from the far side of the car only. Models often have two-sided materials,
	# and those would otherwise throw a pattern of shadows onto themselves.
	if _shadow_material == null:
		_shadow_material = StandardMaterial3D.new()
		_shadow_material.cull_mode = BaseMaterial3D.CULL_FRONT
	var shadow := MeshInstance3D.new()
	shadow.mesh = mesh
	shadow.material_override = _shadow_material
	shadow.visibility_range_end = 60.0
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	parent.add_child(shadow)
	return instance


func _add_lights() -> void:
	var spot := Gradient.new()
	spot.set_color(0, Color.WHITE)
	spot.set_color(1, Color(0, 0, 0))
	spot.add_point(0.25, Color(0.55, 0.55, 0.55))
	var texture := GradientTexture2D.new()
	texture.gradient = spot
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	for side: StringName in [&"front", &"rear"]:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.disable_fog = true
		material.albedo_texture = texture
		material.albedo_color = Color.BLACK
		_glow[side] = material
		for x: float in [-1.0, 1.0]:
			var lamp := MeshInstance3D.new()
			lamp.mesh = QuadMesh.new()
			lamp.mesh.size = Vector2.ONE * (0.6 if side == &"front" else 0.4)
			lamp.material_override = material
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.visibility_range_end = VISIBLE_DISTANCE
			lamp.position = (model.headlight if side == &"front" else model.taillight) * Vector3(x, 1.0, 1.0)
			lamp.position.z += 0.08 if side == &"front" else -0.08
			add_child(lamp)
			lamp.visible = false
			_lamps[side].append(lamp)
	# One lamp in the middle lights the road for both. It hangs higher than the real ones:
	# from bumper height the light would only graze the road and hardly show.
	_headlight.position = Vector3(0.0, 2.0, model.headlight.z + 0.1)
	_headlight.rotation = Vector3(-0.15, PI, 0.0)
	_headlight.spot_range = 45.0
	_headlight.spot_angle = 34.0
	_headlight.spot_attenuation = 0.8
	_headlight.light_color = Color(1.0, 0.93, 0.8)
	_headlight.light_energy = 200.0
	_headlight.spot_angle_attenuation = 1.5
	_headlight.visible = false
	add_child(_headlight)


func _shine(side: StringName, color: Color) -> void:
	_glow[side].albedo_color = color
	for lamp: MeshInstance3D in _lamps[side]:
		lamp.visible = color.r > 0.01


func _add_camera() -> void:
	_camera = Camera3D.new()
	_pivot = Node3D.new()
	_arm = SpringArm3D.new()
	_pivot.top_level = true
	_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arm.shape = SphereShape3D.new()
	_arm.shape.radius = 0.25
	_arm.add_excluded_object(get_rid())
	_camera.fov = 62.0
	_camera.near = 0.08
	_arm.add_child(_camera)
	_pivot.add_child(_arm)
	add_child(_pivot)


# ---------------------------------------------------------------- getting in and out

func enter(hero: Hero) -> void:
	driver = hero
	release(speed)
	if _camera == null:
		_add_camera()
	hero.sit_in(self)
	_wake()
	_yaw = global_rotation.y + PI
	_look_time = 10.0
	_place_camera(1.0)
	_camera.make_current()
	_engine.play()


## Gives the main colour of the body another one.
func paint(color: Color) -> void:
	var most := 0
	var chosen := -1
	for surface in model.body.get_surface_count():
		var material := model.body.surface_get_material(surface) as StandardMaterial3D
		var amount := model.body.surface_get_array_index_len(surface)
		if material and material.albedo_color.v > 0.4 and amount > most:
			most = amount
			chosen = surface
	if chosen >= 0:
		var material: StandardMaterial3D = model.body.surface_get_material(chosen).duplicate()
		material.albedo_color = color
		_body.set_surface_override_material(chosen, material)


# ---------------------------------------------------------------- in the traffic

## Hands the car over to the traffic, which calls follow() every physics frame.
func start_autopilot() -> void:
	autopilot = true
	freeze_mode = FREEZE_MODE_KINEMATIC
	freeze = true
	_engine.volume_db = -16.0
	_engine.play()


## Lets a friend's car look and sound used or parked.
func set_manned(on: bool) -> void:
	if not on:
		_shine(&"front", Color.BLACK)
		_shine(&"rear", Color.BLACK)
	if _engine.playing != on:
		_engine.playing = on


## Metres per second in the world, whoever moves the car.
func motion() -> Vector3:
	return global_basis.z * speed if autopilot else linear_velocity


func shown_steer() -> float:
	return _shown_steer


func follow(there: Transform3D, new_speed: float, steer: float, delta: float) -> void:
	_shine(&"front", Color(1.0, 0.92, 0.75) * night)
	_shine(&"rear", Color(1.0, 0.06, 0.03) * maxf(night * 0.6, 1.0 if new_speed < speed - 1.5 * delta or new_speed < 0.2 else 0.0))
	speed = new_speed
	global_transform = there
	_engine.pitch_scale = 0.6 + absf(speed) * 0.045
	_turn_wheels(steer, delta, false)


## Shows the wheels rolling, steering and following the bumps.
func _turn_wheels(steer: float, delta: float, sprung: bool) -> void:
	var spin := speed / model.wheel_radii[0]
	_roll += SHOWN_SPIN * tanh(spin / SHOWN_SPIN) * delta
	_shown_steer = move_toward(_shown_steer, steer, delta * 3.0)
	for i in _rims.size():
		var turn := Basis(Vector3.UP, _shown_steer if model.wheel_steers[i] == 1 else 0.0)
		var at := model.wheel_positions[i]
		if sprung:
			at.y = clampf(_wheels[i].position.y, at.y - 0.12, at.y + 0.12)
		_rims[i].transform = Transform3D(turn * Basis(Vector3.RIGHT, _roll), at)


## Back to real physics, moving on at the given speed: after a crash, or when somebody gets in.
func release(with_speed: float) -> void:
	if not autopilot:
		return
	autopilot = false
	freeze_mode = FREEZE_MODE_STATIC
	_engine.stop()
	_wake()
	linear_velocity = global_basis.z * with_speed


func honk() -> void:
	_horn.play()
	honked.emit()


## Parked cars are frozen: they cost nothing and cannot creep away.
func _wake() -> void:
	freeze = false
	sleeping = false
	_idle = 0.0


## Puts the driver on a free spot next to the car.
func leave() -> void:
	var hero := driver
	driver = null
	_engine.stop()
	_headlight.visible = false
	hero.stand_up(_free_spot(), _yaw)


func _free_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.32
	body.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 3
	var side := model.size.x / 2.0 + 0.6
	var end := model.size.z / 2.0 + 0.7
	for offset: Vector3 in [Vector3(side, 0, 0.3), Vector3(-side, 0, 0.3), Vector3(side, 0, -end), Vector3(0, 0, -end), Vector3(0, 0, end)]:
		var place := global_position + global_basis.orthonormalized() * offset
		var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 1.5, place + Vector3.DOWN * 3.0, 3, [get_rid()])
		var ground := space.intersect_ray(ray)
		if ground:
			query.transform = Transform3D(Basis.IDENTITY, ground.position + Vector3.UP * 0.95)
			if space.intersect_shape(query, 1).is_empty():
				return ground.position + Vector3.UP * 0.05
	return global_position + Vector3.UP * (model.size.y + 0.3)


# ---------------------------------------------------------------- driving

func _physics_process(delta: float) -> void:
	if autopilot:
		return
	_idle = _idle + delta if driver == null and linear_velocity.length() < 0.15 else 0.0
	if _idle > 1.5:
		freeze = true
	speed = linear_velocity.dot(global_basis.z)
	var gas := 0.0
	var turn := 0.0
	var handbrake := driver == null
	if driver and not Session.reading:
		gas = Input.get_axis(&"move_back", &"move_forward")
		turn = Input.get_axis(&"move_right", &"move_left")
		handbrake = Input.is_action_pressed(&"jump")

	var force := 0.0
	var stopping := 0.0
	if handbrake:
		stopping = 9.0
	elif gas > 0.05 and speed < -0.6 or gas < -0.05 and speed > 0.6:
		stopping = 10.0 * absf(gas)
	elif gas > 0.05:
		# Strong at first, then limited by power, and nothing left at top speed.
		force = gas * minf(ACCELERATION, 75.0 / maxf(speed, 1.0)) * clampf((TOP_SPEED - speed) / 6.0, 0.0, 1.0)
	elif gas < -0.05:
		force = gas * 4.0 * clampf((REVERSE_SPEED + speed) / 3.0, 0.0, 1.0)
	else:
		stopping = 0.8 if absf(speed) > 0.5 else 4.0
	engine_force = force * mass / _wheels.size()
	brake = stopping * mass / _wheels.size() * delta
	apply_central_force(-linear_velocity * linear_velocity.length() * mass * 0.0011)

	# Full lock when parking; at speed only as much as the tyres can take, whatever the wheelbase.
	var wheelbase := model.wheel_positions[0].z - model.wheel_positions[-1].z
	var lock := minf(0.62, atan(wheelbase * MAX_CORNERING / maxf(speed * speed, 1.0)))
	_steer = move_toward(_steer, turn * lock, delta * lerpf(2.2, 0.5, clampf(absf(speed) / 25.0, 0.0, 1.0)))
	steering = _steer
	if not freeze:
		_turn_wheels(signf(turn) * maxf(absf(_steer), absf(turn) * SHOWN_STEER * lerpf(1.0, 0.6, clampf(absf(speed) / 25.0, 0.0, 1.0))) if turn else _steer, delta, true)
	# Small and tall models would tip over in fast turns; push them back.
	var tilt := global_basis.y.cross(Vector3.UP)
	if tilt.length() > 0.35 and global_basis.y.y > 0.2:
		apply_torque(tilt * mass * 14.0)
	_recover(delta)
	if driver:
		driver.global_position = global_position

	var braking := driver != null and (stopping > 5.0)
	var lamps := (0.15 if driver == null else 1.0) * night
	_shine(&"front", Color(1.0, 0.92, 0.75) * (lamps if driver else 0.0))
	_shine(&"rear", Color(1.0, 0.06, 0.03) * maxf(lamps * 0.6, 1.0 if braking else 0.0))
	_headlight.visible = driver != null and night > 0.3


## Turns the car back on its wheels, and lifts it out if it got below the ground.
func _recover(delta: float) -> void:
	var stuck := global_basis.y.y < 0.35 and linear_velocity.length() < 2.0
	_upside_down = _upside_down + delta if stuck and driver else 0.0
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	var ground := terrain.height_at(global_position.x, global_position.z) if terrain else -INF
	if _upside_down > 1.5 or global_position.y < ground - 2.0:
		_upside_down = 0.0
		place(Vector3(global_position.x, maxf(global_position.y, ground), global_position.z), atan2(global_basis.z.x, global_basis.z.z))


## Moves the car somewhere, standing still. `turn` is the direction of its front around y.
func place(where: Vector3, turn: float) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), where + Vector3.UP * 0.35)
	global_transform = there
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, there)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_wake()
	reset_physics_interpolation()


# ---------------------------------------------------------------- camera and sound

func _process(delta: float) -> void:
	if driver == null:
		return
	look(Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down") * 2.4 * delta)
	_look_time += delta
	_place_camera(delta)
	# Pretend to have five gears: the pitch climbs and drops again.
	var way := absf(speed) / TOP_SPEED * 5.0
	var turns := 0.35 + 0.65 * (way - floorf(minf(way, 4.0))) if way > 1.0 else 0.25 + 0.75 * way
	var effort := absf(engine_force) / mass * _wheels.size() / ACCELERATION
	_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.6 + 1.1 * turns, 1.0 - exp(-7.0 * delta))
	_engine.volume_db = lerpf(_engine.volume_db, lerpf(-15.0, -7.0, clampf(effort + turns * 0.4, 0.0, 1.0)), 1.0 - exp(-6.0 * delta))


func _place_camera(delta: float) -> void:
	var here := get_global_transform_interpolated()
	# Swing back behind the car a moment after the last look around.
	if _look_time > 1.6 and absf(speed) > 1.0:
		var behind := atan2(here.basis.z.x, here.basis.z.z) + (PI if speed > -3.0 else 0.0)
		_yaw = lerp_angle(_yaw, behind, 1.0 - exp(-minf(absf(speed), 8.0) * 0.45 * delta))
		_pitch = lerpf(_pitch, -0.2, 1.0 - exp(-1.5 * delta))
	_pivot.global_position = here.origin + Vector3.UP * (model.size.y * 0.85 + 0.25)
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	_arm.spring_length = (model.size.z * 0.95 + 2.0 + absf(speed) * 0.035) * _zoom


func _unhandled_input(event: InputEvent) -> void:
	if driver == null or Session.reading:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * driver.mouse_sensitivity)
	elif event.is_action_pressed(&"zoom_in"):
		zoom(0.88)
	elif event.is_action_pressed(&"zoom_out"):
		zoom(1.0 / 0.88)
	elif event.is_action_pressed(&"horn"):
		honk()


## Turns the camera by the given angles in radians (x: right, y: down).
func look(angles: Vector2) -> void:
	if angles != Vector2.ZERO:
		_look_time = 0.0
	_yaw -= angles.x
	_pitch = clampf(_pitch - angles.y, -1.2, 0.35)


## Multiplies the camera distance.
func zoom(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 0.6, 2.2)


## Direction of the view around y; 0 looks along -Z.
func view_yaw() -> float:
	return _yaw
