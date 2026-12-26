class_name Blocks
extends RefCounted
## Builds a house out of boxes in code: everything of one material becomes one surface with the colours in its
## corners, so that a whole building costs a few draw calls. The solid boxes become the shapes of one body.

const TEXTURES := "res://world/house/textures/"
const METRES := 2.0  # that a picture covers

static var _materials := {}

var body := StaticBody3D.new()

var _tools := {}  # material -> SurfaceTool
var _corners := {}  # material -> how many


## plaster, inside, stone, wood, floor_wood, tiles, roof, grass, plain, shiny, glass, glow
static func material(name: StringName) -> StandardMaterial3D:
	if _materials.has(name):
		return _materials[name]
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.9
	var file := TEXTURES + ("plaster_inside" if name == &"inside" else String(name)) + ".jpg"
	if ResourceLoader.exists(file):
		look.albedo_texture = load(file)
		if name in [&"tiles", &"floor_wood", &"wood"]:
			look.roughness = 0.5
	elif name == &"shiny":
		look.metallic = 0.7
		look.roughness = 0.3
	elif name == &"glass":
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.roughness = 0.04
		look.metallic_specular = 0.8
	elif name == &"glow":
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[name] = look
	return look


## A box with its middle at `at`.
func box(look: StringName, size: Vector3, at: Vector3, color := Color.WHITE, solid := true, turn := Basis.IDENTITY) -> void:
	var half := size / 2.0
	var tool := _tool(look)
	tool.set_color(color)
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			var up := Vector3.UP if axis != 1 else Vector3.BACK
			var side := up.cross(out)
			var middle := out * half
			var a := side * half
			var b := up * half
			var place: Array[Vector3] = [middle - a + b, middle + a + b, middle + a - b, middle - a - b]
			tool.set_normal(turn * out)
			for corner in place:
				var there := at + turn * corner
				var on := (at + corner) if turn == Basis.IDENTITY else corner
				tool.set_uv(Vector2(on.dot(side), -on.dot(up)) / METRES)
				tool.add_vertex(there)
			_quad(look, tool)
	if solid:
		_solid(size, Transform3D(turn, at))


## Four corners seen from outside, clockwise.
func plate(look: StringName, corners: Array[Vector3], color := Color.WHITE) -> void:
	var tool := _tool(look)
	tool.set_color(color)
	tool.set_normal((corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized())
	var side := (corners[1] - corners[0]).normalized()
	var up := (corners[0] - corners[-1]).normalized()
	up = (up - side * up.dot(side)).normalized()
	for corner in corners:
		tool.set_uv(Vector2((corner - corners[0]).dot(side), -(corner - corners[0]).dot(up)) / METRES)
		tool.add_vertex(corner)
	if corners.size() == 4:
		_quad(look, tool)
	else:
		var first: int = _corners[look]
		for i in 3:
			tool.add_index(first + i)
		_corners[look] = first + 3


## An upright round pillar.
func pillar(look: StringName, radius: float, height: float, foot: Vector3, color := Color.WHITE, solid := true, sides := 12) -> void:
	var tool := _tool(look)
	tool.set_color(color)
	for i in sides:
		var a := Vector3.BACK.rotated(Vector3.UP, i * TAU / sides)
		var b := Vector3.BACK.rotated(Vector3.UP, (i + 1) * TAU / sides)
		var k := 0
		for corner: Vector3 in [foot + a * radius + Vector3.UP * height, foot + b * radius + Vector3.UP * height, foot + b * radius, foot + a * radius]:
			tool.set_normal(b if k in [1, 2] else a)
			tool.set_uv(Vector2((i + float(k in [1, 2])) * radius * TAU / sides, -corner.y) / METRES)
			tool.add_vertex(corner)
			k += 1
		_quad(look, tool)
	if solid:
		_solid(Vector3(radius * 1.7, height, radius * 1.7), Transform3D(Basis.IDENTITY, foot + Vector3.UP * height / 2.0))


func _tool(look: StringName) -> SurfaceTool:
	if not _tools.has(look):
		_tools[look] = SurfaceTool.new()
		(_tools[look] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		_corners[look] = 0
	return _tools[look]


func _quad(look: StringName, tool: SurfaceTool) -> void:
	var first: int = _corners[look]
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.add_index(first + i)
	_corners[look] = first + 4


func _solid(size: Vector3, there: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = BoxShape3D.new()
	node.shape.size = size
	node.transform = there
	body.add_child(node)


## What was built, to add to something.
func finish(visible_to := 400.0, shadows := true) -> StaticBody3D:
	var mesh := ArrayMesh.new()
	for look: StringName in _tools:
		(_tools[look] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(look))
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.visibility_range_end = visible_to
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.name = "Shown"
	body.add_child(shown)
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return body
