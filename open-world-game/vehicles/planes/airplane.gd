class_name Airplane
extends Aircraft
## An aeroplane that flies on its wings: lift grows with the square of the speed, so it needs a runway, stalls
## when it gets too slow, trades height for speed and turns only by banking. As in real modern ones a computer
## stands between stick and rudders: the stick asks for climb and bank, it finds the angle of attack.
## UP and DOWN move the throttle, which stays where it is.

const DIR := "res://world/lands/"
const KINDS: Array[Dictionary] = [
	{title = "Airliner", file = DIR + "airliner.glb", turned = true, up = 0.0, mass = 60000.0, stall = 40.0, top = 92.0, thrust = 4.6, bank = 0.8, climb = 0.34, load = 2.2, roll = 1.6,
		solid = [AABB(Vector3(-3.2, 2.8, -34.0), Vector3(6.4, 6.4, 67.0)), AABB(Vector3(-28.0, 4.6, -10.0), Vector3(56.0, 1.4, 13.0)), AABB(Vector3(-0.5, 9.0, -33.0), Vector3(1.0, 9.0, 8.0))],
		wheels = [Vector3(0.0, 0.8, 26.0), Vector3(3.6, 0.8, -3.0), Vector3(-3.6, 0.8, -3.0)], radius = 0.8,
		hull = AABB(Vector3(-3.4, 0.0, -30.0), Vector3(6.8, 9.0, 64.0)), exits = [Vector3(7.0, 0, 20.0), Vector3(-7.0, 0, 20.0), Vector3(7.0, 0, -18.0), Vector3(-7.0, 0, -18.0), Vector3(0, 0, 39.0)],
		camera = 74.0, eye = 12.0, health = 900.0, fires = [Vector3(0.0, 0.0, 0.0)]},
	{title = "F-15", file = DIR + "f15.glb", turned = true, up = -0.7, mass = 14000.0, stall = 40.0, top = 140.0, thrust = 15.0, bank = 1.25, climb = 0.95, load = 6.0, roll = 3.2,
		solid = [AABB(Vector3(-1.6, 1.4, -6.5), Vector3(3.2, 1.9, 17.5)), AABB(Vector3(-6.0, 2.2, -4.0), Vector3(12.0, 0.6, 5.0)), AABB(Vector3(-2.0, 2.6, -7.0), Vector3(4.0, 3.8, 2.5))],
		wheels = [Vector3(0.0, 0.35, 5.2), Vector3(1.4, 0.35, -2.2), Vector3(-1.4, 0.35, -2.2)], radius = 0.35,
		hull = AABB(Vector3(-2.2, 0.0, -6.5), Vector3(4.4, 4.0, 17.0)), exits = [Vector3(3.6, 0, 6.0), Vector3(-3.6, 0, 6.0), Vector3(0, 0, 13.0), Vector3(4.0, 0, -9.0)],
		camera = 24.0, eye = 5.0, health = 500.0, fires = [Vector3(0.6, 2.5, -6.6), Vector3(-0.6, 2.5, -6.6)]},
	{title = "Rafale", file = "res://world/base/rafale.glb", turned = false, up = 1.25, mass = 11000.0, stall = 37.0, top = 132.0, thrust = 13.5, bank = 1.25, climb = 0.95, load = 6.0, roll = 3.6,
		solid = [AABB(Vector3(-1.2, 1.5, -6.5), Vector3(2.4, 1.8, 14.0)), AABB(Vector3(-4.8, 2.2, -5.0), Vector3(9.6, 0.5, 5.0)), AABB(Vector3(-0.3, 3.0, -7.0), Vector3(0.6, 2.8, 3.0))],
		wheels = [Vector3(0.0, 0.35, 4.6), Vector3(1.3, 0.35, -2.4), Vector3(-1.3, 0.35, -2.4)], radius = 0.35,
		hull = AABB(Vector3(-1.8, 0.0, -6.5), Vector3(3.6, 4.0, 14.0)), exits = [Vector3(3.2, 0, 4.0), Vector3(-3.2, 0, 4.0), Vector3(0, 0, 10.5), Vector3(4.0, 0, -8.0)],
		camera = 21.0, eye = 4.5, health = 450.0, fires = [Vector3(0.45, 2.6, -6.6), Vector3(-0.45, 2.6, -6.6)]},
]
const CEILING := 420.0
const HARD := 9.0  # m/s lost at once that destroy it
const CLEANED_AFTER := 25.0  # seconds that a wreck lies there

