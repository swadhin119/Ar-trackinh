extends SceneTree
## Weapons, health, money, the shop, people, bandits and the vehicles of the army.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_fight.gd

var _failures := 0
var home: Node3D
var hero: CharacterBody3D
var life: Node
var arms: Node
var crowd: Node3D
var combat: Node3D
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


func _until(done: Callable, frames := 600) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frame
		if i % 4 == 0:
			OS.delay_msec(1)  # for what is loaded in threads
	return false


func _hold(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await _wait(frames)
	Input.action_release(action)


## Somebody who only stands there.
func _dummy(at: Vector3) -> Node3D:
	await _until(func() -> bool: return crowd._scene("david") != null)
	var person: Node3D = load("res://characters/people/person.gd").create("david")
	person.crowd = crowd
	crowd.add_child(person)
	person.place(at, 0.0)
	person._pause = 1000.0
	return person


func _run() -> void:
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	hero = home.get_node(^"Hero")
	life = home.get_node(^"Life")
	crowd = home.get_node(^"Crowd")
	combat = home.get_node(^"Combat")
	garage = home.get_node(^"Garage")
	arms = hero.arms
	crowd._count = 0
	home.get_node(^"Traffic").count = 0
	life.money = 5000
	life.ammo = {"pistol": 40}
	life.loaded = {"pistol": 8}
	life.grenades = 2
	await _wait(60)

	# Weapons
	_check(arms.current == -1 and life.health == 100.0, "starts healthy and with empty hands")
	arms.next()
	_check(arms.current == 0 and arms.weapon().id == "pistol", "draws the pistol")
	arms.next()
	_check(arms.current == -1, "and puts it away, having no other")
	hero.stand_up(Vector3(-20, 0.1, 26), PI / 2.0)
	arms.choose(0)
	await _wait(30)
	var person := await _dummy(hero.global_position + hero.view_basis() * Vector3(0, 0, -9.0) * Vector3(1, 0, 1))
	await _wait(3)
	var target: Vector3 = person.global_position + Vector3.UP * 1.2
	var eye: Vector3 = root.get_camera_3d().global_position
	var gone: Dictionary = combat.shoot(eye, eye + (target - eye) * 1.5, 25.0, hero)
	_check(gone.get("person") == person or person.health < 60.0, "a shot hits who stands in its way (%s left)" % person.health)
	var money: int = life.money
	var before: int = life.loaded.pistol
	await _hold(&"fire", 6)
	_check(life.loaded.pistol == before - 1, "one pull, one shot of the pistol")
	arms.reload()
	await _wait(150)
	_check(life.loaded.pistol == 8 and life.ammo.pistol == 39, "reloading takes the rounds from the pocket")
	person.hurt(500.0, hero)
	_check(person.is_down() and life.money < money, "who hurts people who did nothing pays for it")
	person.queue_free()
	life.give_weapon("smg")
	arms.choose(1)
	await _wait(30)
	before = life.loaded.smg
	await _hold(&"fire", 60)
	_check(before - life.loaded.smg >= 7, "the SMG goes on firing (%d rounds in a second)" % (before - life.loaded.smg))
	var kept: float = hero.get_node(^"Model").global_basis.z.normalized().dot(-hero.view_basis().z)
	_check(kept > 0.95, "and he faces where he shoots")

	# Grenades
	var near := await _dummy(hero.global_position + Vector3(-30, 0, 2))
	combat.explode(near.global_position + Vector3(2, 0.3, 0), 7.0, 120.0, null)
	_check(near.is_down(), "an explosion reaches those near it")
	near.queue_free()
	arms.throw_grenade()
	_check(life.grenades == 1 and not combat.find_children("*", "RigidBody3D", false, false).is_empty(), "throws a grenade")
	var flown: Vector3 = hero.global_position
	_check(await _until(func() -> bool: return combat.find_children("*", "RigidBody3D", false, false).is_empty(), 400) and hero.global_position.distance_to(flown) < 1.0 and life.health > 60.0, "which goes off far enough away")

	# Money and the shop
	var shop: CanvasLayer = home.get_node(^"ShopMenu")
	_check(not shop.is_near(), "no shop here")
	hero.stand_up(Vector3(-3.8, 0.1, 39.5), PI)
	await _wait(40)
	_check(shop.is_near(), "but there is one in the village")
	shop.open()
	money = life.money
	var buy: Button
	for row: Node in shop._rows.get_children():
		if (row.get_child(0) as Label).text == "Assault rifle":
			buy = row.get_child(2)
	buy.pressed.emit()
	_check(life.owns("rifle") and life.money < money, "the rifle costs Rs %d" % (money - life.money))
	_check(not life.pay(999999) and life.money >= 0, "nothing without money")
	shop.close()
	life._dirty = true
	life.save()
	var again: Node = life.get_script().new()
	root.add_child(again)
	again.set_physics_process(false)
	_check(again.money == life.money and again.owns("rifle") and not again.owns("sniper"), "money and weapons are kept")
	again.free()

	# Health
	life.hurt(40.0, Vector3.ZERO)
	_check(life.health == 60.0, "a hit costs health")
	await _wait(60 * 8)
	_check(life.health > 70.0, "which comes back after a while (%d)" % life.health)
	hero.stand_up(Vector3(-30, 14.0, 40), 0.0)
	var healthy: float = life.health
	await _until(func() -> bool: return life.health < healthy, 200)
	_check(life.health < healthy, "a deep fall hurts")
	life.hurt(500.0)
	_check(life.is_down and hero.fallen, "without health he falls down")
	var drawn := [true]
	var words: Control = home.get_node(^"Hud")._pain
	words.draw.connect(func() -> void: drawn[0] = life.is_down)
	await _wait(330)
	_check(not life.is_down and life.health == 100.0 and not hero.fallen and hero.global_position.distance_to(Vector3(-2, 0.3, 5)) < 2.0, "and wakes up where help is")
	await _wait(10)
	_check(not drawn[0], "and nothing on the screen says any more that he is down")

	# People in the streets
	hero.stand_up(Vector3(-2, 0.1, 21), 0.0)
	crowd._count = 6
	await _until(func() -> bool: return crowd.walkers.size() == 6, 1500)
	_check(crowd.walkers.size() == 6, "%d people walk along the road" % crowd.walkers.size())
	var places := {}
	for walker: Node3D in crowd.walkers:
		places[walker] = walker.global_position
	await _wait(240)
	var walked := 0
	var on_side := true
	for walker: Node3D in crowd.walkers:
		if places.has(walker):
			walked += int(walker.global_position.distance_to(places[walker]) > 1.5)
			on_side = on_side and absf(walker.side) > 3.6
	_check(walked >= 3 and on_side, "beside it, not on it (%d are walking)" % walked)
	combat.noise.emit(crowd.walkers[0].global_position, 75.0, hero)
	_check(crowd.walkers.any(func(walker: Node3D) -> bool: return walker._flee > 0.0), "a shot makes them run")
	crowd._count = 0

	# A hideout
	var terrain: Node3D = home.get_node(^"Terrain")
	var steep := ""
	for post: Dictionary in crowd.posts:
		var ground := []
		for i in 12:
			var at: Vector3 = post.at + Vector3(post.reach * 0.7, 0, 0).rotated(Vector3.UP, i * TAU / 12.0)
			ground.append(terrain.height_at(at.x, at.z))
		if ground.max() - ground.min() > 5.0 or ground.min() < -3.0:
			steep += " %s (%.1f to %.1f)" % [post.title, ground.min(), ground.max()]
	_check(steep == "", "every post stands on fair ground" + steep)
	var bandits: Dictionary = crowd.posts.filter(func(post: Dictionary) -> bool: return post.title == "the highway gang")[0]
	var beside: Vector3 = bandits.at + Vector3(0, 0, 30)
	beside.y = terrain.height_at(beside.x, beside.z) + 0.5
	hero.stand_up(beside, 0.0)
	await _until(func() -> bool: return bandits.people.size() == bandits.weapons.size(), 1500)
	_check(bandits.people.size() == bandits.weapons.size(), "%d of a gang guard their hideout" % bandits.people.size())
	await _until(func() -> bool: return life.health < 100.0, 1800)
	_check(life.health < 100.0, "they shoot at the hero")
	money = life.money
	for fighter: Node3D in bandits.people.duplicate():
		if is_instance_valid(fighter):
			life.health = 100.0
			fighter.hurt(500.0, hero)
	await _wait(30)
	_check(life.money > money, "clearing it pays Rs %d" % (life.money - money))
	var dropped := crowd.find_children("*", "Pickup", true, false).filter(func(thing: Node) -> bool: return not thing.is_crate) + root.find_children("*", "Pickup", true, false).filter(func(thing: Node) -> bool: return not thing.is_crate)
	_check(not dropped.is_empty(), "they drop their weapons")

	# The army
	var army: Node3D = home.get_node(^"Army")
	var yard: Vector3 = army.spot(0).origin
	hero.stand_up(yard + Vector3(8, 0.5, 14), 0.0)
	await _until(func() -> bool: return army.vehicles.slice(0, 12).all(func(car: Variant) -> bool: return car != null) and home.get_node(^"MilitaryBase").is_loaded(), 1500)
	_check(army.vehicles.slice(0, 12).all(func(car: Variant) -> bool: return car != null), "12 vehicles stand in the base")
	await _wait(60)
	var level := true
	for car: Node3D in army.vehicles.slice(0, 12):
		level = level and car.global_basis.y.y > 0.99 and absf(car.global_position.y - yard.y) < 0.4
	_check(level, "level and on the ground")
	var tank: Node3D = army.vehicles[0]
	garage.enter(tank)
	_check(garage.ride() == tank and tank.has_method(&"fire"), "the tank can be driven")
	await _wait(30)
	var start: Vector3 = tank.global_position
	await _hold(&"move_forward", 90)
	_check(tank.global_position.distance_to(start) > 3.0, "and drives (%.1f m)" % tank.global_position.distance_to(start))
	await _wait(120)
	tank.fire()
	_check(combat._shells.size() == 1 and tank.reload_left > 0.0, "fires its cannon")
	await _until(func() -> bool: return combat._shells.is_empty(), 500)
	garage.leave()
	var truck: Node3D = army.vehicles[1]
	garage.enter(truck)
	await _wait(20)
	for i in 40:
		truck.fire()
		await _wait(6)
	_check(truck.rockets < 6 or truck.reload_left > 0.0, "the launcher fires its rockets")
	garage.leave()
	var jeep: Node3D = army.vehicles[3]
	jeep.hurt(99999.0, hero, Vector3.ZERO)
	await _wait(5)
	_check(jeep.is_wrecked, "and a jeep that was hit hard is a wreck")
	garage.changed.emit()
	print("FAILED %d" % _failures if _failures else "all passed")
	home.queue_free()
	await process_frame
	quit(mini(_failures, 1))
