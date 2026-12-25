class_name Terrain
extends StaticBody3D
## The ground of the open world: 1024 x 1024 m around the origin, made by tools/build_world.py.
## The graphics card lifts flat grids to the height map, so nothing has to be built while loading.

const HALF := 512.0
const STEP := 2.0
const POINTS := 513
const CHUNK := 128.0
## The player cannot get past this distance from the middle.
const BORDER := 500.0
const DIR := "res://world/terrain/"

var heights: PackedFloat32Array
var height_texture: ImageTexture

@export var material: ShaderMaterial
## Cheaper look-alike for the far ground, and for all of it on weak phones.
@export var light_material: ShaderMaterial

var _levels: Array[Array] = [[], [], []]


func _enter_tree() -> void:
	add_to_group(&"terrain")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	heights = load_floats(DIR + "heights.bin")
	height_texture = ImageTexture.create_from_image(
			Image.create_from_data(POINTS, POINTS, false, Image.FORMAT_RF, heights.to_byte_array()))
	var road_distance := ImageTexture.create_from_image(
			Image.create_from_data(1024, 1024, false, Image.FORMAT_RH, FileAccess.get_file_as_bytes(DIR + "road_distance.bin")))
	for each: ShaderMaterial in [material, light_material]:
		each.set_shader_parameter(&"heights", height_texture)
		each.set_shader_parameter(&"road_distance", road_distance)
	_add_collision()
	_add_chunks()


static func load_floats(path: String) -> PackedFloat32Array:
	return FileAccess.get_file_as_bytes(path).to_float32_array()


## Height of the ground at a place, on the same triangles that are drawn and collided with.
func height_at(x: float, z: float) -> float:
	var u := clampf((x + HALF) / STEP, 0.0, POINTS - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, POINTS - 1.001)
	var i := int(u) + int(v) * POINTS
	var fu := u - floorf(u)
	var fv := v - floorf(v)
	var a := heights[i]
	var b := heights[i + 1]
	var c := heights[i + POINTS]
	var d := heights[i + POINTS + 1]
	if fu + fv < 1.0:
		return a + (b - a) * fu + (c - a) * fv
	return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)


## Distances at which the ground gets coarser.
func set_detail(near: float, far: float) -> void:
	var ends := [near, far, 0.0]
	for level in 3:
		for chunk: MeshInstance3D in _levels[level]:
			chunk.visibility_range_begin = 0.0 if level == 0 else ends[level - 1]
			chunk.visibility_range_end = ends[level]


## `full` is the ground close by with all its textures; `shadow_distance` is 0 without real shadows.
func set_look(full: bool, shadow_distance: float) -> void:
	for chunk: MeshInstance3D in _levels[0]:
		chunk.material_override = material if full else light_material
	for each: ShaderMaterial in [material, light_material]:
		each.set_shader_parameter(&"shadow_distance", shadow_distance)


func _physics_process(_delta: float) -> void:
	# Safety net: nobody falls out of the world.
	for person: Node3D in get_tree().get_nodes_in_group(&"people"):
		var ground := height_at(person.global_position.x, person.global_position.z)
		if person.global_position.y < ground - 3.0:
			person.global_position.y = ground + 1.0
			person.reset_physics_interpolation()


func _add_collision() -> void:
	# The shape has 1 m cells and is scaled evenly to 2 m ones.
	var map := HeightMapShape3D.new()
	map.map_width = POINTS
	map.map_depth = POINTS
	var halved := heights.duplicate()
	for i in halved.size():
		halved[i] /= STEP
	map.map_data = halved
	var shape := CollisionShape3D.new()
	shape.shape = map
	shape.scale = Vector3.ONE * STEP
	add_child(shape)
	var border := StaticBody3D.new()
	border.collision_layer = 2  # ignored by the camera
	for side in 4:
		var wall := CollisionShape3D.new()
		var plane := WorldBoundaryShape3D.new()
		plane.plane = Plane(Vector3.FORWARD.rotated(Vector3.UP, side * PI / 2.0), -BORDER)
		wall.shape = plane
		border.add_child(wall)
	add_child(border)


func _add_chunks() -> void:
	var grids := [_grid(64), _grid(32), _grid(16)]
	var per_side := int(HALF * 2.0 / CHUNK)
	var points := int(CHUNK / STEP)
	for cz in per_side:
		for cx in per_side:
			var low := INF
			var high := -INF
			for j in range(0, points + 1, 2):
				for i in range(0, points + 1, 2):
					var h := heights[(cz * points + j) * POINTS + cx * points + i]
					low = minf(low, h)
					high = maxf(high, h)
			for level in 3:
				var chunk := MeshInstance3D.new()
				chunk.mesh = grids[level]
				chunk.material_override = material if level == 0 else light_material
				chunk.position = Vector3(cx * CHUNK - HALF, 0.0, cz * CHUNK - HALF)
				chunk.custom_aabb = AABB(Vector3(0.0, low - 6.0, 0.0), Vector3(CHUNK, high - low + 12.0, CHUNK))
				chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_levels[level].append(chunk)
				add_child(chunk)
	set_detail(160.0, 340.0)


## A flat square with a skirt (y = -1) around it that hides gaps between levels of detail.
func _grid(cells: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var size := cells + 3
	for j in size:
		for i in size:
			var x := clampi(i - 1, 0, cells)
			var z := clampi(j - 1, 0, cells)
			var skirt := x != i - 1 or z != j - 1
			vertices.append(Vector3(x * CHUNK / cells, -1.0 if skirt else 0.0, z * CHUNK / cells))
	for j in size - 1:
		for i in size - 1:
			var a := j * size + i
			indices.append_array([a, a + 1, a + size, a + 1, a + size + 1, a + size])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
