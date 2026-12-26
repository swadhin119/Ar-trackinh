class_name Car
extends VehicleBody3D
## A drivable car made from a CarModel. The front is +Z. Handling follows from size and weight,
## so every model drives sensibly without settings: low cars are quick, tall ones lean and are slow.
## Tyres have only so much grip, less on grass. Asked for more they slide: the front pushes wide
## when a bend is too fast, the handbrake lets the rear break away.

signal honked
## Something to tell the driver.
signal message(text: String)

const LAYER := 2  # solid for everybody, ignored by the hero's camera
const REVERSE_SPEED := 9.0
const GRIP := 0.98  # of the tyres on a road; times gravity that is the most they hold
const GRIP_OFF_ROAD := 0.62
## Sideways the tyres hold more than real ones, so that full lock turns the car at any speed.
const CORNERING := 1.42
const BRAKING := 9.0
## Off the road the ground eats up speed: low cars reach about 45 km/h there, tall ones 65, army vehicles 90.
const ROUGH := Vector2(0.021, 0.0095)
const ROUGH_ARMY := 0.0042
const WADES := 0.45  # metres of water that a car still drives through
const DROWNS := 0.85
const SAG := 0.085  # how far the springs give under the weight
const REST := 0.16
const DENTS_AT := 3.2  # m/s that a crash takes away; less only scratches the paint
const CRASHED := 0.18  # of its health always remains after crashes
const VISIBLE_DISTANCE := 260.0
const DETAILED := 30.0  # farther away a simple version is shown, if there is one
## Fastest turning of a wheel that is shown, in radians per second. Really they turn up to five times
## as fast, but on a screen that looks like standing still or going backwards.
const SHOWN_SPIN := 11.0
const SHOWN_STEER := 0.5  # at speed the real angle is too small to see

static var _shadow_material: StandardMaterial3D
static var _burnt: StandardMaterial3D

var model: CarModel
var driver: Hero
## The player, if he sits in this car while a friend drives it.
var passenger: Hero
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
## What it can still take from shots and explosions, see hurt().
var health := 200.0
var most_health := 200.0
## Burnt out: nobody can use it any more.
var is_wrecked := false
## Water got into the engine. It runs again only after garage.bring().
var is_drowned := false
## How deep the wheels are in water, in metres.
var in_water := 0.0
## Somebody else drives (police): he sets the pedals and the wheel, see steer_by().
var ai := false
## Better than from the factory, see Tuning.
var extra_power := 1.0
var extra_grip := 1.0
var armour := 1.0
## 0: sheet metal, 1: no crash leaves a trace (tanks).
var sturdy := 0.0
## Dents, open doors, smoke; null as long as nothing happened to it. See harm().
var damage: CarDamage
## The player has been in it: its door opens without force.
var unlocked := false

var _wheels: Array[VehicleWheel3D] = []
var _steer := 0.0
var _yaw := 0.0
var _pitch := -0.2
var _zoom := 1.0
var _look_time := 10.0
var _upside_down := 0.0
var _ai_pedal := 0.0
var _ai_turn := 0.0
var _ai_brake := false
var _rough := 0.0095
var _idle := 0.0
var _nap := 0
var _is_near := true  # so close that one sees its wheels turn
# Made when somebody gets in: most cars never need a camera.
var _pivot: Node3D
var _arm: SpringArm3D
var _camera: Camera3D
var _body: MeshInstance3D
var _noises := {}
var _far: MeshInstance3D
var _roll := 0.0
var _shown_steer := 0.0
var _rims: Array[Node3D] = []  # what one sees of the wheels
var _headlight := SpotLight3D.new()
var _glow := {}  # &"front" / &"rear" -> material
var _lamps := {&"front": [], &"rear": []}  # the meshes
## Engine and gearbox.
var drive := Drivetrain.new()
## 0 to 1: how much the tyres slide, for the sound.
var sliding := 0.0
## Metres the camera is higher than over other cars, and how far down it looks by itself.
var camera_lift := 0.0
var rest_pitch := -0.2
var paved := true

