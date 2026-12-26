class_name HeroLook
extends RefCounted
## What the player's character wears: clothes and their colours, hair, skin, hat and glasses. A look is a
## dictionary of small numbers, kept in a file and sent to friends as bytes. The other clothes and hair are made
## by  tools/build_hero.py --wardrobe  and put on the skeleton of the hero.

const SAVE_PATH := "user://look.cfg"
const DIR := "res://characters/hero/wardrobe/"
const KEYS: Array[String] = ["outfit", "top", "bottom", "shoes", "hair", "hair_color", "skin", "hat", "hat_color", "glasses", "pattern"]
const TITLES: Dictionary[String, String] = {outfit = "Clothes", top = "Colour above", bottom = "Trousers", shoes = "Shoes", hair = "Hair", hair_color = "Hair colour", skin = "Skin", hat = "Hat", hat_color = "Hat colour", glasses = "Glasses", pattern = "Pattern"}
const OUTFITS: Array[String] = ["jacket", "tshirt", "shirt", "sweater", "suit"]
const HAIRS: Array[String] = ["own", "short", "side", "curly", "afro", "long", "bald"]
const HATS: Array[String] = ["none", "cap", "beanie", "helmet", "cowboy", "headphones", "turban", "party", "crown"]
const GLASSES: Array[String] = ["none", "black", "blue", "clear", "red", "gold", "visor"]
const PATTERNS: Array[String] = ["none", "stripes", "checks", "dots", "zigzag", "camouflage", "leopard", "flames", "tricolour", "galaxy", "gold"]
## Only for money, in the clothes shop. What is not here is free.
const PRICES := {pattern = [0, 600, 800, 900, 1200, 1800, 2500, 3500, 4000, 7000, 15000], hat = [0, 0, 0, 0, 1500, 2000, 2500, 800, 25000], glasses = [0, 0, 0, 0, 700, 5000, 9000]}
## Alpha 0: as it is.
const COLORS: Array[Color] = [Color(1, 1, 1, 0), Color(0.9, 0.9, 0.88), Color(0.05, 0.05, 0.06), Color(0.35, 0.36, 0.38), Color(0.65, 0.06, 0.06), Color(0.85, 0.35, 0.05), Color(0.9, 0.7, 0.1), Color(0.1, 0.42, 0.15),
	Color(0.05, 0.4, 0.42), Color(0.08, 0.2, 0.6), Color(0.05, 0.07, 0.2), Color(0.35, 0.12, 0.5), Color(0.85, 0.3, 0.5), Color(0.3, 0.18, 0.1), Color(0.55, 0.45, 0.3)]
const HAIR_COLORS: Array[Color] = [Color(1, 1, 1, 0), Color(0.03, 0.028, 0.03), Color(0.2, 0.1, 0.05), Color(0.42, 0.22, 0.1), Color(0.75, 0.55, 0.28), Color(0.5, 0.5, 0.52), Color(0.5, 0.06, 0.05), Color(0.08, 0.2, 0.6), Color(0.1, 0.5, 0.25)]
const SKINS: Array[Color] = [Color(0.93, 0.87, 0.84), Color(1.12, 1.08, 1.06), Color(0.8, 0.68, 0.6), Color(0.62, 0.48, 0.4), Color(0.44, 0.32, 0.26), Color(0.32, 0.225, 0.18)]
const HAIR_BRIGHT: Dictionary[String, float] = {own = 0.02, short = 0.014, side = 0.05, curly = 0.05, afro = 0.006, long = 0.028}
## How bright the pictures are above and below, for dyeing (tools: mean of the drawn parts, linear).
const USUAL: Dictionary[String, Vector2] = {jacket = Vector2(0.06, 0.116), tshirt = Vector2(0.62, 0.13), shirt = Vector2(0.09, 0.13), sweater = Vector2(0.075, 0.06), suit = Vector2(0.022, 0.022)}


