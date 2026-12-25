class_name River
extends MeshInstance3D
## The river between the house and Kata Nagar. Made by tools/build_world.py; its north bank is too
## steep to climb, so that only the bridge leads across.

const PATH := "res://world/terrain/river.bin"
const STEP := 8.0
const ACROSS := 6

static var level := 0.0
static var _banks: PackedVector3Array  # x, z of the north bank, z of the south bank


static func _load() -> void:
	var data := Terrain.load_floats(PATH)
	level = data[0]
	for i in range(1, data.size(), 3):
		_banks.append(Vector3(data[i], data[i + 1], data[i + 2]))


## (z of the north bank, z of the south bank) at some x.
static func banks(x: float) -> Vector2:
	if _banks.is_empty():
		_load()
	var at := clampf((x - _banks[0].x) / STEP, 0.0, _banks.size() - 1.001)
	var bank := _banks[int(at)].lerp(_banks[int(at) + 1], at - int(at))
	return Vector2(bank.y, bank.z)


## Metres from a place to the water, 0 in it.
static func distance(place: Vector3) -> float:
	var bank := banks(place.x)
	return maxf(maxf(bank.x - place.z, place.z - bank.y), 0.0)


func _ready() -> void:
	banks(0.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in _banks.size():
		for k in ACROSS + 1:
			vertices.append(Vector3(_banks[i].x, 0.0, lerpf(_banks[i].y - 3.0, _banks[i].z + 5.0, float(k) / ACROSS)))
			normals.append(Vector3.UP)
			if i > 0 and k > 0:
				var d := i * (ACROSS + 1) + k
				var b := d - ACROSS - 1
				indices.append_array([b - 1, d - 1, d, b - 1, d, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = strip
	position.y = level
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	material_override = Lake.make_water(terrain, level)
	add_to_group(&"water")
