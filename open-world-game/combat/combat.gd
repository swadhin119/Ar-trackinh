class_name Combat
extends Node3D
## Shots, explosions and what one sees and hears of them. Persons are hit by calculation, everything else by
## the physics. All effects are made once and used again, so that a fight costs nothing new.

const PICTURES := "res://weapons/models/"
const TRACERS := 8
const PUFFS := 10
const BLASTS := 4
const GRAVITY := Vector3(0.0, -9.8, 0.0)

## Somebody shot or something blew up here: people run, enemies listen.
signal noise(where: Vector3, reach: float, by: Node3D)
## For friends: they see and hear the same.
signal shown(from: Vector3, to: Vector3, sound: String, by: Node3D)
signal launched(kind: String, from: Vector3, velocity: Vector3, by: Node3D, radius: float, pull: float)


class Shell:
	var node: Node3D
	var velocity := Vector3.ZERO
	var pull := 1.0
	var by: Node3D
	var damage := 0.0
	var radius := 0.0
	var left := 8.0


var _tracers: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _puffs: Array[MeshInstance3D] = []
var _blasts: Array[MeshInstance3D] = []
var _until := {}  # effect -> seconds left
var _light := OmniLight3D.new()
var _sounds: Array[AudioStreamPlayer3D] = []
var _next_sound := 0
var _shells: Array[Shell] = []
var _rocket: Mesh
var _grenade: Mesh


func _ready() -> void:
	add_to_group(&"combat")
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	for i in TRACERS:
		var tracer := _effect(BoxMesh.new(), _look("", Color(1.0, 0.82, 0.45, 0.75), true, false))
		tracer.mesh.size = Vector3(0.025, 0.025, 1.0)
		_tracers.append(tracer)
	for i in 4:
		_flashes.append(_effect(QuadMesh.new(), _look("flash.png", Color(1.0, 0.85, 0.55), true, true)))
		_flashes[i].mesh.size = Vector2(0.55, 0.55)
	for i in PUFFS:
		_puffs.append(_effect(QuadMesh.new(), _look("puff.png", Color(0.62, 0.58, 0.5), false, true)))
		_puffs[i].mesh.size = Vector2(0.5, 0.5)
	for i in BLASTS:
		var look := _look("fire.png", Color.WHITE, false, true)
		look.uv1_scale = Vector3(0.25, 0.25, 1.0)
		_blasts.append(_effect(QuadMesh.new(), look))
		_blasts[i].mesh.size = Vector2(9.0, 9.0)
	_light.light_color = Color(1.0, 0.6, 0.25)
	_light.omni_range = 28.0
	_light.visible = false
	add_child(_light)
	for i in 6:
		_sounds.append(Sounds.add(self, "shot_pistol", Vector3.ZERO, 260.0))
		_sounds[i].unit_size = 11.0


func _look(file: String, color: Color, glows: bool, turned: bool) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if glows else BaseMaterial3D.BLEND_MODE_MIX
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.albedo_color = color
	look.disable_receive_shadows = true
	if file:
		look.albedo_texture = load(PICTURES + file)
	if turned:
		look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		look.billboard_keep_scale = true
	return look


func _effect(mesh: Mesh, look: Material) -> MeshInstance3D:
	var effect := MeshInstance3D.new()
	mesh.surface_set_material(0, look)
	effect.mesh = mesh
	effect.visible = false
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(effect)
	return effect


## The one of these that was used longest ago.
func _take(from: Array[MeshInstance3D], seconds: float) -> MeshInstance3D:
	var pick := from[0]
	for effect in from:
		if _until.get(effect, 0.0) < _until.get(pick, 0.0):
			pick = effect
	_until[pick] = seconds
	pick.visible = true
	return pick


func play(sound: String, where: Vector3, db := 0.0, pitch := 1.0) -> void:
	var player := _sounds[_next_sound]
	_next_sound = (_next_sound + 1) % _sounds.size()
	player.stream = Sounds.stream(sound)
	player.global_position = where
	player.volume_db = db
	player.pitch_scale = pitch * randf_range(0.95, 1.05)
	player.play()


# ---------------------------------------------------------------- shots

