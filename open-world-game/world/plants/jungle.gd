class_name Jungle
extends MultiMeshInstance3D
## The undergrowth of the jungle: tall grass and broad leaves on a square that travels with the camera, like
## world/grass. It only exists within the jungle, where the grass of the valley is not drawn.

const AREA := Rect2(2050.0, 262.0, 1400.0, 690.0)
const EXTENT := 52.0
const CLUMPS := 1700


var _amount := 1.0


## 0 outside, 1 well within the jungle.
static func depth(x: float, z: float) -> float:
	var inside := minf(minf(x - AREA.position.x, AREA.end.x - x), minf(z - AREA.position.y, AREA.end.y - z))
	return smoothstep(-15.0, 45.0, inside)


## Share of the clumps in use, see world/grass/grass.gd.
func set_amount(amount: float) -> void:
	_amount = amount
	multimesh.visible_instance_count = int(CLUMPS * amount)
	material_override.set_shader_parameter(&"extent", EXTENT * sqrt(maxf(amount, 0.01)))


func _ready() -> void:
	add_to_group(&"grass")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lands: Lands = (get_tree().get_first_node_in_group(&"terrain") as Terrain).lands
	var look := ShaderMaterial.new()
	look.shader = preload("res://world/plants/undergrowth.gdshader")
	look.set_shader_parameter(&"heights", lands.height_texture)
	look.set_shader_parameter(&"road_distance", lands.material.get_shader_parameter(&"road_distance"))
	look.set_shader_parameter(&"ground_map", lands.material.get_shader_parameter(&"ground_map"))
	look.set_shader_parameter(&"area", Vector4(AREA.position.x, AREA.position.y, AREA.end.x, AREA.end.y))
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _clump(dice)
	multimesh.instance_count = CLUMPS
	for i in CLUMPS:
		var size := dice.randf_range(0.6, 1.35)
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * size),
				Vector3(dice.randf() * EXTENT, 0.0, dice.randf() * EXTENT)))
	material_override = look
	custom_aabb = AABB(Vector3(AREA.position.x, -40.0, AREA.position.y), Vector3(AREA.size.x, 200.0, AREA.size.y)).grow(30.0)
	visible = false


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		var at := camera.global_position
		visible = AREA.grow(EXTENT * 0.6).has_point(Vector2(at.x, at.z)) and _amount > 0.0 and at.y < 130.0


## uv.x: 0 for grass, 1 for a leaf; uv.y: from the root to the tip.
func _clump(dice: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(at: Vector3, normal: Vector3, uv: Vector2) -> void:
		tool.set_normal(normal)
		tool.set_uv(uv)
		tool.add_vertex(at)
	for i in 11:
		var out := Vector3.BACK.rotated(Vector3.UP, dice.randf() * TAU)
		var side := out.cross(Vector3.UP) * 0.014
		var root := out * dice.randf_range(0.0, 0.32)
		var high := dice.randf_range(0.28, 0.62)
		var bend := root + out * high * 0.18 + Vector3.UP * high * 0.65
		var tip := root + out * high * 0.55 + Vector3.UP * high
		for each: Array in [[root - side, 0.0], [root + side, 0.0], [bend + side * 0.8, 0.6], [root - side, 0.0], [bend + side * 0.8, 0.6], [bend - side * 0.8, 0.6], [bend - side * 0.8, 0.6], [bend + side * 0.8, 0.6], [tip, 1.0]]:
			corner.call(each[0], (Vector3.UP + out * 0.4).normalized(), Vector2(0.0, each[1]))
	for i in 6:
		var out := Vector3.BACK.rotated(Vector3.UP, i * TAU / 6.0 + dice.randf() * 0.7)
		var side := out.cross(Vector3.UP)
		var long := dice.randf_range(0.35, 0.7)
		var root := Vector3(0.0, 0.03, 0.0)
		var middle := out * long * 0.5 + Vector3.UP * long * 0.62
		var tip := out * long * 1.15 + Vector3.UP * long * 0.42
		var wide := long * 0.14
		for way: float in [-1.0, 1.0]:  # two halves, folded along the middle
			var edge := middle + side * wide * way + Vector3.UP * 0.035
			var normal := (Vector3.UP - side * way * 0.35 + out * 0.2).normalized()
			corner.call(root, normal, Vector2(1.0, 0.1))
			corner.call(edge, normal, Vector2(1.0, 0.75))
			corner.call(middle, normal, Vector2(1.0, 0.45))
			corner.call(middle, normal, Vector2(1.0, 0.45))
			corner.call(edge, normal, Vector2(1.0, 0.75))
			corner.call(tip, normal, Vector2(1.0, 1.0))
	return tool.commit()
