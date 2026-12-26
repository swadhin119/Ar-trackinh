class_name CarTuning
extends RefCounted
## What the player changes on one of his cars: colour, finish, rims, neon, wing, engine, tyres, armour and the
## number plate. A tuning is a dictionary of small numbers (and the text of the plate), kept in cars.cfg.

const KEYS: Array[String] = ["color", "finish", "rims", "neon", "wing", "engine", "tyres", "armour"]
const TITLES: Dictionary[String, String] = {color = "Colour", finish = "Finish", rims = "Rims", neon = "Neon light", wing = "Rear wing", engine = "Engine", tyres = "Tyres", armour = "Armour", plate = "Number plate"}
const COLORS: Array[Color] = [Color(1, 1, 1, 0), Color(0.93, 0.93, 0.93), Color(0.5, 0.52, 0.55), Color(0.03, 0.03, 0.035), Color(0.72, 0.03, 0.03), Color(0.95, 0.3, 0.03), Color(0.98, 0.72, 0.05), Color(0.35, 0.75, 0.1), Color(0.03, 0.3, 0.14),
	Color(0.05, 0.65, 0.68), Color(0.03, 0.2, 0.75), Color(0.03, 0.05, 0.2), Color(0.38, 0.08, 0.6), Color(0.95, 0.25, 0.55), Color(0.32, 0.16, 0.07), Color(0.8, 0.62, 0.25)]
const NEONS: Array[Color] = [Color(0, 0, 0, 0), Color(0.1, 0.45, 1.0), Color(0.75, 0.1, 1.0), Color(0.1, 1.0, 0.35), Color(1.0, 0.1, 0.1), Color(1.0, 0.75, 0.1), Color(1.0, 0.25, 0.65), Color(0.9, 0.95, 1.0)]
const FINISHES: Array[String] = ["Standard", "Gloss", "Matte", "Chrome"]
const WINGS: Array[String] = ["None", "Lip", "Sport", "Race"]
const LEVELS: Array[String] = ["Standard", "Level 1", "Level 2", "Level 3"]
const COSTS: Dictionary[String, int] = {color = 300, finish = 500, rims = 350, neon = 900, wing = 800, plate = 100}
## Of levels 1 to 3.
const LEVEL_COSTS: Dictionary[String, Array] = {engine = [1500, 3500, 8000], tyres = [1000, 2500, 5000], armour = [1200, 3000, 6500]}
const PLATE := 10  # letters


static func count(key: String) -> int:
	match key:
		"finish":
			return FINISHES.size()
		"neon":
			return NEONS.size()
		"wing":
			return WINGS.size()
		"engine", "tyres", "armour":
			return LEVELS.size()
	return COLORS.size()


static func swatch(key: String, value: int) -> Variant:
	match key:
		"color", "rims":
			return COLORS[value]
		"neon":
			return NEONS[value]
	return null


static func name_of(key: String, value: int) -> String:
	match key:
		"finish":
			return FINISHES[value]
		"wing":
			return WINGS[value]
		"engine", "tyres", "armour":
			return LEVELS[value]
		"neon":
			return "Off" if value == 0 else str(value)
	return "Own" if value == 0 else str(value)


## What it costs to change from one to the other. Going back to a lower level is free.
static func price(was: Dictionary, now: Dictionary) -> int:
	var sum := 0
	for key: String in COSTS:
		if was[key] != now[key] and (now[key] if key != "plate" else now[key] != ""):
			sum += COSTS[key]
	for key: String in LEVEL_COSTS:
		if now[key] > was[key]:
			sum += LEVEL_COSTS[key][now[key] - 1]
	return sum


static func usual() -> Dictionary:
	var tuning := {plate = ""}
	for key in KEYS:
		tuning[key] = 0
	return tuning


static func is_usual(tuning: Dictionary) -> bool:
	return tuning == usual()


## `value` as it was saved or came from another device: whatever it is, a tuning comes out.
static func read(value: Variant) -> Dictionary:
	var tuning := usual()
	if value is Dictionary:
		for key in KEYS:
			var number: Variant = value.get(key, 0)
			tuning[key] = clampi(int(number), 0, count(key) - 1) if number is int or number is float else 0
		tuning.plate = clean(str(value.get("plate", "")))
	return tuning