static var _burnt: StandardMaterial3D

var kind := 0
var data: Dictionary
var throttle := 0.0
var health := 500.0
## Seconds since it was destroyed.
var wrecked_for := 0.0

var _stick := Vector2.ZERO
var _rudder := 0.0
var _bank := 0.0
var _model: Node3D
var _gear := Node3D.new()
var _flames: Array[MeshInstance3D] = []
var _engine: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _hit: AudioStreamPlayer3D
var _told_stall := 0.0


static func create(index: int) -> Airplane:
	var plane: Airplane = Airplane.new() if index == 0 else FighterJet.new()
	plane.kind = index
	plane.data = KINDS[index]
	return plane


func _ready() -> void:
	add_to_group(&"aircraft")
	add_to_group(&"night_lights")
	collision_layer = 1 << (LAYER - 1)
	collision_mask = 3
	mass = data.mass
	health = data.health
	hull = data.hull
	exits.assign(data.exits)
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 1.2, 0.0)
	var long: float = hull.size.z
	inertia = Vector3(long * long, long * long, long * long * 0.6) * mass / 12.0
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.4
	continuous_cd = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.05  # it rolls; brakes are in _roll()
	for box: AABB in data.solid:
		_add_box(box)
	for at: Vector3 in data.wheels:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.shape.radius = data.radius
		shape.position = at
		add_child(shape)
	_model = (load(data.file) as PackedScene).instantiate()
	_model.transform = Transform3D(Basis(Vector3.UP, PI if data.turned else 0.0), Vector3.UP * data.up)
	add_child(_model)
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 1300.0 if kind == 0 else 600.0
		part.lod_bias = 0.6
	if data.up != 0.0:
		_add_gear()
	if kind > 0:
		_add_flames()
	_add_camera()
	_camera.far = 4000.0
	var shadow := BlobShadow.new()
	shadow.size = Vector2(hull.size.x * 2.0, hull.size.z)
	add_child(shadow)
	shadow.visible = Graphics.values.shadows == 0
	_engine = Sounds.add(self, "jet", Vector3(0.0, 2.0, -4.0), 420.0, Sounds.SILENT)
	_engine.unit_size = 16.0
	_wind = Sounds.add(self, "wind", Vector3(0.0, 1.5, 4.0), 60.0, Sounds.SILENT)
	_hit = Sounds.add(self, "bump", Vector3(0.0, 1.5, 0.0), 200.0)


## The jets were modelled in flight; on the ground they stand on these legs.
func _add_gear() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.7, 0.71, 0.72)
	steel.roughness = 0.4
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.05, 0.05, 0.05)
	for at: Vector3 in data.wheels:
		for each: Array in [[0.07, 1.5, steel, 0.95, 0.0], [data.radius, 0.22, rubber, 0.0, PI / 2.0]]:
			var part := MeshInstance3D.new()
			part.mesh = CylinderMesh.new()
			part.mesh.top_radius = each[0]
			part.mesh.bottom_radius = each[0]
			part.mesh.height = each[1]
			part.mesh.radial_segments = 12
			part.mesh.rings = 1
			part.material_override = each[2]
			part.position = at + Vector3.UP * each[3]
			part.rotation.z = each[4]
			part.visibility_range_end = 160.0
			_gear.add_child(part)
	add_child(_gear)


func _add_flames() -> void:
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire.cull_mode = BaseMaterial3D.CULL_DISABLED
	fire.albedo_color = Color(1.0, 0.45, 0.15, 0.32)
	for at: Vector3 in data.fires:
		var flame := MeshInstance3D.new()
		flame.mesh = CylinderMesh.new()
		flame.mesh.top_radius = 0.02
		flame.mesh.bottom_radius = 0.36
		flame.mesh.height = 1.0
		flame.mesh.radial_segments = 12
		flame.mesh.rings = 1
		flame.mesh.cap_bottom = false
		flame.material_override = fire
		flame.rotation.x = -PI / 2.0
		flame.position = at
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.visible = false
		add_child(flame)
		_flames.append(flame)


