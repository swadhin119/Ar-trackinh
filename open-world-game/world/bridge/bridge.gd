class_name Bridge
extends StaticBody3D
## The bridge over the river, the only way to Kata Nagar. Made by tools/import_models.py from a
## downloaded model (see CREDITS.md): it starts at NEAR_END and leads north to the city's edge.

const NEAR_END := Vector3(56.0, 0.03, 8.0)
const LENGTH := 168.0
const HALF_WIDTH := 7.4
const DIR := "res://world/bridge/"
## Seen from the middle of the near end: middle and size of what is solid beside the deck.
const SOLID: Array[AABB] = [
	AABB(Vector3(14.0, -20.0, -103.0), Vector3(6.6, 65.0, 5.0)), AABB(Vector3(-20.6, -20.0, -103.0), Vector3(6.6, 65.0, 5.0)),
	AABB(Vector3(11.5, -20.0, -39.0), Vector3(9.0, 28.0, 11.0)), AABB(Vector3(-20.5, -20.0, -39.0), Vector3(9.0, 28.0, 11.0)),
	AABB(Vector3(11.5, -20.0, -167.0), Vector3(9.0, 28.0, 11.0)), AABB(Vector3(-20.5, -20.0, -167.0), Vector3(9.0, 28.0, 11.0)),
]


## Is a place on the bridge or on the street between it and the ring road?
static func carries(place: Vector3) -> bool:
	return absf(place.x - NEAR_END.x) < HALF_WIDTH and place.z < 24.0 and place.z > NEAR_END.z - LENGTH - 1.0


func _ready() -> void:
	position = NEAR_END
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var model := MeshInstance3D.new()
	model.mesh = load(DIR + "bridge.obj")
	for i in model.mesh.get_surface_count():
		var material := StandardMaterial3D.new()
		material.albedo_texture = load(DIR + (model.mesh as ArrayMesh).surface_get_name(i) + ".jpg")
		material.albedo_color = Color(0.42, 0.42, 0.46) if material.albedo_texture.resource_path.ends_with("road.jpg") else Color(0.8, 0.8, 0.8)
		material.roughness = 0.9
		material.metallic_specular = 0.2
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		model.set_surface_override_material(i, material)
	add_child(model)
	var deck := ConcavePolygonShape3D.new()
	var data := Terrain.load_floats(DIR + "solid.bin")
	var faces := PackedVector3Array()
	for i in range(0, data.size(), 3):
		faces.append(Vector3(data[i], data[i + 1], data[i + 2]))
	deck.backface_collision = true
	deck.set_faces(faces)
	_add(deck, Transform3D.IDENTITY)
	for box in SOLID:
		_add_box(box.size, Transform3D(Basis(), box.get_center()))
	# Railings, and the strip between the carriageways, along the curve of the deck.
	const PIECES := 14
	for i in PIECES:
		var from := _deck_height(faces, LENGTH * i / PIECES)
		var to := _deck_height(faces, LENGTH * (i + 1) / PIECES)
		var tilt := Basis(Vector3.RIGHT, atan2(to - from, LENGTH / PIECES))
		var middle := Vector3(0.0, (from + to) / 2.0, -LENGTH * (i + 0.5) / PIECES)
		for side: float in [-1.0, 1.0]:
			_add_box(Vector3(0.6, 3.0, LENGTH / PIECES + 0.1), Transform3D(tilt, middle + Vector3(side * (HALF_WIDTH + 0.3), 1.0, 0.0)))
		_add_box(Vector3(0.7, 1.0, LENGTH / PIECES + 0.1), Transform3D(tilt, middle))


static func _deck_height(faces: PackedVector3Array, along: float) -> float:
	var down := Vector3.DOWN * 40.0
	for x: float in [3.2, 3.0, 3.6]:
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(x, 20.0, -clampf(along, 0.05, LENGTH - 0.45)), Vector3(x, 20.0, -clampf(along, 0.05, LENGTH - 0.45)) + down, faces[i], faces[i + 1], faces[i + 2])
			if hit != null:
				return hit.y
	return 0.0


func _add(shape: Shape3D, at: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	add_child(node)


func _add_box(size: Vector3, at: Transform3D) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_add(box, at)
