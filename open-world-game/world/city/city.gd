class_name City
extends Node3D
## Kata Nagar, the neon city across the river, made by tools/build_city.py. What it is built of:
## one mesh per block with its towers and signs, always there; street furniture that is loaded in the
## background only for the blocks around the camera and given up again when it leaves; and one simple
## mesh of the whole city for looking at it from far away. All of it shares one material.

const DIR := "res://world/city/"
## Level ground: x, z, width, depth. The plan is also in ui/map.gdshader and world/terrain/ground.gdshaderinc.
const AREA := Rect2(-126.0, -352.0, 312.0, 192.0)
const BLOCK := 52.0
const CROSSING := Vector2(56.0, -170.0)
const FAR_VIEW := 140.0  # from here on the simple mesh is enough
const MOOD_FROM := 48.0  # the sky takes on the colours of the city within this distance ...
const MOOD_FULL := 6.0  # ... completely here
const FLYERS := 44
const CHUNK_BYTES := 44  # per vertex, without the triangles

## Street furniture is there up to this distance.
var near_distance := 70.0

## 0 by day, 1 at night.
var night := 0.0:
	set(value):
		night = value
		for material: ShaderMaterial in [_wall, _street]:
			material.set_shader_parameter(&"night", night)


class Part:
	var name: String
	var box: AABB
	var vertices: int
	var at: int
	var size: int
	var full: int
	var node: MeshInstance3D
	var task := -1
	var mesh: ArrayMesh  # finished in the background, not yet shown


var parts: Array[Part] = []

var _wall := ShaderMaterial.new()
var _street := ShaderMaterial.new()
var _data_at := 0
var _shapes: Array[Shape3D] = []  # keeps them alive
var _flyers: MultiMeshInstance3D


func _ready() -> void:
	add_to_group(&"city")
	add_to_group(&"night_lights")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_wall.shader = preload("res://world/city/city.gdshader")
	_wall.set_shader_parameter(&"atlas", preload("res://world/city/atlas.png"))
	_street.shader = preload("res://world/city/street.gdshader")
	for material: ShaderMaterial in [_wall, _street]:
		material.set_shader_parameter(&"skyline", preload("res://world/city/skyline_kata.webp"))
	_street.set_shader_parameter(&"street", preload("res://world/city/street.png"))
	_street.set_shader_parameter(&"light_map", preload("res://world/city/glow.png"))
	_street.set_shader_parameter(&"grain", preload("res://world/terrain/textures/asphalt.jpg"))
	_street.set_shader_parameter(&"area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	var file := FileAccess.open(DIR + "city.bin", FileAccess.READ)
	var length := file.get_32()
	_data_at = 4 + length
	for entry: Dictionary in JSON.parse_string(file.get_buffer(length).get_string_from_utf8()):
		var part := Part.new()
		part.name = entry.name
		var low := Vector3(entry.low[0], entry.low[1], entry.low[2])
		part.box = AABB(low, Vector3(entry.high[0], entry.high[1], entry.high[2]) - low)
		part.vertices = entry.vertices
		part.at = entry.at
		part.size = entry.size
		part.full = entry.full
		parts.append(part)
	_add_solid()
	_add_ground()
	_add_flyers()


func _exit_tree() -> void:
	for part in parts:
		if part.task >= 0:
			WorkerThreadPool.wait_for_task_completion(part.task)
			part.task = -1


# ---------------------------------------------------------------- what is there

## Metres from a place to the city, 0 inside.
static func distance(place: Vector3) -> float:
	var end := AREA.end
	return Vector2(maxf(maxf(AREA.position.x - place.x, place.x - end.x), 0.0), maxf(maxf(AREA.position.y - place.z, place.z - end.y), 0.0)).length()


## How much the city colours the sky at a place, 0 to 1.
static func mood_at(place: Vector3) -> float:
	return smoothstep(MOOD_FROM, MOOD_FULL, distance(place)) * smoothstep(260.0, 130.0, place.y)


## The colour behind the streets, for reflections.
func set_haze(color: Color) -> void:
	for material: ShaderMaterial in [_wall, _street]:
		material.set_shader_parameter(&"haze", color)


func set_near_distance(value: float) -> void:
	near_distance = value


func near_count() -> int:
	return parts.filter(func(part: Part) -> bool: return part.name.begins_with("near") and part.node != null).size()


func is_loading() -> bool:
	return parts.any(func(part: Part) -> bool: return part.task >= 0)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var from_far := distance(eye) > FAR_VIEW
	_flyers.visible = not from_far
	var shown := false  # one new part per frame is enough
	for part in parts:
		var is_near := part.name.begins_with("near")
		if part.task >= 0:
			if shown or not WorkerThreadPool.is_task_completed(part.task):
				continue
			WorkerThreadPool.wait_for_task_completion(part.task)
			part.task = -1
			_show(part, is_near)
			shown = true
		if is_near:
			var away := _flat_distance(part.box, eye)
			if part.node == null and away < near_distance and not from_far:
				_load(part)
			elif part.node and away > near_distance + 15.0:
				part.node.queue_free()
				part.node = null
		elif part.node == null:
			_load(part)
		else:
			part.node.visible = (part.name == "far") == from_far


static func _flat_distance(box: AABB, eye: Vector3) -> float:
	return Vector3(eye.x, box.position.y, eye.z).distance_to(Vector3(clampf(eye.x, box.position.x, box.end.x), box.position.y, clampf(eye.z, box.position.z, box.end.z)))


func _load(part: Part) -> void:
	part.task = WorkerThreadPool.add_task(_build.bind(part), false, "city")


func _show(part: Part, is_near: bool) -> void:
	part.node = MeshInstance3D.new()
	part.node.mesh = part.mesh
	part.mesh = null
	part.node.material_override = _wall
	if is_near or part.name == "far":
		part.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part.node)


