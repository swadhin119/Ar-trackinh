class_name Plants
extends Node3D
## Trees and rocks. Near trees are real models, picked anew while the player moves; all others are
## flat pictures that always face the camera. The two cross-fade around `near_distance`.

const CELL := 128.0
const FLOATS := 6  # x, y, z, turn, scale, kind
const FADE := 5.0
const REFRESH := 4.0  # metres the camera moves between two picks
const TREE_LAYER := 2  # solid for characters, ignored by the camera
const VISUAL_LAYER := 2  # lets lamps inside houses leave out the trees

@export_file var path := "res://world/terrain/plants.bin"
## Beyond this distance not even their pictures are drawn; 0: no end.
@export var visible_distance := 0.0
## Trunks and rocks become solid only around the player.
@export var solid_when_near := false
@export var tree_meshes: Array[Mesh] = []
## Fewer, larger leaves: for weak phones, and to cast the shadows of the full trees.
@export var light_tree_meshes: Array[Mesh] = []
@export var tree_materials: Array[ShaderMaterial] = []
@export var bark: Material
## Kinds from here on are not solid.
@export var soft_kinds_from := 100
@export var rock_mesh: Mesh
@export var rock_material: Material
@export var picture_material: ShaderMaterial

var near_distance := 45.0

## Where nothing may grow, because something was built there: x, z, radius.
static var clearings: Array[Vector3] = []

var _kinds := 2  # of trees; the kind after them is rock
var _data: PackedFloat32Array
## Cell -> indices of the trees in it
var _trees := {}
var _near: Array[MultiMeshInstance3D] = []
var _shadows: Array[MultiMeshInstance3D] = []
## Per kind: the full and the light model
var _models: Array[Array] = []
var _rocks: Array[MultiMeshInstance3D] = []
var _picked_at := Vector3.INF
var _trunk := CylinderShape3D.new()
var _stone: Shape3D
## Cell -> its pictures for the distance
var _far := {}
var _rock_cells := {}
## [indices, body] with one shape for each index
var _solids: Array[Array] = []
## Index -> size of what was cut down
var _cut := {}
var _waiting: Array[Array] = []  # [cell, indices, are they rocks]


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_kinds = tree_meshes.size()
	_data = Terrain.load_floats(path)
	var rocks := {}
	for i in _data.size() / FLOATS:
		if _is_cleared(_data[i * FLOATS], _data[i * FLOATS + 2]):
			continue
		var cell := _cell(_data[i * FLOATS], _data[i * FLOATS + 2])
		var group: Dictionary = rocks if int(_data[i * FLOATS + 5]) == _kinds else _trees
		if not group.has(cell):
			group[cell] = PackedInt32Array()
		group[cell].append(i)
	for kind in _kinds:
		_models.append([_prepare(tree_meshes[kind], kind), _prepare(light_tree_meshes[kind], kind)])
		_near.append(_add_many(_models[kind][0], PackedInt32Array()))
		_shadows.append(_add_many(_models[kind][1], PackedInt32Array()))
		_shadows[kind].multimesh = _near[kind].multimesh.duplicate()
		_shadows[kind].multimesh.mesh = _models[kind][1]
		_near[kind].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadows[kind].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for many: MultiMeshInstance3D in [_near[kind], _shadows[kind]]:
			many.layers = 1 << (VISUAL_LAYER - 1)
	var quad := QuadMesh.new()
	quad.material = picture_material
	for cell: Vector2i in _trees:
		var far := _add_many(quad, _trees[cell])
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.custom_aabb = _bounds(_trees[cell], 14.0)
		_far[cell] = [far, _trees[cell]]
		if visible_distance > 0.0:
			far.visibility_range_end = visible_distance
	for cell: Vector2i in rocks:
		var many := _add_many(rock_mesh, rocks[cell])
		many.material_override = rock_material
		many.custom_aabb = _bounds(rocks[cell], 4.0)
		_rocks.append(many)
		_rock_cells[cell] = [many, rocks[cell]]
	_add_solids(rocks)
	set_near_distance(near_distance)


