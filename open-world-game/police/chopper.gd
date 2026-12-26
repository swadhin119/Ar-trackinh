class_name Chopper
extends AnimatableBody3D
## The helicopter of the army when it chases the player: circles around him, fires its gun and, with six stars,
## rockets. It can be shot down.

const FILE := "res://vehicles/helicopter/aw249.glb"
const ABOVE := 30.0
const AROUND := 42.0
const FAST := 42.0
const SEEN_TO := 480.0

static var _asked := false

var wanted: Wanted
var health := 700.0
var is_falling := false
var is_leaving := false
var velocity := Vector3.ZERO

var _angle := randf() * TAU
var _blades: Node3D
var _tail: Node3D
var _turned := 0.0
var _cool := 3.0
var _burst := 0
var _rocket := 6.0
var _sound: AudioStreamPlayer3D
var _light := SpotLight3D.new()
var _yaw := 0.0
var _terrain: Terrain
var _fallen := 0.0


static func is_ready() -> bool:
	if not _asked:
		_asked = true
		ResourceLoader.load_threaded_request(FILE)
	return ResourceLoader.load_threaded_get_status(FILE) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _ready() -> void:
	add_to_group(&"targets")
	collision_layer = 1 << (Aircraft.LAYER - 1)
	collision_mask = 0
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(3.4, 3.2, 14.0)
	shape.position = Vector3(0.0, 1.9, -1.5)
	add_child(shape)
	var model: Node3D = (load(FILE) as PackedScene).instantiate()
	add_child(model)
	_blades = model.find_child("rotor", true, false)
	_tail = model.find_child("tail_rotor", true, false)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = SEEN_TO
	_sound = Sounds.add(self, "rotor", Vector3.UP * 3.0, 340.0, -1.0)
	_sound.unit_size = 14.0
	_sound.play()
	_light.position = Vector3(0.0, 0.4, 5.0)
	_light.spot_range = 90.0
	_light.spot_angle = 11.0
	_light.light_energy = 220.0
	_light.light_color = Color(0.92, 0.95, 1.0)
	add_child(_light)


func hurt(amount: float, _by: Node3D = null, _push := Vector3.ZERO) -> void:
	if is_falling:
		return
	health -= amount
	if health <= 0.0:
		is_falling = true
		_light.visible = false
		(get_tree().get_first_node_in_group(&"combat") as Combat).explode(global_position + Vector3.UP * 2.0, 6.0, 40.0, null)


func _physics_process(delta: float) -> void:
	_turned = fposmod(_turned + Helicopter.SHOWN_SPIN * delta * (0.4 if is_falling else 1.0), TAU)
	_blades.rotation.y = _turned
	_tail.rotation.x = _turned * 2.0
	var here := global_position
	var ground := _terrain.height_at(here.x, here.z)
	if is_falling:
		_fall(delta, ground)
		return
	var goal := wanted.goal()
	var there := goal
	if is_leaving:
		there = here + (here - wanted.target()).normalized() * 100.0
	else:
		_angle += delta * 0.32
		there += Vector3(cos(_angle), 0.0, sin(_angle)) * AROUND
	var over := maxf(_terrain.height_at(there.x, there.z), maxf(ground, _terrain.height_at(here.x + velocity.x * 1.5, here.z + velocity.z * 1.5)))
	there.y = maxf(maxf(over, _terrain.water_level(there.x, there.z)) + ABOVE, goal.y + 14.0)
	var wish := ((there - here) * 0.7).limit_length(FAST)
	velocity = velocity.lerp(wish, 1.0 - exp(-1.3 * delta))
	var face := (goal - here) if not is_leaving else velocity
	_yaw = lerp_angle(_yaw, atan2(face.x, face.z), 1.0 - exp(-2.2 * delta))
	var turn := Basis(Vector3.UP, _yaw)
	var local := turn.inverse() * velocity
	global_transform = Transform3D(turn * Basis.from_euler(Vector3(clampf(local.z * 0.012, -0.3, 0.4), 0.0, clampf(-local.x * 0.014, -0.4, 0.4))), here + velocity * delta)
	var night := (get_tree().get_first_node_in_group(&"day_night") as DayNight).night_amount() if Engine.get_physics_frames() % 60 == 0 else -1.0
	if night >= 0.0:
		_light.visible = night > 0.3
	if _light.visible:
		_light.look_at(goal + Vector3.UP, Vector3.UP)
	if not is_leaving:
		_attack(delta)


func _attack(delta: float) -> void:
	_cool -= delta
	_rocket -= delta
	if not wanted.is_seen():
		return
	var there := wanted.target()
	var away := global_position.distance_to(there)
	if away > 120.0:
		return
	if _cool <= 0.0:
		if _burst <= 0:
			_burst = randi_range(6, 10)
		_burst -= 1
		_cool = 0.11 if _burst > 0 else randf_range(2.2, 3.6)
		wanted.fire_at(global_transform * Vector3(0.0, 0.5, 5.2), away, 0.42, 7.0, self)
	if wanted.stars >= 6 and _rocket <= 0.0:
		_rocket = randf_range(7.0, 11.0)
		var from := global_transform * Vector3(2.4, 1.0, 1.6)
		var to := there + wanted.motion() * 0.5 + Vector3(randfn(0.0, 4.0), 0.0, randfn(0.0, 4.0))
		(get_tree().get_first_node_in_group(&"combat") as Combat).launch("rocket", from, (to - from).normalized() * 90.0, self, 95.0, 6.5, 0.0)


func _fall(delta: float, ground: float) -> void:
	_fallen += delta
	velocity.y -= 7.0 * delta
	_yaw += delta * 4.5
	_sound.pitch_scale = maxf(_sound.pitch_scale - delta * 0.12, 0.4)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, 0.35), global_position + velocity * delta)
	if global_position.y < ground + 0.8 or _fallen > 12.0:
		(get_tree().get_first_node_in_group(&"combat") as Combat).explode(global_position + Vector3.UP, 11.0, 90.0, null)
		wanted.chopper_lost()
		queue_free()
