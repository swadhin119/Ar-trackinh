extends SceneTree
## Checks playing together with two real copies of the game on this computer: this one hosts and
## starts a second one that joins. They must run in real time, so without --fixed-fps.
## Run: godot --headless --path . -s tests/test_party.gd
## Over the internet relay, which must run (see online-server/README.md):
##      godot --headless --path . -s tests/test_party.gd -- ws://127.0.0.1:8787

const PORT := 24599
## x, turn, z
const HOST_PLOT := Vector3(-180.0, 1.0, 180.0)
const GUEST_PLOT := Vector3(60.0, 0.0, 90.0)

var _failures := 0
var relay := ""  # address, or "" for playing in the same Wi-Fi
var _infos_seen: Array = []
var home: Node3D
var party: Node
var garage: Node3D
var traffic: Node3D
var hero: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "guest":
		relay = args[2]
		_guest.call_deferred(args[1])
	else:
		relay = args[0] if args else ""
		_host.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await physics_frame
	return done.call()


## A tone instead of a voice, as if it came from the microphone.
func _speak(calls: Node, seconds: float) -> void:
	calls.has_mic = false
	calls._retry = 1000.0
	var end := Time.get_ticks_msec() + seconds * 1000.0
	var last := Time.get_ticks_usec()
	var phase := 0.0
	while Time.get_ticks_msec() < end and calls.state == 3:
		await process_frame
		var now := Time.get_ticks_usec()
		var frames := PackedVector2Array()
		for i in int((now - last) * 0.048):
			phase += TAU * 440.0 / 48000.0
			frames.append(Vector2.ONE * sin(phase) * 0.4)
		last = now
		calls.take(frames, 48000.0)


func _open() -> void:
	home = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	party = home.get_node(^"Party")
	garage = home.get_node(^"Garage")
	traffic = home.get_node(^"Traffic")
	hero = home.get_node(^"Hero")
	home.get_node(^"PartyMenu").layer = 9
	await physics_frame


func _build(estate: Node, plot: Vector3, title: String) -> void:
	estate._add({x = plot.x, z = plot.z, turn = plot.y}, load("res://world/land/house_style.gd").read({name = title, floors = 1, walls = 4}))
	estate.changed.emit()


# ---------------------------------------------------------------- the second copy