## Runs in the background: reads a part and turns it into a mesh.
func _build(part: Part) -> void:
	var file := FileAccess.open(DIR + "city.bin", FileAccess.READ)
	file.seek(_data_at + part.at)
	var data := file.get_buffer(part.size).decompress(part.full, FileAccess.COMPRESSION_GZIP)
	var n := part.vertices
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.slice(0, n * 12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = data.slice(n * 12, n * 24).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = data.slice(n * 24, n * 32).to_vector2_array()
	arrays[Mesh.ARRAY_TEX_UV2] = data.slice(n * 32, n * 40).to_vector2_array()
	arrays[Mesh.ARRAY_CUSTOM0] = data.slice(n * 40, n * CHUNK_BYTES)
	arrays[Mesh.ARRAY_INDEX] = data.slice(n * CHUNK_BYTES).to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	part.mesh = mesh


# ---------------------------------------------------------------- building

func _add_solid() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var data := Terrain.load_floats(DIR + "solid.bin")
	for i in range(0, data.size(), 6):
		var low := Vector3(data[i], data[i + 1], data[i + 2])
		var high := Vector3(data[i + 3], data[i + 4], data[i + 5])
		var box := BoxShape3D.new()
		box.size = high - low
		_shapes.append(box)
		PhysicsServer3D.body_add_shape(body.get_rid(), box.get_rid(), Transform3D(Basis(), (low + high) / 2.0))


## The level ground, and the street between the ring road and the bridge.
func _add_ground() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var end := AREA.end
	var middle := func(x: float, z: float) -> Vector2: return (Vector2(x, z) - CROSSING) / BLOCK + Vector2(0.5, 0.5)
	_quad(tool, [Vector3(AREA.position.x, 0, AREA.position.y), Vector3(end.x, 0, AREA.position.y), Vector3(end.x, 0, end.y), Vector3(AREA.position.x, 0, end.y)],
			[middle.call(AREA.position.x, AREA.position.y), middle.call(end.x, AREA.position.y), middle.call(end.x, end.y), middle.call(AREA.position.x, end.y)])
	# Only the part of the picture between two crossings, again and again.
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	var z := Bridge.NEAR_END.z
	var stop := Road.point(Road.nearest_s(Vector3(CROSSING.x, 0, end.y), 0)).z - Road.HALF_WIDTH + 0.7
	while z < stop:
		var next := minf(z + 2.0, stop)
		var v := 0.5 + (12.0 + fposmod(z - Bridge.NEAR_END.z, 28.0)) / BLOCK
		var corners: Array[Vector3] = []
		for corner: Vector2 in [Vector2(-8, z), Vector2(8, z), Vector2(8, next), Vector2(-8, next)]:
			corners.append(Vector3(CROSSING.x + corner.x, terrain.height_at(CROSSING.x + corner.x, corner.y) + 0.03, corner.y))
		var last := v + (next - z) / BLOCK
		var left := 0.5 - 8.0 / BLOCK
		_quad(tool, corners, [Vector2(left, v), Vector2(1.0 - left, v), Vector2(1.0 - left, last), Vector2(left, last)])
		z = next
	var ground := MeshInstance3D.new()
	ground.mesh = tool.commit()
	ground.material_override = _street
	ground.position.y = 0.03
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


func _quad(tool: SurfaceTool, corners: Array, uvs: Array) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.set_uv(uvs[i])
		tool.add_vertex(corners[i])


func _add_flyers() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 7
	var body := BoxMesh.new()
	body.size = Vector3(1.9, 0.8, 4.6)
	body.subdivide_height = 1
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true  # see Plants
	many.use_custom_data = true
	many.mesh = body
	many.instance_count = FLYERS
	for i in FLYERS:
		var along_x := i % 2 == 0
		var way := 1.0 if chance.randf() < 0.5 else -1.0
		var street := chance.randi() % (4 if along_x else 6)
		var place := Vector3(AREA.get_center().x, 0.0, CROSSING.y - street * BLOCK + way * 3.0) if along_x else Vector3(-100.0 + street * BLOCK - way * 3.0, 0.0, AREA.get_center().y)
		place.y = 17.0 + 6.0 * (chance.randi() % 8) + chance.randf()
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, (PI / 2.0 if along_x else 0.0) + (0.0 if way > 0.0 else PI)), place))
		many.set_instance_color(i, Color.WHITE)
		many.set_instance_custom_data(i, Color(chance.randf(), chance.randf(), 0.44 if along_x else 0.34, chance.randf()))
	_flyers = MultiMeshInstance3D.new()
	_flyers.multimesh = many
	_flyers.material_override = ShaderMaterial.new()
	(_flyers.material_override as ShaderMaterial).shader = preload("res://world/city/flyers.gdshader")
	_flyers.custom_aabb = AABB(Vector3(AREA.position.x - 70.0, 10.0, AREA.position.y - 80.0), Vector3(AREA.size.x + 140.0, 60.0, AREA.size.y + 160.0))
	_flyers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flyers)