var _grip := GRIP
var _gas := 0.0  # the pedals take a moment
var _brake := 0.0
var _look_at_ground := 0
var _last_velocity := Vector3.ZERO
var _last_turn := 0.0
var _before := Vector3.ZERO  # how it moved before the crash that goes on now
var _before_turn := 0.0
var _crash_left := 0  # physics steps
var _since_crash := 1.0
var _shake := 0.0
var _placed := 0  # frames since it was put somewhere
var _engine: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _hit: AudioStreamPlayer3D
# Only for whoever drives.
var _engine_high: AudioStreamPlayer3D
var _tyres: AudioStreamPlayer3D
var _rolling: AudioStreamPlayer3D
var _stones: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _starter: AudioStreamPlayer3D
var _door: AudioStreamPlayer3D
var _gear: AudioStreamPlayer3D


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
	health = clampf(mass * 0.16, 160.0, 1500.0)
	most_health = health
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, model.wheel_radii[0] * 0.9, _axle_middle() + 0.06 * (model.wheel_positions[0].z - model.wheel_positions[-1].z))
	angular_damp = 0.25
	linear_damp_mode = DAMP_MODE_REPLACE  # the air and the tyres do that, see _drive()
	linear_damp = 0.0
	var low := clampf(inverse_lerp(1.5, 1.15, model.size.y / maxf(model.size.z, 1.0) * 4.4), 0.0, 1.0)
	drive.strength = lerpf(0.85, 1.35, low) * clampf(1500.0 / mass, 0.75, 1.1)
	drive.top_speed = lerpf(31.0, 40.0, low)
	_rough = ROUGH_ARMY if source.begins_with("res://vehicles/army/") else lerpf(ROUGH.y, ROUGH.x, low)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.35

	var shape := CollisionShape3D.new()
	shape.shape = ConvexPolygonShape3D.new()
	shape.shape.points = model.hull
	add_child(shape)
	_body = _add_mesh(self, model.body)
	if model.far:
		_far = MeshInstance3D.new()
		_far.mesh = model.far
		_far.visibility_range_begin = DETAILED
		_far.visibility_range_end = VISIBLE_DISTANCE
		add_child(_far)

	for i in model.wheel_positions.size():
		var wheel := VehicleWheel3D.new()
		wheel.position = model.wheel_positions[i] + Vector3.UP * (REST - SAG - 0.04)
		wheel.wheel_radius = model.wheel_radii[i]
		wheel.wheel_rest_length = REST
		wheel.suspension_travel = 0.25
		wheel.suspension_stiffness = 9.8 / (SAG * model.wheel_positions.size())
		wheel.suspension_max_force = mass * 40.0
		wheel.damping_compression = 0.35 * 2.0 * sqrt(wheel.suspension_stiffness)
		wheel.damping_relaxation = 0.5 * 2.0 * sqrt(wheel.suspension_stiffness)
		wheel.wheel_friction_slip = GRIP
		wheel.wheel_roll_influence = 0.3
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
	var bonnet := Vector3(0.0, 0.7, model.size.z * 0.3)
	_engine = Sounds.add(self, "engine_low", bonnet, 70.0)
	_horn = Sounds.add(self, "horn", bonnet, 110.0)
	_hit = Sounds.add(self, "bump", Vector3(0.0, 0.6, 0.0), 90.0)
	_hit.max_polyphony = 2


func _axle_middle() -> float:
	return (model.wheel_positions[0].z + model.wheel_positions[-1].z) / 2.0