## Writes what it sees into a file, for the host to compare.
func _guest(report: String) -> void:
	await _open()
	var told := {}
	var tell := func(key: String, value: Variant) -> void:
		told[key] = value
		var file := FileAccess.open(report + ".new", FileAccess.WRITE)
		file.store_string(var_to_str(told))
		file.close()
		DirAccess.rename_absolute(report + ".new", report)
	party.set_player_name("Guest\n of the very long name")
	if relay:
		party.join_online("AAAAAA@" + relay)
		tell.call("found", await _until(func() -> bool: return not party.joining, 10.0) and not Session.online)
		party.join_online(FileAccess.get_file_as_string(report + ".code"))
	else:
		party.finder.search()
		tell.call("found", await _until(func() -> bool: return not party.finder.games.is_empty(), 8.0))
		tell.call("found_name", party.finder.games.values()[0].name if party.finder.games else "")
		party.finder.stop()
		party.join("127.0.0.1", PORT)
	# He has a house, sees that of the host, and paints his own later.
	var estate: Node = home.get_node(^"Estate")
	tell.call("host_house", await _until(func() -> bool: return estate.guests.size() == 1, 15.0) and estate.guests[0][1].style.name == "HOST HOME")
	_build(estate, GUEST_PLOT, "GUEST HOME")
	tell.call("joined", await _until(func() -> bool: return Session.online and party.friends.size() == 1, 10.0))
	await _until(func() -> bool: return absf(home.get_node(^"DayNight").hour - 15.0) < 0.5, 5.0)
	tell.call("hour", home.get_node(^"DayNight").hour)
	tell.call("traffic", await _until(func() -> bool: return not traffic.rides.is_empty(), 20.0))
	# On foot.
	Input.action_press(&"move_forward")
	await _until(func() -> bool: return false, 1.5)
	Input.action_release(&"move_forward")
	await _until(func() -> bool: return false, 0.5)
	tell.call("walked", hero.global_position)
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go1"), 40.0)
	# In a car of his own, from a GLB file that the host does not have.
	var path: String = garage.add_file(ProjectSettings.globalize_path("res://tests/data/suv.glb"))
	await _until(func() -> bool: return garage.cars.has(path), 25.0)
	# The host needs a moment to build it, and has to see it being driven.
	tell.call("waiting", true)
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go5"), 60.0)
	garage.cars[path].place(Vector3(14, 0, 21), PI / 2.0)  # with nothing in front of it
	await _until(func() -> bool: return false, 0.5)
	garage.enter(garage.cars[path])
	Input.action_press(&"move_forward")
	await _until(func() -> bool: return garage.driven.speed > 5.0, 6.0)
	garage.driven._take_crash(Vector3(-2, 0, -9), 0.3)
	garage.driven.damage.break_window(1)
	tell.call("driving", true)
	Input.action_release(&"move_forward")
	Input.action_press(&"jump")
	await _until(func() -> bool: return garage.driven.speed < 0.1, 6.0)
	await _until(func() -> bool: return false, 0.5)
	Input.action_release(&"jump")
	tell.call("parked", garage.driven.global_position)
	garage.leave()
	# He dances, is called, answers and speaks, then sits in the host's car.
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go7"), 25.0)
	hero.perform("macarena")
	var calls: Node = home.get_node(^"Calls")
	tell.call("rings", await _until(func() -> bool: return calls.state == 2, 20.0) and calls.name_of_other() == "Host")
	hero.perform("")
	calls.answer()
	await _speak(calls, 2.5)
	tell.call("heard", calls.got_packets)
	tell.call("hung_up", await _until(func() -> bool: return calls.state == 0, 15.0))
	var life: Node = home.get_node(^"Life")
	tell.call("money", await _until(func() -> bool: return life.money >= 777, 10.0))
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go8"), 25.0)
	var host_friend: Node3D = party.friends.values()[0]
	await _until(func() -> bool: return host_friend.driving, 5.0)
	hero.stand_up(host_friend.car.global_position + host_friend.car.global_basis.x * 2.0 + Vector3.UP * 0.3, 0.0)
	tell.call("in_reach", await _until(func() -> bool: return garage.friend_in_reach() == host_friend, 5.0))
	garage.use()
	tell.call("sits", await _until(func() -> bool: return garage.host == host_friend and garage.ride() == host_friend.car and not hero.model.visible, 5.0) and host_friend.car.is_ancestor_of(get_root().get_camera_3d()))
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go9"), 25.0)
	tell.call("came_along", hero.global_position)
	tell.call("put_out", await _until(func() -> bool: return garage.host == null and hero.model.visible, 10.0))
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go10"), 10.0)
	# In the helicopter.
	var heli: RigidBody3D = get_first_node_in_group(&"helicopters")
	garage.fly(heli)
	heli.rotor = 1.0
	Input.action_press(&"jump")
	await _until(func() -> bool: return heli.height > 12.0, 10.0)
	Input.action_release(&"jump")
	tell.call("flying", true)
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go6"), 25.0)
	heli.linear_velocity = Vector3.ZERO
	heli.global_position.y -= heli.height - 0.4
	await _until(func() -> bool: return heli.is_landed() and heli.linear_velocity.length() < 0.2, 5.0)
	garage.leave()
	tell.call("landed", heli.global_position)
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go2"), 25.0)
	# Takes a car out of the traffic. The cars must be where the host has them.
	var seen := {}
	for ride in traffic.rides:
		seen[ride.id] = ride.car.global_position
	tell.call("seen", seen)
	await _until(func() -> bool: return not traffic.rides.is_empty(), 10.0)
	var taken: RefCounted = traffic.rides[0]
	garage.enter(taken.car)
	tell.call("taken", taken.id)
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go3"), 15.0)
	tell.call("not_back", traffic.rides.all(func(ride: RefCounted) -> bool: return ride.id != taken.id))
	home.get_node(^"Clock").button.pressed.emit()
	await _until(func() -> bool: return FileAccess.file_exists(report + ".go4"), 15.0)
	# The host ends the game.
	tell.call("left", await _until(func() -> bool: return not Session.online, 15.0))
	tell.call("no_house", estate.guests.is_empty() and estate.houses.size() == 1)
	tell.call("alone", party.friends.is_empty())
	await _until(func() -> bool: return traffic.rides.size() > 0, 5.0)
	tell.call("own_traffic", traffic.rides.size())
	tell.call("done", true)
	home.queue_free()
	await process_frame
	quit()


# ---------------------------------------------------------------- the host