static var _placed := {}  # mesh -> the same with places


static func count(key: String) -> int:
	match key:
		"outfit":
			return OUTFITS.size()
		"hair":
			return HAIRS.size()
		"hat":
			return HATS.size()
		"glasses":
			return GLASSES.size()
		"pattern":
			return PATTERNS.size()
		"skin":
			return SKINS.size()
		"hair_color":
			return HAIR_COLORS.size()
	return COLORS.size()


## The colour of a choice, or null where it has a name.
static func swatch(key: String, value: int) -> Variant:
	match key:
		"skin":
			return SKINS[value] * Color(0.8, 0.62, 0.52)
		"hair_color":
			return HAIR_COLORS[value]
		"top", "bottom", "shoes", "hat_color":
			return COLORS[value]
	return null


static func name_of(key: String, value: int) -> String:
	match key:
		"outfit":
			return ["Jacket", "T-shirt", "Striped shirt", "Sweater", "Suit"][value]
		"hair":
			return ["Classic", "Short", "Parted", "Curly", "Afro", "Long", "Bald"][value]
		"hat", "glasses", "pattern":
			var name: String = {hat = HATS, glasses = GLASSES, pattern = PATTERNS}[key][value].capitalize()
			return name if owns(key, value) else "%s  (Rs %d)" % [name, PRICES[key][value]]
	return "Own" if value == 0 else str(value)


static func owns(key: String, value: int) -> bool:
	return not PRICES.has(key) or PRICES[key][value] == 0 or Goods.owns("%s:%d" % [key, value])


## What is still to be paid for a look.
static func price(_was: Dictionary, now: Dictionary) -> int:
	var sum := 0
	for key: String in PRICES:
		if not owns(key, now[key]):
			sum += PRICES[key][now[key]]
	return sum


static func buy(look: Dictionary) -> void:
	for key: String in PRICES:
		if not owns(key, look[key]):
			Goods.add("%s:%d" % [key, look[key]])


static func usual() -> Dictionary:
	var look := {}
	for key in KEYS:
		look[key] = 0
	return look


static func load_saved() -> Dictionary:
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	var look := usual()
	for key in KEYS:
		look[key] = clampi(int(file.get_value("look", key, 0)), 0, count(key) - 1)
	return look


static func save(look: Dictionary) -> void:
	var file := ConfigFile.new()
	for key in KEYS:
		file.set_value("look", key, look[key])
	file.save(SAVE_PATH)


static func pack(look: Dictionary) -> PackedByteArray:
	var data := PackedByteArray()
	for key in KEYS:
		data.append(look[key])
	return data


## From another device: whatever comes, a look comes out.
static func unpack(data: PackedByteArray) -> Dictionary:
	var look := usual()
	for i in mini(data.size(), KEYS.size()):
		look[KEYS[i]] = clampi(data[i], 0, count(KEYS[i]) - 1)
	return look


# ---------------------------------------------------------------- putting it on

## Dresses the model of the hero (characters/hero/hero.glb). May be called again and again.
static func apply(model: Node3D, look: Dictionary) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for old in skeleton.find_children("Look*", "Node3D", false, false):
		skeleton.remove_child(old)
		old.queue_free()
	var outfit := OUTFITS[look.outfit]
	var hair := HAIRS[look.hair]
	if look.hat and hair in ["afro", "long", "curly"]:
		hair = "own"  # it would look out of the hat
	for part: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
		if part.name.begins_with("Outfit"):
			part.visible = look.outfit == 0
			_dye(part, outfit, look)
		elif part.name.begins_with("Shoes"):
			_tint(part, COLORS[look.shoes], 0.035)
		elif part.name.begins_with("Hair"):
			part.visible = hair == "own"
			_tint(part, HAIR_COLORS[look.hair_color], HAIR_BRIGHT.own)
		elif part.name.begins_with("Eyebrows"):
			_tint(part, HAIR_COLORS[look.hair_color], 0.03)
		elif part.name.begins_with("Body"):
			_skin(part, look)
	if look.outfit:
		for part in _wear(skeleton, outfit):
			if part.name.contains("Skin"):
				part.set_surface_override_material(0, load("res://characters/hero/materials/skin.tres"))
				_skin(part, look)
			else:
				_dye(part, outfit, look)
	if hair not in ["own", "bald"]:
		for part in _wear(skeleton, hair):
			var look_of: StandardMaterial3D = load("res://characters/hero/materials/hair.tres").duplicate()
			look_of.albedo_texture = load(DIR + hair + ".png")
			part.set_surface_override_material(0, look_of)
			_tint(part, HAIR_COLORS[look.hair_color], HAIR_BRIGHT[hair])
	if look.hat or look.glasses:
		_add_things(skeleton, look)