static func clean(text: String) -> String:
	var out := ""
	for letter in text.left(40).to_upper():
		if letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 -":
			out += letter
	return out.strip_edges().left(PLATE)


static func pack(tuning: Dictionary) -> PackedByteArray:
	var data := PackedByteArray()
	for key in KEYS:
		data.append(tuning[key])
	data.append_array((tuning.plate as String).to_ascii_buffer())
	return data


static func unpack(data: PackedByteArray) -> Dictionary:
	var value := {}
	for i in mini(KEYS.size(), data.size()):
		value[KEYS[i]] = data[i]
	value.plate = data.slice(KEYS.size(), KEYS.size() + PLATE).get_string_from_ascii() if data.size() > KEYS.size() else ""
	return read(value)


# ---------------------------------------------------------------- putting it on

static func apply(car: Car, tuning: Dictionary) -> void:
	for old in car.find_children("Tuned*", "Node3D", false, false):
		car.remove_child(old)
		old.queue_free()
	_paint(car, tuning)
	_dye_rims(car, tuning.rims)
	if tuning.neon:
		_add_neon(car, NEONS[tuning.neon])
	if tuning.wing:
		_add_wing(car, tuning)
	if tuning.plate:
		_add_plates(car, tuning.plate)
	if not car.has_meta(&"top_speed"):
		car.set_meta(&"top_speed", car.drive.top_speed)
	car.drive.top_speed = float(car.get_meta(&"top_speed")) * (1.0 + 0.07 * tuning.engine)
	car.extra_power = 1.0 + 0.16 * tuning.engine
	car.extra_grip = 1.0 + 0.09 * tuning.tyres + 0.02 * tuning.wing
	car.armour = 1.0 + 0.6 * tuning.armour


static func _paint(car: Car, tuning: Dictionary) -> void:
	var color := COLORS[tuning.color]
	car.unpaint()
	if tuning.color == 0 and tuning.finish == 0:
		return
	var own := car.paint(color if color.a > 0.0 else Color.TRANSPARENT)
	if own == null or tuning.finish == 0:
		return
	own.roughness_texture = null
	own.metallic_texture = null
	match tuning.finish:
		1:
			own.metallic = 0.25
			own.roughness = 0.16
			own.clearcoat_enabled = true
			own.clearcoat = 0.8
			own.clearcoat_roughness = 0.05
		2:
			own.metallic = 0.0
			own.roughness = 0.92
			own.metallic_specular = 0.2
		3:
			own.metallic = 1.0
			own.roughness = 0.07
			own.albedo_color = own.albedo_color.lerp(Color.WHITE, 0.35)


static func _dye_rims(car: Car, value: int) -> void:
	var color := COLORS[value]
	for rim in car._rims:
		for part: MeshInstance3D in rim.find_children("*", "MeshInstance3D", false, false):
			if part.material_override:
				continue  # throws the shadow
			for i in part.mesh.get_surface_count():
				var own := part.mesh.surface_get_material(i) as StandardMaterial3D
				if value == 0 or own == null:
					part.set_surface_override_material(i, null)
					continue
				own = own.duplicate()
				# The tyres are black and stay so.
				own.albedo_color = own.albedo_color * Color(color.r * 1.7, color.g * 1.7, color.b * 1.7)
				part.set_surface_override_material(i, own)


## Light on the road below, as a picture: no real lamp, so it costs next to nothing.
static func _add_neon(car: Car, color: Color) -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color.BLACK)
	fade.add_point(0.6, Color(0.55, 0.55, 0.55))
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(1.0, 0.5)
	picture.width = 64
	picture.height = 64
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.albedo_texture = picture
	shine.albedo_color = color
	shine.disable_fog = true
	var glow := MeshInstance3D.new()
	glow.name = "TunedNeon"
	glow.mesh = PlaneMesh.new()
	glow.mesh.size = Vector2(car.model.size.x * 1.85, car.model.size.z * 1.35)
	glow.material_override = shine
	glow.position.y = 0.07
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = 90.0
	car.add_child(glow)
	var tube := StandardMaterial3D.new()
	tube.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tube.albedo_color = color.lerp(Color.WHITE, 0.4)
	for side: float in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		bar.name = "TunedTube%d" % side
		bar.mesh = BoxMesh.new()
		bar.mesh.size = Vector3(0.03, 0.025, absf(car.model.wheel_positions[0].z - car.model.wheel_positions[-1].z) * 0.68)
		bar.material_override = tube
		bar.position = Vector3(side * car.model.size.x * 0.43, 0.16, (car.model.wheel_positions[0].z + car.model.wheel_positions[-1].z) / 2.0)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.visibility_range_end = 60.0
		car.add_child(bar)