## Takes away what grows within a circle (x, z, radius).
func cut(spot: Vector3) -> void:
	var changed := {}
	for group: Dictionary in [_far, _rock_cells]:
		for cell: Vector2i in group:
			var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
			if middle.distance_to(Vector2(spot.x, spot.y)) > spot.z + CELL * 0.75:
				continue
			for i: int in group[cell][1]:
				if Vector2(_data[i * FLOATS] - spot.x, _data[i * FLOATS + 2] - spot.y).length_squared() < spot.z * spot.z and _data[i * FLOATS + 4] > 0.0:
					_cut[i] = _data[i * FLOATS + 4]
					_data[i * FLOATS + 4] = 0.0
					changed[i] = true
	_redraw(changed)


## Brings back what was cut there, except on the player's own land.
func grow(spot: Vector3) -> void:
	var changed := {}
	for i: int in _cut:
		var x := _data[i * FLOATS]
		var z := _data[i * FLOATS + 2]
		if Vector2(x - spot.x, z - spot.y).length_squared() < spot.z * spot.z and not _is_cleared(x, z):
			_data[i * FLOATS + 4] = _cut[i]
			changed[i] = true
	for i: int in changed:
		_cut.erase(i)
	_redraw(changed)


func _redraw(changed: Dictionary) -> void:
	if changed.is_empty():
		return
	for group: Dictionary in [_far, _rock_cells]:
		for part: Array in group.values():
			for i: int in part[1]:
				if changed.has(i):
					_fill((part[0] as MultiMeshInstance3D).multimesh, part[1])
					break
	for part in _solids:
		for k in (part[0] as PackedInt32Array).size():
			if changed.has(part[0][k]):
				PhysicsServer3D.body_set_shape_disabled((part[1] as StaticBody3D).get_rid(), k, _data[part[0][k] * FLOATS + 4] == 0.0)
	_picked_at = Vector3.INF


static func _is_cleared(x: float, z: float) -> bool:
	for bank in BankSites.PLACES:
		if absf(bank.at.x - x) < 17.0 and absf(bank.at.y - z) < 17.0:
			return true
	if BazaarSites.covers(x, z):
		return true
	for spot in clearings:
		if Vector2(spot.x - x, spot.y - z).length_squared() < spot.z * spot.z:
			return true
	return false


func _prepare(source: Mesh, kind: int) -> ArrayMesh:
	var mesh := source.duplicate() as ArrayMesh
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, bark if mesh.surface_get_name(surface) == "bark" else (tree_materials[1] if mesh.surface_get_name(surface) == "fronds" else tree_materials[kind]))
	return mesh


## `full` trees have all their leaves. Without real shadows nothing is spent on casting them.
func set_look(full: bool, shadows: bool) -> void:
	for kind in _kinds:
		_near[kind].multimesh.mesh = _models[kind][0 if full else 1]
		_shadows[kind].visible = shadows
	_picked_at = Vector3.INF


func set_near_distance(distance: float) -> void:
	near_distance = distance
	picture_material.set_shader_parameter(&"near_distance", distance)
	for material in tree_materials + [bark as ShaderMaterial]:
		material.set_shader_parameter(&"near_distance", distance)
	for many in _rocks:
		many.visibility_range_end = distance * 4.0 + CELL
	_picked_at = Vector3.INF


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(_picked_at) > REFRESH:
		_picked_at = camera.global_position
		if visible_distance == 0.0 or _picked_at.x > Terrain.HALF - 100.0:
			_pick()
	if _waiting and _picked_at.is_finite() and Engine.get_process_frames() % 4 == 0:
		_add_near_solids()


func _pick() -> void:
	var reach := near_distance + FADE + REFRESH
	var picked: Array[PackedInt32Array] = []
	for kind in _kinds:
		picked.append(PackedInt32Array())
	var from := _cell(_picked_at.x - reach, _picked_at.z - reach)
	var to := _cell(_picked_at.x + reach, _picked_at.z + reach)
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			for i: int in _trees.get(Vector2i(x, z), PackedInt32Array()):
				var o := i * FLOATS
				var place := Vector3(_data[o], _data[o + 1], _data[o + 2])
				if place.distance_squared_to(_picked_at) < reach * reach:
					picked[int(_data[o + 5])].append(i)
	for kind in _kinds:
		_fill(_near[kind].multimesh, picked[kind])
		if _shadows[kind].visible:
			_fill(_shadows[kind].multimesh, picked[kind])
			_shadows[kind].custom_aabb = AABB(_picked_at, Vector3.ZERO).grow(reach + 16.0)
		_near[kind].custom_aabb = AABB(_picked_at, Vector3.ZERO).grow(reach + 16.0)