static func _wear(skeleton: Skeleton3D, file: String) -> Array[MeshInstance3D]:
	var got: Array[MeshInstance3D] = []
	var scene: Node = (load(DIR + file + ".glb") as PackedScene).instantiate()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var copy := MeshInstance3D.new()
		copy.mesh = part.mesh
		copy.skin = part.skin
		copy.name = "Look" + part.name
		copy.layers = _layers(skeleton)
		skeleton.add_child(copy)
		copy.skeleton = ^".."
		got.append(copy)
	scene.free()
	return got


static func _layers(skeleton: Skeleton3D) -> int:
	for part: MeshInstance3D in skeleton.find_children("Body*", "MeshInstance3D", false, false):
		return part.layers
	return 1


static func _skin(part: MeshInstance3D, look: Dictionary) -> void:
	var skin: ShaderMaterial = part.get_active_material(0).duplicate()
	var tint := SKINS[look.skin]
	skin.set_shader_parameter(&"tint", tint)
	part.set_surface_override_material(0, skin)


static func _dye(part: MeshInstance3D, outfit: String, look: Dictionary) -> void:
	if look.top == 0 and look.bottom == 0 and look.outfit == 0 and look.pattern == 0:
		part.set_surface_override_material(0, null)
		return
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://characters/hero/materials/cloth.gdshader")
	var base := "res://characters/hero/textures/outfit" if outfit == "jacket" else DIR + outfit
	cloth.set_shader_parameter(&"albedo_map", load(base + ".jpg"))
	if ResourceLoader.exists(base + "_normal.jpg"):
		cloth.set_shader_parameter(&"normal_map", load(base + "_normal.jpg"))
	cloth.set_shader_parameter(&"zone_by_place", outfit == "jacket")
	cloth.set_shader_parameter(&"usual", USUAL[outfit])
	cloth.set_shader_parameter(&"top", COLORS[look.top])
	cloth.set_shader_parameter(&"bottom", COLORS[look.bottom])
	if look.pattern:
		part.mesh = _with_places(part.mesh)
		cloth.set_shader_parameter(&"pattern", look.pattern)
	part.set_surface_override_material(0, cloth)


## The same mesh, but every corner remembers where it is on the standing body, so that patterns do not tear at the seams.
static func _with_places(mesh: Mesh) -> Mesh:
	if mesh.has_meta(&"places"):
		return mesh
	if not _placed.has(mesh):
		var made := ArrayMesh.new()
		var arrays := mesh.surface_get_arrays(0)
		var places := PackedFloat32Array()
		for corner: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			places.append_array([corner.x, corner.y, corner.z])
		arrays[Mesh.ARRAY_CUSTOM0] = places
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		made.surface_set_material(0, mesh.surface_get_material(0))
		made.set_meta(&"places", true)
		_placed[mesh] = made
	return _placed[mesh]


