class_name Person
extends Node3D
## Somebody who lives here: walks along the road, stops now and then, runs from shots. Made by tools/people.py.
## Has no physics body: Combat calculates hits, and the ground is looked for only now and then.

const DIR := "res://characters/people/"
const WALK := 1.29  # m/s the animation was made for
const JOG := 3.19
const RADIUS := 0.3
const VISIBLE := 95.0
const STAYS := 14.0  # seconds that he lies there

static var scenes := {}  # name -> PackedScene
static var looks := {}  # name -> [material, material of the hair]

var kind := ""
var health := 60.0
var crowd: Crowd
var speed := 0.0
## Along the road, see Road. Used by those who walk there.
var s := 0.0
var side := 0.0
var way := 1.0
var down_for := -1.0

var _model: Node3D
var _player: AnimationPlayer
var _playing := &""
var _rate := 1.0
var _pace := randf_range(0.92, 1.1)
var _pause := 0.0
var _friend: Person
var _until_pause := randf_range(4.0, 30.0)
var _flee := 0.0
var _ground := 0.0
var _look_down := 0
var _yaw := 0.0
var _skip := randi() % 4
var _late := 0.0


static func create(name: String) -> Person:
	var person := Person.new()
	person._build(name)
	return person


func _build(name: String) -> void:
	kind = name
	add_to_group(&"persons")
	_model = (scenes[name] as PackedScene).instantiate()
	add_child(_model)
	if not looks.has(name):
		var look := StandardMaterial3D.new()
		look.albedo_texture = load(DIR + name + ".png")
		look.roughness = 0.8
		look.metallic_specular = 0.3
		if RenderingServer.get_current_rendering_method() == "gl_compatibility":
			look.disable_receive_shadows = true
		var hair: StandardMaterial3D = look.duplicate()
		hair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		hair.alpha_scissor_threshold = 0.35
		hair.cull_mode = BaseMaterial3D.CULL_DISABLED
		looks[name] = [look, hair]
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = looks[name][1 if mesh.name == &"Hair" else 0]
		mesh.visibility_range_end = VISIBLE
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mesh.name == &"Hair" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_player = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip: StringName in [&"idle", &"walk", &"jog"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_play(&"idle")
	_player.advance(randf() * 4.0)


## Puts him somewhere at once.
func place(where: Vector3, yaw: float) -> void:
	_ground = _floor(where)
	global_position = Vector3(where.x, _ground, where.z)
	_yaw = yaw
	rotation.y = yaw
	reset_physics_interpolation()


## Walks as fast as somebody and stops with him.
func keep_with(other: Person) -> void:
	_pace = other._pace
	_until_pause = other._until_pause
	_friend = other


func is_down() -> bool:
	return down_for >= 0.0


func _play(clip: StringName, blend := 0.25) -> void:
	if clip != _playing:
		_playing = clip
		_player.play(clip, blend)


## Metres along the ray to him, or -1. `way_` is a unit vector.
func hit_by_ray(from: Vector3, way_: Vector3, reach: float) -> float:
	var flat := Vector2(way_.x, way_.z)
	var there := Vector2(global_position.x - from.x, global_position.z - from.z)
	var a := flat.length_squared()
	if a < 0.0001:
		return -1.0
	var t := there.dot(flat) / a
	if t < 0.0 or t > reach + RADIUS or (there - flat * t).length_squared() > RADIUS * RADIUS:
		return -1.0
	var y := from.y + way_.y * t - global_position.y
	return t if y > 0.0 and y < 1.82 else -1.0


func hurt(amount: float, by: Node3D) -> void:
	if is_down():
		return
	health -= amount
	if health <= 0.0:
		down_for = 0.0
		speed = 0.0
		_play(&"die", 0.12)
		_player.speed_scale = 1.0
		if crowd:
			crowd.fell(self, by)
	else:
		scare()


## Runs away along the road, from wherever the noise was.
func scare(from := Vector3.INF) -> void:
	if is_down():
		return
	if _flee <= 0.0 and from.is_finite():
		way = 1.0 if Road.at(s + 3.0, 0.0).distance_squared_to(from) > Road.at(s - 3.0, 0.0).distance_squared_to(from) else -1.0
	_flee = randf_range(8.0, 13.0)
	_pause = 0.0


func _physics_process(delta: float) -> void:
	if is_down():
		down_for += delta
	else:
		_think(delta)
	_show(delta)


func _think(delta: float) -> void:
	_flee = maxf(_flee - delta, 0.0)
	var wanted := JOG * 1.05 if _flee > 0.0 else WALK * _pace
	if _pause > 0.0:
		_pause -= delta
		wanted = 0.0
	else:
		_until_pause -= delta
		if _until_pause < 0.0 and _flee <= 0.0:
			_until_pause = randf_range(12.0, 50.0)
			_pause = randf_range(2.0, 7.0)
	if _friend and _flee <= 0.0:
		if not is_instance_valid(_friend) or _friend.is_down() or _friend._flee > 0.0 or _friend.way != way or absf(Road.way(s, _friend.s)) > 4.0:
			_friend = null
		else:
			wanted = _friend.speed
	speed = move_toward(speed, wanted, delta * 4.0)
	if speed > 0.01:
		s = Road.around(s + speed * way * delta / Road.step(s))
		walk_to(Road.at(s, side), delta)
		_face(Road.heading(s) * way, delta)


## Goes on to a place close by, on whatever ground there is.
func walk_to(there: Vector3, delta: float) -> void:
	_look_down -= 1
	if _look_down <= 0:
		_look_down = 5 if speed > 2.0 else 9
		_ground = _floor(there)
	global_position = Vector3(there.x, lerpf(global_position.y, _ground, 1.0 - exp(-12.0 * delta)), there.z)


func _face(direction: Vector3, delta: float) -> void:
	_yaw = lerp_angle(_yaw, atan2(direction.x, direction.z), 1.0 - exp(-7.0 * delta))
	rotation.y = _yaw


func _floor(at: Vector3) -> float:
	var from := Vector3(at.x, (global_position.y if absf(global_position.y - at.y) < 3.0 else at.y) + 1.6, at.z)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1))
	if hit:
		return hit.position.y
	return crowd.terrain.height_at(at.x, at.z) if crowd and crowd.terrain else at.y


## Moves the limbs; those far away only in every second or fourth step.
func _show(delta: float) -> void:
	_late += delta
	_skip += 1
	var camera := get_viewport().get_camera_3d()
	var away := camera.global_position.distance_to(global_position) if camera else 0.0
	if away > VISIBLE + 5.0 or _skip % (1 if away < 22.0 else (2 if away < 45.0 else 4)):
		if away > VISIBLE + 5.0:
			_late = 0.0
		return
	if not is_down():
		if speed > 2.3:
			_play(&"jog")
			_player.speed_scale = speed / JOG * JOG / 2.421
		elif speed > 0.15:
			_play(&"walk")
			_player.speed_scale = speed / 1.454
		else:
			_play(&"idle")
			_player.speed_scale = 1.0
	_player.advance(_late)
	_late = 0.0
