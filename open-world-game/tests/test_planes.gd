extends SceneTree
## Aeroplanes: taking off, turning, stalling, landing, crashing, jumping out.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_planes.gd [-- kind]

const START := 1040.0

var _failures := 0
var home: Node3D
var hero: CharacterBody3D
var garage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _until(done: Callable, frames := 900) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frame
		if i % 4 == 0:
			OS.delay_msec(1)
	return false


func _run() -> void:
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	hero = home.get_node(^"Hero")
	garage = home.get_node(^"Garage")
	home.get_node(^"Traffic").count = 0
	home.get_node(^"Crowd")._count = 0
	var field: Node3D = home.get_node(^"Airfield")
	hero.stand_up(Vector3(1000, 9.3, 700), 0.0)
	await _until(func() -> bool: return field.planes.all(func(plane: Object) -> bool: return plane != null))
	_check(field.planes.all(func(plane: Object) -> bool: return plane != null), "six aeroplanes stand at the airport")
	await _wait(150)
	for i in field.planes.size():
		var plane: RigidBody3D = field.planes[i]
		var off: float = plane.global_position.distance_to(field.spot(i).origin)
		_check(off < 0.3 and plane.freeze, "%s %d stands still (%.2f m)" % [plane.data.title, i, off])
	var only := OS.get_cmdline_user_args()  # to test one kind at a time
	for i: int in [0, 1, 2]:
		if only.is_empty() or int(only[0]) == i:
			await _fly(field.planes[i], i)
	if only and int(only[0]) != 1:
		print("%d failures" % _failures)
		quit(1 if _failures else 0)
		return
	# Jumping out.
	var plane: RigidBody3D = field.planes[1]
	garage.fly(plane)
	plane.place(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1100, 200, 300)))
	plane.linear_velocity = Vector3(90, 0, 0)
	plane._last_velocity = plane.linear_velocity
	plane.rotor = 1.0
	await _wait(30)
	garage.use()
	_check(garage.flown == plane, "the first press only warns")
	garage.use()
	_check(garage.flown == null and hero.gliding, "the second one jumps out")
	await _wait(120)
	var falls: float = -hero.velocity.y
	await _until(func() -> bool: return not hero.gliding, 5000)
	await _wait(10)
	_check(absf(falls - 4.2) < 0.5 and hero.is_on_floor() and home.get_node(^"Life").health == 100.0, "floats down at %.1f m/s and lands unhurt" % falls)
	await _until(func() -> bool: return not is_instance_valid(plane) or plane.broken, 4000)
	_check(not is_instance_valid(plane) or plane.broken, "the empty jet crashes" + ("" if not is_instance_valid(plane) else " (%s, %.0f m/s, %.0f m up)" % [plane.global_position, plane.speed, plane.height]))
	_check(await _until(func() -> bool: return field.planes[1] != null and not field.planes[1].broken, 6000), "and a new one stands in its place later")
	print("%d failures" % _failures)
	quit(1 if _failures else 0)


func _fly(plane: RigidBody3D, i: int) -> void:
	var name: String = plane.data.title
	plane.place(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(START, 9.05, 720)))
	garage.fly(plane)
	_check(garage.flown == plane and not hero.model.visible, "%s: gets in" % name)
	Input.action_press(&"jump")
	await _wait(200)
	Input.action_release(&"jump")
	_check(plane.throttle == 1.0, "%s: the throttle stays at full power" % name)
	Input.action_press(&"move_back", 0.6)
	var up := await _until(func() -> bool: return plane.height > 4.0, 1500)
	var away: float = plane.global_position.x - START
	_check(up and away < 650.0 and plane.speed > plane.data.stall, "%s: takes off after %d m at %d km/h" % [name, away, plane.speed * 3.6])
	await _wait(420)
	Input.action_release(&"move_back")
	var high: float = plane.global_position.y
	_check(high > 50.0 and not plane.broken, "%s: climbs (%d m)" % [name, high])
	await _wait(360)
	var level: float = plane.global_position.y
	await _wait(240)
	_check(absf(plane.global_position.y - level) < 12.0 and absf(plane.global_basis.x.y) < 0.05, "%s: flies level with the stick let go (%.1f m, %d km/h)" % [name, plane.global_position.y - level, plane.speed * 3.6])
	var before: float = plane._heading()
	Input.action_press(&"move_right")
	await _wait(180)
	var turned: float = angle_difference(before, plane._heading())
	_check(plane.global_basis.x.y > 0.4 or turned < -0.3, "%s: banks and turns right (%.2f rad in 3 s)" % [name, turned])
	Input.action_release(&"move_right")
	await _wait(120)
	_check(not plane.broken and absf(plane.global_basis.x.y) < 0.1, "%s: levels its wings again" % name)
	# Without power.
	plane.place(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1000, 330, 300)))
	plane.linear_velocity = Vector3(plane.data.stall * 1.2, 0, 0)
	plane._last_velocity = plane.linear_velocity
	plane.throttle = 0.0
	Input.action_press(&"move_back")
	var fell := false
	for k in 700:
		await physics_frame
		fell = fell or plane.linear_velocity.y < -9.0
	Input.action_release(&"move_back")
	_check(fell and not plane.broken, "%s: stalls when it gets too slow" % name)
	# Landing.
	plane.place(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(700, 60, 720)))
	plane.linear_velocity = Vector3(plane.data.stall * 1.35, 0, 0)
	plane._last_velocity = plane.linear_velocity
	plane.throttle = 0.12
	Input.action_press(&"move_forward", 0.55)
	Input.action_press(&"sprint")
	await _until(func() -> bool: return plane.height < 0.3, 1500)
	Input.action_release(&"move_forward")
	var where: float = plane.global_position.x
	var stopped := await _until(func() -> bool: return plane.linear_velocity.length() < 1.0 or plane.broken, 1500)
	Input.action_release(&"sprint")
	_check(stopped and not plane.broken and plane.health > plane.data.health * 0.5, "%s: lands at x %d and stops at %d, health %d" % [name, where, plane.global_position.x, plane.health])
	garage.use()
	_check(garage.flown == null and hero.model.visible, "%s: gets out" % name)
	if i == 2:
		garage.fly(plane)
		plane.place(Transform3D(Basis(Vector3.UP, PI), Vector3(1300, 17, 640)))
		plane.linear_velocity = plane.global_basis.z * 70.0
		plane._last_velocity = plane.linear_velocity
		await _until(func() -> bool: return plane.broken, 600)
		await _wait(5)
		_check(plane.broken and garage.flown == null, "flying into the terminal destroys it")
		home.get_node(^"Life").heal(100.0)
		await _wait(5)
	else:
		plane.place(home.get_node(^"Airfield").spot(i))
	hero.stand_up(Vector3(1000, 9.3, 690), 0.0)