func _add_mesh(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.visibility_range_end = DETAILED if model.far else VISIBLE_DISTANCE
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
	shadow.visibility_range_end = DETAILED if model.far else 60.0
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
	if _glow[side].albedo_color == color:
		return
	_glow[side].albedo_color = color
	for lamp: MeshInstance3D in _lamps[side]:
		lamp.visible = color.r > 0.01


func _add_driver_sounds() -> void:
	var middle := Vector3(0.0, 0.7, 0.0)
	_engine_high = Sounds.add(self, "engine_high", _engine.position, 90.0, Sounds.SILENT)
	_tyres = Sounds.add(self, "squeal", middle, 70.0, Sounds.SILENT)
	_rolling = Sounds.add(self, "road", middle, 30.0, Sounds.SILENT)
	_stones = Sounds.add(self, "offroad", middle, 40.0, Sounds.SILENT)
	_wind = Sounds.add(self, "wind", middle, 30.0, Sounds.SILENT)
	_starter = Sounds.add(self, "starter", _engine.position, 50.0, -3.0)
	_door = Sounds.add(self, "door", Vector3(model.size.x * 0.4, 0.8, 0.0), 40.0, 2.0)
	_gear = Sounds.add(self, "gear", middle, 15.0, -8.0)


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
	unlocked = true
	release(speed)
	if _camera == null:
		_add_camera()
		_add_driver_sounds()
	hero.sit_in(self)
	_wake()
	_yaw = global_rotation.y + PI
	_pitch = rest_pitch
	_look_time = 10.0
	_place_camera(1.0)
	_camera.make_current()
	_gas = 0.0
	_brake = 0.0
	_door.play()
	if absf(speed) < 1.0:
		_starter.play()
	_engine.volume_db = -30.0
	_engine.play()


## Takes the player along in the car of a friend.
func carry(hero: Hero) -> void:
	passenger = hero
	if _camera == null:
		_add_camera()
		_add_driver_sounds()
	hero.sit_in(self)
	_yaw = global_rotation.y + PI
	_pitch = rest_pitch
	_look_time = 10.0
	_place_camera(1.0)
	_camera.make_current()
	_door.play()


## Lets him out.
func drop(hero: Hero) -> void:
	passenger = null
	_door.play()
	hero.stand_up(_free_spot(), _yaw)
	_swing_door(hero)


## The door he came out of falls shut behind him.
func _swing_door(hero: Hero) -> void:
	var at := to_local(hero.global_position)
	if damage and damage.is_ready() and not is_wrecked and absf(at.x) > model.size.x / 2.0 and at.y < 1.5:
		damage.open(CarDamage.Side.LEFT if at.x > 0.0 else CarDamage.Side.RIGHT, true, 0.75)


## Metres from a place to the outline of the car, or INF if it is far above or below.
func gap(where: Vector3) -> float:
	var local := global_transform.affine_inverse() * where
	if absf(local.y) > 2.5:
		return INF
	return Vector2(maxf(absf(local.x) - model.size.x / 2.0, 0.0), maxf(absf(local.z) - model.size.z / 2.0, 0.0)).length()


## Takes back what paint() did.
func unpaint() -> void:
	for surface in model.body.get_surface_count():
		_body.set_surface_override_material(surface, null)
	if _far:
		_far.set_surface_override_material(0, null)
	if damage:
		damage.dress()


## Gives the main colour of the body another one (transparent: leaves it). Returns its material.
func paint(color: Color) -> StandardMaterial3D:
	var painted: StandardMaterial3D
	var most := 0
	var chosen := -1
	for surface in model.body.get_surface_count():
		var material := model.body.surface_get_material(surface) as StandardMaterial3D
		var amount := model.body.surface_get_array_index_len(surface)
		if material and material.resource_name == "paint":
			amount = 1 << 30
		if material and (material.albedo_color.v > 0.4 or amount == 1 << 30) and amount > most:
			most = amount
			chosen = surface
	if chosen >= 0:
		var material: StandardMaterial3D = model.body.surface_get_material(chosen).duplicate()
		if color.a > 0.0:
			material.albedo_color = color
		painted = material
		_body.set_surface_override_material(chosen, material)
	if _far and color.a > 0.0:
		var simple: StandardMaterial3D = model.far.surface_get_material(0).duplicate()
		simple.albedo_color = color
		_far.set_surface_override_material(0, simple)
	if damage:
		damage.dress()
	return painted


# ---------------------------------------------------------------- in the traffic

## Hands the car over to the traffic, which calls follow() every physics frame.
func start_autopilot() -> void:
	autopilot = true
	freeze_mode = FREEZE_MODE_KINEMATIC
	freeze = true
	_engine.volume_db = -14.0


## Lets a friend's car look and sound used or parked.
func set_manned(on: bool) -> void:
	if not on:
		_shine(&"front", Color.BLACK)
		_shine(&"rear", Color.BLACK)
	if _engine.playing != on:
		_engine.playing = on


## The traffic is heard only from close by; a player that nobody hears would still cost time.
func set_heard(on: bool) -> void:
	_is_near = on
	if autopilot and _engine.playing != on:
		_engine.playing = on
		if on:
			_engine.seek(randf())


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
	drive.follow(speed)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, drive.rpm / 1500.0, 1.0 - exp(-6.0 * delta))
	if _is_near:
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