func _host() -> void:
	var dir := OS.get_temp_dir().path_join("open_world_party_test_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	var report := dir.path_join("report")
	await _open()
	var told := func(key: String) -> Variant:
		if not FileAccess.file_exists(report):
			return null
		var all: Variant = str_to_var(FileAccess.get_file_as_string(report))
		return all.get(key) if all is Dictionary else null
	var go := func(step: int) -> void: FileAccess.open(report + ".go%d" % step, FileAccess.WRITE)

	# What comes from other devices is never trusted.
	var moment := Moment.new()
	moment.has_car = true
	moment.car.origin = Vector3(12.0, 3.0, -7.0)
	moment.car.basis = Basis(Vector3.UP, 2.0)
	moment.weapon = 3
	moment.aiming = true
	moment.pitch = 0.4
	moment.fallen = true
	var back := Moment.unpack(moment.pack())
	moment.host = 1234567890
	moment.seat = 2
	moment.emote = 5
	back = Moment.unpack(moment.pack())
	_check(back.host == 1234567890 and back.seat == 2 and back.emote == 5, "whose car he sits in and what he dances too")
	_check(back.weapon == 3 and back.aiming and back.fallen and absf(back.pitch - 0.4) < 0.01, "the weapon in his hands is sent along")
	_check(back != null and back.car.is_equal_approx(moment.car) or back.car.origin.distance_to(moment.car.origin) < 0.01, "a moment survives packing")
	moment.flying = true
	moment.helicopter.origin = Vector3(300.0, 60.0, 5.0)
	back = Moment.unpack(moment.pack())
	_check(back != null and back.flying and back.has_car and back.helicopter.origin.distance_to(moment.helicopter.origin) < 0.01, "with the helicopter too")
	moment.place.x = NAN
	var damaged := moment.pack()
	_check(Moment.unpack(damaged) == null and Moment.unpack(PackedByteArray([1, 2, 3])) == null, "nonsense from outside is refused")
	_check(party.clean("a\nb\tc" + "x".repeat(200)).length() == 14, "names are cut and cleaned")

	home.get_node(^"DayNight").hour = 15.0
	party.set_player_name("Host")
	if relay:
		var before: String = party.own_server
		party.set_server("not a server")
		_check(party.own_server == before, "a senseless server address is refused")
		party.own_server = relay
		party.host_online()
		_check(await _until(func() -> bool: return party.is_host(), 10.0), "hosting over the relay starts")
		party.own_server = relay
		var invitation: String = party.invitation()
		party.set_server(before)
		_check(invitation.length() > 6 and invitation.ends_with("@" + relay), "there is a code for friends: " + invitation)
		FileAccess.open(report + ".code", FileAccess.WRITE).store_string(invitation)
	else:
		_check(party.host(PORT) and party.is_host(), "hosting starts")
	home.get_node(^"PartyMenu").open()
	_check(not paused and Session.is_held(self), "menus do not stop the game for the others")
	home.get_node(^"PartyMenu").close()
	var estate: Node = home.get_node(^"Estate")
	for old: Node in estate.houses:  # those of earlier games on this computer
		old.queue_free()
	estate.houses.clear()
	_build(estate, HOST_PLOT, "HOST HOME")
	# The second copy gets its own folder for files.
	var own := OS.get_environment("XDG_DATA_HOME")
	OS.set_environment("XDG_DATA_HOME", dir)
	var guest := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "tests/test_party.gd", "--log-file", dir.path_join("log"), "--", "guest", report, relay])
	if own:
		OS.set_environment("XDG_DATA_HOME", own)
	else:
		OS.unset_environment("XDG_DATA_HOME")

	_check(await _until(func() -> bool: return party.friends.size() == 1, 40.0), "a guest joins")
	if party.friends.is_empty():
		_finish(guest, dir)
		return
	var friend: Node3D = party.friends.values()[0]
	if relay:
		_check(told.call("found") == true, "a wrong code leads nowhere")
	else:
		_check(told.call("found") == true and told.call("found_name") == "Host", "the guest found the game by itself")
	_check(await _until(func() -> bool: return estate.guests.size() == 1, 15.0) and estate.guests[0][1].style.name == "GUEST HOME" and estate.guests[0][1].style.floors == 1, "his house stands here, with its name")
	_check(await _until(func() -> bool: return told.call("host_house") == true, 15.0), "and he sees the host's")
	_check(not estate.can_build({x = GUEST_PLOT.x, z = GUEST_PLOT.z, turn = 0.0}), "nobody can build on his land")
	estate.share(99, [[1.0, 2.0], "x", [NAN, 0.0, 0.0, {}], [0.0, 26.0, 0.0, {}], [HOST_PLOT.x, HOST_PLOT.z, 0.0, {}]], Color.RED)
	for i in 10:
		await physics_frame
	_check(estate.guests.size() == 1 and estate.houses.size() == 1, "no houses on the road or over one's own")
	estate.unshare(99)
	_check(friend.title == "Guest of the v", "his name arrives, cleaned: " + friend.title)
	await _until(func() -> bool: return told.call("walked") != null, 40.0)
	_check(told.call("joined") == true, "the guest sees the host")
	_check(absf(float(told.call("hour")) - 15.0) < 0.5, "both have the same time of day")
	_check(told.call("traffic") == true, "the guest sees the host's traffic")
	await _until(func() -> bool: return false, 0.5)
	var walked: Vector3 = told.call("walked")
	_check(friend.hero.global_position.distance_to(walked) < 0.2, "he stands where he stands on his own phone (%.2f m)" % friend.hero.global_position.distance_to(walked))
	_check(walked.distance_to(hero.global_position) < 12.0, "he started next to the host")
	var hero_cameras := get_root().get_camera_3d()
	_check(hero.is_ancestor_of(hero_cameras), "the host keeps his own camera")
	go.call(1)
	await _until(func() -> bool: return party._models.size() == 1 and friend.car and friend.car.model in party._models.values(), 40.0)
	_check(friend.car != null and friend.car.model in party._models.values() and not friend.driving, "his own GLB car is seen as soon as he has it, before he drives it")
	go.call(5)

	_check(await _until(func() -> bool: return friend.driving and friend.car and friend.car.speed > 3.0, 45.0), "he is seen driving")
	var turned := false
	if friend.car:
		var before: float = friend.car._roll
		await _until(func() -> bool: return false, 0.3)
		turned = friend.car == null or absf(friend.car._roll - before) > 0.1
	_check(turned, "the wheels of his car turn")
	_check(await _until(func() -> bool: return friend.car and friend.car.damage and friend.car.damage.dents.size() >= 7 and not friend.car.damage.windows[1], 10.0), "one sees the dent and the broken window")
	await _until(func() -> bool: return told.call("parked") != null, 20.0)
	var infos: Dictionary = party._infos
	_infos_seen = infos.values()
	var key: String = infos.values()[0].key
	_check(await _until(func() -> bool: return party._models.size() == 1 and friend.car and friend.car.model in party._models.values(), 20.0), "his own GLB car was sent and built here")
	_check(FileAccess.get_md5("user://friends/%s.glb" % key) == key, "the file arrived whole")
	var parked: Vector3 = told.call("parked")
	await _until(func() -> bool: return friend.car.global_position.distance_to(parked) < 0.3 and not friend.driving, 3.0)
	_check(friend.car.global_position.distance_to(parked) < 0.3 and not friend.driving, "his car stays where he left it (%.2f m, driving %s)" % [friend.car.global_position.distance_to(parked), friend.driving])
	_check(garage.car_in_reach() != friend.car, "nobody else can take it")
	go.call(7)
	_check(await _until(func() -> bool: return friend.hero.emote == "macarena", 10.0), "he is seen dancing")
	var calls: Node = home.get_node(^"Calls")
	_check(calls.call_friend(friend.peer) and calls.state == 1, "the host calls him")
	_check(not calls.call_friend(friend.peer), "one call at a time")
	_check(await _until(func() -> bool: return calls.state == 3, 15.0), "he answers")
	await _speak(calls, 2.5)
	_check(calls.got_packets > 25, "his voice arrives (%d packets)" % calls.got_packets)
	_check(await _until(func() -> bool: return told.call("heard") != null, 5.0) and told.call("heard") > 25 and told.call("rings") == true, "and he heard the host (%s packets)" % told.call("heard"))
	calls.hang_up()
	_check(await _until(func() -> bool: return told.call("hung_up") == true, 5.0), "hanging up ends it for both")
	var life: Node = home.get_node(^"Life")
	life.money = 1000
	_check(party.send_money(friend, 777) and life.money == 223 and not party.send_money(friend, 5000), "money can be sent, as much as one has")
	_check(await _until(func() -> bool: return told.call("money") == true, 5.0), "and arrives")
	garage.bring(garage.list()[0])
	await _until(func() -> bool: return garage.cars.has(garage.list()[0]), 25.0)
	var mine: Node3D = garage.cars[garage.list()[0]]
	garage.enter(mine)
	await _until(func() -> bool: return false, 0.6)
	go.call(8)
	_check(await _until(func() -> bool: return friend.host == multiplayer_id(), 15.0) and party.riders.size() == 1, "he sits in the host's car")
	_check(await _until(func() -> bool: return told.call("sits") == true, 5.0) and told.call("in_reach") == true and not friend.hero.visible and friend.ride_with() == mine, "and looks out of it")
	for id in 2:
		party.riders[1000 + id] = 2 + id
	_check(party.riders.size() == 3, "three beside the driver")
	Input.action_press(&"move_forward")
	await _until(func() -> bool: return mine.speed > 6.0, 6.0)
	Input.action_release(&"move_forward")
	Input.action_press(&"jump")
	await _until(func() -> bool: return mine.speed < 0.1, 6.0)
	await _until(func() -> bool: return false, 0.6)
	Input.action_release(&"jump")
	go.call(9)
	_check(await _until(func() -> bool: return told.call("came_along") != null, 5.0) and mine.global_position.distance_to(told.call("came_along")) < 0.6, "he goes where the car goes")
	garage.leave()
	_check(await _until(func() -> bool: return told.call("put_out") == true and friend.host == 0, 10.0) and party.riders.is_empty(), "when the driver gets out, so does he")
	await _until(func() -> bool: return friend.hero.visible, 3.0)
	_check(friend.hero.visible and friend.hero.global_position.distance_to(mine.global_position) < 7.0, "and stands beside the car")
	go.call(10)
	var heli: RigidBody3D = get_first_node_in_group(&"helicopters")
	_check(await _until(func() -> bool: return told.call("flying") == true and friend.flying and heli.global_position.y > MilitaryBase.helipad().y + 8.0, 20.0), "he is seen flying the helicopter (%.0f m up)" % (heli.global_position.y - MilitaryBase.helipad().y))
	_check(heli.puppet and heli.rotor > 0.9 and not friend.hero.visible, "with its rotor turning")
	go.call(6)
	await _until(func() -> bool: return told.call("landed") != null, 15.0)
	await _until(func() -> bool: return not heli.puppet and not friend.flying, 5.0)
	await _until(func() -> bool: return false, 0.5)
	_check(not heli.puppet and heli.global_position.distance_to(told.call("landed")) < 0.5, "and it stands where he landed (%.2f m)" % heli.global_position.distance_to(told.call("landed")))
	go.call(2)

	_check(await _until(func() -> bool: return told.call("taken") != null, 20.0), "he takes a car out of the traffic")
	var seen: Dictionary = told.call("seen")
	var worst := 0.0
	var compared := 0
	for ride in traffic.rides:
		if seen.has(ride.id):
			compared += 1
			worst = maxf(worst, seen[ride.id].distance_to(ride.car.global_position))
	# Up to a second passes until the report is read, and they drive at 13 m/s.
	_check(compared > 0 and worst < 20.0, "both see the traffic in the same places (%d cars, %.1f m)" % [compared, worst])
	var taken: int = told.call("taken")
	_check(await _until(func() -> bool: return traffic.rides.all(func(ride: RefCounted) -> bool: return ride.id != taken), 3.0), "it is gone from the host's traffic")
	_check(await _until(func() -> bool: return friend.driving, 3.0), "and he is seen in it")
	var ride: RefCounted = traffic.rides[0]
	traffic.hit(ride.id)
	_check(not ride.car.autopilot, "a car that a guest hits gets real physics")
	await _until(func() -> bool: return false, 0.5)
	go.call(3)
	_check(await _until(func() -> bool: return home.get_node(^"DayNight").hour > 17.5, 8.0), "the clock can be moved by a guest")
	go.call(4)
	await _until(func() -> bool: return false, 0.5)
	party.leave()
	_check(party.friends.is_empty() and not Session.online and get_nodes_in_group(&"friends").all(func(node: Node) -> bool: return node.is_queued_for_deletion()), "the host is alone after ending the game")
	_check(estate.guests.is_empty() and estate.houses.size() == 1, "his house went with him")
	_check(await _until(func() -> bool: return told.call("done") == true, 30.0), "the guest got through")
	_check(told.call("not_back") == true, "the car he took did not come twice")
	_check(told.call("left") == true and told.call("alone") == true, "the guest notices the end and plays on alone")
	_check(told.call("no_house") == true, "and without the host's house")
	_check(int(told.call("own_traffic")) > 0, "with traffic of his own")
	_finish(guest, dir)


func multiplayer_id() -> int:
	return party.multiplayer.get_unique_id()


func _finish(guest: int, dir: String) -> void:
	await _until(func() -> bool: return not OS.is_process_running(guest), 5.0)
	if OS.is_process_running(guest):
		OS.kill(guest)
	var log := FileAccess.get_file_as_string(dir.path_join("log"))
	_check(not log.contains("SCRIPT ERROR"), "no script errors on the guest's side")
	for line in log.split("\n"):
		if line.contains("ERROR"):
			print("   guest: ", line)
	for id: Dictionary in _infos_seen:
		DirAccess.remove_absolute("user://friends/%s.glb" % id.key)  # sent anew next time
	home.queue_free()
	await process_frame
	print("%d failure(s)" % _failures)
	quit(1 if _failures else 0)
