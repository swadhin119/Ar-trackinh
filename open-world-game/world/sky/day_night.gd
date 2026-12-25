class_name DayNight
extends Node
## Moves the sun and moon and sets every colour that depends on the time of day.

## Real minutes for 24 game hours.
@export var day_minutes := 16.0
@export_range(0.0, 24.0) var hour := 9.0
@export var environment: Environment
@export var light: DirectionalLight3D

## Colours by height of the sun (its sine), from deep night to high day.
const HEIGHTS := [-0.25, -0.08, 0.02, 0.16, 0.45]
const TOP := [Color(0.02, 0.035, 0.085), Color(0.05, 0.08, 0.2), Color(0.16, 0.22, 0.42), Color(0.2, 0.36, 0.64), Color(0.15, 0.33, 0.65)]
const HORIZON := [Color(0.06, 0.085, 0.15), Color(0.26, 0.19, 0.26), Color(0.86, 0.52, 0.34), Color(0.8, 0.73, 0.66), Color(0.66, 0.76, 0.85)]
const GLOW := [Color(0, 0, 0), Color(0.5, 0.16, 0.06), Color(1, 0.46, 0.16), Color(1, 0.74, 0.42), Color(1, 0.93, 0.8)]
const CLOUD := [Color(0.05, 0.06, 0.09), Color(0.36, 0.22, 0.27), Color(1, 0.62, 0.42), Color(1, 0.9, 0.8), Color(1, 1, 1)]
const CLOUD_SHADE := [Color(0.02, 0.026, 0.045), Color(0.13, 0.11, 0.18), Color(0.46, 0.33, 0.36), Color(0.62, 0.6, 0.63), Color(0.63, 0.69, 0.77)]
const AMBIENT := [Color(0.16, 0.22, 0.4), Color(0.25, 0.27, 0.42), Color(0.55, 0.47, 0.5), Color(0.62, 0.66, 0.74), Color(0.64, 0.73, 0.86)]
const AMBIENT_ENERGY := [1.15, 1.15, 1.25, 1.15, 1.05]
const SUNLIGHT := [Color(1, 0.4, 0.15), Color(1, 0.4, 0.15), Color(1, 0.5, 0.22), Color(1, 0.8, 0.58), Color(1, 0.95, 0.87)]
const MOONLIGHT := Color(0.55, 0.68, 1.0)

var _skip := 0.0
var _sky: ShaderMaterial


func _ready() -> void:
	add_to_group(&"day_night")
	_sky = environment.sky.sky_material
	light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	update()


func _process(delta: float) -> void:
	var hours := delta * 24.0 / (day_minutes * 60.0)
	if _skip > 0.0:
		var jump := minf(_skip, delta * 2.5)
		_skip -= jump
		hours += jump
	hour = fposmod(hour + hours, 24.0)
	update()


## Lets some hours pass quickly.
func skip(hours: float) -> void:
	_skip = hours


func is_skipping() -> bool:
	return _skip > 0.0


func clock_text() -> String:
	var minutes := int(hour * 60.0)
	var h := minutes / 60
	return "%d:%02d %s" % [(h + 11) % 12 + 1, minutes % 60, "AM" if h < 12 else "PM"]


## Direction towards the sun: rises at 6 in the east (+x), highest at noon in the south (+z).
func sun_direction() -> Vector3:
	var angle := (hour - 6.0) / 12.0 * PI
	return Vector3(cos(angle), sin(angle) * 0.82, sin(angle) * 0.57).normalized()


## 0 by day, 1 at night.
func night_amount() -> float:
	return smoothstep(0.1, -0.06, sun_direction().y)


func update() -> void:
	var sun := sun_direction()
	var moon := Vector3(-sun.x, -sun.y, sun.z + 0.25).normalized()
	var k := 0
	while k < HEIGHTS.size() - 2 and sun.y > HEIGHTS[k + 1]:
		k += 1
	var t := clampf(inverse_lerp(HEIGHTS[k], HEIGHTS[k + 1], sun.y), 0.0, 1.0)
	var night := night_amount()

	var horizon: Color = HORIZON[k].lerp(HORIZON[k + 1], t)
	_sky.set_shader_parameter(&"top_color", TOP[k].lerp(TOP[k + 1], t))
	_sky.set_shader_parameter(&"horizon_color", horizon)
	_sky.set_shader_parameter(&"glow_color", GLOW[k].lerp(GLOW[k + 1], t))
	_sky.set_shader_parameter(&"cloud_color", CLOUD[k].lerp(CLOUD[k + 1], t))
	_sky.set_shader_parameter(&"cloud_shade", CLOUD_SHADE[k].lerp(CLOUD_SHADE[k + 1], t))
	_sky.set_shader_parameter(&"sun", sun)
	_sky.set_shader_parameter(&"moon", moon)
	_sky.set_shader_parameter(&"stars", smoothstep(0.02, -0.15, sun.y))
	_sky.set_shader_parameter(&"drift", Vector2(hour * 0.05, hour * 0.021))
	environment.ambient_light_color = AMBIENT[k].lerp(AMBIENT[k + 1], t)
	environment.ambient_light_energy = lerpf(AMBIENT_ENERGY[k], AMBIENT_ENERGY[k + 1], t)
	environment.fog_light_color = horizon * lerpf(0.7, 1.0, smoothstep(0.0, 0.3, sun.y))

	for water: MeshInstance3D in get_tree().get_nodes_in_group(&"water"):
		var look: ShaderMaterial = water.material_override
		look.set_shader_parameter(&"sky_top", TOP[k].lerp(TOP[k + 1], t))
		look.set_shader_parameter(&"sky_horizon", horizon)
		look.set_shader_parameter(&"ambient", environment.ambient_light_color * environment.ambient_light_energy)

	# One light plays both parts; it is dark while they change over.
	var by_day := sun.y > -0.02
	light.light_color = SUNLIGHT[k].lerp(SUNLIGHT[k + 1], t) if by_day else MOONLIGHT
	light.light_energy = 2.1 * smoothstep(-0.02, 0.12, sun.y) if by_day else 0.6 * smoothstep(0.02, 0.2, moon.y)
	light.look_at_from_position(Vector3.ZERO, -(sun if by_day else moon))
	for lamp: Node in get_tree().get_nodes_in_group(&"night_lights"):
		if lamp.get(&"night") != night:
			lamp.set(&"night", night)
