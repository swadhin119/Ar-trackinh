extends MultiMeshInstance3D
## Grass tufts on a square that travels with the camera. The shader wraps every tuft around the
## camera and sets it on the ground, so the whole world is covered by one small set of tufts.

@export var tufts := 7000

## Flowers instead of grass: a few stand in patches here and there.
@export var flowers := false

const EXTENT := 44.0
## Beyond the tunnel the weakest phones (preset Low) do without: there is more to see at once.
const LANDS_FROM := 0.25

var _amount := 1.0
var _here: ShaderMaterial
var _there := ShaderMaterial.new()


## Share of the tufts in use. Fewer tufts cover a smaller square, equally thick.
func set_amount(amount: float) -> void:
	_amount = amount
	visible = amount > 0.0
	if _here == null:
		return
	multimesh.visible_instance_count = int(multimesh.instance_count * amount)
	for look: ShaderMaterial in [_here, _there]:
		look.set_shader_parameter(&"extent", EXTENT * sqrt(amount))


## The same tufts stand in the valley and beyond the tunnel; only what they read is another. The jungle and the
## streets of the city do without.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		var at := camera.global_position
		var far := at.x > Terrain.HALF
		if far != (material_override == _there):
			material_override = _there if far else _here
		visible = _amount > (LANDS_FROM if far else 0.0) and at.y < 190.0 and not (far and (Jungle.depth(at.x, at.z) > 0.95 or Lands.city_distance(at.x, at.z) == 0.0))


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29 if flowers else 11
	if flowers:
		material_override = preload("res://world/grass/grass.tres").duplicate()
		material_override.set_shader_parameter(&"is_flower", true)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _flower() if flowers else _tuft(rng)
	multimesh.instance_count = tufts
	for i in tufts:
		var size := rng.randf_range(0.7, 1.5)
		multimesh.set_instance_transform(i, Transform3D(
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.7, 1.2), size)),
				Vector3(rng.randf() * EXTENT, 0.0, rng.randf() * EXTENT)))
	custom_aabb = AABB(Vector3(-600, -50, -1100), Vector3(4300, 500, 4300))
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	_here = material_override
	_here.set_shader_parameter(&"heights", terrain.height_texture)
	_there.shader = preload("res://world/grass/grass_lands.gdshader")
	_there.set_shader_parameter(&"is_flower", flowers)
	if terrain.lands:
		_there.set_shader_parameter(&"heights", terrain.lands.height_texture)
		for name: StringName in [&"normals", &"road_distance", &"ground_map"]:
			_there.set_shader_parameter(name, terrain.lands.material.get_shader_parameter(name))
	set_amount(_amount)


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


func _flower() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(at: Vector3, uv: Vector2) -> void:
		tool.set_uv(uv)
		tool.set_normal(Vector3.UP)
		tool.add_vertex(at)
	for stem in 3:
		var foot := Vector3(0.09, 0.0, 0.0).rotated(Vector3.UP, stem * 2.1) * (0.5 + stem * 0.7)
		var top := foot * 1.5 + Vector3.UP * (0.2 + 0.05 * stem)
		corner.call(foot - Vector3(0.006, 0, 0), Vector2(0.5, 0.0))
		corner.call(foot + Vector3(0.006, 0, 0), Vector2(0.5, 0.0))
		corner.call(top, Vector2(0.5, 0.6))
		for petal in 5:  # uv.x above 0.75: petal, above 1.5: its middle
			var a := petal * TAU / 5.0
			var out := Vector3(cos(a), 0.35, sin(a)) * 0.042
			var side := Vector3(-sin(a), 0.0, cos(a)) * 0.022
			corner.call(top, Vector2(2.0, 1.0))
			corner.call(top + out + side, Vector2(1.0, 1.0))
			corner.call(top + out - side, Vector2(1.0, 1.0))
	return tool.commit()