## Back to real physics, moving on at the given speed: after a crash (`was_hit`), or when somebody gets in.
func release(with_speed: float, was_hit := false) -> void:
	if not autopilot:
		return
	autopilot = false
	_is_near = true
	freeze_mode = FREEZE_MODE_STATIC
	_engine.stop()
	_wake()
	linear_velocity = global_basis.z * with_speed
	_last_velocity = linear_velocity
	if was_hit:
		_placed = 100  # it has long been standing on its wheels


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
	for sound: AudioStreamPlayer3D in [_engine, _engine_high, _tyres, _rolling, _stones, _wind]:
		sound.stop()
	sliding = 0.0
	_door.play()
	_headlight.visible = false
	hero.stand_up(_free_spot(), _yaw)
	_swing_door(hero)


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


# ---------------------------------------------------------------- shots and explosions

func harm() -> CarDamage:
	if damage == null:
		damage = CarDamage.of(self)
	return damage


func is_damaged() -> bool:
	return damage != null and (damage.is_broken or damage.is_apart())


## Shows the body in one piece, or not because its parts are there instead.
func show_body(on: bool) -> void:
	_body.visible = on


## The material that a surface of the body has now, painted or not.
func surface_look(surface: int) -> Material:
	return _body.get_active_material(surface)


## A noise at a place on the car, now and then needed.
func sound(name: String, at: Vector3, db := 0.0) -> void:
	if not _noises.has(name):
		_noises[name] = Sounds.add(self, name, at, 60.0)
	var player: AudioStreamPlayer3D = _noises[name]
	player.position = at
	player.volume_db = db
	player.pitch_scale = randf_range(0.92, 1.08)
	player.play()


static func burnt() -> StandardMaterial3D:
	if _burnt == null:
		_burnt = StandardMaterial3D.new()
		_burnt.albedo_color = Color(0.035, 0.032, 0.03)
		_burnt.roughness = 0.95
		_burnt.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _burnt


## A bullet hit it there.
func struck(where: Vector3, normal: Vector3) -> void:
	if not puppet:
		harm().shot(where, normal)

## Damage by `by`; `push`: the direction an explosion throws it.
func hurt(amount: float, by: Node3D = null, push := Vector3.ZERO) -> void:
	if puppet or is_wrecked or amount <= 0.0:
		return
	health -= amount / armour
	if autopilot and (push or health <= 0.0):
		release(speed)
	if push:
		_wake()
		apply_central_impulse((push + Vector3.UP * 0.8) * minf(amount * 22.0, mass * 5.0))
		apply_torque_impulse(Vector3(randfn(0.0, 1.0), randfn(0.0, 0.5), randfn(0.0, 1.0)) * minf(amount * 12.0, mass * 2.0))
	if health <= 0.0:
		is_wrecked = true
		_burn.call_deferred(by)
	elif health < most_health * CarDamage.SMOKES:
		harm().ail(by)


func _burn(by: Node3D) -> void:
	var inside := driver
	if inside:
		(get_tree().get_first_node_in_group(&"garage") as Garage).leave()
	burn_out()
	_wake()
	apply_central_impulse(Vector3.UP * mass * 3.5)
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	if combat:
		combat.explode(global_position + Vector3.UP * 0.6, 6.0, 90.0, by if is_instance_valid(by) else null)


