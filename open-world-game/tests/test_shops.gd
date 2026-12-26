extends SceneTree
## Dances, the shops of the bazaar, the phone and its services, the voices of calls, and all kinds of work:
##   godot --headless --path . --fixed-fps 60 -s tests/test_shops.gd [-- jobs]

var _good := 0
var _bad := 0
var home: Node
var hero: Node
var garage: Node
var life: Node
var bazaar: Node
var phone: Node
var jobs: Node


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


func _until(done: Callable, frames: int) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _run() -> void:
	var saved := {}
	for file: String in ["look", "goods", "life", "land"]:
		saved[file] = FileAccess.get_file_as_bytes("user://%s.cfg" % file)
		DirAccess.remove_absolute("user://%s.cfg" % file)
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	hero = home.get_node("Hero")
	garage = home.get_node("Garage")
	life = home.get_node("Life")
	bazaar = home.get_node("Bazaar")
	phone = home.get_node("Phone")
	jobs = home.get_node("Jobs")
	home.get_node("Crowd")._count = 0
	home.get_node("Wanted").asleep = true
	await _wait(30)
	if OS.get_cmdline_user_args().has("jobs"):
		await _jobs()
	else:
		await _shops()
		await _phone()
		_voices()
	home.queue_free()
	await process_frame
	for file: String in saved:
		if saved[file]:
			FileAccess.open("user://%s.cfg" % file, FileAccess.WRITE).store_buffer(saved[file])
		else:
			DirAccess.remove_absolute("user://%s.cfg" % file)
	print("%d ok, %d failed" % [_good, _bad])
	quit(1 if _bad else 0)


func _go_to(shop: int, row := 0) -> String:
	hero.stand_up(bazaar.customer(bazaar.rows[row], shop), 0.0)
	await _wait(40)
	bazaar._process(1.0)
	return bazaar.offer()


func _shops() -> void:
	var emotes: Script = load("res://characters/hero/emotes.gd")
	var goods: Script = load("res://shops/goods.gd")
	var look: Script = load("res://characters/hero/hero_look.gd")
	var counter: Node = home.get_node("Counter")
	# Everybody can wave; whoever walks stops dancing.
	hero.stand_up(Vector3(-2.0, 0.3, 5.0), 0.0)
	await _wait(60)
	hero.perform("wave")
	_check(hero.emote == "wave", "he waves")
	_check(await _until(func() -> bool: return hero.emote == "", 400), "and stops by himself")
	var skeleton: Skeleton3D = hero.model.find_children("*", "Skeleton3D", true, false)[0]
	var strange := []
	for emote: Dictionary in emotes.ALL:
		hero.perform(emote.id)
		var before := skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin
		var moved := 0.0
		var low := INF
		for i in 100:
			await physics_frame
			await process_frame
			if i > 20:
				low = minf(low, skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin.y)
			moved = maxf(moved, before.distance_to(skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin))
		if hero.emote != emote.id and emotes.goes_round(emote.id) or moved < 0.05 or low < 0.05 or not is_finite(low):
			strange.append([emote.id, hero.emote, moved, low])
	_check(strange.is_empty(), "all %d dances move him: %s" % [emotes.ALL.size(), strange])
	hero.perform("sit")
	await _wait(20)
	Input.action_press(&"move_forward")
	await _wait(40)
	_check(hero.emote == "", "walking ends it")
	Input.action_release(&"move_forward")

	for row: int in bazaar.rows.size():
		var offer: String = await _go_to(0, row)
		var stands: bool = await _until(func() -> bool: return hero.is_on_floor(), 60)
		_check(offer == "DANCES" and stands and absf(hero.global_position.y - bazaar.rows[row].origin.y) < 0.3, "row %d stands on the ground and sells (%s)" % [row, offer])
	_check(bazaar._inside.filter(func(one: Node) -> bool: return one != null).size() == 1, "only the row he is at is furnished")
	_check(not home.get_node("Estate").can_build({x = bazaar.rows[0].origin.x, z = bazaar.rows[0].origin.z, turn = 0.0}), "nobody can buy the land of the shops")

	life.money = 1000
	_check(await _go_to(0) == "DANCES", "the dance studio")
	bazaar.use()
	_check(counter.is_open and not paused and Session.reading, "it opens and the game goes on")
	hero.perform("twist")
	_check(not emotes.owns("twist") and hero.emote == "twist", "a dance can be seen before it is bought")
	counter._buy(500, func() -> void: goods.add("emote:twist"))
	_check(life.money == 500 and emotes.owns("twist") and emotes.mine().size() == 6, "and is his after paying")
	counter._buy(99999, func() -> void: goods.add("emote:robot"))
	_check(life.money == 500 and not emotes.owns("robot"), "not without money")
	counter.close()
	_check(not Session.reading, "and goes on when it closes")

	_check(await _go_to(1) == "CLOTHES", "the clothes shop")
	var was: Dictionary = look.usual()
	var now := was.duplicate()
	now.pattern = 1
	now.hat = 4
	_check(look.price(was, now) == 2100, "a pattern and a hat cost money")
	var studio: Node = home.get_node("Studio")
	life.money = 5000
	studio.open_hero(false)
	studio._done(now)
	_check(life.money == 5000 and look.load_saved().pattern == 0, "outside of the shop they cannot be had")
	bazaar.use()
	_check(studio.is_open, "the shop shows him")
	studio._done(now)
	_check(life.money == 2900 and look.load_saved().pattern == 1 and look.price(was, now) == 0, "in the shop they can, and only once for money")
	_check(look.unpack(look.pack(now)) == now, "friends see them")
	look.save(look.usual())

	_check(await _go_to(2) == "PHONES", "the mobile store")
	bazaar.use()
	life.money = 2000
	counter._buy(1500, func() -> void:
		goods.add("phone:1")
		counter._take_phone(1))
	_check(goods.phone == 1 and goods.my_phone().camera and life.money == 500, "a new phone, with a camera")
	counter.close()
	goods._is_read = false
	_check(goods.owns("emote:twist") and goods.my_phone().title == "Nova 5" and goods.has_phone(1) and not goods.has_phone(3), "everything is still his after a restart")
	_check(await _go_to(3) == "PIZZA", "the pizza shop")
	bazaar.use()
	life.health = 40.0
	counter._fill()
	counter._buy(60, func() -> void: life.heal(100.0))
	_check(life.health == 100.0 and life.money == 440, "a pizza makes healthy")
	counter.close()