## Height of the body at a place along the car, from its hull.
static func _top(car: Car, z: float) -> float:
	var best := car.model.size.y * 0.4
	var points := car.model.hull
	for a in points:
		for b in points:
			if a.z <= z and b.z >= z and b.z - a.z > 0.01 and absf(a.x) < car.model.size.x * 0.35 and absf(b.x) < car.model.size.x * 0.35:
				best = maxf(best, lerpf(a.y, b.y, (z - a.z) / (b.z - a.z)))
	return best


static func _add_wing(car: Car, tuning: Dictionary) -> void:
	var size := car.model.size
	var z := -size.z * 0.455
	var top := _top(car, z)
	var up: float = [0.0, 0.05, 0.2, 0.36][tuning.wing]
	var wide: float = size.x * [0.0, 0.66, 0.74, 0.84][tuning.wing]
	var deep: float = [0.0, 0.2, 0.26, 0.32][tuning.wing]
	var color := COLORS[tuning.color] if tuning.color and tuning.wing < 3 else Color(0.025, 0.025, 0.03)
	var b := Blocks.new()
	b.box(&"shiny", Vector3(wide, 0.028, deep), Vector3(0.0, top + up, z), color, false, Basis(Vector3.RIGHT, 0.16))
	if tuning.wing > 1:
		for side: float in [-1.0, 1.0]:
			b.box(&"shiny", Vector3(0.025, up + 0.12, deep * 0.5), Vector3(side * wide * 0.3, top + up / 2.0 - 0.06, z + 0.02), Color(0.03, 0.03, 0.035), false)
			b.box(&"shiny", Vector3(0.018, 0.16 if tuning.wing == 3 else 0.09, deep * 1.1), Vector3(side * wide * 0.5, top + up, z), color, false)
	var shown := b.finish(Car.DETAILED + 40.0).get_node(^"Shown")
	b.body.remove_child(shown)
	b.body.free()
	shown.name = "TunedWing"
	car.add_child(shown)


static func _add_plates(car: Car, text: String) -> void:
	var size := car.model.size
	for side: float in [-1.0, 1.0]:
		var plate := MeshInstance3D.new()
		plate.name = "TunedPlate%d" % side
		plate.mesh = BoxMesh.new()
		plate.mesh.size = Vector3(0.5, 0.115, 0.014)
		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.92, 0.92, 0.88)
		white.roughness = 0.5
		plate.material_override = white
		plate.visibility_range_end = 60.0
		var y := clampf((car.model.headlight if side > 0.0 else car.model.taillight).y - 0.2, 0.34, 0.62)
		plate.position = Vector3(0.0, y, side * (_end(car, side, y) + 0.006))
		plate.rotation.y = 0.0 if side > 0.0 else PI
		car.add_child(plate)
		var letters := Label3D.new()
		letters.text = text
		letters.font_size = 64
		letters.pixel_size = minf(0.00125, 0.46 / maxf(letters.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x if letters.font else text.length() * 42.0, 1.0))
		letters.outline_size = 0
		letters.modulate = Color(0.03, 0.03, 0.05)
		letters.position.z = 0.0085
		letters.visibility_range_end = 30.0
		letters.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		plate.add_child(letters)


## Metres from the middle to the end of the car at this height.
static func _end(car: Car, side: float, y: float) -> float:
	var far := 0.0
	var middle := Array(car.model.hull).filter(func(p: Vector3) -> bool: return p.z * side > car.model.size.z * 0.3)
	for a: Vector3 in middle:
		for b: Vector3 in middle:
			if a.y <= y and b.y >= y and b.y - a.y > 0.005 and a.x * b.x <= 0.0:
				far = maxf(far, lerpf(a.z, b.z, (y - a.y) / (b.y - a.y)) * side)
	return far if far > 0.0 else car.model.size.z / 2.0
