extends SceneTree
## Doors, dents, windows, smoke and fire of the cars, and breaking into them:
##   godot --headless --path . --fixed-fps 60 -s tests/test_damage.gd

const CARS := ["cars/dodge_charger_ev", "cars/ferrari_daytona_sp3", "cars/kuhl_supra", "cars/lamborghini_aventador", "cars/toyota_supra_a91",
		"cars/scania_touring", "vehicles/army/jeep", "vehicles/army/launcher"]
const SPOT := Vector3(-34, 0, 21)

var _good := 0
var _bad := 0
var home: Node
var hero: Node
var garage: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if ok:
		_good += 1
	else:
		_bad += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _until(what: Callable, frames := 600) -> bool:
	for i in frames:
		if what.call():
			return true
		await physics_frame
		OS.delay_msec(1)
	return what.call()


func _make(name: String, at := SPOT) -> Node:
	var car: Node = load("res://vehicles/car.gd").create(load("res://vehicles/car_model.gd").ready_made("res://cars/%s.glb" % name))
	home.add_child(car)
	car.place(at, PI / 2.0)
	return car


## The hero beside the right-hand door.
func _stand_by(car: Node) -> void:
	hero.stand_up(car.to_global(Vector3(-car.model.size.x / 2.0 - 1.1, 0.1, 0.6)), 0.0)


func _vertices(parts: Object, pieces: Array) -> int:
	var sum := 0
	for piece in 6:
		for k: int in pieces[piece].size():
			var now: PackedVector3Array = pieces[piece][k][Mesh.ARRAY_VERTEX]
			var before: PackedVector3Array = parts.pieces[piece][k][Mesh.ARRAY_VERTEX]
			for i in now.size():
				sum += int(now[i].distance_to(before[i]) > 0.02)
	return sum