func _phone() -> void:
	var goods: Script = load("res://shops/goods.gd")
	for page: String in ["home", "calls", "jobs", "help", "bank", "shops"]:
		phone.open(page)
		_check(phone.is_open and phone._rows.get_child_count() > 0, "the phone shows " + page)
		phone.close()
	_check(goods.gift() == 500, "the bank has a present")
	_check(goods.take_gift() == 500 and goods.take_gift() == 0, "once a day")
	goods.gift_day -= 1
	_check(goods.gift() == 700, "more on the next day")
	goods.gift_day -= 3
	_check(goods.gift() == 500, "from the beginning after a break")
	hero.stand_up(Vector3(-2.0, 0.3, 5.0), 0.0)
	await _wait(20)
	phone.show_way("phone")
	_check(home.get_node("MiniMap").marker.distance_to(Vector2(bazaar.rows[0].origin.x, bazaar.rows[0].origin.z)) < 14.0, "it shows the way to a shop")
	life.money = 5000
	phone._take_taxi(Vector2(1300.0, 672.0), 200)
	await _wait(150)
	_check(life.money == 4800 and hero.global_position.x > 1200.0 and hero.is_on_floor(), "the taxi goes to the airport")
	phone._take_taxi(Vector2(-2.0, 5.0), 200)
	await _wait(60)
	var wanted: Node = home.get_node("Wanted")
	wanted.asleep = false
	wanted.crime(&"bank")
	_check(wanted.stars > 0, "the police look for him")
	wanted.forget()
	_check(wanted.stars == 0, "the lawyer ends it")
	wanted.asleep = true
	phone._bring_car()
	_check(await _until(func() -> bool: return not garage.cars.is_empty() and is_instance_valid(garage.latest) and garage.latest.global_position.distance_to(hero.global_position) < 60.0, 1500), "his car comes")
	var car: Node = garage.latest
	car.health = 20.0
	car.is_drowned = true
	hero.stand_up(car.global_position + Vector3(3.0, 0.5, 0.0), 0.0)
	phone._mend()
	_check(car.health == car.most_health and not car.is_drowned, "the mechanic mends it")
	var picture := Image.create(64, 36, false, Image.FORMAT_RGB8)
	OS.set_environment("HOME", OS.get_user_data_dir())
	_check(phone._keep(picture, "test.jpg").contains("saved") or phone._keep(picture, "test.jpg").contains("Saved"), "a picture is kept")


func _voices() -> void:
	var calls: Node = home.get_node("Calls")
	var voice := PackedFloat32Array()
	for i in 4000:  # something like a voice
		var t := i / 8000.0
		voice.append((sin(t * TAU * 180.0) * 0.3 + sin(t * TAU * 720.0) * 0.15 + sin(t * TAU * 1500.0) * 0.06) * (0.6 + 0.4 * sin(t * TAU * 5.0)))
	var wrong := 0.0
	var loud := 0.0
	var bytes := 0
	var spent := Time.get_ticks_usec()
	for k in 10:
		var part := voice.slice(k * 400, k * 400 + 400)
		var sent: PackedByteArray = calls.encode(part)
		bytes += sent.size()
		var back: PackedFloat32Array = calls.decode(sent)
		if k == 0:
			continue
		for i in 400:
			loud += part[i] * part[i]
			wrong += (part[i] - back[i]) * (part[i] - back[i])
	spent = Time.get_ticks_usec() - spent
	var clear := 10.0 * log(loud / wrong) / log(10.0)
	_check(clear > 18.0 and bytes < 2100, "a voice arrives clearly (%.0f dB) in %d bytes for half a second, %.1f ms of work" % [clear, bytes, spent / 1000.0])
	_check(calls.decode(PackedByteArray([255, 127, 255, 255, 255, 0, 119])).size() == 9, "nonsense does no harm")
	_check(not calls.call_friend(7) and calls.state == 0, "nobody to call when alone")


