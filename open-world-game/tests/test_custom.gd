extends SceneTree
## Clothes, tuned cars, land with a house, and the lobby:
##   godot --headless --path . --fixed-fps 60 -s tests/test_custom.gd

var _good := 0
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if ok:
		_good += 1
	else:
		_bad += 1


func _run() -> void:
	var saved := {}
	for file: String in ["look", "cars", "land", "life"]:
		saved[file] = FileAccess.get_file_as_bytes("user://%s.cfg" % file)
		DirAccess.remove_absolute("user://%s.cfg" % file)
	var look_class: Script = load("res://characters/hero/hero_look.gd")
	var tuning_class: Script = load("res://vehicles/car_tuning.gd")
	var style_class: Script = load("res://world/land/house_style.gd")

	# What comes from other devices or broken files is made harmless.
	_check(look_class.unpack(PackedByteArray([255, 255, 3])).outfit < 5, "a senseless look becomes a look")
	_check(tuning_class.read({color = "x", engine = 99, plate = "<b>a\n1"}) == tuning_class.read({engine = 3, plate = "BA1"}), "a senseless tuning becomes a tuning")
	_check(tuning_class.read("nothing") == tuning_class.usual(), "no tuning is the usual one")
	var tuned: Dictionary = tuning_class.read({color = 4, wing = 2, engine = 2, tyres = 1, armour = 3, neon = 3, rims = 2, finish = 3, plate = "BOSS 7"})
	_check(tuning_class.unpack(tuning_class.pack(tuned)) == tuned, "a tuning survives the way to a friend")
	_check(tuning_class.price(tuned, tuned) == 0 and tuning_class.price(tuning_class.usual(), tuned) > 5000 and tuning_class.price(tuned, tuning_class.usual()) == 0, "tuning costs money, going back does not")
	_check((style_class.read({size = 7, name = "A".repeat(90)}).name as String).length() == style_class.NAME, "a long name is cut")

	# Every piece of clothing can be worn.
	var model: Node3D = load("res://characters/hero/hero.glb").instantiate()
	root.add_child(model)
	var parts := model.find_children("*", "MeshInstance3D", true, false).size()
	for key: String in look_class.KEYS:
		for value: int in look_class.count(key):
			var look: Dictionary = look_class.usual()
			look[key] = value
			look_class.apply(model, look)
	look_class.apply(model, look_class.usual())
	_check(model.find_children("*", "MeshInstance3D", true, false).size() == parts, "after trying on everything he is as before")
	model.free()

	var home: Node = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	var hero: Node = home.get_node("Hero")
	var garage: Node = home.get_node("Garage")
	var life: Node = home.get_node("Life")
	var estate: Node = home.get_node("Estate")
	var studio: Node = home.get_node("Studio")
	for i in 1500:
		await physics_frame
		if garage.cars.size() >= 2:
			break
	life.money = 50000
	var path: String = garage.cars.keys()[0]
	var car: Node = garage.cars[path]
	var fast: float = car.drive.top_speed
	studio.open_car(path)
	_check(studio.is_open and paused, "the game holds while the car is changed")
	studio._show(tuned)
	studio._done({})
	_check(car.extra_power == 1.0 and is_equal_approx(car.drive.top_speed, fast) and life.money == 50000 and not paused, "not bought: as before, nothing paid")
	studio.open_car(path)
	studio._done(tuned)
	_check(car.extra_power > 1.2 and car.armour > 2.0 and car.drive.top_speed > fast and life.money < 45000, "bought: faster, stronger, and paid")
	_check(car.get_node_or_null(^"TunedWing") != null and car.get_node_or_null(^"TunedPlate1") != null, "wing and number plate are on the car")
	garage.set_tuning(path, tuned)
	_check(garage.tuning_of(path) == tuned and is_equal_approx(car.drive.top_speed, fast * 1.14), "it is kept, and does not add up")

	studio.open_hero()
	var look2: Dictionary = look_class.usual()
	look2.outfit = 4
	studio._done(look2)
	_check(look_class.load_saved().outfit == 4, "the suit is kept")

	# Land: not on the road, not in the city, not at the house he has.
	_check(not estate.can_build({x = 0.0, z = 26.0, turn = 0.0}), "no house on the road")
	_check(not estate.can_build({x = 30.0, z = -240.0, turn = 0.0}), "no house in Kata Nagar")
	_check(not estate.can_build({x = 4.0, z = 4.0, turn = 0.0}), "no house in the garden")
	_check(not estate.can_build({x = 1300.0, z = 600.0, turn = 0.0}), "no house on the runway")
	var terrain: Node = home.get_node("Terrain")
	var free := 0
	var places: Array[Vector2] = []
	for x in range(-400, 401, 80):
		for z in range(-400, 401, 80):
			if estate.can_build({x = float(x), z = float(z), turn = 0.0}):
				free += 1
				places.append(Vector2(x, z))
	print("     free places in the valley: ", free, " of 121")
	_check(free > 12, "there is much land to buy")
	var place: Vector2 = Vector2.INF
	for each in places:
		if each.length() < place.length():
			place = each
	hero.stand_up(Vector3(place.x, terrain.height_at(place.x, place.y - 13.0) + 0.1, place.y - 13.0), 0.0)
	hero.model.global_rotation.y = 0.0
	for i in 240:
		await physics_frame
		if estate.offer() == "BUY LAND":
			break
	_check(estate.offer() == "BUY LAND", "standing on free ground he is offered the land")
	estate.use()
	_check(estate.houses.size() == 1 and studio.is_open, "the house is shown before it is paid")
	studio._done({})
	_check(estate.houses.is_empty(), "not bought: no house")
	life.money = 100
	await physics_frame
	await physics_frame
	estate.use()
	studio._done(style_class.read({size = 2}))
	_check(estate.houses.is_empty() and life.money == 100, "without money there is no house")
	life.money = 60000
	await physics_frame
	await physics_frame
	estate.use()
	var style: Dictionary = style_class.read({size = 1, floors = 1, roof = 2, fence = 2, extra = 3, garden = 3, name = "Sher Villa"})
	studio._done(style)
	_check(estate.houses.size() == 1 and life.money < 45000, "bought: the house stands")
	var house: Node3D = estate.houses[0]
	_check(estate._load().size() == 1 and estate._load()[0].style == style, "it is kept with its name")

	# In through the door, up the stairs.
	hero.stand_up(house.front() + Vector3.UP * 0.3, house.rotation.y)
	hero.set_physics_process(true)
	await _walk(hero, house, Vector3(0.0, 0.0, -1.5), 200)
	_check(house.holds(hero.global_position), "he can walk in through the door %s" % house.to_local(hero.global_position))
	life.health = 40.0
	for i in 120:
		await physics_frame
	_check(life.health > 50.0, "he recovers at home")
	var back: float = -2.0 - house.size().y / 2.0 + 0.25 + 0.67
	var left: float = -house.size().x / 2.0 + 0.45
	hero.stand_up(house.to_global(Vector3(left, 0.1, back)), 0.0)
	await _walk(hero, house, Vector3(left + 6.0, 3.0, back), 300)
	_check(house.to_local(hero.global_position).y > 2.8, "he can walk up the stairs %s" % house.to_local(hero.global_position))
	_check(estate.offer() == "HOUSE", "at home he can change the house")
	_check(life._refuge().distance_to(house.global_position) < 12.0, "he wakes up at home")
	var stamp: int = life.money
	estate.use()
	style.walls = 5
	studio._done(style)
	_check(life.money == stamp - 150 and house.style.walls == 5, "painting it costs little")
	home.free()

	# The lobby.
	change_scene_to_file("res://lobby/lobby.tscn")
	await process_frame
	await process_frame
	var lobby: Node = current_scene
	for i in 10:
		await process_frame
	_check(lobby._cars.size() >= 4 and lobby._car != null, "the lobby shows a car")
	lobby._show_car(1)
	lobby._open_car()
	lobby._done(tuned)
	var file := ConfigFile.new()
	file.load("user://cars.cfg")
	_check(tuning_class.read(file.get_value(lobby._cars[lobby._chosen], "tuning", {})) == tuned, "a car can be tuned in the lobby")
	# A car of one's own, straight from a file.
	var count: int = lobby._cars.size()
	lobby._take_file(ProjectSettings.globalize_path("res://README.md"))
	_check(lobby._cars.size() == count and lobby._note.text != "", "a wrong file is refused in the lobby: " + lobby._note.text)
	lobby._take_file(ProjectSettings.globalize_path("res://tests/data/suv.glb"))
	for i in 3000:
		await process_frame
		if lobby._car and lobby._car.source.begins_with("user://"):
			break
		OS.delay_msec(3)
	_check(lobby._car != null and lobby._car.source.begins_with("user://") and lobby._car.model.triangles > 100, "a GLB file added in the lobby stands on the stage")
	lobby._show_car(1)
	lobby._show_car(-1)
	for i in 100:
		await process_frame
		OS.delay_msec(3)
		if lobby._car:
			break
	_check(lobby._car != null and lobby._car.source == lobby._cars[lobby._chosen], "and is there again when one comes back to it")
	var chosen: String = lobby._cars[lobby._chosen]
	lobby.play()
	for i in 3000:
		await process_frame
		if current_scene and current_scene.has_node(^"Garage"):
			break
		OS.delay_msec(3)
	_check(current_scene != null and current_scene.has_node(^"Garage"), "PLAY leads into the world")
	garage = current_scene.get_node(^"Garage")
	var first: Array = garage.list()
	first.sort_custom(func(a: String, b: String) -> bool: return garage.get_value(a, "used", 0) > garage.get_value(b, "used", 0))
	_check(first[0] == chosen, "with the chosen car at the door")
	for i in 2000:
		await process_frame
		if garage.cars.has(chosen):
			break
		OS.delay_msec(3)
	_check(garage.cars.has(chosen), "his own car waits in front of the house")
	garage.remove(chosen)
	_check(current_scene.get_node(^"Estate").houses.size() == 1, "the house is still there")
	for i in 30:
		await process_frame
	lobby.get_script().go_back(self) if is_instance_valid(lobby) else load("res://lobby/lobby.gd").go_back(self)
	for i in 5:
		await process_frame
	_check(current_scene != null and current_scene.name == &"Lobby", "and there is a way back to the lobby")
	current_scene.free()

	for name: String in saved:
		DirAccess.remove_absolute("user://%s.cfg" % name)
		if saved[name]:
			FileAccess.open("user://%s.cfg" % name, FileAccess.WRITE).store_buffer(saved[name])
	print("%s %d" % ["ok" if _bad == 0 else "FAILED", _good])
	quit(0 if _bad == 0 else 1)


func _walk(hero: Node3D, house: Node3D, to: Vector3, steps: int) -> void:
	var goal := house.to_global(to)
	Input.action_press("move_forward")
	for i in steps:
		var way := goal - hero.global_position
		way.y = 0.0
		if way.length() < 0.35:
			break
		hero._yaw = atan2(-way.x, -way.z)
		await physics_frame
	Input.action_release("move_forward")
	await physics_frame
