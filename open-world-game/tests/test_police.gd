extends SceneTree
## The police: what brings stars, who comes, the chase, the arrest and how to get away.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_police.gd -- [crimes|chase|arrest|army|jungle]   (all without a word)

var _failures := 0
var home: Node3D
var hero: CharacterBody3D
var garage: Node3D
var life: Node
var crowd: Node3D
var wanted: Node3D
var traffic: Node3D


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
		if i % 4 == 0:
			OS.delay_msec(1)
	return false


func _car(where: Vector3, turn: float, parent: Node3D = home) -> RigidBody3D:
	var car: RigidBody3D = load("res://vehicles/car.gd").create(load("res://vehicles/car_model.gd").ready_made("res://cars/toyota_supra_a91.glb"))
	parent.add_child(car)
	car.place(where, turn)
	return car


func _clear() -> void:
	wanted._finish(false)
	for unit in wanted.units:
		unit.remove()
	wanted.units.clear()
	if wanted.chopper:
		wanted.chopper.queue_free()
		wanted.chopper = null
	if garage.ride():
		garage.leave()
	life.is_down = false
	hero.fallen = false
	life.health = 100.0


func _road(i: int) -> Vector3:
	return load("res://world/road/road.gd").point(i)


func _run() -> void:
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	hero = home.get_node(^"Hero")
	garage = home.get_node(^"Garage")
	life = home.get_node(^"Life")
	crowd = home.get_node(^"Crowd")
	wanted = home.get_node(^"Wanted")
	traffic = home.get_node(^"Traffic")
	traffic.count = 0
	crowd._count = 0
	await _wait(20)
	var chosen := OS.get_cmdline_user_args()
	for part: String in ["crimes", "chase", "arrest", "army", "jungle"]:
		if chosen.is_empty() or part in chosen:
			await call("_" + part)
			_clear()
			await _wait(5)
	print("%d failures" % _failures)
	quit(1 if _failures else 0)


func _crimes() -> void:
	_check(wanted.stars == 0, "no stars at first")
	await _until(func() -> bool: return crowd._scene("david") != null)
	for i in 10:
		var person: Node3D = load("res://characters/people/person.gd").create("david")
		person.crowd = crowd
		crowd.add_child(person)
		person.place(hero.global_position + Vector3(3, 0, 3), 0.0)
		person.hurt(500.0, hero)
		if i == 8:
			_check(wanted.stars == 0, "nine people: not yet")
		person.queue_free()
	_check(wanted.stars == 1, "ten people: the police come")
	_clear()
	garage.entered.emit(_car(Vector3(0, 0, 40), 0.0, traffic))
	_check(wanted.stars == 1, "stealing a car of the traffic: one star")
	_clear()
	var own := _car(Vector3(0, 0, 40), 0.0)
	garage.entered.emit(own)
	_check(wanted.stars == 0, "his own car: none")
	for each: Array in [[&"soldier", 3], [&"bank", 4], [&"big_bank", 5]]:
		wanted.crime(each[0])
		_check(wanted.stars == each[1], "%s: %d stars" % each)
		_clear()
	for i in 12:
		wanted.crime(&"soldier")
	_check(wanted.stars == 6, "never more than six")


