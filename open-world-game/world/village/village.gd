class_name Village
extends Node3D
## The houses along the road. Models and solid parts come from tools/build_village.py, positions
## from tools/build_world.py and tools/build_lands.py. One can walk into every house and up to the flat roofs.

const DIR := "res://world/village/"
const MATERIALS := "res://world/house/materials/"
const DESIGNS: Array[String] = ["villa", "bungalow", "cottage", "shop"]
const FLOATS := 6  # x, y, z, turn, design, colour
const COLORS: Array[Color] = [Color(1.0, 0.97, 0.92), Color(0.62, 0.86, 1.0), Color(1.0, 0.72, 0.62), Color(0.72, 1.0, 0.78), Color(1.0, 0.86, 0.5)]
const PAINTS: Array[Color] = [Color(0.75, 0.12, 0.1), Color(0.1, 0.3, 0.6), Color(0.1, 0.45, 0.2), Color(0.85, 0.45, 0.05), Color(0.4, 0.15, 0.45)]
const SHOP_NAMES: Array[String] = ["SHARMA GENERAL STORE", "HIGHWAY DHABA & STORE"]
const VISIBLE_DISTANCE := 420.0
const INSIDE_DISTANCE := 38.0  # behind the dark windows nobody misses it from farther away
const DOOR_RANGE := 1.7
const DOOR_ANGLE := deg_to_rad(-100.0)

@export_file var path := DIR + "houses.bin"

## 0 by day, 1 at night: windows shine and lamps are bright.
var night := 0.0:
	set(value):
		night = value
		_window.emission_energy_multiplier = 1.6 * night
		for lamp in _lamps:
			lamp.light_energy = lerpf(0.5, 1.5, night)

## x, y, z, turn, design and colour per house.
var places: PackedFloat32Array

var _window := StandardMaterial3D.new()
var _lamps: Array[OmniLight3D] = []
var _doors: Array[Dictionary] = []  # {leaf, center, amount, shape}
var _shapes: Array[Shape3D] = []  # keeps them alive
var _materials := {}
var _designs: Dictionary


func _ready() -> void:
	add_to_group(&"village")
	add_to_group(&"night_lights")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_window.albedo_color = Color(0.1, 0.14, 0.18, 0.72)
	_window.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_window.roughness = 0.05
	_window.metallic_specular = 0.8
	_window.emission_enabled = true
	_window.emission = Color(1.0, 0.68, 0.32)
	_designs = JSON.parse_string(FileAccess.get_file_as_string(DIR + "village.bin"))
	places = Terrain.load_floats(path)
	for i in range(0, places.size(), FLOATS):
		_add_house(places.slice(i, i + FLOATS))
	night = 0.0


func _add_house(data: PackedFloat32Array) -> void:
	var house := Node3D.new()
	house.position = Vector3(data[0], data[1], data[2])
	house.rotation.y = data[3]
	add_child(house)
	var design := DESIGNS[int(data[4])]
	var color := int(data[5])
	_add_mesh(house, design, color).visibility_range_end = VISIBLE_DISTANCE
	var inside := _add_mesh(house, design + "_inside", color)
	inside.visibility_range_end = INSIDE_DISTANCE
	inside.layers = 1 << (House.INSIDE_LAYER - 1)
	if design == "shop":
		var sign := Label3D.new()
		sign.text = SHOP_NAMES[_lamps.size() % SHOP_NAMES.size()]
		sign.font_size = 96
		sign.pixel_size = 0.0045
		sign.outline_size = 0
		sign.modulate = Color(1.0, 0.95, 0.75)
		sign.position = Vector3(0.0, 3.35, 3.235)
		sign.visibility_range_end = 90.0
		house.add_child(sign)

	var parts: Dictionary = _designs[design]
	_add_solid(house, parts.walls, parts.ramps, 1)
	_add_solid(house, parts.furniture, [], House.FURNITURE_LAYER)
	for at: Array in parts.lamps:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(at[0], at[1], at[2])
		lamp.light_color = Color(1.0, 0.84, 0.64)
		lamp.omni_range = 6.5
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = INSIDE_DISTANCE * 0.7
		lamp.distance_fade_length = 8.0
		lamp.light_cull_mask &= ~(1 << (Plants.VISUAL_LAYER - 1))
		house.add_child(lamp)
		_lamps.append(lamp)
	for door: Dictionary in parts.doors:
		_add_door(house, door)