## What is left after an explosion.
func burn_out() -> void:
	is_wrecked = true
	_engine.stop()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not part is BlobShadow and part not in _lamps.front and part not in _lamps.rear:
			part.material_override = burnt()
	_shine(&"front", Color.BLACK)
	_shine(&"rear", Color.BLACK)
	harm().blow_up()


## What is in the middle of the screen of whoever drives.
static func sight(own: CollisionObject3D, camera: Camera3D, reach: float) -> Vector3:
	var from := camera.global_position
	var to := from - camera.global_basis.z * reach
	var hit := own.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 3, [own.get_rid()]))
	return hit.position if hit else to


# ---------------------------------------------------------------- driving

func _physics_process(delta: float) -> void:
	if autopilot:
		return
	if freeze and driver == null:  # parked: only the lamps change, with the time of day
		_nap = (_nap + 1) % 30
		if _nap:
			return
	_idle = _idle + delta if not is_manned() and linear_velocity.length() < 0.15 else 0.0
	if _idle > 1.5:
		freeze = true
	speed = linear_velocity.dot(global_basis.z)
	var gas := 0.0
	var turn := 0.0
	var handbrake := not is_manned()
	if ai:
		gas = _ai_pedal
		turn = _ai_turn
		handbrake = _ai_brake
	elif driver and not Session.reading:
		gas = Input.get_axis(&"move_back", &"move_forward")
		turn = Input.get_axis(&"move_right", &"move_left")
		handbrake = Input.is_action_pressed(&"jump")

	_feel_ground()
	gas *= 0.0 if is_drowned else 1.0 - smoothstep(WADES, DROWNS, in_water) * 0.8
	_feel_crash(delta)
	_drive(gas, turn, handbrake, delta)
	if not freeze:
		_turn_wheels(signf(turn) * maxf(absf(_steer), absf(turn) * SHOWN_STEER * lerpf(1.0, 0.6, clampf(absf(speed) / 25.0, 0.0, 1.0))) if turn else _steer, delta, true)
	# Small and tall models would tip over in fast turns; push them back.
	var tilt := global_basis.y.cross(Vector3.UP)
	if tilt.length() > 0.35 and global_basis.y.y > 0.2:
		apply_torque(tilt * mass * 14.0)
	_recover(delta)
	if driver:
		driver.global_position = global_position

	if is_wrecked:
		return
	var braking := is_manned() and (_brake > 0.2 or handbrake)
	var lamps := (0.15 if not is_manned() else 1.0) * night
	_shine(&"front", Color(1.0, 0.92, 0.75) * (lamps if is_manned() else 0.0))
	_shine(&"rear", Color(1.0, 0.06, 0.03) * maxf(lamps * 0.6, 1.0 if braking else 0.0))
	_headlight.visible = driver != null and night > 0.3


func is_manned() -> bool:
	return driver != null or ai


## For whoever drives without being a player. Pedal: 1 full gas, -1 brake and reverse; turn: 1 left.
func steer_by(pedal: float, turn: float, handbrake := false) -> void:
	_ai_pedal = pedal
	_ai_turn = turn
	_ai_brake = handbrake
	if freeze:
		_wake()


