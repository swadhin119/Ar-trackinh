class_name Fighter
extends Person
## Somebody with a weapon. Bandits shoot at the player when they see him; soldiers only at whoever attacked them.

const SEES := 46.0
const LOSES := 95.0  # farther away they give up
const ANGRY := 45.0  # seconds a soldier stays angry
const CHANCE := 0.62  # to hit somebody who stands close by

var home := Vector3.ZERO
var reach := 12.0  # how far he walks around at home
var is_bandit := true
var weapon: Dictionary
var pose := WeaponPose.new()

var _alert := 0.0  # seconds until he calms down
var _goal := Vector3.INF
var _wait := randf_range(0.0, 5.0)
var _burst := 0
var _cool := 1.0
var _look := randf() * 0.5
var _sees := false
var _blocked := 0.0
var _combat: Combat


static var _cap: ArrayMesh


func _build(name: String) -> void:
	super(name)
	if name == "police":
		_add_cap()


func _add_cap() -> void:
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	var head := BoneAttachment3D.new()
	head.bone_name = "Head"
	skeleton.add_child(head)
	var cap := MeshInstance3D.new()
	cap.mesh = _make_cap()
	cap.visibility_range_end = VISIBLE
	head.add_child(cap)
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone("Head"))
	cap.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, -0.08), Vector3(0.0, _top_of_head(), rest.origin.z + 0.012))


## Metres from the feet to where the cap sits.
func _top_of_head() -> float:
	return 1.665


static func _make_cap() -> ArrayMesh:
	if _cap:
		return _cap
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.03, 0.04, 0.085)
	cloth.roughness = 0.85
	var shine := StandardMaterial3D.new()
	shine.albedo_color = Color(0.015, 0.015, 0.02)
	shine.roughness = 0.25
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.65, 0.25)
	gold.metallic = 0.6
	gold.roughness = 0.35
	_cap = ArrayMesh.new()
	for part: Array in [[0.098, 0.102, 0.05, Vector3(0, 0, 0), Vector3(1, 1, 1.22), shine, 0.0], [0.142, 0.1, 0.05, Vector3(0, 0.048, 0.004), Vector3(1, 1, 1.16), cloth, 0.0],
			[0.125, 0.142, 0.018, Vector3(0, 0.082, 0.004), Vector3(1, 1, 1.16), cloth, 0.0], [0.094, 0.094, 0.008, Vector3(0, -0.022, 0.075), Vector3(1, 1, 1.0), shine, 0.32], [0.018, 0.018, 0.012, Vector3(0, 0.04, 0.142), Vector3(1, 1, 1), gold, 1.4]]:
		var shape := CylinderMesh.new()
		shape.top_radius = part[0]
		shape.bottom_radius = part[1]
		shape.height = part[2]
		shape.radial_segments = 18
		shape.rings = 1
		var builder := SurfaceTool.new()
		builder.append_from(shape, 0, Transform3D(Basis(Vector3.RIGHT, part[6]) * Basis.from_scale(part[4]), part[3]))
		builder.set_material(part[5])
		builder.commit(_cap)
	return _cap


func arm(id: String) -> void:
	weapon = Weapon.ALL[Weapon.find(id)]
	pose.attach(_model)
	pose.hold(weapon)
	pose.influence = 1.0


func is_hostile() -> bool:
	return is_bandit or _alert > 0.0


func hurt(amount: float, by: Node3D) -> void:
	super(amount, by)
	if by == crowd.hero or by is Car or by == null or by is Aircraft:
		alarm()
	if is_down():
		pose.weapon.visible = false
		pose.active = false


func scare(_from := Vector3.INF) -> void:
	if is_bandit:
		alarm()


func alarm() -> void:
	_alert = ANGRY


func _target() -> Vector3:
	return crowd.hero.global_position


func _think(delta: float) -> void:
	_look -= delta
	_alert = maxf(_alert - delta, 0.0)
	var life := crowd.life
	var there := _target()
	var away := there.distance_to(global_position)
	if _look <= 0.0:
		_look = 0.45
		_sees = not life.is_down and away < (LOSES if _alert > 0.0 else SEES) and is_hostile() and _is_free(there + Vector3.UP * 1.3)
		if _sees:
			_alert = maxf(_alert, 14.0 if is_bandit else _alert)
	if life.is_down or away > LOSES * 1.3:
		_alert = 0.0
	if _alert > 0.0:
		_fight(there, away, delta)
	else:
		_guard(delta)


