class_name Region
extends StaticBody3D
## A group of buildings made by tools/import_lands.py: DIR/file.glb with DIR/file.png (a picture with one
## layer per material) and DIR/file_solid.bin. All of it is loaded in the background when the camera
## comes near, and given up when it is far away.

const DIR := "res://world/lands/"
## Parts called "spin..." turn about their z axis: radians per second, if not 1.1.
const SPIN := {"spinwheel": 0.1}

## Cities whose windows are lit at night and mirror their skyline.
const GLASS: Array[String] = ["sagar", "madrid"]

var file := ""
var load_at := 900.0
## Parts called "..._small" and "props..." are seen up to here.
var near_view := 330.0
## Other models that stand here: [path, transform, size of a box to bump into or null, visible up to]
var guests: Array[Array] = []
var material: ShaderMaterial
var cut_material: ShaderMaterial

var night := 0.0:
	set(value):
		night = value
		for each: ShaderMaterial in [material, cut_material]:
			if each:
				each.set_shader_parameter(&"night", night)

var _model: Node3D
var _spinning: Array[Node3D] = []
var _walls: CollisionShape3D
var _picture := ""
var _is_asked := false
var _middle := Vector3.INF
var _faces := ConcavePolygonShape3D.new()
var _task := -1
var _box: AABB  # around all that is solid


func _ready() -> void:
	add_to_group(&"night_lights")
	add_to_group(&"regions")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_picture = DIR + file + (".webp" if ResourceLoader.exists(DIR + file + ".webp") else ".png")
	var data := Terrain.load_floats(DIR + file + "_solid.bin")
	var box := AABB(Vector3(data[0], data[1], data[2]), Vector3.ZERO)
	for i in range(0, data.size() - 2, 27):
		box = box.expand(Vector3(data[i], data[i + 1], data[i + 2]))
	_box = box


func is_loaded() -> bool:
	return _model != null


## Metres from a place to the outline of the region, seen from above.
func distance(where: Vector3) -> float:
	var local := where - global_position
	return Vector2(maxf(maxf(_box.position.x - local.x, local.x - _box.end.x), 0.0), maxf(maxf(_box.position.z - local.z, local.z - _box.end.z), 0.0)).length()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var away := distance(camera.global_position)
	if _spinning:
		var time := Time.get_ticks_msec() / 1000.0
		for part in _spinning:
			part.rotation.z = fmod(time * SPIN.get(part.name, 1.1), TAU)
	if _is_asked:
		_receive()
	elif _model == null and away < load_at * 0.5:
		_is_asked = true
		ResourceLoader.load_threaded_request(DIR + file + ".glb")
		ResourceLoader.load_threaded_request(_picture)
		for guest in guests:
			ResourceLoader.load_threaded_request(guest[0])
		_task = WorkerThreadPool.add_task(_read_faces)
	elif _model and away > load_at * 0.5 + 80.0:
		_spinning.clear()
		_model.queue_free()
		_model = null
		_walls.queue_free()
		_walls = null
		material = null
		cut_material = null


func _read_faces() -> void:
	var data := Terrain.load_floats(DIR + file + "_solid.bin")
	var corners := PackedVector3Array()
	corners.resize(data.size() / 3)
	for i in corners.size():
		corners[i] = Vector3(data[i * 3], data[i * 3 + 1], data[i * 3 + 2])
	_faces = ConcavePolygonShape3D.new()
	_faces.backface_collision = true
	_faces.set_faces(corners)


func _receive() -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	for path: String in [DIR + file + ".glb", _picture]:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	for guest in guests:
		if ResourceLoader.load_threaded_get_status(guest[0]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	WorkerThreadPool.wait_for_task_completion(_task)
	_is_asked = false
	_walls = CollisionShape3D.new()
	_walls.shape = _faces
	add_child(_walls)
	material = ShaderMaterial.new()
	material.shader = preload("res://world/lands/region_glass.gdshader") if file in GLASS else preload("res://world/lands/region.gdshader")
	material.set_shader_parameter(&"layers", ResourceLoader.load_threaded_get(_picture))
	if file in GLASS:
		material.set_shader_parameter(&"skyline", load(DIR + "skyline_%s.webp" % file))
	cut_material = material.duplicate()
	cut_material.shader = preload("res://world/lands/region_cut.gdshader")
	night = night
	_model = (ResourceLoader.load_threaded_get(DIR + file + ".glb") as PackedScene).instantiate()
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with("spin"):
			_spinning.append(part)
		for surface in part.mesh.get_surface_count():
			var is_cut := (part.mesh as ArrayMesh).surface_get_material(surface).resource_name == "cut"
			part.set_surface_override_material(surface, cut_material if is_cut else material)
		var is_small := part.name.ends_with("_small") or part.name.begins_with("props")
		part.visibility_range_end = near_view + part.get_aabb().size.length() * 0.5 if is_small else load_at + 200.0
		part.lod_bias = 0.7
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_model)
	for guest in guests:
		var scene := ResourceLoader.load_threaded_get(guest[0]) as PackedScene
		var place: Node3D = scene.instantiate()
		place.transform = guest[1]
		_model.add_child(place)
		for part: MeshInstance3D in place.find_children("*", "MeshInstance3D", true, false):
			part.visibility_range_end = guest[3]
			part.lod_bias = 0.6
		if guest[2]:
			var body := StaticBody3D.new()
			for each: AABB in guest[2]:
				var shape := CollisionShape3D.new()
				shape.shape = BoxShape3D.new()
				shape.shape.size = each.size
				shape.position = each.get_center()
				body.add_child(shape)
			place.add_child(body)