# ---------------------------------------------------------------- work

## Puts him or his car at the next stop, the right way, and lets time pass.
func _do_stop() -> void:
	var stop: Dictionary = jobs.stops[jobs.index]
	var number: int = jobs.index
	match stop.how:
		"foot":
			if garage.ride():
				garage.leave()
			hero.stand_up(stop.at + Vector3.UP * 0.3, 0.0)
		"car":
			if garage.driven == null:
				garage.enter(garage.latest)
			garage.driven.place(stop.at + Vector3.UP * 0.2, 0.0)
	await _until(func() -> bool: return jobs.running.is_empty() or jobs.index != number, 420)


func _jobs() -> void:
	garage.bring(garage.list()[0])
	await _until(func() -> bool: return not garage.cars.is_empty(), 1500)
	home.get_node("Traffic").process_mode = Node.PROCESS_MODE_DISABLED
	_check(jobs.KINDS.size() == 10 and jobs.text() == "" and not jobs.goal().is_finite(), "ten kinds of work, none of them now")
	var lands: Array[Vector3] = [Vector3(-2.0, 0.3, 5.0), Vector3(1960.0, 60.0, 60.0)]
	for kind: Dictionary in jobs.KINDS:
		if kind.id in ["bounty", "air"]:
			continue
		if garage.ride():
			garage.leave()
		hero.stand_up(lands[0], 0.0)
		await _wait(10)
		life.money = 0
		_check(jobs.start(kind.id), kind.title + " starts")
		var count: int = jobs.stops.size()
		var far := 0.0
		for i in range(1, count):
			far = maxf(far, jobs.stops[i].at.distance_to(jobs.stops[i - 1].at))
		_check(jobs.stops.all(func(stop: Dictionary) -> bool: return stop.at.x < 512.0 and stop.at.is_finite()) and far > 15.0, "  %d stops, up to %d m apart, all this side of the tunnel" % [count, far])
		_check(jobs.goal().is_finite() and jobs._beacon.visible and jobs.text() != "" and not jobs.start("taxi"), "  the way is shown, one job at a time")
		for i in count:
			await _do_stop()
		_check(jobs.running.is_empty() and life.money > 200 and not jobs._beacon.visible, "  done for Rs %d" % life.money)
	# In the other half of the world too.
	garage.leave() if garage.ride() else null
	hero.stand_up(Vector3(1960.0, 60.0, 60.0), 0.0)
	for id: String in ["pizza", "parcel", "taxi", "ambulance"]:
		jobs.start(id)
		_check(jobs.stops.all(func(stop: Dictionary) -> bool: return stop.at.x > 512.0), id + " in the big lands stays there")
		jobs.stop()
	hero.stand_up(lands[0], 0.0)
	await _wait(10)
	# Too late, in different ways.
	jobs.start("pizza")
	await _do_stop()
	jobs.left = 0.01
	await _wait(3)
	life.money = 0
	var full: int = jobs.stops[jobs.index].pay
	await _do_stop()
	_check(life.money == int(full * 0.5), "cold pizza brings half (Rs %d of %d)" % [life.money, full])
	jobs.stop()
	jobs.start("race")
	jobs.left = 0.01
	await _wait(3)
	_check(jobs.running.is_empty(), "a race is lost when the time is up")
	jobs.start("fragile")
	await _do_stop()
	for i in 3:
		await _wait(5)
		if jobs.running:
			garage.driven.linear_velocity = Vector3(9.0 if i % 2 else -9.0, 0.0, 0.0)
		await _wait(5)
	_check(jobs.running.is_empty(), "broken glass brings nothing")
	garage.leave()
	# Bandits.
	life.money = 0
	_check(jobs.start("bounty"), "there are bandits to hunt")
	await _wait(5)
	_check(jobs.running and life.money == 0, "they must be found first")
	jobs._post.back = 100.0
	await _wait(3)
	_check(jobs.running.is_empty() and life.money >= 2000, "clearing the hideout is paid")
	# With the helicopter.
	life.money = 0
	var heli: RigidBody3D = get_first_node_in_group(&"helicopters")
	jobs.start("air")
	garage.fly(heli)
	heli.freeze = true
	for i in 4:
		heli.global_position = jobs.goal() + Vector3(5.0, 60.0, 0.0)
		await _wait(3)
	_check(jobs.running.is_empty() and life.money > 1600, "four crates from the air: Rs %d" % life.money)
	garage.leave()
	jobs.start("rubbish")
	life.hurt(500.0)
	await _wait(3)
	_check(jobs.running.is_empty(), "who is down loses the job")
