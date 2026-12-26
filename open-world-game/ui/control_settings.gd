class_name ControlSettings
## How the player wants to control the game with his fingers. Saved in user://controls.cfg.

const SAVE_PATH := "user://controls.cfg"
enum {WHEEL, ARROWS, TILT}
const USUAL := {
	look = 1.0,  # speed of the camera
	aim = 0.6,  # the same while aiming, as a share
	steering = WHEEL,
	size = 1.0,  # of all buttons
	opacity = 0.8,
	left_fire = false,
	buzz = true,
}
const LIMITS := {look = [0.3, 2.5], aim = [0.2, 1.5], size = [0.7, 1.4], opacity = [0.25, 1.0]}

static var values := {}
## Buttons that he moved: name -> [x, y, size]; x and y as far from where they usually are, size as a share.
static var moved := {}


static func value(key: StringName) -> Variant:
	if values.is_empty():
		read()
	return values[key]


static func change(key: StringName, to: Variant) -> void:
	value(key)
	values[key] = to
	save()


static func place(name: StringName) -> Array:
	if values.is_empty():
		read()
	return moved.get(name, [0.0, 0.0, 1.0])


static func move(name: StringName, by: Vector2, size: float) -> void:
	moved[name] = [clampf(by.x, -2000.0, 2000.0), clampf(by.y, -1200.0, 1200.0), clampf(size, 0.6, 1.8)]


static func reset_places() -> void:
	moved = {}
	save()


static func read() -> void:
	values = USUAL.duplicate()
	moved = {}
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	for key: StringName in USUAL:
		var found: Variant = file.get_value("controls", key, USUAL[key])
		if typeof(found) == typeof(USUAL[key]):
			values[key] = clampf(found, LIMITS[key][0], LIMITS[key][1]) if LIMITS.has(key) else found
	values.steering = clampi(values.steering, WHEEL, TILT)
	for name: String in file.get_section_keys("places") if file.has_section("places") else PackedStringArray():
		var spot: Variant = file.get_value("places", name)
		if spot is Array and spot.size() == 3 and spot.all(func(v: Variant) -> bool: return v is float and is_finite(v)):
			move(name, Vector2(spot[0], spot[1]), spot[2])


static func save() -> void:
	var file := ConfigFile.new()
	for key: StringName in values:
		file.set_value("controls", key, values[key])
	for name: String in moved:
		file.set_value("places", name, moved[name])
	file.save(SAVE_PATH)