## One bullet. Returns what it met: {position, person, car} (person and car may be null).
func shoot(from: Vector3, to: Vector3, damage: float, by: Node3D, leave_out: Array[RID] = []) -> Dictionary:
	var way := to - from
	var length := way.length()
	way /= maxf(length, 0.001)
	var ray := PhysicsRayQueryParameters3D.create(from, to, 3, leave_out)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var reach := from.distance_to(hit.position) if hit else length
	var result := {position = from + way * reach, person = null, car = null}
	var head := false
	for person: Person in get_tree().get_nodes_in_group(&"persons"):
		if person == by or person.is_down():
			continue
		var at := person.hit_by_ray(from, way, reach)
		if at >= 0.0:
			reach = at
			result.person = person
			result.position = from + way * at
			head = result.position.y > person.global_position.y + 1.45
	if result.person:
		(result.person as Person).hurt(damage * (2.2 if head else 1.0), by)
		_puff(result.position, Color(0.75, 0.7, 0.62), 0.6)
	elif hit:
		_puff(hit.position + hit.normal * 0.05, Color(0.62, 0.58, 0.5), 1.0)
		var car := hit.collider as Car
		if car:
			result.car = car
		if hit.collider.has_method(&"hurt"):
			hit.collider.hurt(damage, by)
		if car:
			car.struck(hit.position, hit.normal)
	return result


## The line, flash and bang of a shot.
func show_shot(from: Vector3, to: Vector3, sound: String, by: Node3D) -> void:
	var length := from.distance_to(to)
	if length > 2.0:
		var tracer := _take(_tracers, 0.045)
		var start := randf_range(0.0, 0.35)
		tracer.global_transform = Transform3D(Basis.looking_at((to - from) / length, Vector3.UP if absf((to - from).y) < length * 0.99 else Vector3.RIGHT) * Basis.from_scale(Vector3(1.0, 1.0, length * (0.85 - start))), from.lerp(to, start + (0.85 - start) / 2.0))
	var flash := _take(_flashes, 0.05)
	flash.global_position = from
	flash.scale = Vector3.ONE * randf_range(0.7, 1.2)
	play(sound, from)
	noise.emit(from, 75.0, by)
	shown.emit(from, to, sound, by)


