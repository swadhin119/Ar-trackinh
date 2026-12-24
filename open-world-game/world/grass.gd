extends MultiMeshInstance3D
## Scatters grass tufts over a square, leaving the given ground rectangles bare.

@export var tufts := 5000
@export var extent := 22.0
## Areas without grass, in world x/z.
@export var bare: Array[Rect2] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var places: Array[Transform3D] = []
	for i in tufts:
		var spot := Vector2(rng.randf_range(-extent, extent), rng.randf_range(-extent, extent))
		if bare.any(func(r: Rect2) -> bool: return r.has_point(spot + Vector2(global_position.x, global_position.z))):
			continue
		var size := rng.randf_range(0.6, 1.3)
		places.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.7, 1.2), size)),
				Vector3(spot.x, 0.0, spot.y)))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _tuft(rng)
	multimesh.instance_count = places.size()
	for i in places.size():
		multimesh.set_instance_transform(i, places[i])


func _tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var root := Vector3(rng.randf_range(-0.16, 0.16), 0.0, rng.randf_range(-0.16, 0.16))
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * 0.007
		var tip := root + Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(0.07, 0.17), rng.randf_range(-0.06, 0.06))
		for corner: Array in [[root - side, 0.0], [root + side, 0.0], [tip, 1.0]]:
			tool.set_uv(Vector2(0.5, corner[1]))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(corner[0])
	return tool.commit()