func near_count() -> int:
	var sum := 0
	for many in _near:
		sum += many.multimesh.instance_count
	return sum


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func _add_many(mesh: Mesh, indices: PackedInt32Array) -> MultiMeshInstance3D:
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.use_colors = true  # stays white; without it OpenGL turns the vertex colours black
	many.multimesh.use_custom_data = true
	many.multimesh.mesh = mesh
	_fill(many.multimesh, indices)
	add_child(many)
	return many


func _fill(multimesh: MultiMesh, indices: PackedInt32Array) -> void:
	multimesh.instance_count = indices.size()
	if indices.is_empty():
		return
	var buffer := PackedFloat32Array()
	buffer.resize(indices.size() * 20)
	var at := 0
	for i in indices:
		var o := i * FLOATS
		var turn := _data[o + 3]
		var size := _data[o + 4]
		var c := cos(turn) * size
		var s := sin(turn) * size
		buffer[at] = c
		buffer[at + 2] = s
		buffer[at + 3] = _data[o]
		buffer[at + 5] = size
		buffer[at + 7] = _data[o + 1]
		buffer[at + 8] = -s
		buffer[at + 10] = c
		buffer[at + 11] = _data[o + 2]
		for channel in 4:
			buffer[at + 12 + channel] = 1.0
		buffer[at + 16] = _data[o + 5]
		buffer[at + 17] = turn
		buffer[at + 18] = fposmod(turn * 7.31, 1.0)  # shade of green
		at += 20
	multimesh.buffer = buffer


func _bounds(indices: PackedInt32Array, height: float) -> AABB:
	var box := AABB(_place(indices[0]), Vector3.ZERO)
	for i in indices:
		box = box.expand(_place(i))
	box = box.grow(5.0)
	box.size.y += height
	return box


func _place(i: int) -> Vector3:
	return Vector3(_data[i * FLOATS], _data[i * FLOATS + 1], _data[i * FLOATS + 2])


func _add_solids(rocks: Dictionary) -> void:
	_trunk.radius = 0.3
	_trunk.height = 5.0
	if rock_mesh:
		_stone = rock_mesh.create_convex_shape(true, false)
	for group: Dictionary in [_trees, rocks]:
		for cell: Vector2i in group:
			if solid_when_near:
				_waiting.append([cell, group[cell], group == rocks])
			else:
				_add_solid(group[cell], group == rocks)


func _add_solid(indices: PackedInt32Array, are_rocks: bool) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 if are_rocks else 1 << (TREE_LAYER - 1)
	add_child(body)
	var made := PackedInt32Array()
	for i in indices:
		if not are_rocks and int(_data[i * FLOATS + 5]) >= soft_kinds_from:
			continue
		var place := Transform3D(Basis(), _place(i) + Vector3.UP * 2.4)
		if are_rocks:
			var size: float = _data[i * FLOATS + 4] if _data[i * FLOATS + 4] > 0.0 else _cut.get(i, 1.0)
			place = Transform3D(Basis(Vector3.UP, _data[i * FLOATS + 3]).scaled(Vector3.ONE * size), _place(i))
		PhysicsServer3D.body_add_shape(body.get_rid(), (_stone if are_rocks else _trunk).get_rid(), place, _data[i * FLOATS + 4] == 0.0)
		made.append(i)
	_solids.append([made, body])


## One cell per call, so that nothing stutters.
func _add_near_solids() -> void:
	for i in _waiting.size():
		var middle: Vector2 = (Vector2(_waiting[i][0]) + Vector2(0.5, 0.5)) * CELL
		if middle.distance_to(Vector2(_picked_at.x, _picked_at.z)) < CELL * 1.8:
			_add_solid(_waiting[i][1], _waiting[i][2])
			_waiting.remove_at(i)
			return