## Colours something dark: `bright` is how bright its picture is.
static func _tint(part: MeshInstance3D, color: Color, bright: float) -> void:
	var own := part.get_surface_override_material(0) as StandardMaterial3D
	if own == null:
		own = part.mesh.surface_get_material(0)
	if color.a == 0.0:
		return part.set_surface_override_material(0, null if part.name.begins_with("Look") == false else own)
	var dyed: StandardMaterial3D = own.duplicate()
	var line := color.srgb_to_linear()
	dyed.albedo_color = Color(line.r / bright, line.g / bright, line.b / bright).linear_to_srgb()
	part.set_surface_override_material(0, dyed)


static func _add_things(skeleton: Skeleton3D, look: Dictionary) -> void:
	var hair: AABB
	var eyes: AABB
	for part: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
		if part.name.begins_with("Hair"):
			hair = part.mesh.get_aabb()
		elif part.name.begins_with("Eyes"):
			eyes = part.mesh.get_aabb()
	var head := BoneAttachment3D.new()
	head.name = "LookHead"
	head.bone_name = "Head"
	skeleton.add_child(head)
	var back := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).affine_inverse()
	var color := COLORS[look.hat_color]
	if look.hat:
		var hat := MeshInstance3D.new()
		hat.mesh = _hat(HATS[look.hat], color if color.a > 0.0 else Color(0.06, 0.06, 0.07))
		# Its rim goes round the head above the ears.
		hat.transform = back * Transform3D(Basis(), Vector3(0.0, hair.end.y - (0.1 if look.hat == 3 else 0.078), hair.get_center().z + 0.004))
		hat.layers = _layers(skeleton)
		head.add_child(hat)
	if look.glasses:
		var glasses := MeshInstance3D.new()
		glasses.mesh = _glasses(GLASSES[look.glasses])
		glasses.transform = back * Transform3D(Basis(), Vector3(0.0, eyes.get_center().y, eyes.end.z + 0.014))
		glasses.layers = _layers(skeleton)
		head.add_child(glasses)


