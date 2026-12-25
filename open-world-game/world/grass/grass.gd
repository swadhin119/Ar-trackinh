extends MultiMeshInstance3D
## Grass tufts on a square that travels with the camera. The shader wraps every tuft around the
## camera and sets it on the ground, so the whole world is covered by one small set of tufts.

@export var tufts := 7000

const EXTENT := 44.0


## Share of the tufts in use. Fewer tufts cover a smaller square, equally thick.
func set_amount(amount: float) -> void:
	visible = amount > 0.0
	multimesh.visible_instance_count = int(multimesh.instance_count * amount)
	material_override.set_shader_parameter(&"extent", EXTENT * sqrt(amount))


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _tuft(rng)
	multimesh.instance_count = tufts
	for i in tufts:
		var size := rng.randf_range(0.7, 1.5)
		multimesh.set_instance_transform(i, Transform3D(
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.7, 1.2), size)),
				Vector3(rng.randf() * EXTENT, 0.0, rng.randf() * EXTENT)))
	custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 500, 1200))
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	material_override.set_shader_parameter(&"heights", terrain.height_texture)


func _tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var root := Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2))
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * 0.009
		var tip := root + Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.08, 0.2), rng.randf_range(-0.08, 0.08))
		for corner: Array in [[root - side, 0.0], [root + side, 0.0], [tip, 1.0]]:
			tool.set_uv(Vector2(0.5, corner[1]))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(corner[0])
	return tool.commit()
