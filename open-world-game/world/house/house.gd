class_name House
extends Node3D
## The hero's house. Doors open by themselves when someone walks up to them.

const FURNITURE_LAYER := 2  # solid for characters, ignored by the camera
const DOOR_RANGE := 1.7

@onready var _model: Node3D = $Model
## Door node -> {center, angle when open, amount opened 0..1, collision}
var _doors := {}
## Lamp -> brightness at night
var _lamps := {}

## 0 by day, 1 at night: the lamps stay on, but much weaker by day.
var night := 0.0:
	set(value):
		night = value
		for lamp: Light3D in _lamps:
			lamp.light_energy = _lamps[lamp] * lerpf(0.45, 1.0, night)


func _ready() -> void:
	for lamp: Node in find_children("*", "Light3D", true, false):
		_lamps[lamp] = (lamp as Light3D).light_energy
		(lamp as Light3D).light_cull_mask &= ~(1 << (Plants.VISUAL_LAYER - 1))
		(lamp as Light3D).shadow_caster_mask &= ~(1 << (Plants.VISUAL_LAYER - 1))
	add_to_group(&"night_lights")
	for body: Node in _model.find_children("Furn*", "StaticBody3D", true, false):
		(body as StaticBody3D).collision_layer = 1 << (FURNITURE_LAYER - 1)
	_add_door(_model.get_node(^"FrontDoor"), 96.0)
	_add_door(_model.get_node(^"BedroomDoor"), 96.0)


func _add_door(door: MeshInstance3D, open_degrees: float) -> void:
	var box := door.mesh.get_aabb()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size
	body.position = box.get_center()
	body.add_child(shape)
	door.add_child(body)
	_doors[door] = {center = door.to_global(box.get_center()), open = deg_to_rad(open_degrees), amount = 0.0, shape = shape}


func _physics_process(delta: float) -> void:
	for door: MeshInstance3D in _doors:
		var data: Dictionary = _doors[door]
		var near := false
		for person: Node3D in get_tree().get_nodes_in_group(&"people"):
			var offset: Vector3 = person.global_position - data.center
			near = near or (Vector2(offset.x, offset.z).length() < DOOR_RANGE and absf(offset.y) < 2.0)
		var amount: float = move_toward(data.amount, 1.0 if near else 0.0, delta * 1.8)
		if amount != data.amount:
			data.amount = amount
			door.rotation.y = data.open * smoothstep(0.0, 1.0, amount)
			data.shape.disabled = amount > 0.0  # never push anyone around
