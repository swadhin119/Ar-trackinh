class_name Lake
extends MeshInstance3D
## The lake in the middle of the ring road. Made by tools/build_world.py; knee- to chest-deep.

const PATH := "res://world/terrain/lake.bin"
const CELLS := 48

## x, z, reach (half the side of the square around it) and water level.
static var place: PackedFloat32Array


func _ready() -> void:
	place = Terrain.load_floats(PATH)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * place[2] * 2.0
	plane.subdivide_width = CELLS
	plane.subdivide_depth = CELLS
	mesh = plane
	position = Vector3(place[0], place[3], place[1])
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	material_override = make_water(terrain, place[3])
	add_to_group(&"water")


## The look of water at some height. DayNight keeps its colours up to date (group "water").
static func make_water(terrain: Terrain, height: float) -> ShaderMaterial:
	var water := ShaderMaterial.new()
	water.shader = preload("res://world/lake/water.gdshader")
	water.set_shader_parameter(&"heights", terrain.height_texture)
	water.set_shader_parameter(&"noise", preload("res://world/terrain/textures/clouds.png"))
	water.set_shader_parameter(&"level", height)
	return water


## Metres of water above the ground at a place, 0 on land.
static func depth_at(terrain: Terrain, x: float, z: float) -> float:
	if place.is_empty() or maxf(absf(x - place[0]), absf(z - place[1])) > place[2]:
		return 0.0
	return maxf(place[3] - terrain.height_at(x, z), 0.0)