static func _paint(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = rough
	paint.metallic = metal
	return paint


static func _join(mesh: ArrayMesh, shape: PrimitiveMesh, there: Transform3D, look: Material) -> void:
	var tool := SurfaceTool.new()
	tool.append_from(shape, 0, there)
	tool.set_material(look)
	tool.commit(mesh)


static func _dome(radius: float, height: float) -> SphereMesh:
	var dome := SphereMesh.new()
	dome.radius = radius
	dome.height = height
	dome.is_hemisphere = true
	dome.radial_segments = 24
	dome.rings = 8
	return dome


static func _hat(kind: String, color: Color) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var cloth := _paint(color, 0.9)
	var wide := Basis.from_scale(Vector3(1.0, 1.0, 1.2))
	if kind == "helmet":
		cloth = _paint(color, 0.18, 0.2)
		var shell := SphereMesh.new()
		shell.radius = 0.142
		shell.height = 0.3
		shell.radial_segments = 24
		shell.rings = 14
		_join(mesh, shell, Transform3D(Basis.from_scale(Vector3(0.98, 1.0, 1.13)), Vector3(0.0, -0.022, 0.004)), cloth)
		var pane := SphereMesh.new()
		pane.radius = 0.135
		pane.height = 0.16
		pane.radial_segments = 24
		pane.rings = 10
		_join(mesh, pane, Transform3D(Basis.from_scale(Vector3(0.94, 1.0, 1.12)), Vector3(0.0, -0.045, 0.026)), _paint(Color(0.015, 0.018, 0.025), 0.06, 0.4))
		return mesh
	if kind == "cowboy":
		_join(mesh, _dome(0.104, 0.13), Transform3D(wide, Vector3(0.0, 0.0, 0.0)), cloth)
		var brim := CylinderMesh.new()
		brim.top_radius = 0.19
		brim.bottom_radius = 0.18
		brim.height = 0.008
		brim.radial_segments = 28
		_join(mesh, brim, Transform3D(Basis.from_scale(Vector3(0.95, 1.0, 1.15)), Vector3(0.0, 0.0, 0.0)), cloth)
		var ribbon := CylinderMesh.new()
		ribbon.top_radius = 0.105
		ribbon.bottom_radius = 0.107
		ribbon.height = 0.022
		_join(mesh, ribbon, Transform3D(wide, Vector3(0.0, 0.016, 0.0)), _paint(Color(0.25, 0.12, 0.05), 0.5))
		return mesh
	if kind == "headphones":
		var arc := TorusMesh.new()
		arc.inner_radius = 0.106
		arc.outer_radius = 0.122
		arc.rings = 24
		arc.ring_segments = 8
		_join(mesh, arc, Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(0.94, 1.0, 1.2)), Vector3(0.0, -0.025, 0.0)), _paint(Color(0.05, 0.05, 0.06), 0.35))
		for side: float in [-1.0, 1.0]:
			var cup := CylinderMesh.new()
			cup.top_radius = 0.042
			cup.bottom_radius = 0.046
			cup.height = 0.034
			_join(mesh, cup, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(side * 0.102, -0.065, 0.0)), cloth)
		return mesh
	if kind == "turban":
		for i in 4:
			var wrap := TorusMesh.new()
			wrap.inner_radius = 0.052 - i * 0.008
			wrap.outer_radius = 0.128 - i * 0.012
			wrap.rings = 22
			wrap.ring_segments = 8
			_join(mesh, wrap, Transform3D(Basis(Vector3.BACK, 0.2 if i % 2 else -0.2) * Basis.from_scale(Vector3(0.95, 1.0, 1.15)), Vector3(0.0, 0.0 + i * 0.03, 0.0)), _paint(color if i % 2 else color.darkened(0.12), 0.85))
		_join(mesh, _dome(0.06, 0.05), Transform3D(wide, Vector3(0.0, 0.085, 0.0)), cloth)
		return mesh
	if kind == "party":
		var cone := CylinderMesh.new()
		cone.top_radius = 0.004
		cone.bottom_radius = 0.085
		cone.height = 0.22
		_join(mesh, cone, Transform3D(Basis(), Vector3(0.0, 0.14, 0.0)), cloth)
		var ball := SphereMesh.new()
		ball.radius = 0.025
		ball.height = 0.05
		_join(mesh, ball, Transform3D(Basis(), Vector3(0.0, 0.255, 0.0)), _paint(Color(1.0, 0.85, 0.2), 0.7))
		return mesh
	if kind == "crown":
		var gold := _paint(Color(1.0, 0.72, 0.2), 0.22, 0.85)
		var ring := CylinderMesh.new()
		ring.top_radius = 0.112
		ring.bottom_radius = 0.104
		ring.height = 0.035
		_join(mesh, ring, Transform3D(wide, Vector3(0.0, 0.005, 0.0)), gold)
		for i in 9:
			var spike := CylinderMesh.new()
			spike.top_radius = 0.002
			spike.bottom_radius = 0.02
			spike.height = 0.055
			spike.radial_segments = 6
			var out := Vector3(0.106, 0.045, 0.0).rotated(Vector3.UP, i * TAU / 9.0) * Vector3(1.0, 1.0, 1.2)
			_join(mesh, spike, Transform3D(Basis(), out), gold)
			var gem := SphereMesh.new()
			gem.radius = 0.008
			gem.height = 0.016
			gem.radial_segments = 8
			gem.rings = 4
			_join(mesh, gem, Transform3D(Basis(), out * Vector3(1.03, 0.1, 1.03)), _paint([Color(0.8, 0.02, 0.05), Color(0.02, 0.2, 0.8), Color(0.02, 0.6, 0.2)][i % 3], 0.1, 0.3))
		return mesh
	if kind == "beanie":
		_join(mesh, _dome(0.1, 0.12), Transform3D(wide, Vector3(0.0, -0.012, 0.0)), cloth)
		var fold := CylinderMesh.new()
		fold.top_radius = 0.103
		fold.bottom_radius = 0.104
		fold.height = 0.045
		_join(mesh, fold, Transform3D(wide, Vector3(0.0, -0.004, 0.0)), _paint(color.darkened(0.25), 0.95))
		return mesh
	_join(mesh, _dome(0.101, 0.1), Transform3D(wide, Vector3(0.0, 0.0, 0.0)), cloth)
	var band := CylinderMesh.new()
	band.top_radius = 0.101
	band.bottom_radius = 0.1
	band.height = 0.03
	_join(mesh, band, Transform3D(wide, Vector3(0.0, -0.012, 0.0)), cloth)
	var visor := CylinderMesh.new()
	visor.top_radius = 0.084
	visor.bottom_radius = 0.084
	visor.height = 0.006
	visor.radial_segments = 24
	_join(mesh, visor, Transform3D(Basis(Vector3.RIGHT, 0.2) * Basis.from_scale(Vector3(1.0, 1.0, 1.15)), Vector3(0.0, -0.022, 0.105)), _paint(color.darkened(0.3), 0.8))
	var knob := SphereMesh.new()
	knob.radius = 0.009
	knob.height = 0.012
	_join(mesh, knob, Transform3D(Basis(), Vector3(0.0, 0.1, 0.0)), cloth)
	return mesh