## Pedals and steering wheel become forces at the wheels.
func _drive(gas: float, turn: float, handbrake: bool, delta: float) -> void:
	# The brake pedal is the same as the one for reversing: it depends on where the car rolls.
	var wants_brake := gas > 0.05 and speed < -0.6 or gas < -0.05 and speed > 0.6
	_brake = move_toward(_brake, absf(gas) if wants_brake else 0.0, delta * 7.0)
	_gas = move_toward(_gas, 0.0 if wants_brake else absf(gas), delta * (4.0 if absf(gas) > _gas else 9.0))
	var side := linear_velocity.dot(global_basis.x)
	var turning := angular_velocity.dot(global_basis.y)
	var front_z := model.wheel_positions[0].z
	var rear_z := model.wheel_positions[-1].z
	var front_slip := absf((side + turning * front_z) * cos(_steer) - speed * sin(_steer))
	var rear_slip := absf(side + turning * rear_z)
	var touching := 0
	for wheel in _wheels:
		touching += int(wheel.is_in_contact())

	var push := drive.update(speed, _gas * extra_power if is_manned() else 0.0, gas < -0.05 and speed < 0.6 or drive.gear < 0 and gas <= 0.05 and speed < -0.6, rear_slip > 2.5, delta)
	if drive.gear < 0:
		push *= clampf((REVERSE_SPEED + speed) / 3.0, 0.0, 1.0)
	if handbrake and is_manned():
		push = 0.0  # the clutch is pressed
	var hold := _grip * 9.8
	var spin := maxf(absf(push) - hold, 0.0)  # more than the tyres can take: they spin
	push = clampf(push, -hold, hold)
	var stopping := _brake * minf(BRAKING, hold)
	if not is_manned():
		stopping = 9.0
	elif absf(gas) < 0.05 and absf(speed) < 0.5:
		stopping = 4.0  # the automatic holds it
	# In the air, on two wheels: only what touches the ground does anything.
	var share := mass / _wheels.size()
	engine_force = push * share if stopping == 0.0 else 0.0
	# Under braking the weight moves forward, so the front wheels do more of it.
	for i in _wheels.size():
		var is_front := model.wheel_positions[i].z > (front_z + rear_z) / 2.0
		var effort := stopping * (1.0 if not is_manned() else (1.25 if is_front else 0.75))
		var holds := _grip * CORNERING * (1.0 if is_front else 1.08)
		if handbrake and is_manned() and not is_front:
			effort = 11.0
			holds = _grip * 0.6
		elif not is_front and rear_slip > 3.0:
			holds = _grip * 1.2  # a tyre that slides holds less
		_wheels[i].brake = effort * share * delta
		_wheels[i].wheel_friction_slip = holds
	if touching > 0:
		var resistance := 0.12 if paved else minf(0.9 + _rough * speed * speed, 6.0)
		apply_central_force(-linear_velocity.limit_length(1.0) * mass * resistance)
	apply_central_force(-linear_velocity * linear_velocity.length() * mass * 0.0009)
	if in_water > 0.1:  # it has to push the water aside
		apply_central_force(-linear_velocity * mass * minf(in_water, 1.5) * (0.8 + 0.25 * linear_velocity.length()))

	# Full lock when parking; at speed a little more than the tyres can take, whatever the wheelbase.
	var wheelbase := front_z - rear_z
	var lock := minf(0.6, atan(wheelbase * hold * CORNERING * 1.1 / maxf(speed * speed, 1.0)) + 0.015)
	var wanted := turn * lock
	# When the rear comes round, the driver steers into the slide by himself.
	if speed > 5.0 and rear_slip > 1.2:
		wanted = clampf(wanted + atan2(side, speed) * 0.75, -0.6, 0.6)
	_steer = move_toward(_steer, wanted, delta * (3.4 if absf(wanted) < absf(_steer) or wanted * _steer < 0.0 else lerpf(3.0, 1.3, clampf(absf(speed) / 25.0, 0.0, 1.0))))
	steering = _steer

	var slide := smoothstep(1.4, 4.5, maxf(front_slip * 0.8, rear_slip)) * smoothstep(2.0, 6.0, linear_velocity.length())
	slide = maxf(slide, 0.5 * smoothstep(0.82, 1.0, absf(turning * speed) / hold / CORNERING))  # tyres sing before they let go
	slide = maxf(slide, clampf(spin / 3.0, 0.0, 0.8))
	if _brake > 0.9 and speed > 6.0:
		slide = maxf(slide, 0.45)
	if handbrake and speed > 3.0:
		slide = maxf(slide, 0.6)
	sliding = lerpf(sliding, slide if touching > 1 and is_manned() else 0.0, 1.0 - exp(-12.0 * delta))


