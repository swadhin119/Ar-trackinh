class_name MilitaryBase
extends StaticBody3D
## The military base east of the ring road, made by tools/import_base.py from a downloaded model (see
## CREDITS.md). What one sees of it is loaded in the background when the camera comes near and given
## up again when it leaves. The ground is levelled for it in tools/build_world.py.

const DIR := "res://world/base/"
## Level ground around the middle: x, z, width, depth.
const AREA := Rect2(-47.5, -51.0, 102.0, 102.0)
const GATE := Vector3(-47.5, 0.0, 1.5)
const HELIPAD := Vector3(33.6, 0.0, 1.0)
const MONUMENT := Vector3(-58.0, 0.0, 17.0)
const RISE := 0.03  # the yard above the ground around it
const LOAD_AT := 430.0
const FAR_VIEW := 400.0
const NEAR_VIEW := 130.0
const LAMPS: Array[Vector3] = [Vector3(28.4, 0.2, -4.2), Vector3(28.4, 0.2, 6.2), Vector3(38.8, 0.2, -4.2), Vector3(38.8, 0.2, 6.2)]

static var place: PackedFloat32Array  # x, z, height

## 0 by day, 1 at night.
var night := 0.0:
	set(value):
		night = value
		_glow.albedo_color = Color(1.0, 0.12, 0.05) * night
		if _lamps:
			_lamps.visible = night > 0.01

var _model: Node3D
var _is_asked := false
var _glow := StandardMaterial3D.new()
var _lamps: MultiMeshInstance3D


static func middle() -> Vector3:
	if place.is_empty():
		place = Terrain.load_floats("res://world/terrain/base.bin")
	return Vector3(place[0], place[2], place[1])


## Where the helicopter stands.
static func helipad() -> Vector3:
	return middle() + HELIPAD + Vector3.UP * RISE


static func contains(where: Vector3) -> bool:
	var here := middle()
	return AREA.has_point(Vector2(where.x - here.x, where.z - here.z))


func _ready() -> void:
	add_to_group(&"night_lights")
	position = middle()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var yard := BoxShape3D.new()
	yard.size = Vector3(AREA.size.x, 1.0, AREA.size.y)
	_add(yard, Vector3(AREA.get_center().x, RISE - 0.5, AREA.get_center().y))
	var data := Terrain.load_floats(DIR + "solid.bin")
	var faces := PackedVector3Array()
	for i in range(0, data.size(), 3):
		faces.append(Vector3(data[i], data[i + 1], data[i + 2]))
	var walls := ConcavePolygonShape3D.new()
	walls.backface_collision = true
	walls.set_faces(faces)
	_add(walls, Vector3.ZERO)
	var pillar := CylinderShape3D.new()
	pillar.radius = 1.3
	pillar.height = 5.0
	_add(pillar, MONUMENT + Vector3.UP * 2.5)
	_add_lamps()


func _add(shape: Shape3D, at: Vector3) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	add_child(node)


## Red lamps around the helipad and on the watchtower side of the hangars.
func _add_lamps() -> void:
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.albedo_color = Color.BLACK
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = BoxMesh.new()
	many.mesh.size = Vector3(0.22, 0.22, 0.22)
	many.instance_count = LAMPS.size()
	for i in LAMPS.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, LAMPS[i]))
	_lamps = MultiMeshInstance3D.new()
	_lamps.multimesh = many
	_lamps.material_override = _glow
	_lamps.visible = false
	_lamps.visibility_range_end = FAR_VIEW
	_lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lamps)


func is_loaded() -> bool:
	return _model != null


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var away := camera.global_position.distance_to(global_position)
	if _is_asked:
		_receive()
	elif _model == null and away < LOAD_AT:
		_is_asked = true
		for file: String in ["base.glb", "rafale.glb"]:
			ResourceLoader.load_threaded_request(DIR + file)
	elif _model and away > LOAD_AT + 60.0:
		_model.queue_free()
		_model = null


func _receive() -> void:
	for file: String in ["base.glb", "rafale.glb"]:
		if ResourceLoader.load_threaded_get_status(DIR + file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	_is_asked = false
	_model = Node3D.new()
	var yard: Node3D = (ResourceLoader.load_threaded_get(DIR + "base.glb") as PackedScene).instantiate()
	_model.add_child(yard)
	for part: MeshInstance3D in yard.find_children("*", "MeshInstance3D", true, false):
		var is_far := part.name.begins_with("big") or part.name == "ground"
		part.lod_bias = 0.6
		part.visibility_range_end = FAR_VIEW if is_far else NEAR_VIEW
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part.name.begins_with("big") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part.name == "ground":
			part.position.y = RISE
	_add_monument()
	add_child(_model)


## A fighter on a slanted pillar beside the gate.
func _add_monument() -> void:
	var jet: Node3D = (ResourceLoader.load_threaded_get(DIR + "rafale.glb") as PackedScene).instantiate()
	jet.transform = Transform3D(Basis.from_euler(Vector3(-0.32, PI, 0.22)), MONUMENT + Vector3.UP * 5.2)
	_model.add_child(jet)
	for part: MeshInstance3D in jet.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 260.0
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.55, 0.54, 0.5)
	concrete.roughness = 0.95
	for block: Array in [[Vector3(5.0, 1.6, 5.0), -0.4, 0.0], [Vector3(3.4, 0.5, 3.4), 0.6, 0.0], [Vector3(0.7, 6.0, 1.5), 3.2, -0.12]]:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		part.mesh.size = block[0]
		part.mesh.material = concrete
		part.position = MONUMENT + Vector3.UP * block[1]
		part.rotation.x = block[2]
		part.visibility_range_end = 260.0
		_model.add_child(part)