func _puff(where: Vector3, color: Color, size: float) -> void:
	var puff := _take(_puffs, 0.35)
	puff.global_position = where
	puff.set_meta(&"size", size)
	(puff.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = color


# ---------------------------------------------------------------- explosions

## Hurts everybody and everything close by. `by` gets the credit.
func explode(where: Vector3, radius: float, damage: float, by: Node3D) -> void:
	var blast := _take(_blasts, 0.8)
	blast.global_position = where + Vector3.UP * radius * 0.22
	blast.set_meta(&"size", radius / 6.5)
	_light.global_position = where + Vector3.UP * 1.5
	_light.visible = true
	_until[_light] = 0.22
	play("explosion", where, 6.0)
	for person: Person in get_tree().get_nodes_in_group(&"persons"):
		var away := person.global_position.distance_to(where)
		if away < radius and not person.is_down():
			person.hurt(damage * (1.0 - away / radius * 0.7), by)
	for car: Car in get_tree().get_nodes_in_group(&"cars"):
		var gap := maxf(car.global_position.distance_to(where) - car.model.size.z * 0.35, 0.0)
		if gap < radius:
			car.hurt(damage * 2.0 * (1.0 - gap / radius * 0.7), by, (car.global_position - where).normalized())
	for group: StringName in [&"targets", &"aircraft"]:
		for target: Node3D in get_tree().get_nodes_in_group(group):
			var gap := maxf(target.global_position.distance_to(where) - 4.0, 0.0)
			if gap < radius and target != by and target.has_method(&"hurt"):
				target.hurt(damage * 2.0 * (1.0 - gap / radius * 0.7), by)
	var life: Life = get_tree().get_first_node_in_group(&"life")
	if life:
		var away := life.hero.global_position.distance_to(where)
		if away < radius and life.hero.model.visible:
			life.hurt(damage * 0.45 * (1.0 - away / radius), where)
	noise.emit(where, 130.0, by)


## A shell, rocket or grenade that flies until it meets something.
func launch(kind: String, from: Vector3, velocity: Vector3, by: Node3D, damage: float, radius: float, pull := 1.0) -> void:
	if _rocket == null:
		_rocket = Weapon.mesh("rocket")
	var shell := Shell.new()
	shell.node = MeshInstance3D.new()
	shell.node.mesh = _rocket
	shell.node.scale = Vector3.ONE * (1.6 if kind == "rocket" else 0.8)
	shell.velocity = velocity
	shell.by = by
	shell.damage = damage
	shell.radius = radius
	shell.pull = pull
	add_child(shell.node)
	shell.node.global_position = from
	_shells.append(shell)
	var flash := _take(_flashes, 0.09)
	flash.global_position = from
	flash.scale = Vector3.ONE * 4.0
	noise.emit(from, 110.0, by)
	launched.emit(kind, from, velocity, by, radius, pull)


## Which way to fire so that it comes down at a place, or straight at it if that is too far. `steep` takes the high way.
static func aim_at(from: Vector3, to: Vector3, speed: float, pull := 1.0, steep := false) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var x := flat.length()
	var y := to.y - from.y
	var g := 9.8 * pull
	var root := pow(speed, 4.0) - g * (g * x * x + 2.0 * y * speed * speed)
	if x < 0.5 or root < 0.0:
		return ((to - from).normalized() + Vector3.UP * (0.8 if root < 0.0 else 0.0)).normalized() * speed
	var angle := atan((speed * speed + (sqrt(root) if steep else -sqrt(root))) / (g * x))
	return (flat / x * cos(angle) + Vector3.UP * sin(angle)) * speed


func throw_grenade(from: Vector3, velocity: Vector3, by: Node3D, damage: float = Weapon.GRENADE.damage) -> void:
	launched.emit("grenade", from, velocity, by, 0.0, 1.0)
	if _grenade == null:
		_grenade = Weapon.mesh("grenade")
	var body := RigidBody3D.new()
	body.mass = 0.6
	body.collision_layer = 0
	body.collision_mask = 3
	body.angular_velocity = Vector3(randf(), randf(), randf()) * 12.0
	body.linear_velocity = velocity
	body.angular_damp = 3.0
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.bounce = 0.3
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.05
	body.add_child(shape)
	var picture := MeshInstance3D.new()
	picture.mesh = _grenade
	picture.scale = Vector3.ONE * 1.5
	body.add_child(picture)
	add_child(body)
	body.global_position = from
	get_tree().create_timer(Weapon.GRENADE.fuse, false, true).timeout.connect(func() -> void:
		if is_instance_valid(body) and is_inside_tree():
			explode(body.global_position, Weapon.GRENADE.radius, damage, by if is_instance_valid(by) else null)
			body.queue_free())


func _physics_process(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var shell := _shells[i]
		shell.left -= delta
		shell.velocity += GRAVITY * shell.pull * delta
		var before := shell.node.global_position
		var after := before + shell.velocity * delta
		var by := shell.by if is_instance_valid(shell.by) else null
		var ray := PhysicsRayQueryParameters3D.create(before, after, 3, [(by as CollisionObject3D).get_rid()] if by is CollisionObject3D else [])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		var stop: Vector3 = hit.position if hit else after
		for person: Person in get_tree().get_nodes_in_group(&"persons"):
			if not hit and not person.is_down() and person.hit_by_ray(before, shell.velocity.normalized(), before.distance_to(after)) >= 0.0:
				hit = {position = person.global_position}
				stop = person.global_position + Vector3.UP
		if hit or shell.left < 0.0:
			_shells.remove_at(i)
			shell.node.queue_free()
			explode(stop, shell.radius, shell.damage, by)
		else:
			shell.node.global_transform = Transform3D(Basis.looking_at(shell.velocity.normalized(), Vector3.UP if absf(shell.velocity.normalized().y) < 0.99 else Vector3.RIGHT) * Basis.from_scale(shell.node.scale), after)


func _process(delta: float) -> void:
	for effect: Node3D in _until.keys():
		var left: float = _until[effect] - delta
		_until[effect] = left
		if left <= 0.0:
			effect.visible = false
			_until.erase(effect)
		elif effect == _light:
			_light.light_energy = left / 0.22 * 9.0
		elif effect in _puffs:
			effect.scale = Vector3.ONE * lerpf(2.2, 0.6, left / 0.35) * float(effect.get_meta(&"size"))
			((effect as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = left / 0.35 * 0.8
		elif effect in _blasts:
			var frame := clampi(int((1.0 - left / 0.8) * 16.0), 0, 15)
			effect.scale = Vector3.ONE * float(effect.get_meta(&"size")) * lerpf(1.25, 0.8, left / 0.8)
			((effect as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).uv1_offset = Vector3(frame % 4 * 0.25, frame / 4 * 0.25, 0.0)