## Road or grass? Now and then is enough.
func _feel_ground() -> void:
	_look_at_ground -= 1
	if _look_at_ground > 0 and is_manned():
		return
	_look_at_ground = 8
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	in_water = maxf(terrain.water_level(global_position.x, global_position.z) - global_position.y, 0.0) if terrain else 0.0
	if in_water > (DROWNS if _rough > ROUGH_ARMY else DROWNS * 1.7) and not is_drowned:
		is_drowned = true
		if driver:
			message.emit("Water got into the engine! This car does not run any more.")
	if not is_manned():
		return
	paved = Road.is_paved(global_position)
	_grip = (GRIP if paved else GRIP_OFF_ROAD) * extra_grip * (0.7 if in_water > 0.1 else 1.0)


## A sudden change of the motion that no tyre could cause is a crash.
func _feel_crash(delta: float) -> void:
	var blow := linear_velocity - _last_velocity
	var change := blow.length()
	var turned := angular_velocity.dot(global_basis.y) - _last_turn
	_last_velocity = linear_velocity
	_last_turn += turned
	_since_crash += delta
	_placed += 1
	if _crash_left > 0:
		_crash_left -= 1
		if _crash_left == 0:
			_take_crash(global_basis.inverse() * (linear_velocity - _before), _last_turn - _before_turn)
	if _placed < 40 or freeze or change < 1.6 or _since_crash < 0.18:
		return
	_since_crash = 0.0
	_before = linear_velocity - blow
	_before_turn = _last_turn - turned
	_crash_left = 4  # sheet metal gives way for a moment; then one knows how hard it was
	_hit.stream = Sounds.stream("bump" if change < 4.0 else "crash_%d" % randi_range(1, 2))
	_hit.volume_db = lerpf(-10.0, 5.0, clampf(change / 12.0, 0.0, 1.0))
	_hit.pitch_scale = randf_range(0.9, 1.1)
	_hit.play()
	_shake = clampf(change / 14.0, _shake, 1.0)


## Dents it and costs strength, but only shots and explosions set it on fire.
func _take_crash(blow: Vector3, turned: float) -> void:
	var hard := Vector2(blow.x, blow.z).length()
	if hard < DENTS_AT or hard < absf(blow.y) * 0.8 or sturdy >= 1.0 or is_wrecked:
		return
	var at := to_global(harm().crash(blow, turned))
	weaken(hard)
	# Whatever stands there gets the same.
	for other: Car in get_tree().get_nodes_in_group(&"cars"):
		if other == self or other.puppet or other._since_crash < 0.18 or other.global_position.distance_squared_to(at) > 100.0 or other.gap(at) > 0.6:
			continue
		var half := other.model.size / 2.0
		var there := other.to_local(at).clamp(Vector3(-half.x, half.y * 0.5, -half.z), Vector3(half.x, half.y * 1.1, half.z))
		var way := other.global_basis.inverse() * (global_basis * -blow)
		other._since_crash = 0.0
		other._crash_left = 0
		if other.autopilot:
			other.release(other.speed, true)
		other._wake()
		other.harm().hit(there, Vector3(way.x, 0.0, way.z).normalized(), hard * 0.9)
		other.weaken(hard * 0.9)


## A crash with so many metres per second.
func weaken(hard: float) -> void:
	if is_wrecked or puppet:
		return
	var least := most_health * CRASHED
	health = maxf(health - (hard - DENTS_AT) * 0.022 * most_health * (1.0 - sturdy) / armour, minf(health, least))
	if health < most_health * CarDamage.SMOKES:
		harm().ail(null)


## Turns the car back on its wheels, and lifts it out if it got below the ground.
func _recover(delta: float) -> void:
	var stuck := global_basis.y.y < 0.35 and linear_velocity.length() < 2.0
	_upside_down = _upside_down + delta if stuck and is_manned() else 0.0
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	var ground := terrain.height_at(global_position.x, global_position.z) if terrain else -INF
	if _upside_down > 1.5 and is_manned() or global_position.y < ground - 0.7:
		_upside_down = 0.0
		var was_drowned := is_drowned
		place(Vector3(global_position.x, maxf(global_position.y, ground), global_position.z), atan2(global_basis.z.x, global_basis.z.z))
		is_drowned = was_drowned


## As good as new, but not one that has burnt.
func mend() -> void:
	if not is_wrecked:
		health = most_health
		is_drowned = false
		in_water = 0.0
		if damage:
			damage.reset()