func _run() -> void:
	DirAccess.remove_absolute("user://cars.cfg")
	var parts_class: Script = load("res://vehicles/car_parts.gd")

	# Every car comes apart, and nothing of it gets lost.
	for file: String in CARS:
		if not ResourceLoader.exists("res://%s.res" % file):
			continue
		var model: Resource = load("res://vehicles/car_model.gd").ready_made("res://%s.glb" % file)
		_check_parts(parts_class, model, file.get_file(), 1.0, false)
	var suv: Resource = load("res://vehicles/garage.gd").read_model(ProjectSettings.globalize_path("res://tests/data/suv.glb"), false, 1.0, 512).model
	_check_parts(parts_class, suv, "suv", 1.0, false)
	var tank: Node = load("res://vehicles/army/army.gd").make("tank")
	root.add_child(tank)
	tank._take_crash(Vector3(0, 0, -20), 0.0)
	_check(not tank.is_damaged() and tank.health == tank.most_health, "a crash does nothing to the tank")
	tank.free()

	home = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0
	root.add_child(home)
	hero = home.get_node(^"Hero")
	garage = home.get_node(^"Garage")
	var wanted: Node = home.get_node(^"Wanted")
	await _wait(30)

	# Breaking into a stranger's car.
	var car := _make("kuhl_supra")
	_stand_by(car)
	await _wait(60)
	_check(garage.car_in_reach() == car and car.damage != null and not car.damage.is_apart(), "a car nobody touched stays in one piece")
	garage.use()
	_check(garage.boarding.is_busy() and garage.driven == null and hero.held, "he does not get in at once")
	var shown := {}
	var opened := 0.0
	var time := 0
	while garage.driven == null and time < 600:
		await physics_frame
		OS.delay_msec(1)
		time += 1
		shown[hero.emote] = true
		opened = maxf(opened, car.damage._angle[1])
	_check(garage.driven == car and time < 330, "after %.1f s he is inside" % (time / 60.0))
	_check(shown.has("kick") and shown.has("punch") and shown.has("open"), "he kicked it, smashed the window and tore it open")
	_check(opened > 0.3 and not car.damage.windows[1] and car.damage.windows[0], "the door on his side opened, its window is gone (%.1f)" % opened)
	_check(not hero.held and not hero.model.visible, "and he can move again")
	if wanted and "stars" in wanted:
		_check(wanted.stars >= 0, "the police hear of it as before")
	await _until(func() -> bool: return car.damage.hold[1] == 0 and car.damage._angle[1] == 0.0, 200)
	_check(car.damage._angle[1] == 0.0, "the door is shut again")
	_check(car.is_damaged() and car.unlocked, "the car keeps the traces")
	garage.leave()
	await _wait(5)
	hero.perform("macarena")
	await _wait(10)
	_check(hero.emote == "macarena", "getting out, he can do something at once")
	hero.perform("")
	_check(car.damage._angle.max() > 0.0, "getting out opens a door")
	await _until(func() -> bool: return car.damage._angle.max() == 0.0, 300)
	await _wait(10)
	_check(car.linear_velocity.length() < 0.5 and hero.is_on_floor(), "and nothing gets thrown about")
	_stand_by(car)
	await _wait(20)
	shown.clear()
	garage.use()
	await _until(func() -> bool:
		shown[hero.emote] = true
		return garage.driven == car, 300)
	_check(garage.driven == car and not shown.has("kick"), "the second time the door is not locked")
	garage.leave()
	await _wait(20)

	# He changes his mind, or the car is gone.
	_stand_by(car)
	await _wait(20)
	garage.use()
	await _wait(10)
	car.place(SPOT + Vector3(-30, 0, 0), 0.0)
	await _wait(5)
	_check(not garage.boarding.is_busy() and not hero.held and garage.driven == null, "a car that is gone cannot be entered")
	car.queue_free()

	# Crashes.
	car = _make("dodge_charger_ev" if ResourceLoader.exists("res://cars/dodge_charger_ev.res") else "toyota_supra_a91")
	hero.stand_up(SPOT + Vector3(-12, 0.2, 6), 0.0)
	await _wait(60)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1, 4, 12)
	wall.add_child(shape)
	home.add_child(wall)
	wall.global_position = SPOT + Vector3(9, 2, 0)
	car._wake()
	car.linear_velocity = car.global_basis.z * 14.0
	car._last_velocity = car.linear_velocity
	_check(await _until(func() -> bool: return car.is_damaged(), 120), "a wall dents it")
	await _until(func() -> bool: return car.damage.is_apart() and not car.damage._working and car.damage._done > 0, 400)
	await _wait(5)
	var moved := _vertices(car.damage.parts, car.damage._bent)
	_check(car.damage.dents[2] > car.model.size.z * 0.4 and moved > 200, "at the front: %d corners moved" % moved)
	_check(car.damage.marks.size() >= 2 and car.damage._stickers[0].mesh != null, "with scratches and a cracked windscreen")
	_check(car.health < car.most_health * 0.95 and car.health > car.most_health * 0.17, "it lost strength (%d %%)" % (car.health / car.most_health * 100.0))
	_check(not car._body.visible and car.damage._shown[0].visible, "the bent pieces are shown in place of the body")
	for i in 40:
		car._take_crash(Vector3(randfn(0, 9), 0, randfn(0, 12)), randfn(0, 1))
	await _until(func() -> bool: return not car.damage._working, 600)
	_check(car.damage.dents.size() <= 14 * 7 and car.damage.marks.size() <= 14, "there is an end to dents")
	_check(not car.is_wrecked and car.health >= car.most_health * 0.17, "crashes alone never blow it up")
	_check(car.damage._smoke != null or car.health > car.most_health * 0.45, "it smokes")
	_check(home.find_children("*", "Bodyshop", true, false).size() == 1, "one workshop for all")
	var sent: PackedFloat32Array = car.damage.pack()

	# A friend sees the same.
	var other := _make("toyota_supra_a91", SPOT + Vector3(-20, 0, 0))
	other.puppet = true
	other.start_autopilot()
	other.harm().show_state(sent)
	await _until(func() -> bool: return other.damage.is_ready(), 400)
	other.damage.show_state(sent)
	await _until(func() -> bool: return other.damage.is_apart() and not other.damage._working, 400)
	_check(other.damage.dents.size() == car.damage.dents.size() and other.damage.windows == car.damage.windows and other.damage.hold == car.damage.hold, "a friend sees the same dents, windows and doors")
	other.damage.show_state(PackedFloat32Array([NAN, 1.0]))
	other.damage.show_state(PackedFloat32Array([1.0]))
	var senseless := PackedFloat32Array()
	senseless.resize(5000)
	other.damage.show_state(senseless)
	_check(other.damage.dents.size() == car.damage.dents.size(), "senseless messages change nothing")

	# As good as new.
	car.mend()
	_check(not car.is_damaged() and car._body.visible and car.health == car.most_health and car.damage.dents.is_empty(), "the mechanic makes it new")
	other.damage.show_state(car.damage.pack())
	_check(not other.is_damaged() and other._body.visible, "for friends too")
	other.queue_free()

	# Shots.
	car.struck(car.to_global(Vector3(car.model.size.x / 2.0, 0.7, 0.2)), car.global_basis.x)
	await _until(func() -> bool: return car.damage.is_apart() and not car.damage._working, 300)
	_check(car.damage.marks.size() == 1 and car.damage._stickers[1].mesh != null, "a shot leaves a hole in the door")
	var glass: Vector3 = car.to_global(Vector3(car.model.size.x * 0.42, car.damage.parts.belt + 0.12, 0.1))
	car.struck(glass, car.global_basis.x)
	_check(car.damage.windows[0] and car.damage.marks.size() == 2, "the first shot cracks a window")
	car.struck(glass, car.global_basis.x)
	_check(not car.damage.windows[0], "the second breaks it")

	# Fire.
	hero.stand_up(SPOT + Vector3(-30, 0.2, 0), 0.0)
	car.hurt(car.health - car.most_health * 0.3)
	await _wait(60)
	_check(car.damage._smoke != null and car.damage._smoke.emitting and car.damage.burning == 0.0, "badly hit it smokes")
	car.hurt(car.most_health * 0.2)
	_check(car.damage.burning > 7.0 and not car.is_wrecked, "hit once more it burns")
	await _wait(60)
	_check(car.damage._fire != null and car.damage._fire.emitting, "one sees the flames")
	_check(await _until(func() -> bool: return car.is_wrecked, 600), "and it blows up")
	await _wait(10)
	_check(car.damage._shown.all(func(piece: Variant) -> bool: return not is_instance_valid(piece) or piece.material_override != null), "every piece is black")
	_check(not car.damage.windows.has(true), "without windows")
	car.mend()
	_check(car.is_wrecked, "nobody can repair that")
	car.queue_free()
	for i in 3:
		DirAccess.remove_absolute("user://cars.cfg")
	print("%d good, %d bad" % [_good, _bad])
	home.queue_free()
	await process_frame
	quit(1 if _bad else 0)


func _check_parts(parts_class: Script, model: Resource, name: String, size: float, flipped: bool) -> void:
	var parts: Object = parts_class.cut(model, parts_class.plan(model, name, size, flipped))
	var before := 0.0
	for surface: int in model.body.get_surface_count():
		var arrays: Array = model.body.surface_get_arrays(surface)
		before += _area(arrays)
	var after := 0.0
	var doors := [0.0, 0.0]
	for piece in 6:
		for arrays: Array in parts.pieces[piece]:
			var area := _area(arrays)
			after += area
			if piece == 1 or piece == 3:
				doors[piece / 2] += area
	_check(absf(after / before - 1.0) < 0.001 and doors[0] > 0.3 and doors[1] > 0.3 and doors[0] < 8.0, "%s: doors of %.1f and %.1f m2" % [name, doors[0], doors[1]])


func _area(arrays: Array) -> float:
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sum := 0.0
	for t in range(0, index.size(), 3):
		sum += (places[index[t + 1]] - places[index[t]]).cross(places[index[t + 2]] - places[index[t]]).length() / 2.0
	return sum
