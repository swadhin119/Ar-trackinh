class_name Bodyshop
extends Node
## A thread that cuts and bends the bodies of cars, one after the other, so that the game never waits for it.
## It also keeps what breaks off: shards, sparks, and doors that lie on the road.

const MOST_LYING := 6
const LIES := 30.0  # seconds

var _thread: Thread
var _waiting: Array[Dictionary] = []
var _running := {}


var _bursts := {}  # kind -> Array[CPUParticles3D]
var _lying: Array[RigidBody3D] = []


static func of(node: Node) -> Bodyshop:
	var shop: Bodyshop = node.get_tree().get_first_node_in_group(&"bodyshop")
	if shop == null:
		shop = Bodyshop.new()
		shop.name = "Bodyshop"
		shop.add_to_group(&"bodyshop")
		# With the world, so that nothing stays lying about in the lobby.
		var world := node.get_tree().get_first_node_in_group(&"garage")
		(world if world else node.get_tree().root).add_child(shop)
	return shop


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS


## `work` runs in the thread; its result goes to `done`, unless whoever asked is gone by then.
func ask(who: Node, work: Callable, done: Callable) -> void:
	_waiting.append({who = who, work = work, done = done})


func is_idle() -> bool:
	return _thread == null and _waiting.is_empty()


func _process(_delta: float) -> void:
	if _thread:
		if _thread.is_alive():
			return
		var result: Variant = _thread.wait_to_finish()
		_thread = null
		if is_instance_valid(_running.who):
			_running.done.call(result)
	while _thread == null and _waiting:
		_running = _waiting.pop_front()
		if is_instance_valid(_running.who):
			_thread = Thread.new()
			_thread.start(_running.work, Thread.PRIORITY_LOW)


func _exit_tree() -> void:
	while _thread and _thread.is_alive():
		RenderingServer.force_sync()  # the thread may be waiting for the renderer
		OS.delay_msec(5)
	if _thread:
		_thread.wait_to_finish()


# ---------------------------------------------------------------- what flies about

func burst(kind: StringName, where: Vector3, motion: Vector3) -> void:
	if not _bursts.has(kind):
		_bursts[kind] = [_make_burst(kind), _make_burst(kind)]
	var pair: Array = _bursts[kind]
	var one: CPUParticles3D = pair.pop_front()
	pair.append(one)
	one.global_position = where
	var speed := motion.length()
	one.direction = (motion / speed + Vector3.UP * 0.4).normalized() if speed > 0.1 else Vector3.UP
	one.initial_velocity_min = speed * 0.5 + 0.6
	one.initial_velocity_max = speed + (2.6 if kind == &"glass" else 7.0)
	one.restart()


func _make_burst(kind: StringName) -> CPUParticles3D:
	var one := CPUParticles3D.new()
	var is_glass := kind == &"glass"
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.disable_receive_shadows = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shape: PrimitiveMesh
	if is_glass:
		shape = PrismMesh.new()
		(shape as PrismMesh).size = Vector3(0.05, 0.06, 0.006)
		look.albedo_color = Color(0.62, 0.78, 0.8)
		look.metallic = 0.4
		look.roughness = 0.1
	else:
		shape = BoxMesh.new()
		(shape as BoxMesh).size = Vector3(0.012, 0.09, 0.012)
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.albedo_color = Color(1.0, 0.78, 0.35)
		one.particle_flag_align_y = true
	shape.material = look
	one.mesh = shape
	one.emitting = false
	one.one_shot = true
	one.explosiveness = 0.95
	one.amount = 34 if is_glass else 18
	one.lifetime = 1.1 if is_glass else 0.5
	one.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	one.emission_box_extents = Vector3(0.35, 0.2, 0.35) if is_glass else Vector3.ONE * 0.1
	one.spread = 60.0
	one.gravity = Vector3(0.0, -9.8, 0.0)
	one.scale_amount_min = 0.4
	one.scale_amount_max = 1.3
	if is_glass:
		one.angle_min = -180.0
		one.angle_max = 180.0
		one.particle_flag_rotate_y = true
	one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(one)
	return one


static func smoke() -> CPUParticles3D:
	var one := _cloud("puff.png", false, 1.3)
	one.amount = 11
	one.lifetime = 2.0
	one.initial_velocity_min = 1.2
	one.initial_velocity_max = 2.0
	one.scale_amount_curve = _curve(0.3, 1.5)
	return one


static func fire() -> CPUParticles3D:
	var one := _cloud("fire.png", true, 1.15)
	one.amount = 9
	one.lifetime = 0.75
	one.initial_velocity_min = 0.9
	one.initial_velocity_max = 1.7
	one.anim_speed_min = 1.0
	one.anim_speed_max = 1.0
	one.scale_amount_curve = _curve(0.9, 0.35)
	return one


static func _curve(from: float, to: float) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(from, to)
	curve.add_point(Vector2(0.0, from))
	curve.add_point(Vector2(1.0, to))
	return curve


static func _cloud(file: String, is_fire: bool, size: float) -> CPUParticles3D:
	var one := CPUParticles3D.new()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.disable_receive_shadows = true
	look.albedo_texture = load(Combat.PICTURES + file)
	if is_fire:
		look.particles_anim_h_frames = 4
		look.particles_anim_v_frames = 4
	var square := QuadMesh.new()
	square.size = Vector2.ONE * size
	square.material = look
	one.mesh = square
	one.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	one.emission_sphere_radius = 0.3
	one.direction = Vector3.UP
	one.spread = 12.0
	one.gravity = Vector3(0.0, 0.5, 0.0)
	one.angle_min = -40.0
	one.angle_max = 40.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fade.add_point(0.15, Color.WHITE)
	fade.add_point(0.5, Color(1.0, 1.0, 1.0, 0.7))
	one.color_ramp = fade
	one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return one


## Lets pieces of a car fall. `box` is their size around `there`, the place of the hinge.
func drop(pieces: Array[MeshInstance3D], there: Transform3D, motion: Vector3, box: AABB) -> void:
	var body := RigidBody3D.new()
	body.mass = 25.0
	body.collision_layer = 0
	body.collision_mask = 1
	body.angular_damp = 0.8
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = box.get_center()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = box.size.max(Vector3.ONE * 0.08)
	shape.position = box.get_center()
	body.add_child(shape)
	add_child(body)
	body.global_transform = there.orthonormalized()
	for piece in pieces:
		piece.reparent(body, false)
	body.linear_velocity = motion
	body.angular_velocity = Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)) * 2.5
	_lying.append(body)
	if _lying.size() > MOST_LYING:
		var oldest: RigidBody3D = _lying.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	get_tree().create_timer(LIES).timeout.connect(func() -> void:
		if is_instance_valid(body):
			_lying.erase(body)
			body.queue_free())