func _add_mesh(house: Node3D, name: String, color: int) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh: ArrayMesh = load(DIR + name + ".obj")
	instance.mesh = mesh
	for surface in mesh.get_surface_count():
		instance.set_surface_override_material(surface, _material(mesh.surface_get_name(surface), color))
	house.add_child(instance)
	return instance


## Those of the hero's house, with other colours for the walls.
func _material(name: String, color: int) -> Material:
	var key := name if name not in ["plaster", "paint", "sign"] else name + str(color)
	if not _materials.has(key):
		var material: StandardMaterial3D
		match name:
			"window":
				material = _window
			"paint", "sign":
				material = StandardMaterial3D.new()
				material.albedo_color = PAINTS[color] if name == "paint" else PAINTS[color].darkened(0.45)
				material.roughness = 0.6
			"plaster":
				material = load(MATERIALS + "plaster.tres").duplicate()
				material.albedo_color = COLORS[color]
			_:
				material = load(MATERIALS + name + ".tres")
		_materials[key] = material
	return _materials[key]


func _add_solid(house: Node3D, boxes: Array, ramps: Array, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << (layer - 1)
	house.add_child(body)
	for b: Array in boxes:
		var low := Vector3(b[0], b[1], b[2])
		var high := Vector3(b[3], b[4], b[5])
		var box := BoxShape3D.new()
		box.size = (high - low).max(Vector3.ONE * 0.02)
		_shapes.append(box)
		PhysicsServer3D.body_add_shape(body.get_rid(), box.get_rid(), Transform3D(Basis(), (low + high) / 2.0))
	for ramp: Array in ramps:
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for p: Array in ramp:
			points.append(Vector3(p[0], p[1], p[2]))
		hull.points = points
		_shapes.append(hull)
		PhysicsServer3D.body_add_shape(body.get_rid(), hull.get_rid())


func _add_door(house: Node3D, data: Dictionary) -> void:
	var size := Vector3(data.size[0], data.size[1], 0.05)
	var leaf := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = load(MATERIALS + "wood.tres")
	leaf.mesh = box
	leaf.position = size / 2.0 * Vector3(1, 1, 0)
	leaf.visibility_range_end = 120.0
	var knob := MeshInstance3D.new()
	knob.mesh = BoxMesh.new()
	knob.mesh.size = Vector3(0.04, 0.16, 0.14)
	knob.mesh.material = load(MATERIALS + "metal.tres")
	knob.position = Vector3(size.x / 2.0 - 0.1, -0.05, 0.0)
	knob.visibility_range_end = 30.0
	leaf.add_child(knob)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	leaf.add_child(body)
	var frame := Node3D.new()
	frame.position = Vector3(data.at[0], data.at[1], data.at[2])
	frame.rotation.y = 0.0 if data.along == "x" else -PI / 2.0
	var hinge := Node3D.new()
	hinge.add_child(leaf)
	frame.add_child(hinge)
	house.add_child(frame)
	_doors.append({hinge = hinge, center = leaf.global_position, amount = 0.0, shape = shape})


## Doors open by themselves for anybody on foot.
func _physics_process(delta: float) -> void:
	if not visible:
		return
	var people := get_tree().get_nodes_in_group(&"people")
	for door in _doors:
		var near := false
		for person: Node3D in people:
			var offset: Vector3 = person.global_position - door.center
			near = near or (absf(offset.y) < 2.0 and Vector2(offset.x, offset.z).length() < DOOR_RANGE)
		var amount := move_toward(door.amount, 1.0 if near else 0.0, delta * 1.8)
		if amount != door.amount:
			door.amount = amount
			door.hinge.rotation.y = DOOR_ANGLE * smoothstep(0.0, 1.0, amount)
			door.shape.disabled = amount > 0.0  # never push anyone around
