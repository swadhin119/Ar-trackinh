extends SceneTree
## The banks and the guard of the military base.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_bank.gd -- [rob|base|siege]

var _failures := 0
var home: Node3D
var hero: CharacterBody3D
var garage: Node3D
var life: Node
var crowd: Node3D
var wanted: Node3D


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


func _run() -> void:
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	hero = home.get_node(^"Hero")
	garage = home.get_node(^"Garage")
	life = home.get_node(^"Life")
	crowd = home.get_node(^"Crowd")
	wanted = home.get_node(^"Wanted")
	home.get_node(^"Traffic").count = 0
	crowd._count = 0
	await _wait(10)
	var chosen := OS.get_cmdline_user_args()
	for part: String in ["rob", "base", "siege"]:
		if chosen.is_empty() or part in chosen:
			await call("_" + part)
	print("%d failures" % _failures)
	quit(1 if _failures else 0)


func _walk_to(goal: Vector3, frames := 600) -> bool:
	for i in frames:
		var way := goal - hero.global_position
		way.y = 0.0
		if way.length() < 0.5:
			break
		hero._yaw = atan2(-way.x, -way.z)
		Input.action_press(&"move_forward")
		await physics_frame
	Input.action_release(&"move_forward")
	if OS.has_environment("WHERE"):
		print("at ", hero.global_position, " goal ", goal)
	await physics_frame
	return Vector2(hero.global_position.x - goal.x, hero.global_position.z - goal.z).length() < 0.8


func _rob() -> void:
	var banks := home.get_node(^"Banks").get_children()
	_check(banks.size() == 3, "three banks")
	var space := home.get_world_3d().direct_space_state
	for bank: Node3D in banks:
		var road: Vector3 = load("res://world/road/road.gd").point(load("res://world/road/road.gd").nearest_s(bank.global_position))
		var gap: float = bank.to_global(Vector3(0, 0, 13.5)).y - road.y
		_check(absf(gap) < 0.7, "%s stands at the height of the road (%.2f m)" % [bank.name, gap])
	var bank: Node3D = banks[1]
	hero.stand_up(bank.to_global(Vector3(0.0, 1.0, 17.0)), 0.0)
	await _until(func() -> bool: return bank._inside != null and get_nodes_in_group(&"persons").size() >= 4, 600)
	_check(get_nodes_in_group(&"persons").size() >= 4, "guards are inside")
	var offers: Node = home.get_node(^"Offers")
	for person: Node3D in get_nodes_in_group(&"persons"):
		person.set_physics_process(false)
	_check(await _walk_to(bank.to_global(Vector3(0.0, 0.4, 3.0))), "one can walk in through the door")
	_check(hero.global_position.y > bank.global_position.y + 0.3, "and stands on the floor")
	_check(await _walk_to(bank.to_global(Vector3(5.0, 0.4, 2.0))) and await _walk_to(bank.to_global(Vector3(5.0, 0.4, -0.9))), "and up to the vault")
	_check(not await _walk_to(bank.to_global(Vector3(5.0, 0.4, -4.5)), 120), "which is shut")
	offers.look()
	_check(offers.text == "ROB", "there one can rob it")
	hero.arms.choose(-1)
	offers.use()
	_check(bank.state == 0, "not without a weapon")
	hero.arms.choose(0)
	life.money = 1000
	offers.use()
	_check(bank.state == 1 and wanted.stars == 4, "alarm and four stars")
	_check(bank.state_text().contains("55"), "the vault takes long: " + bank.state_text())
	wanted._next_unit = 10000.0
	var frames := 0
	while bank.state == 1 and frames < 4000:
		life.health = 100.0
		frames += 1
		await physics_frame
	_check(bank.state == 2 and frames > 3000, "it opens after %d s" % (frames / 60))
	await _wait(200)
	for i in 4:
		_check(await _walk_to(bank.to_global(Vector3(5.0, 0.4, -3.6))) or i > 0, "one gets into the vault") if i == 0 else null
		await _walk_to(bank.to_global(Vector3(5.6 - i * 3.1, 0.4, -3.6)))
		await _wait(80)
	_check(wanted.loot == 35000, "all the money is packed (Rs %d)" % wanted.loot)
	_check(life.money == 1000, "but it is not his yet")
	hero.stand_up(Vector3(1700, 15, 700), 0.0)
	await _until(func() -> bool: return wanted.stars == 0, 60 * 60)
	_check(life.money == 36000 and wanted.loot == 0, "only when the police have lost him (Rs %d)" % life.money)
	_check(bank.state == 3, "and the vault is empty for some time")
	# Those who are caught lose it.
	wanted.crime(&"bank")
	wanted.loot = 5000
	life.hurt(1000.0)
	await _wait(60)
	_check(wanted.loot == 0 and wanted.stars == 0 and life.money == 36000, "whoever goes down loses it")