## Moves the car somewhere, standing still. `turn` is the direction of its front around y.
func place(where: Vector3, turn: float) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), where + Vector3.UP * 0.35)
	global_transform = there
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, there)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_last_turn = 0.0
	_crash_left = 0
	_placed = 0
	is_drowned = false
	in_water = 0.0
	_wake()
	reset_physics_interpolation()


# ---------------------------------------------------------------- camera and sound

func _process(delta: float) -> void:
	if driver == null and passenger == null:
		return
	look(Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down") * 2.4 * delta)
	_look_time += delta
	_place_camera(delta)
	if driver:
		_sound(delta)


func _sound(delta: float) -> void:
	var rpm := drive.rpm + (sin(Time.get_ticks_msec() * 0.06) * 90.0 if drive.rpm > Drivetrain.LIMIT - 200.0 else 0.0)
	var high := smoothstep(2000.0, 3700.0, rpm)
	var load := 0.55 + 0.45 * _gas * (0.3 if drive.shifting > 0.0 else 1.0)
	_engine.pitch_scale = rpm / 1500.0
	Sounds.fade(_engine, sqrt(1.0 - high) * load + 0.02, -5.0, delta)
	_engine_high.pitch_scale = rpm / 4200.0
	Sounds.fade(_engine_high, sqrt(high) * load, -5.0, delta)
	var fast := absf(speed)
	_tyres.pitch_scale = 0.85 + 0.25 * clampf(fast / 30.0, 0.0, 1.0)
	Sounds.fade(_tyres, sliding if paved else 0.0, -4.0, delta)
	_rolling.pitch_scale = 0.7 + fast * 0.022
	Sounds.fade(_rolling, clampf(fast / 28.0, 0.0, 1.0) if paved else 0.0, -7.0, delta)
	_stones.pitch_scale = 0.75 + fast * 0.02
	Sounds.fade(_stones, 0.0 if paved else clampf(fast / 9.0, 0.0, 1.0), -4.0, delta)
	Sounds.fade(_wind, clampf((fast - 11.0) / 24.0, 0.0, 1.0), -7.0, delta)
	if drive.clicked:
		_gear.play()


func _place_camera(delta: float) -> void:
	var here := get_global_transform_interpolated()
	# Swing back behind the car a moment after the last look around.
	if _look_time > 1.6 and absf(speed) > 1.0:
		var behind := atan2(here.basis.z.x, here.basis.z.z) + (PI if speed > -3.0 else 0.0)
		# In a slide it looks where the car goes, not where the nose points.
		if speed > 6.0:
			behind += clampf(atan2(linear_velocity.dot(here.basis.x), speed), -0.6, 0.6) * 0.5
		_yaw = lerp_angle(_yaw, behind, 1.0 - exp(-minf(absf(speed), 8.0) * 0.45 * delta))
		_pitch = lerpf(_pitch, rest_pitch, 1.0 - exp(-1.5 * delta))
	_pivot.global_position = here.origin + Vector3.UP * (model.size.y * 0.85 + 0.25 + camera_lift)
	_shake = move_toward(_shake, 0.0, delta * 2.2)
	var shaken := _shake * _shake * 0.07
	_pivot.rotation = Vector3(_pitch + randf_range(-shaken, shaken), _yaw + randf_range(-shaken, shaken), 0.0)
	_camera.fov = lerpf(_camera.fov, lerpf(62.0, 74.0, clampf(absf(speed) / 36.0, 0.0, 1.0)), 1.0 - exp(-3.0 * delta))
	_arm.spring_length = (model.size.z * 0.95 + 2.0 + absf(speed) * 0.035) * _zoom


func _unhandled_input(event: InputEvent) -> void:
	var who := driver if driver else passenger
	if who == null or Session.reading:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * who.mouse_sensitivity)
	elif event.is_action_pressed(&"zoom_in"):
		zoom(0.88)
	elif event.is_action_pressed(&"zoom_out"):
		zoom(1.0 / 0.88)
	elif event.is_action_pressed(&"horn") and driver:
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
