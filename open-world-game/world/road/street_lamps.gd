extends Node3D
## Street lamps along the road. The DayNight cycle switches them on through `night`.

@export_file var path := "res://world/terrain/lamps.bin"

@export var mesh: Mesh
@export var metal: Material
@export var glow: StandardMaterial3D

## 0 = off, 1 = on
var night := 0.0:
	set(value):
		night = value
		glow.emission_energy_multiplier = 6.0 * night
		for light in _lights:
			light.visible = night > 0.0
			light.light_energy = 18.0 * night

var _lights: Array[SpotLight3D] = []


func _ready() -> void:
	add_to_group(&"night_lights")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var data := Terrain.load_floats(path)
	var shape := CylinderShape3D.new()
	shape.radius = 0.1
	shape.height = 5.0
	if data.is_empty():
		return
	var body := StaticBody3D.new()
	body.collision_layer = 2  # ignored by the camera
	add_child(body)
	for i in range(0, data.size(), 4):
		var lamp := MeshInstance3D.new()
		lamp.mesh = mesh
		for surface in mesh.get_surface_count():
			var is_metal: bool = (mesh as ArrayMesh).surface_get_name(surface) == "metal"
			lamp.set_surface_override_material(surface, metal if is_metal else glow)
		lamp.position = Vector3(data[i], data[i + 1], data[i + 2])
		lamp.rotation.y = data[i + 3]
		lamp.visibility_range_end = 350.0
		add_child(lamp)
		var light := SpotLight3D.new()
		light.position = Vector3(0, 5.4, 1.6)
		light.rotation_degrees.x = -90.0
		light.spot_range = 17.0
		light.spot_angle = 68.0
		light.spot_attenuation = 0.8
		light.light_color = Color(1.0, 0.78, 0.5)
		light.light_specular = 0.3
		light.distance_fade_enabled = true
		light.distance_fade_begin = 90.0
		light.distance_fade_length = 40.0
		lamp.add_child(light)
		_lights.append(light)
		var pole := CollisionShape3D.new()
		pole.shape = shape
		pole.position = lamp.position + Vector3.UP * 2.5
		body.add_child(pole)
	night = 0.0
