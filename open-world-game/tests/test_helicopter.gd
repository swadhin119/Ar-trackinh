extends SceneTree
## Gets into the helicopter, takes off, hovers, flies, turns, lands, gets out, and breaks it.
## Also turns the steering wheel on the screen.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_helicopter.gd

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _until(done: Callable, frames := 600) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frame
	return false


func _run() -> void:
	var home: Node = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0
	root.add_child(home)
	var garage: Node3D = home.get_node(^"Garage")
	var hero: CharacterBody3D = get_first_node_in_group(&"player")
	var heli: RigidBody3D = get_first_node_in_group(&"helicopters")
	var said := []
	garage.message.connect(func(text: String) -> void: said.append(text))
	heli.message.connect(func(text: String) -> void: said.append(text))
	await _wait(150)
	_check(heli.global_position.distance_to(MilitaryBase.helipad()) < 0.3 and heli.global_basis.y.y > 0.999, "stands upright on the helipad (%.2f m off)" % heli.global_position.distance_to(MilitaryBase.helipad()))
	_check(heli.freeze and heli.rotor == 0.0, "costs nothing while parked")
	_check(Road.is_paved(MilitaryBase.middle()) and MilitaryBase.contains(MilitaryBase.helipad()), "the yard is paved")
	var base: MilitaryBase = home.get_node(^"MilitaryBase")
	hero.stand_up(heli.global_position + Vector3(0.0, 0.1, 2.4), 0.0)
	_check(await _until(base.is_loaded, 900), "the base is loaded when one comes near")
	await _wait(10)
	_check(garage.helicopter_in_reach() == heli, "it can be entered from beside it")
	garage.use()
	await _wait(2)
	_check(garage.flown == heli and garage.ride() == heli and not hero.model.visible, "the hero gets in")
	Input.action_press(&"jump")
	await _wait(60)
	_check(heli.height < 0.3, "does not lift off before the rotor is up to speed")
	_check(await _until(func() -> bool: return heli.height > 25.0, 900), "takes off (%.0f m, climbs %.1f m/s)" % [heli.height, heli.linear_velocity.y])
	_check(heli.linear_velocity.y > 6.0 and heli.linear_velocity.y < 11.0, "climbs steadily, %.1f m/s" % heli.linear_velocity.y)
	Input.action_release(&"jump")
	await _wait(150)
	var from := heli.global_position
	await _wait(180)
	_check(heli.global_position.distance_to(from) < 1.5, "hovers when nothing is pressed (moved %.2f m in 3 s)" % heli.global_position.distance_to(from))
	garage.use()
	_check(garage.flown == heli and said.size() == 1, "one cannot get out in the air")
	# Turning on the spot, both ways.
	var yaw := heli.global_rotation.y
	Input.action_press(&"fly_left")
	await _wait(45)
	Input.action_release(&"fly_left")
	var turned := angle_difference(yaw, heli.global_rotation.y)
	_check(turned > 0.3, "turns left with the pedal (%.0f degrees)" % rad_to_deg(turned))
	await _wait(60)
	turned = angle_difference(yaw, heli.global_rotation.y)
	Input.action_press(&"fly_right")
	await _wait(60)
	Input.action_release(&"fly_right")
	_check(angle_difference(yaw + turned, heli.global_rotation.y) < -0.2, "and right")
	await _wait(60)
	# To the north west, over the open land.
	heli.place(Transform3D(Basis(Vector3.UP, PI), Vector3(280.0, 60.0, 380.0)))
	Input.action_press(&"move_forward")
	var low := INF
	var high := -INF
	var lean := 0.0
	for i in 480:
		await physics_frame
		lean = maxf(lean, heli.global_basis.y.angle_to(Vector3.UP))
		if i > 120:
			low = minf(low, heli.global_position.y)
			high = maxf(high, heli.global_position.y)
	_check(heli.speed > 25.0 and heli.speed < 60.0, "flies forward at %.0f km/h, leaning %.0f degrees" % [heli.speed * 3.6, rad_to_deg(lean)])
	_check(lean > 0.25 and lean < 0.6 and high - low < 5.0, "keeps its height on the way (%.1f m)" % (high - low))
	var before := heli.global_rotation.y
	Input.action_press(&"move_left", 0.7)
	await _wait(120)
	var bank := heli.global_basis.x.y
	Input.action_release(&"move_left")
	Input.action_release(&"move_forward")
	_check(angle_difference(before, heli.global_rotation.y) > 0.3 and bank < -0.1, "banks into a bend and turns (%.0f degrees)" % rad_to_deg(angle_difference(before, heli.global_rotation.y)))
	_check(await _until(func() -> bool: return Vector2(heli.linear_velocity.x, heli.linear_velocity.z).length() < 1.5, 900), "stops by itself when the stick is let go")
	_check(heli.global_basis.y.y > 0.98, "and is level again")
	# The end of the world.
	heli.place(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(3440.0, 200.0, -300.0)))
	Input.action_press(&"move_forward")
	var far := 0.0
	for i in 600:
		await physics_frame
		far = maxf(far, heli.global_position.x)
	Input.action_release(&"move_forward")
	_check(far > 3450.0 and far < 3584.0, "cannot leave the world (%.0f)" % far)
	Input.action_press(&"jump")
	await _wait(900)
	Input.action_release(&"jump")
	_check(heli.global_position.y < 325.0, "nor the sky (%.0f m)" % heli.global_position.y)
	# Landing by just holding DOWN.
	var pad := MilitaryBase.helipad()
	heli.place(Transform3D(Basis(Vector3.UP, 0.4), pad + Vector3.UP * 30.0))
	await _wait(60)
	Input.action_press(&"sprint")
	var hardest := 0.0
	var last := heli.linear_velocity
	var landed := false
	for i in 1200:
		await physics_frame
		hardest = maxf(hardest, (heli.linear_velocity - last).length())
		last = heli.linear_velocity
		if heli.is_landed() and heli.linear_velocity.length() < 0.2:
			landed = true
			break
	Input.action_release(&"sprint")
	_check(landed and not heli.broken and heli.global_position.distance_to(pad) < 4.0, "lands softly on the pad (touches down at %.1f m/s, %.1f m off)" % [hardest, heli.global_position.distance_to(pad)])
	garage.use()
	await _wait(5)
	_check(garage.flown == null and hero.model.visible and hero.global_position.distance_to(heli.global_position) < 9.0, "the hero gets out beside it")
	await _wait(60)
	_check(hero.is_on_floor(), "and stands on the ground")
	_check(await _until(func() -> bool: return heli.freeze, 900) and heli.rotor == 0.0, "the rotor stops and it rests")
	# A crash into a hangar.
	garage.fly(heli)
	await _wait(300)
	heli.place(Transform3D(Basis(Vector3.UP, 0.0), pad + Vector3(6.0, 5.0, -2.0)))
	await _wait(50)
	heli.linear_velocity = Vector3(0.0, 0.0, 28.0)
	_check(await _until(func() -> bool: return heli.broken, 240), "breaks when it flies into a hangar")
	_check(await _until(func() -> bool: return not heli.broken, 1800), "and is repaired after a while")
	_check(await _until(func() -> bool: return heli.global_basis.y.y > 0.8, 600), "upright (%.2f)" % heli.global_basis.y.y)
	garage.leave()

	# ---- the steering wheel on the screen
	var pad_: Control = home.find_children("*", "TouchControls", true, false)[0]
	pad_.visible = true
	pad_.set_process_input(true)
	await _until(func() -> bool: return not garage.cars.is_empty(), 4000)
	while garage.cars.is_empty():
		OS.delay_msec(5)
		await process_frame
	var car = garage.cars.values()[0]
	garage.enter(car)
	await _wait(5)
	var middle: Vector2 = pad_._wheel_rest()
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.pressed = true
	touch.position = pad_.get_global_transform_with_canvas() * (middle + Vector2(0.0, -120.0))
	pad_._touch_down(3, middle + Vector2(0.0, -120.0))
	for i in 11:
		pad_._drag(3, middle + Vector2(0.0, -120.0).rotated(-i * 0.1))
	_check(absf(pad_._wheel + 1.0) < 0.01 and absf(Input.get_action_strength(&"move_left") - 1.0 / pad_.WHEEL_LOCK) < 0.01, "the steering wheel follows the thumb: %.2f" % Input.get_action_strength(&"move_left"))
	await _wait(20)
	_check(car._steer > 0.15, "and turns the front wheels to the left (%.2f)" % car._steer)
	for i in 40:
		pad_._drag(3, middle + Vector2(0.0, -120.0).rotated(-1.0 + i * 0.1))
	_check(is_equal_approx(Input.get_action_strength(&"move_right"), 1.0), "to full lock on the other side")
	pad_._touch_up(3)
	await _until(func() -> bool: return pad_._wheel == 0.0, 60)
	_check(pad_._wheel == 0.0 and Input.get_axis(&"move_left", &"move_right") == 0.0, "springs back when it is let go")
	garage.leave()

	print("%d failure(s)" % _failures)
	quit(1 if _failures else 0)
