class_name Officer
extends Fighter
## Somebody of a patrol who got out. With one star he runs up to the player to arrest him, later he shoots.

var unit: Patrol


static var _cap: ArrayMesh


func _build(name: String) -> void:
	super(name)
	if name != "police":
		return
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


func is_hostile() -> bool:
	return unit._wanted.stars > 0


func scare(_from := Vector3.INF) -> void:
	pass


func _think(delta: float) -> void:
	var wanted := unit._wanted
	home = global_position  # goes wherever it takes him
	if unit.wants_back():
		_go_back(delta)
		return
	if wanted.stars == 0 or crowd.life.is_down:
		_guard(delta)
		return
	_alert = ANGRY
	if wanted.stars == 1:
		_arrest(delta)
	else:
		super(delta)


func _go_back(delta: float) -> void:
	pose.aim = move_toward(pose.aim, 0.0, delta * 3.0)
	_goal = unit.where()
	if global_position.distance_to(_goal) < 3.4:
		unit.got_in(self)
		return
	_walk(JOG * 1.35, delta)


func _arrest(delta: float) -> void:
	var there := unit._wanted.goal()
	pose.aim = move_toward(pose.aim, 0.8, delta * 2.0)
	pose.pitch = 0.0
	if global_position.distance_to(there) < (1.5 if unit._wanted.garage.ride() == null else 3.2):
		_goal = Vector3.INF
		speed = 0.0
		_face(there - global_position, delta)
		return
	_goal = there
	_walk(JOG * 1.3, delta)