func enter(hero_: Hero) -> void:
	super(hero_)
	message.emit("PWR+: more power. Pull the stick back to climb, sideways to turn." if DisplayServer.is_touchscreen_available() else "Space: more power, Shift: less. S climbs, A and D turn.")


func can_leave() -> bool:
	return linear_velocity.length() < 3.0 and height < 1.5


func is_flying() -> bool:
	return height > 0.5


# ---------------------------------------------------------------- damage

func hurt(amount: float, by: Node3D = null, _push := Vector3.ZERO) -> void:
	if puppet or broken or amount <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		_explode.call_deferred(by)


func _explode(by: Node3D) -> void:
	if broken:
		return
	broken = true
	throttle = 0.0
	_wake()
	if driver:
		(get_tree().get_first_node_in_group(&"garage") as Garage).leave()
		var life: Life = get_tree().get_first_node_in_group(&"life")
		if life:
			life.hurt(Life.MOST * 0.8, global_position + Vector3.UP)
	if _burnt == null:
		_burnt = StandardMaterial3D.new()
		_burnt.albedo_color = Color(0.035, 0.032, 0.03)
		_burnt.roughness = 0.95
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _burnt
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	if combat:
		combat.explode(global_position + Vector3.UP * 2.0, 16.0 if kind == 0 else 10.0, 130.0, by if is_instance_valid(by) else null)


func _feel_hit() -> void:
	var change := (linear_velocity - _last_velocity).length()
	_last_velocity = linear_velocity
	_placed += 1
	if _placed < 40 or change < 2.6:
		return
	_hit.stream = Sounds.stream("bump" if change < 5.0 else "crash_%d" % randi_range(1, 2))
	_hit.play()
	_shake = clampf(change / 12.0, _shake, 1.0)
	if change > HARD:
		_explode(null)
	else:
		hurt(change * 12.0)


# ---------------------------------------------------------------- flying