func _base() -> void:
	var guard: Node3D = home.get_node(^"BaseGuard")
	var middle: Vector3 = guard.position
	hero.stand_up(middle + Vector3(-62, 1, 1.5), 0.0)
	await _until(func() -> bool: return get_nodes_in_group(&"persons").size() >= 12, 900)
	var towers := 0
	for person: Node3D in get_nodes_in_group(&"persons"):
		towers += int(person.global_position.y > middle.y + 4.0)
	_check(get_nodes_in_group(&"persons").size() >= 12 and towers == 2, "%d soldiers, %d of them on towers" % [get_nodes_in_group(&"persons").size(), towers])
	_check(wanted.stars == 0 and guard.warned < 0.0, "outside nobody minds")
	hero.stand_up(middle + Vector3(-40, 0.5, 1.5), 0.0)
	await _wait(60)
	_check(guard.warned >= 0.0 and wanted.stars == 0, "inside there is a warning first")
	hero.stand_up(middle + Vector3(-62, 1, 1.5), 0.0)
	await _wait(60)
	_check(guard.warned < 0.0, "who leaves is left alone")
	hero.stand_up(middle + Vector3(-40, 0.5, 1.5), 0.0)
	var hits := [0]
	life.hit.connect(func(_a: float, _b: Vector3) -> void: hits[0] += 1)
	await _until(func() -> bool: return guard.is_alarm, 900)
	_check(guard.is_alarm and wanted.stars >= 2, "then the alarm and %d stars" % wanted.stars)
	await _until(func() -> bool: return hits[0] > 2, 600)
	_check(hits[0] > 2, "and they shoot")
	life.health = 100.0
	wanted._finish(true)
	hero.stand_up(middle + Vector3(-62, 1, 1.5), 0.0)
	await _wait(60)
	var jeep: Node3D
	for car: Node3D in home.get_node(^"Army").find_children("*", "Car", false, false):
		if jeep == null and car.get_script() == load("res://vehicles/car.gd"):
			jeep = car
	jeep.set_meta(&"taken", true)
	garage.enter(jeep)
	jeep.place(middle + Vector3(-42, 0.5, 1.5), 0.0)
	await _wait(120)
	_check(guard.warned < 0.0 and guard._raised > 0.3, "in a vehicle of the army he may pass, the barrier opens")


## The police come into the bank.
func _siege() -> void:
	var bank: Node3D = home.get_node(^"Banks").get_child(2)
	hero.stand_up(bank.to_global(Vector3(-7.0, 0.6, -1.0)), 0.0)
	await _until(func() -> bool: return bank._inside != null, 300)
	hero.arms.choose(0)
	bank.use()
	bank.left = 500.0
	for post in crowd.posts:
		if post.look == "police":
			post.at.y -= 500.0
	var inside := [0]
	await _until(func() -> bool:
		life.health = 100.0
		for unit in wanted.units:
			for officer in unit.officers:
				if is_instance_valid(officer) and bank.holds(officer.global_position):
					inside[0] += 1
		return inside[0] > 30, 60 * 80)
	_check(wanted.units.size() >= 2, "%d cars stand outside" % wanted.units.size())
	_check(inside[0] > 30, "and the police come in")
