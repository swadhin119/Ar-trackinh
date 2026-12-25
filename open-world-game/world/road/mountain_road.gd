class_name MountainRoad
extends StaticBody3D
## The stones beside the road up the mountain. The road itself is part of the ground: see
## tools/build_world.py, which made it from a scan of a real one (CREDITS.md).

const SIZE := Vector3(0.42, 0.75, 1.5)

static var _points: PackedVector3Array


## The middle of the road, 2 m apart, from the ring road to the turning place at the top.
static func points() -> PackedVector3Array:
	if _points.is_empty():
		var data := Terrain.load_floats("res://world/terrain/mountain_road.bin")
		for i in range(0, data.size(), 3):
			_points.append(Vector3(data[i], data[i + 1], data[i + 2]))
	return _points


func _ready() -> void:
	collision_layer = 2  # ignored by the camera
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var data := Terrain.load_floats("res://world/terrain/parapets.bin")
	var box := BoxMesh.new()
	box.size = SIZE
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true  # see Plants
	many.mesh = box
	many.instance_count = data.size() / 4
	var solid := BoxShape3D.new()
	solid.size = SIZE
	for i in many.instance_count:
		var at := Transform3D(Basis(Vector3.UP, data[i * 4 + 3]), Vector3(data[i * 4], data[i * 4 + 1] + 0.25, data[i * 4 + 2]))
		many.set_instance_transform(i, at)
		many.set_instance_color(i, Color(0.85, 0.83, 0.77) if i % 2 else Color(0.75, 0.52, 0.06))
		var node := CollisionShape3D.new()
		node.shape = solid
		node.transform = at
		add_child(node)
	var stones := MultiMeshInstance3D.new()
	stones.multimesh = many
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 1.0
	stones.material_override = paint
	stones.visibility_range_end = 330.0
	stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stones)
