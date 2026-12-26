class_name BlobShadow
extends MeshInstance3D
## A soft dark spot under a character, for when real shadows are switched off.

const REACH := 4.0

@export var size := Vector2(1.4, 1.4)

var _body: CollisionObject3D
var _beat := randi() % 30
var _away := 0.0
var _was_at := Vector3.INF


func _ready() -> void:
	_body = get_parent()
	add_to_group(&"blob_shadows")
	top_level = true
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 90.0
	mesh = PlaneMesh.new()
	mesh.size = size
	var fade := Gradient.new()
	fade.set_color(0, Color(0, 0, 0, 0.95))
	fade.set_color(1, Color(0, 0, 0, 0))
	fade.add_point(0.45, Color(0, 0, 0, 0.6))
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = spot
	material.render_priority = 1
	mesh.material = material


func _physics_process(_delta: float) -> void:
	if not visible or not is_inside_tree():
		return
	_beat += 1
	if _beat % 30 == 0:
		var camera := get_viewport().get_camera_3d()
		_away = camera.global_position.distance_to(_body.global_position) if camera else 0.0
	# Far ones are not drawn, and under what stands still nothing changes.
	var here := _body.global_position
	if _away > visibility_range_end + 5.0 or _beat % 20 and here.distance_squared_to(_was_at) < 0.0004 or _away > 30.0 and _beat % 2:
		return
	_was_at = here
	var from := _body.global_position + Vector3.UP * 0.5
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * REACH, 3, [_body.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		var up: Vector3 = hit.normal
		var side := up.cross(-_body.global_basis.z).normalized()
		global_transform = Transform3D(Basis(side, up, side.cross(up)), hit.position + up * 0.03)
	transparency = clampf((from.y - hit.position.y - 0.5) / 2.0, 0.0, 1.0) if hit else 1.0