func _guard(delta: float) -> void:
	pose.aim = move_toward(pose.aim, 0.0, delta * 2.5)
	pose.turn = move_toward(pose.turn, 0.0, delta * 3.0)
	_wait -= delta
	if reach <= 0.0:  # stands on a tower
		_goal = Vector3.INF
	elif _goal == Vector3.INF and _wait <= 0.0:
		var spot := Vector2.from_angle(randf() * TAU) * randf() * reach
		_goal = home + Vector3(spot.x, 0.0, spot.y)
	_walk(WALK, delta)
	if _goal == Vector3.INF and _wait <= 0.0:
		_wait = randf_range(3.0, 11.0)


func _fight(there: Vector3, away: float, delta: float) -> void:
	_cool -= delta
	var flat := Vector3(there.x - global_position.x, 0.0, there.z - global_position.z)
	var direction := flat.normalized()
	_wait -= delta
	if reach <= 0.0:
		_goal = Vector3.INF
	elif _wait <= 0.0:  # another place, closer when he cannot see him
		_wait = randf_range(2.0, 4.5)
		var near := 14.0 if weapon.reach < 150.0 else 22.0
		if not _sees or away > near * 1.6:
			_goal = global_position + direction.rotated(Vector3.UP, randf_range(-0.5, 0.5)) * minf(9.0, away * 0.5)
		elif randf() < 0.6:
			_goal = global_position + direction.rotated(Vector3.UP, (PI / 2.0 + 0.2) * (1.0 if randf() < 0.5 else -1.0)) * randf_range(2.0, 5.0)
		if _goal != Vector3.INF and _goal.distance_to(home) > reach + 45.0:
			_goal = home
	_walk(JOG * (1.0 if not _sees else 0.75), delta, direction if _sees else Vector3.ZERO)
	pose.aim = move_toward(pose.aim, 1.0 if _sees else 0.35, delta * 4.0)
	pose.recoil = move_toward(pose.recoil, 0.0, delta * 0.5)
	pose.turn = lerp_angle(pose.turn, clampf(wrapf(atan2(direction.x, direction.z) - _yaw, -PI, PI), -1.2, 1.2), 1.0 - exp(-9.0 * delta))
	pose.pitch = atan2(there.y - global_position.y, maxf(away, 1.0))
	if _sees and pose.aim > 0.9 and _cool <= 0.0:
		_shoot(there, away)


func _walk(fast: float, delta: float, face := Vector3.ZERO) -> void:
	if _goal == Vector3.INF:
		speed = move_toward(speed, 0.0, delta * 8.0)
		if face:
			_face(face, delta)
		return
	var there := Vector3(_goal.x - global_position.x, 0.0, _goal.z - global_position.z)
	if there.length() < 0.4 or _blocked > 0.0:
		_blocked = 0.0
		_goal = Vector3.INF
		return
	var direction := there.normalized()
	speed = move_toward(speed, fast, delta * 6.0)
	if _skip % 6 == 0:  # walls, trees, steep places
		var from := global_position + Vector3.UP * 0.8
		if get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + direction * 1.2, 3)):
			_blocked = 1.0
	walk_to(global_position + direction * speed * delta, delta)
	var ahead := direction
	if face:  # sideways while he aims, but not backwards
		var off := clampf(face.signed_angle_to(direction, Vector3.UP), -0.9, 0.9)
		ahead = face.rotated(Vector3.UP, off)
	_face(ahead, delta)


func _is_free(there: Vector3) -> bool:
	var from := global_position + Vector3.UP * 1.45
	var himself: Array[RID] = [crowd.hero.get_rid()]
	if crowd.garage.ride():
		himself.append((crowd.garage.ride() as CollisionObject3D).get_rid())
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, there, 1, himself))
	return hit.is_empty()


func _shoot(there: Vector3, away: float) -> void:
	if _burst <= 0:
		_burst = randi_range(2, 5) if weapon.auto else 1
	_burst -= 1
	_cool = 1.0 / weapon.rate if _burst > 0 else randf_range(1.1, 2.3)
	if _combat == null:
		_combat = get_tree().get_first_node_in_group(&"combat")
	pose.recoil = 0.05
	var ride := crowd.garage.ride()
	var fast := (ride.linear_velocity if ride else crowd.hero.velocity).length() as float
	var hits := randf() < clampf(CHANCE - away / 80.0 - fast * 0.035, 0.05, CHANCE) and crowd.may_hit()
	var target := there + Vector3.UP * 1.15
	var off := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.6), randfn(0.0, 1.0)).normalized() * randf_range(0.5, 1.4)
	var from := pose.muzzle() if pose.weapon.is_inside_tree() else global_position + Vector3.UP * 1.45
	if not hits:
		target += off + (target - from).normalized() * 10.0
	elif ride is Car:
		(ride as Car).hurt(weapon.damage * 0.4, self)
	elif ride == null:
		crowd.life.hurt(weapon.damage * 0.3, global_position)
	_combat.show_shot(from, target, weapon.sound, self)