func _physics_process(delta: float) -> void:
	if puppet:
		return
	if broken:
		wrecked_for += delta
	rotor = move_toward(rotor, 1.0 if driver and not broken else 0.0, delta / 3.0)
	if freeze:
		return
	_measure_height()
	_idle = _idle + delta if driver == null and linear_velocity.length() < 0.15 else 0.0
	if _idle > 1.5:
		freeze = true
	speed = linear_velocity.dot(global_basis.z)
	_feel_hit()
	if driver == null and not broken and height < 0.8 and linear_velocity.length() > 30.0 and _placed > 40:
		_explode(null)  # nobody was there to land it
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	if terrain:
		var ground := terrain.height_at(global_position.x, global_position.z)
		if not broken and height > 1.0 and maxf(terrain.water_level(global_position.x, global_position.z), ground - 2.0) > global_position.y + 1.0:
			_explode(null)  # in the water or in a hill
		elif global_position.y < ground - 3.0:
			place(Transform3D(Basis(Vector3.UP, _heading()), Vector3(global_position.x, ground + 1.0, global_position.z)))
	if driver:
		driver.global_position = global_position
	_told_stall -= delta
	if driver and height > 15.0 and speed < data.stall * 0.92 and _told_stall < 0.0:
		_told_stall = 6.0
		message.emit("STALL! More power, nose down.")


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if puppet or freeze:
		return
	var delta := state.step
	var wants := Vector2.ZERO
	var lever := 0.0
	var pedal := 0.0
	if driver and not Session.reading and not broken:
		wants = Vector2(Input.get_axis(&"move_left", &"move_right"), Input.get_axis(&"move_forward", &"move_back")).limit_length()
		lever = Input.get_axis(&"sprint", &"jump")
		pedal = Input.get_axis(&"fly_right", &"fly_left")
	_stick = _stick.lerp(wants, 1.0 - exp(-4.0 * delta))
	_rudder = move_toward(_rudder, pedal, delta * 4.0)
	throttle = clampf(throttle + lever * delta * 0.55, 0.0, 1.0) if driver and not broken else move_toward(throttle, 0.0, delta * 0.3)
	if broken:
		return

	var axes := state.transform.basis.orthonormalized()
	var velocity := state.linear_velocity
	var fast := velocity.length()
	var along := velocity.dot(axes.z)
	var on_ground := height < 0.35
	# Engines and air.
	var thrust: float = data.thrust
	var top: float = data.top
	velocity += axes.z * thrust * throttle * rotor * delta
	velocity -= velocity * fast * thrust / (top * top) * delta * (1.0 if throttle > 0.05 else 1.7)

	var stall: float = data.stall
	var most := GRAVITY * minf(along * absf(along) / (stall * stall), data.load)  # what the wings can carry
	if on_ground and (_stick.y < 0.12 or most < GRAVITY):
		state.linear_velocity = velocity
		_roll(state, axes, along, lever, delta)
		return
	if fast < 4.0:
		state.linear_velocity = velocity
		return
	var way := velocity / fast
	var slope := asin(clampf(way.y, -1.0, 1.0))
	var heading := atan2(way.x, way.z)
	var clear := smoothstep(1.0, 12.0, height)

	# ---- roll
	_bank = lerpf(_bank, _stick.x * float(data.bank) * clear, 1.0 - exp(-float(data.roll) * delta))
	# ---- climb: from the stick to the load on the wings
	var climb: float = _stick.y * data.climb
	if driver == null:
		climb = -0.25
	climb = minf(climb, (CEILING - state.transform.origin.y) * 0.012)
	if climb < 0.0 and driver:  # a careful pilot: he rounds out for the landing
		climb = maxf(climb, -(1.2 + minf(height * 0.5, sqrt(height * 9.0))) / maxf(fast, 1.0))
	var need := (GRAVITY * cos(slope) + clampf((climb - slope) * fast * 1.5, -16.0, float(data.load) * GRAVITY)) / maxf(cos(_bank), 0.35)
	var lift := clampf(need, -0.6 * maxf(most, 0.0), maxf(most, 0.0))
	var up := (Vector3.UP - way * way.y).normalized() if absf(way.y) < 0.99 else axes.y
	up = up.rotated(way.normalized(), _bank)
	velocity += up * lift * delta
	# ---- turning: the bank does it; a little more than in reality, for this small world
	var turn := -lift * sin(_bank) / maxf(fast, 10.0) * 0.9 + _rudder * 0.22 * clampf(along / stall, 0.0, 1.0)
	turn += _turn_back(state.transform.origin, heading)
	velocity = velocity.rotated(Vector3.UP, clampf(turn, -1.2, 1.2) * delta)
	state.linear_velocity = velocity

	# ---- the nose points where it flies, higher by the angle of attack
	var attack := 0.03 + 0.24 * clampf(lift / maxf(most, 1.0), -0.3, 1.0)
	var nose := slope + attack * cos(_bank)
	var wanted := Basis(Vector3.UP, atan2(velocity.x, velocity.z) - attack * sin(_bank)) * Basis(Vector3.RIGHT, -clampf(nose, -1.3, 1.3)) * Basis(Vector3.BACK, _bank)
	var error := axes.get_rotation_quaternion().inverse() * wanted.get_rotation_quaternion()
	if error.w < 0.0:
		error = -error
	var spin := axes * (Vector3(error.x, error.y, error.z) * 2.0 * 4.0).limit_length(2.8)
	var authority := clampf(along / stall, 0.1, 1.0)
	state.angular_velocity = state.angular_velocity.lerp(spin, 1.0 - exp(-7.0 * authority * delta))