static func _glasses(kind: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if kind == "visor":
		var pane := BoxMesh.new()
		pane.size = Vector3(0.15, 0.036, 0.012)
		var glow := _paint(Color(0.05, 0.9, 1.0), 0.1)
		glow.emission_enabled = true
		glow.emission = Color(0.0, 0.7, 0.9)
		_join(mesh, pane, Transform3D(Basis(), Vector3(0.0, -0.002, 0.004)), glow)
		for side: float in [-1.0, 1.0]:
			var rod := BoxMesh.new()
			rod.size = Vector3(0.006, 0.02, 0.12)
			_join(mesh, rod, Transform3D(Basis(Vector3.UP, side * 0.06), Vector3(side * 0.075, 0.0, -0.058)), _paint(Color(0.05, 0.05, 0.06), 0.3))
		return mesh
	var frame := _paint(Color(0.02, 0.02, 0.022), 0.3) if kind != "gold" else _paint(Color(1.0, 0.72, 0.2), 0.2, 0.85)
	var lens := _paint({"black": Color(0.01, 0.01, 0.012), "blue": Color(0.04, 0.16, 0.4), "red": Color(0.5, 0.03, 0.03), "gold": Color(0.35, 0.2, 0.04)}.get(kind, Color(0.8, 0.9, 1.0, 0.16)), 0.05, 0.3)
	if kind == "clear":
		lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side: float in [-1.0, 1.0]:
		var disc := CylinderMesh.new()
		disc.top_radius = 0.0225
		disc.bottom_radius = 0.0225
		disc.height = 0.002
		var turn := Basis(Vector3.UP, side * 0.16) * Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1.18, 1.0, 0.92))
		_join(mesh, disc, Transform3D(turn, Vector3(side * 0.033, -0.003, 0.0)), lens)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.0215
		ring.outer_radius = 0.0255
		ring.rings = 20
		ring.ring_segments = 6
		_join(mesh, ring, Transform3D(turn, Vector3(side * 0.033, -0.003, 0.0)), frame)
		var arm := BoxMesh.new()
		arm.size = Vector3(0.003, 0.006, 0.115)
		_join(mesh, arm, Transform3D(Basis(Vector3.UP, side * 0.1), Vector3(side * 0.068, 0.004, -0.062)), frame)
	var bridge := BoxMesh.new()
	bridge.size = Vector3(0.02, 0.004, 0.004)
	_join(mesh, bridge, Transform3D(Basis(), Vector3(0.0, 0.004, 0.003)), frame)
	return mesh