func _chase() -> void:
	var here := _road(100)
	var way: Vector3 = load("res://world/road/road.gd").heading(100.0)
	var car := _car(here, atan2(way.x, way.z))
	hero.stand_up(here + Vector3(4, 0.3, 0), 0.0)
	garage.enter(car)
	wanted.crime(&"theft")
	_check(await _until(func() -> bool: return wanted.units.size() == 1, 1500), "a police car comes")
	if wanted.units.is_empty():
		return
	var first: float = wanted.units[0].where().distance_to(car.global_position)
	_check(first > 55.0, "from out of sight (%d m)" % first)
	# The player drives on along the road by himself.
	var least := INF
	var Road_ = load("res://world/road/road.gd")
	var closest := 0.0
	var beats := 0
	car.ai = true
	for i in 2400:
		var at: Vector2 = Road_.locate(car.global_position)
		var goal: Vector3 = car.global_transform.affine_inverse() * Road_.at(Road_.around(at.x + 7.0), -1.8)
		car.steer_by(clampf((13.0 - car.speed) * 0.4, -1.0, 1.0), clampf(atan2(goal.x, goal.z) * 1.6, -1.0, 1.0))
		await physics_frame
		if wanted.units:
			var away: float = wanted.units[0].where().distance_to(car.global_position)
			least = minf(least, away)
			closest += float(away < 40.0)
		beats += 1
	car.ai = false
	_check(least < 14.0 and closest / beats > 0.4, "it catches up and stays close (%.0f m, %d %% of the time)" % [least, 100.0 * closest / beats])
	_check(wanted.stars >= 1 and car.global_position.distance_to(here) > 60.0, "while he drives %d m" % car.global_position.distance_to(here))
	# Getting away: another car that nobody knows.
	garage.leave()
	hero.stand_up(Vector3(-300, home.get_node(^"Terrain").height_at(-300, -300) + 0.3, -300), 0.0)
	for unit in wanted.units:
		unit.remove()
	wanted.units.clear()
	wanted._next_unit = 1000.0
	await _wait(60 * 3)
	_check(wanted.is_searching() or wanted.unseen > 1.5, "they lose sight of him (%.1f s)" % wanted.unseen)
	garage.enter(_car(hero.global_position + Vector3(2, 0, 2), 0.0))
	await _until(func() -> bool: return wanted.stars == 0, 60 * 7)
	_check(wanted.stars == 0, "changing the car where nobody sees it shakes them off")
	wanted.crime(&"theft")
	garage.leave()
	wanted._next_unit = 1000.0
	var frames := 0
	while wanted.stars > 0 and frames < 60 * 40:
		await physics_frame
		frames += 1
	_check(wanted.stars == 0 and frames > 60 * 15, "hiding does too, after %d s" % (frames / 60))


func _arrest() -> void:
	hero.stand_up(_road(100) + Vector3(0, 0.3, 0), 0.0)
	life.money = 1000
	wanted.crime(&"theft")
	var out := await _until(func() -> bool: return wanted.units and wanted.units[0].officers.size() == 2, 3600)
	_check(out, "two officers get out next to him")
	var busted := await _until(func() -> bool: return life.is_down, 1800)
	_check(busted and life.down_text == "BUSTED" and wanted.stars == 0, "and arrest him")
	await _until(func() -> bool: return not life.is_down, 600)
	_check(life.money == 800 and life.health > 90.0 and not hero.fallen, "that costs a fine (Rs %d left)" % life.money)


func _army() -> void:
	hero.stand_up(_road(100) + Vector3(0, 0.3, 0), 0.0)
	for i in 12:
		wanted.crime(&"soldier")
	life.health = 100.0
	var kinds := {}
	var hits := [0]
	life.hit.connect(func(_a: float, _b: Vector3) -> void: hits[0] += 1)
	for i in 3600:
		life.health = 100.0
		await physics_frame
		OS.delay_usec(300)
		for unit in wanted.units:
			kinds[unit.kind] = true
		if wanted.chopper:
			kinds["chopper"] = true
		if kinds.size() == 4 and hits[0] > 5:
			break
	_check(kinds.size() == 4, "six stars bring everybody: %s" % [kinds.keys()])
	_check(hits[0] > 3, "and they shoot (%d hits)" % hits[0])
	if wanted.chopper:
		var there: Vector3 = wanted.chopper.global_position
		_check(there.y > 15.0 and there.distance_to(hero.global_position) < 250.0, "the helicopter circles %d m up" % there.y)
		wanted.chopper.hurt(2000.0, hero)
		_check(await _until(func() -> bool: return wanted.chopper == null, 900), "it can be shot down")


func _jungle() -> void:
	var lands: Node3D = home.get_node(^"Terrain").lands
	var at := Vector3(2560, 0, 420)
	at.y = lands.height_at(at.x, at.z) + 0.4
	hero.stand_up(at, 0.0)
	await _wait(120)
	for i in 2:
		wanted.crime(&"soldier")
	var least := INF
	for i in 3600:
		life.health = 100.0
		await physics_frame
		OS.delay_usec(300)
		for unit in wanted.units:
			least = minf(least, unit.where().distance_to(hero.global_position))
			for officer in unit.officers:
				if is_instance_valid(officer):
					least = minf(least, officer.global_position.distance_to(hero.global_position))
		if least < 18.0:
			break
	_check(least < 18.0, "they follow into the jungle (%d m)" % least)