## On its wheels: steering with stick or rudder, brakes with DOWN when the engines idle, and slowly backwards.
func _roll(state: PhysicsDirectBodyState3D, axes: Basis, along: float, lever: float, delta: float) -> void:
	_bank = 0.0
	var velocity := state.linear_velocity
	var steer := clampf(_rudder - _stick.x, -1.0, 1.0)
	var turn := steer * clampf(along / 7.0, -0.7, 1.0) * lerpf(0.5, 0.06, clampf(along / 45.0, 0.0, 1.0))
	var side := velocity.dot(axes.x)
	velocity -= axes.x * side * (1.0 - exp(-7.0 * delta))
	if throttle < 0.02:
		var brake := 7.0 if lever < -0.3 or driver == null else 0.8
		if driver and lever < -0.3 and along < 0.6:
			velocity += axes.z * clampf(-4.5 - along, -1.5, 1.5) * delta
		else:
			velocity -= axes.z * clampf(along, -brake * delta, brake * delta)
	state.linear_velocity = velocity
	var level := axes.y.cross(Vector3.UP) if axes.y.y > 0.5 else Vector3.ZERO
	state.angular_velocity = state.angular_velocity.lerp(Vector3.UP * turn + level * 2.0, 1.0 - exp(-8.0 * delta))


## The world ends somewhere: before that it flies a bend by itself. Radians per second.
func _turn_back(at: Vector3, heading: float) -> float:
	var room := EDGE.grow(-90.0)
	var out := maxf(maxf(room.position.x - at.x, at.x - room.end.x), maxf(room.position.y - at.z, at.z - room.end.y))
	if at.x < Terrain.HALF:
		out = maxf(out, absf(at.z) - 400.0)
	if out <= 0.0:
		return 0.0
	var middle := Vector2(clampf(at.x, 200.0, 3100.0), clampf(at.z, -400.0, 2500.0) if at.x > Terrain.HALF else 0.0)
	var off := angle_difference(heading, atan2(middle.x - at.x, middle.y - at.z))
	return clampf(off * 2.0, -1.0, 1.0) * clampf(out / 60.0, 0.0, 1.0) if absf(off) > 0.5 else 0.0


# ---------------------------------------------------------------- what one sees and hears

func _process(delta: float) -> void:
	_gear.visible = height < 14.0
	var burning := throttle > 0.75 and rotor > 0.5
	for flame in _flames:
		flame.visible = burning
		if burning:
			var length := 3.6 * throttle * randf_range(0.85, 1.1)
			flame.scale = Vector3(1.0, length, 1.0)
	if _flames:
		for i in _flames.size():
			_flames[i].position = data.fires[i] + Vector3.BACK * -_flames[i].scale.y * 0.5
	_engine.pitch_scale = 0.55 + 0.35 * rotor + 0.5 * throttle
	Sounds.fade(_engine, rotor * (0.3 + 0.7 * throttle), 3.0 if driver == null else -4.0, delta)
	if driver == null:
		if _wind.playing:
			Sounds.fade(_wind, 0.0, -6.0, delta)
		return
	Sounds.fade(_wind, clampf((linear_velocity.length() - 20.0) / 80.0, 0.0, 1.0), -4.0, delta)
	look(Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down") * 2.4 * delta)
	_look_time += delta
	_place_camera(delta)


func _place_camera(delta: float) -> void:
	var here := get_global_transform_interpolated()
	if _look_time > 1.5 and speed > 6.0:
		_yaw = lerp_angle(_yaw, atan2(here.basis.z.x, here.basis.z.z) + PI, 1.0 - exp(-3.2 * delta))
		_pitch = lerpf(_pitch, clampf(asin(clampf(here.basis.z.y, -1.0, 1.0)) * 0.75 - 0.12, -0.9, 0.6), 1.0 - exp(-2.4 * delta))
	_pivot.global_position = here.origin + Vector3.UP * float(data.eye)
	_shake = move_toward(_shake, 0.0, delta * 1.6)
	var shaken := _shake * _shake * 0.06
	_pivot.rotation = Vector3(_pitch + randf_range(-shaken, shaken), _yaw + randf_range(-shaken, shaken), 0.0)
	var fast := clampf(linear_velocity.length() / 130.0, 0.0, 1.0)
	_camera.fov = lerpf(_camera.fov, lerpf(62.0, 78.0, fast), 1.0 - exp(-2.0 * delta))
	_arm.spring_length = float(data.camera) * (1.0 + 0.15 * fast) * _zoom


func state_text() -> String:
	return "%d km/h   %d m   power %d %%" % [roundi(linear_velocity.length() * 3.6), roundi(height), roundi(throttle * 100.0)]
