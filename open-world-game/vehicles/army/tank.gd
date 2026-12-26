class_name Tank
extends Car
## Drives on tracks: slowly, over everything, and turns on the spot. The turret follows the camera; the cannon
## hits what is in the middle of the screen.

const PIVOT := Vector3(0.0, 2.18, 0.0)
const MUZZLE := 8.6  # metres in front of the pivot
const TOP := 13.0
const TURN := 0.75  # radians per second
const TURRET := 1.1
const RELOAD := 2.6
const SHELL := 130.0  # m/s

var reload_left := 0.0

var _turret := MeshInstance3D.new()
var _aim := 0.0  # of the turret, against the hull


func _build() -> void:
	super()
	mass = 16000.0
	for wheel in _wheels:
		wheel.suspension_max_force = mass * 40.0
	center_of_mass = Vector3(0.0, 0.8, -0.2)
	drive.top_speed = TOP
	camera_lift = 2.6
	rest_pitch = -0.09
	_turret.mesh = load("res://vehicles/army/turret.res")
	_turret.position = PIVOT
	_turret.visibility_range_end = VISIBLE_DISTANCE
	add_child(_turret)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_turret.mesh.surface_get_material(0).disable_receive_shadows = true



func _drive(gas: float, turn: float, handbrake: bool, delta: float) -> void:
	_gas = move_toward(_gas, absf(gas), delta * 3.0)
	var touching := 0
	for wheel in _wheels:
		touching += int(wheel.is_in_contact())
		wheel.wheel_friction_slip = 0.55
		wheel.brake = 0.0
	drive.update(speed * 0.8 + absf(angular_velocity.y) * 3.0, _gas if is_manned() else 0.0, gas < 0.0, false, delta)
	steering = 0.0
	engine_force = 0.0
	if touching < 3:
		return
	var wanted := gas * (TOP if gas > 0.0 else 6.0)
	if handbrake or not is_manned():
		wanted = 0.0
	if in_water > 1.4:
		wanted = clampf(wanted, -2.0, 2.0)
	var push := clampf((wanted - speed) * 2.5, -6.0, 3.6 if absf(wanted) > absf(speed) else 6.0)
	apply_central_force(global_basis.z * (push) * mass)
	var side := linear_velocity.dot(global_basis.x)
	apply_central_force(-global_basis.x * clampf(side * 6.0, -9.0, 9.0) * mass)
	var spin := turn * TURN * (1.0 if gas >= -0.05 else -1.0)
	angular_velocity += global_basis.y * clampf(spin - angular_velocity.dot(global_basis.y), -3.0 * delta, 3.0 * delta)
	sliding = 0.0


func _process(delta: float) -> void:
	super(delta)
	reload_left = maxf(reload_left - delta, 0.0)
	if driver == null:
		return
	var there := global_basis.inverse() * Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var wanted := atan2(there.x, there.z)
	_aim += clampf(angle_difference(_aim, wanted), -TURRET * delta, TURRET * delta)
	_turret.rotation = Vector3(-clampf(_pitch + 0.05, -0.06, 0.12), _aim, 0.0)


func muzzle() -> Vector3:
	return _turret.global_transform * Vector3(0.0, 1.45, MUZZLE)


func _place_camera(delta: float) -> void:
	_look_time = 0.0  # it stays where he looks: that is how he aims
	super(delta)


## For whoever drives without being a player: turns the turret and fires when it points there.
func attack(there: Vector3, away: float) -> void:
	reload_left = maxf(reload_left - 0.1, 0.0)
	var local := global_basis.inverse() * (there - global_position)
	_aim = rotate_toward(_aim, atan2(local.x, local.z), TURRET * 0.1)
	_turret.rotation = Vector3(0.0, _aim, 0.0)
	if reload_left > 0.0 or is_wrecked or away > 160.0 or away < 9.0 or absf(angle_difference(_aim, atan2(local.x, local.z))) > 0.06:
		return
	reload_left = randf_range(4.5, 7.0)
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	var from := muzzle()
	var spread := away * 0.045 + 1.5
	combat.launch("shell", from, Combat.aim_at(from, there + Vector3(randfn(0.0, spread), 0.0, randfn(0.0, spread)), SHELL), self, 150.0, 7.0)
	combat.play("explosion", from, 3.0, 1.5)
	apply_central_impulse(-_turret.global_basis.z * mass * 0.9)


func ammo_text() -> String:
	return "CANNON  loading" if reload_left > 0.0 else "CANNON  ready"


func fire() -> void:
	if reload_left > 0.0 or is_wrecked:
		return
	reload_left = RELOAD
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	var from := muzzle()
	var target := sight(self, _camera, 400.0)
	var way := Combat.aim_at(from, target, SHELL)
	var ahead := _turret.global_basis.z
	if way.normalized().dot(ahead) < 0.97:  # the turret has not come round yet
		way = ahead * SHELL
	combat.launch("shell", from, way, self, 420.0, 8.0)
	combat.play("explosion", from, 3.0, 1.5)
	apply_central_impulse(-ahead * mass * 0.9)
	_shake = 0.6
