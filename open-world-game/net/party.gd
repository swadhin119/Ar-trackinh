class_name Party
extends Node
## Playing together: one phone hosts, the others join over the same Wi-Fi or hotspot, or from
## anywhere through the relay (net/relay_peer.gd) with a code. Everybody moves his own character and car; the host also
## runs the traffic and the clock. Cars that a player added as GLB files are sent to the others.

signal changed
signal message(text: String)

const VERSION := 12  # raise it whenever the messages below change
const PORT := 24565
const MAX_PLAYERS := 6
const GIFT_MOST := 100000  # Rs
const MOMENTS_PER_SECOND := 15.0
const TRAFFIC_PER_SECOND := 10.0
const JOIN_SECONDS := 9.0
const JOIN_ONLINE_SECONDS := 25.0
const SAVE_PATH := "user://player.cfg"
## GLB cars of friends, named by the MD5 of their contents.
const CAR_DIR := "user://friends"
const CAR_MAX := 100 * 1024 * 1024
const CAR_DIR_MAX := 200 * 1024 * 1024
const CHUNK := 24 * 1024
const CHUNKS_AT_ONCE := 6
const NAME_LENGTH := 14

@export var hero: Hero
@export var garage: Garage
@export var traffic: Traffic

var player_name := ""
## Address of the relay as the player typed it; "" for the one built into the game.
var own_server := ""
## What friends elsewhere type to join; "" unless playing over the internet.
var code := ""
## Peer id -> Friend
var friends := {}
## Those who sit in the car that this player drives: peer id -> seat
var riders := {}

var _estate: Estate
var finder := Finder.new()
## True from the tap on JOIN until the host has answered.
var joining := false

var _day_night: DayNight
var _helicopter: Helicopter
var _combat: Combat
var _was_flying := false
var _relay: RelayPeer  # while playing online or connecting
var _since_moment := 0.0
var _since_traffic := 0.0
var _since_clock := 0.0
var _join_time := 0.0
## The car the others see: the one driven last.
var _my_car: Car
var _my_car_info := {}
var _is_harmed := false  # friends do not know yet what happened to it
var _next_harm := 0.0
var _harms := {}  # peer id -> what his car has been through
var _own_files := {}  # key -> path of GLB files that others may ask for
## Peer id -> description of his car
var _infos := {}
## Key -> {peer, size, parts, asked, got, time}
var _loads := {}
var _thread: Thread
var _building := {}
var _built: CarModel
var _models := {}  # built from GLB files


func _ready() -> void:
	hero.look_changed.connect(_on_look_changed)
	garage.changed.connect(_on_garage_changed)
	garage.brought.connect(_on_car_brought)
	_estate = get_node_or_null(^"../Estate")
	if _estate:
		_estate.changed.connect(_on_land_changed)
	add_to_group(&"party")
	process_mode = PROCESS_MODE_ALWAYS
	_day_night = get_tree().get_first_node_in_group(&"day_night")
	_helicopter = get_tree().get_first_node_in_group(&"helicopters")
	_combat = get_tree().get_first_node_in_group(&"combat")
	if _combat:
		_combat.shown.connect(_on_shown)
		_combat.launched.connect(_on_launched)
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	player_name = clean(str(file.get_value("player", "name", "")))
	if player_name.is_empty():
		player_name = "Player %d" % randi_range(10, 99)
	own_server = str(file.get_value("player", "server", ""))
	add_child(finder)
	multiplayer.peer_connected.connect(_peer_came)
	multiplayer.peer_disconnected.connect(_peer_left)
	multiplayer.connection_failed.connect(func() -> void: _end.call_deferred("The game could not be reached."))
	multiplayer.server_disconnected.connect(func() -> void: _lost.call_deferred())


func _exit_tree() -> void:
	while _thread and _thread.is_alive():
		RenderingServer.force_sync()  # the thread may be waiting for the renderer
		OS.delay_msec(5)
	if _thread:
		_thread.wait_to_finish()
	if Session.online or joining:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _relay:
		_relay.close()  # may still be connecting
		_relay = null
	Session.online = false
	Session.reading = false


## The relay says itself why it ended.
func _lost() -> void:
	if _relay == null and Session.online:
		_end("The host has ended the game.")


## A name that comes from outside, made harmless.
static func clean(text: String) -> String:
	var result := ""
	for letter in text.left(100):
		if letter.unicode_at(0) >= 32 and result.length() < NAME_LENGTH:
			result += letter
	return result.strip_edges()


func set_player_name(text: String) -> void:
	text = clean(text)
	if text.is_empty() or text == player_name:
		return
	player_name = text
	_save()


func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "name", player_name)
	file.set_value("player", "server", own_server)
	file.save(SAVE_PATH)


## The relay in use, or "" if there is none yet.
func server() -> String:
	var chosen := own_server if own_server else RelayPeer.DEFAULT_SERVER
	return RelayPeer.server_url(chosen) if chosen else ""


## Uses another relay than the built-in one; "" goes back to that.
func set_server(text: String) -> bool:
	text = text.strip_edges()
	if text and RelayPeer.server_url(text).is_empty():
		message.emit("This is not a valid server address.")
		return false
	if text != own_server:
		own_server = text
		_save()
		changed.emit()
	return true


# ---------------------------------------------------------------- hosting and joining

func is_host() -> bool:
	return Session.online and multiplayer.is_server()


func host(port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PLAYERS - 1, 4) != OK:
		message.emit("Hosting does not work. Is another game already open?")
		return false
	multiplayer.multiplayer_peer = peer
	_start()
	finder.host({name = player_name, players = 1, port = port, version = VERSION})
	message.emit("Your game is open. Friends can join now.")
	return true


## `address` may end in :port.
func join(address: String, port := PORT) -> bool:
	leave()
	address = address.strip_edges()
	if address.count(":") == 1:
		port = int(address.get_slice(":", 1))
		address = address.get_slice(":", 0)
	var peer := ENetMultiplayerPeer.new()
	if address.is_empty() or port < 1 or port > 65535 or peer.create_client(address, port, 4) != OK:
		message.emit("This is not a valid address.")
		return false
	multiplayer.multiplayer_peer = peer
	joining = true
	_join_time = 0.0
	changed.emit()
	return true


## Opens a game that friends anywhere can join with a code.
func host_online() -> bool:
	return _go_online("")


## `text` is a code. Behind an @ it can carry the server, when that is not the built-in one.
func join_online(text: String) -> bool:
	var room := RelayPeer.clean_code(text.get_slice("@", 0))
	if room.is_empty():
		message.emit("The code has %d letters and digits." % RelayPeer.CODE_LENGTH)
		return false
	if text.contains("@") and not set_server(text.get_slice("@", 1)):
		return false
	return _go_online(room)


func _go_online(room: String) -> bool:
	leave()
	if server().is_empty():
		message.emit("The online server is not set up yet.")
		return false
	var relay := RelayPeer.new()
	if relay.start(server(), room) != OK:
		message.emit("The online server could not be reached.")
		return false
	_relay = relay
	# By its id: a callable that holds the relay itself would keep it and its connection alive for ever.
	relay.ended.connect(_stop.bind(relay.get_instance_id()), CONNECT_DEFERRED)
	joining = true
	_join_time = 0.0
	changed.emit()
	return true


## The relay has let us in: from now on it works like a game in the same Wi-Fi.
func _enter_room() -> void:
	code = _relay.code
	multiplayer.multiplayer_peer = _relay
	if _relay.get_unique_id() == 1:
		_start()
		message.emit("Your game is open. Send the code to your friends.")


func _stop(reason: String, relay: int) -> void:
	if _relay and _relay.get_instance_id() == relay:
		_end(reason)


## The text to send to friends.
func invitation() -> String:
	return code if own_server.is_empty() or own_server == RelayPeer.DEFAULT_SERVER else "%s@%s" % [code, own_server]


func leave() -> void:
	if Session.online or joining:
		_end("")


func _start() -> void:
	joining = false
	Session.set_online(get_tree(), true)
	_my_car = null
	_my_car_info = {}
	if is_instance_valid(garage.latest):
		_take_car(garage.latest)
	_tidy_up()
	changed.emit()


func _end(text: String) -> void:
	finder.stop()
	joining = false
	code = ""
	if _relay:
		_relay.close()
		_relay = null
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	riders.clear()
	if garage.host:
		garage.leave()
	for friend: Friend in friends.values():
		friend.queue_free()
		if _estate:
			_estate.unshare(friend.peer)
	friends.clear()
	_infos.clear()
	_harms.clear()
	_loads.clear()
	_own_files.clear()
	if Session.online:
		Session.set_online(get_tree(), false)
		traffic.set_remote(false)
	if text:
		message.emit(text)
	changed.emit()


func _peer_came(id: int) -> void:
	if not multiplayer.is_server() and not Session.online and id == 1:
		traffic.set_remote(true)
		_start()
	_introduce.rpc_id(id, VERSION, player_name, HeroLook.pack(HeroLook.load_saved()))
	_send_car(id)
	if _estate:
		_land.rpc_id(id, _estate.pack())


func _peer_left(id: int) -> void:
	riders.erase(id)
	if friends.has(id):
		if garage.host == friends[id]:
			garage.leave()
		message.emit("%s has left." % friends[id].title)
		friends[id].queue_free()
		if _estate:
			_estate.unshare(id)
		friends.erase(id)
	_infos.erase(id)
	_harms.erase(id)
	for key: String in _loads.keys():
		if _loads[key].peer == id:
			_loads.erase(key)
	_count_players()
	changed.emit()


func _count_players() -> void:
	if finder.answer:
		finder.answer.players = friends.size() + 1


@rpc("any_peer", "reliable")
func _introduce(version: int, title: String, look: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		if multiplayer.is_server():
			_refuse.rpc_id(id, "The host has another version of the game.")
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				if Session.online and id in multiplayer.get_peers():
					multiplayer.multiplayer_peer.disconnect_peer(id))
		return
	if friends.has(id) or friends.size() >= MAX_PLAYERS:
		return
	var friend := Friend.new()
	friend.peer = id
	friend.late = Friend.LATE_ONLINE if _relay else Friend.LATE
	friend.name = "Friend%d" % id
	add_child(friend)
	friend.process_mode = PROCESS_MODE_PAUSABLE
	title = clean(title)
	friend.introduce(title if title else "Player", Friend.COLORS[absi(id) % Friend.COLORS.size()])
	friend.dress(look)
	for blob: Node3D in friend.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0
	friends[id] = friend
	message.emit("%s is here." % friend.title)
	_count_players()
	if multiplayer.is_server():
		_welcome.rpc_id(id, _day_night.hour, _meeting_place(), hero.view_yaw())
		if not _helicopter.puppet and not garage.flown is Helicopter:
			_helicopter_stands.rpc_id(id, _helicopter.global_transform)
	changed.emit()


func _on_look_changed() -> void:
	if Session.online:
		_dressed.rpc(HeroLook.pack(HeroLook.load_saved()))


func _on_land_changed() -> void:
	if Session.online:
		_land.rpc(_estate.pack())


## The houses of a friend.
@rpc("any_peer", "reliable")
func _land(plots: Array) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend and _estate:
		_estate.share(friend.peer, plots, friend.color)


@rpc("any_peer", "reliable")
func _dressed(look: PackedByteArray) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend:
		friend.dress(look)


## Where a guest is put: next to the host, or at home while he is in the air.
func _meeting_place() -> Vector3:
	if garage.flown:
		return Vector3(-2.0, 0.2, 5.0)
	return garage.driven.global_position if garage.driven else hero.global_position


## The guest starts next to the host.
@rpc("authority", "reliable")
func _welcome(hour: float, near: Vector3, yaw: float) -> void:
	_set_hour(hour)
	if not Moment.is_sane(near) or not is_finite(yaw):
		return
	if garage.ride():
		garage.leave()
	hero.stand_up(_spot_beside(near), yaw)


@rpc("authority", "reliable")
func _refuse(text: String) -> void:
	_end.call_deferred(text.left(100))


## A place where a person can stand, close to `near`.
func _spot_beside(near: Vector3) -> Vector3:
	var space := hero.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 3
	query.exclude = [hero.get_rid()]
	var first := randf() * TAU
	for ring: float in [1.4, 2.4, 4.0, 6.0]:
		for step in 8:
			var spot := near + Vector3(ring, 0.0, 0.0).rotated(Vector3.UP, first + step * TAU / 8.0)
			var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.6, spot + Vector3.DOWN * 4.0, 3, [hero.get_rid()])
			var ground := space.intersect_ray(ray)
			if ground:
				query.transform = Transform3D(Basis.IDENTITY, ground.position + Vector3.UP * 0.95)
				if space.intersect_shape(query, 1).is_empty():
					return ground.position + Vector3.UP * 0.05
	return near + Vector3.UP * 0.1


# ---------------------------------------------------------------- what everybody does

func _process(delta: float) -> void:
	_keep_building()
	if joining:
		_join_time += delta
		if _relay:
			if multiplayer.multiplayer_peer != _relay:
				_relay.poll()
				if _relay and _relay.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
					_enter_room()
			if _join_time > JOIN_ONLINE_SECONDS:
				_end("The server does not answer. Is the internet on?")
		elif _join_time > JOIN_SECONDS:
			_end("No answer. Are both phones in the same Wi-Fi?")
	if Session.online:
		_ask_for_parts(delta)


func _physics_process(delta: float) -> void:
	if not Session.online or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_watch_car()
	_watch_helicopter()
	if garage.driven == null:
		riders.clear()
	if friends.is_empty():
		return
	_since_moment += delta
	if _since_moment >= 1.0 / MOMENTS_PER_SECOND:
		_since_moment = fmod(_since_moment, 1.0 / MOMENTS_PER_SECOND)
		_tell_harm(1.0 / MOMENTS_PER_SECOND)
		_moment.rpc(_moment_now().pack())
	if multiplayer.is_server():
		_since_traffic += delta
		_since_clock += delta
		if _since_traffic >= 1.0 / TRAFFIC_PER_SECOND:
			_since_traffic = fmod(_since_traffic, 1.0 / TRAFFIC_PER_SECOND)
			_traffic.rpc(traffic.snapshot())
		if _since_clock > 3.0:
			_since_clock = 0.0
			_clock.rpc(_day_night.hour)


func _moment_now() -> Moment:
	var moment := Moment.new()
	moment.time = Time.get_ticks_msec() / 1000.0
	moment.driving = garage.driven != null
	if garage.flown:
		moment.flying = true
		moment.helicopter = garage.flown.global_transform
		moment.rotor = garage.flown.rotor
		moment.craft = (garage.flown as Airplane).kind + 1 if garage.flown is Airplane else 0
	moment.place = hero.global_position
	moment.yaw = hero.model.rotation.y
	moment.speed = hero.shown_speed()
	moment.lean = hero.model.rotation.z
	moment.state = maxi(Moment.STATES.find(hero.state()), 0)
	moment.fallen = hero.fallen
	moment.weapon = hero.arms.current
	moment.aiming = hero.arms.is_raised()
	moment.pitch = hero.view_pitch()
	moment.emote = Emotes.find(hero.emote) if hero.emote else -1
	if garage.host:
		moment.host = garage.host.peer
		moment.seat = garage.seat
	if is_instance_valid(_my_car):
		moment.has_car = true
		moment.car = _my_car.global_transform
		moment.car_speed = _my_car.speed
		moment.steer = _my_car.shown_steer()
	return moment


@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func _moment(data: PackedByteArray) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	var moment := Moment.unpack(data)
	if friend and moment:
		friend.add_moment(moment)
		if moment.flying and moment.craft == 0 and garage.flown is Helicopter and friend.peer < multiplayer.get_unique_id():
			garage.leave()  # both got in at the same moment: the lower number flies


## Shots, rockets and grenades of friends: everybody sees them, but they hurt only in the game of whoever fired.
## People and enemies live in each game for themselves.
func _on_shown(from: Vector3, to: Vector3, sound: String, by: Node3D) -> void:
	if Session.online and by == hero:
		_shot.rpc(from, to, hero.arms.current)


func _on_launched(kind: String, from: Vector3, velocity: Vector3, by: Node3D, radius: float, pull: float) -> void:
	if Session.online and by and (by == hero or by == garage.ride()):
		_launch.rpc(kind == "grenade", from, velocity, radius, pull)


@rpc("any_peer", "unreliable")
func _shot(from: Vector3, to: Vector3, weapon: int) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend and Moment.is_sane(from) and Moment.is_sane(to) and weapon >= 0 and weapon < Weapon.ALL.size():
		_combat.show_shot(from, to, Weapon.ALL[weapon].sound, friend)


@rpc("any_peer", "reliable")
func _launch(is_grenade: bool, from: Vector3, velocity: Vector3, radius: float, pull: float) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend == null or not Moment.is_sane(from) or not velocity.is_finite() or velocity.length() > 200.0 or not is_finite(radius + pull):
		return
	if is_grenade:
		_combat.throw_grenade(from, velocity, friend, 0.0)
	else:
		_combat.launch("rocket", from, velocity, friend, 0.0, clampf(radius, 1.0, 9.0), clampf(pull, 0.0, 1.0))


# ---------------------------------------------------------------- four in a car

## Asks a friend who drives whether there is room.
func ask_for_seat(friend: Friend) -> void:
	_wants_seat.rpc_id(friend.peer)


func give_seat_back(friend: Friend) -> void:
	if Session.online and friends.has(friend.peer):
		_gets_out.rpc_id(friend.peer)


@rpc("any_peer", "reliable")
func _wants_seat() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not friends.has(id):
		return
	var free := 0
	if garage.driven and absf(garage.driven.speed) < Garage.SLOW:
		for number in range(Moment.SEATS, 0, -1):
			if not number in riders.values() or riders.get(id, 0) == number:
				free = number
	if free and not riders.has(id):
		riders[id] = free
		message.emit("%s is in your car." % friends[id].title)
	_seat.rpc_id(id, riders.get(id, 0))


@rpc("any_peer", "reliable")
func _seat(number: int) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend == null:
		return
	if number < 1 or number > Moment.SEATS:
		message.emit("There is no room in this car." if friend.driving else "Nobody drives this car.")
	elif not garage.sit_with(friend, number):
		give_seat_back(friend)


@rpc("any_peer", "reliable")
func _gets_out() -> void:
	riders.erase(multiplayer.get_remote_sender_id())


## Money for a friend.
func send_money(friend: Friend, amount: int) -> bool:
	var life: Life = get_tree().get_first_node_in_group(&"life")
	if amount < 1 or amount > GIFT_MOST or not friends.has(friend.peer) or not life.pay(amount):
		return false
	_money.rpc_id(friend.peer, amount)
	message.emit("You sent Rs %d to %s." % [amount, friend.title])
	return true


@rpc("any_peer", "reliable")
func _money(amount: int) -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend and amount > 0 and amount <= GIFT_MOST:
		(get_tree().get_first_node_in_group(&"life") as Life).earn(amount, "%s sent you Rs %d!" % [friend.title, amount])


@rpc("any_peer", "reliable")
func _honk() -> void:
	var friend: Friend = friends.get(multiplayer.get_remote_sender_id())
	if friend and friend.car:
		friend.car.honk()


# ---------------------------------------------------------------- the host's world

@rpc("authority", "unreliable_ordered", "call_remote", 2)
func _traffic(data: PackedByteArray) -> void:
	if Session.online:
		traffic.apply_snapshot(data)


## A guest is about to touch a car of the traffic, or has got into one.
func traffic_hit(id: int) -> void:
	_on_traffic_hit.rpc_id(1, id)


func traffic_taken(id: int) -> void:
	_on_traffic_taken.rpc_id(1, id)


@rpc("any_peer", "reliable")
func _on_traffic_hit(id: int) -> void:
	if multiplayer.is_server():
		traffic.hit(id)


@rpc("any_peer", "reliable")
func _on_traffic_taken(id: int) -> void:
	if multiplayer.is_server():
		traffic.give_away(id)


@rpc("authority", "unreliable")
func _clock(hour: float) -> void:
	_set_hour(hour)


func _set_hour(hour: float) -> void:
	if is_finite(hour) and not _day_night.is_skipping():
		_day_night.hour = fposmod(hour, 24.0)


## Lets time pass for everybody.
func skip(hours: float) -> void:
	if Session.online:
		_skip.rpc()
	_day_night.skip(hours)


@rpc("any_peer", "reliable")
func _skip() -> void:
	_day_night.skip(Clock.SKIP_HOURS)


# ---------------------------------------------------------------- cars

## Tells the others when this player drives another car than before.
func _watch_car() -> void:
	if garage.driven and garage.driven != _my_car:
		_take_car(garage.driven)


## The others see a car as soon as it was brought, not only when he drives it.
func _on_car_brought(car: Car) -> void:
	if Session.online and garage.driven == null:
		_take_car(car)


func _take_car(car: Car) -> void:
	if is_instance_valid(_my_car) and _my_car.honked.is_connected(_on_honk):
		_my_car.honked.disconnect(_on_honk)
	if is_instance_valid(_my_car) and _my_car.damage and _my_car.damage.changed.is_connected(_on_harm):
		_my_car.damage.changed.disconnect(_on_harm)
	_my_car = car
	_my_car.honked.connect(_on_honk)
	_my_car.harm().changed.connect(_on_harm)
	_my_car_info = _describe(_my_car)
	_send_car(0)
	_on_harm()


func _on_harm() -> void:
	_is_harmed = true


## A few times per second at most.
func _tell_harm(delta: float) -> void:
	_next_harm -= delta
	if _is_harmed and _next_harm <= 0.0 and is_instance_valid(_my_car) and _my_car.damage:
		_is_harmed = false
		_next_harm = 0.25
		_harm.rpc(_my_car.damage.pack())


@rpc("any_peer", "reliable")
func _harm(data: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	var friend: Friend = friends.get(id)
	if friend == null:
		return
	_harms[id] = data
	if friend.car:
		friend.car.harm().show_state(data)


## Where it stays when nobody flies it any more, exactly.
func _watch_helicopter() -> void:
	if _was_flying and not garage.flown is Helicopter:
		_helicopter_stands.rpc(_helicopter.global_transform)
	_was_flying = garage.flown is Helicopter


@rpc("any_peer", "reliable")
func _helicopter_stands(there: Transform3D) -> void:
	if not Moment.is_sane(there.origin) or not there.basis.is_finite() or absf(there.basis.determinant() - 1.0) > 0.1 or garage.flown is Helicopter:
		return
	for friend: Friend in friends.values():
		if friend.flying and friend.peer != multiplayer.get_remote_sender_id():
			return
	_helicopter.release()
	_helicopter.place(there.orthonormalized())


## The car he drives got another colour or something new.
func _on_garage_changed() -> void:
	if not Session.online or _my_car_info.is_empty():
		return
	if not is_instance_valid(_my_car) or _my_car.is_queued_for_deletion():
		# Built anew, larger or turned round.
		for car: Car in garage.cars.values():
			if not car.is_queued_for_deletion() and car.source == _my_car_info.source:
				return _take_car(car)
		return
	var tuning := CarTuning.pack(garage.tuning_of(_my_car.source))
	if garage.cars.values().has(_my_car) and tuning != _my_car_info.tuning:
		_my_car_info.tuning = tuning
		_send_car(0)


func _on_honk() -> void:
	_honk.rpc()


func _describe(car: Car) -> Dictionary:
	var info := {source = car.source, file = car.source.get_file().get_basename(), key = "", bytes = 0, flip = car.flipped, size = car.size_factor, tint = car.tint, tuning = CarTuning.pack(garage.tuning_of(car.source)) if garage.cars.values().has(car) else PackedByteArray()}
	if car.source.begins_with("user://") and FileAccess.file_exists(car.source):
		var file := FileAccess.open(car.source, FileAccess.READ)
		info.bytes = file.get_length() if file else 0
		if info.bytes <= CAR_MAX:
			info.key = FileAccess.get_md5(car.source)
			_own_files[info.key] = car.source
		else:
			message.emit("This car file is too large to send: friends see another car.")
	return info


func _send_car(id: int) -> void:
	if _my_car_info:
		_is_harmed = true
		var i := _my_car_info
		_car.rpc_id(id, i.file, i.key, i.bytes, i.flip, i.size, i.tint, i.tuning)


@rpc("any_peer", "reliable")
func _car(file: String, key: String, bytes: int, flip: bool, size: float, tint: int, tuning: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if key and (key.length() != 32 or not key.is_valid_hex_number() or bytes <= 0 or bytes > CAR_MAX):
		return
	size = clampf(size, 0.5, 2.0) if is_finite(size) else 1.0
	_harms.erase(id)
	if friends.has(id) and friends[id].car and friends[id].car.is_wrecked:
		friends[id].set_car(null)
	_infos[id] = {file = file.left(60), key = key.to_lower(), bytes = bytes, flip = flip, size = size, tint = tint, tuning = tuning}
	_show_car(id)


## Gives a friend the car he drives, or a stand-in while that is on its way.
func _show_car(id: int) -> void:
	var friend: Friend = friends.get(id)
	var info: Dictionary = _infos.get(id, {})
	if friend == null or info.is_empty():
		return
	var model: CarModel
	var exact := true
	if info.file in Army.KINDS:
		if friend.car == null or friend.car.source.get_file().get_basename() != info.file:
			_give_car(friend, Army.make(info.file))
		return
	if info.key.is_empty() and not info.flip and info.size == 1.0:
		model = traffic.model_of(info.file)
	if model == null:
		model = _models.get(_model_key(info))
	if model == null:
		exact = false
		_get_model(id, info)
		model = traffic.model_of(info.file if info.key.is_empty() else "")
	if model == null or friend.car and friend.car.model == model:
		if model and exact and info.tuning:
			CarTuning.apply(friend.car, CarTuning.unpack(info.tuning))
		return
	var car := Car.create(model)
	if exact and info.tint >= 0 and info.tint < Traffic.COLORS.size():
		car.paint(Traffic.COLORS[info.tint])
	_give_car(friend, car)
	if exact and info.tuning:
		CarTuning.apply(car, CarTuning.unpack(info.tuning))


func _give_car(friend: Friend, car: Car) -> void:
	friend.set_car(car)
	if _harms.has(friend.peer):
		car.harm().show_state(_harms[friend.peer])
	car.night = _day_night.night_amount()
	for blob: Node3D in car.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0


func _model_key(info: Dictionary) -> String:
	return "%s|%s|%s" % [info.key if info.key else info.file, info.flip, info.size]


func _path_of(info: Dictionary) -> String:
	if info.key:
		return CAR_DIR.path_join(info.key + ".glb")
	return Garage.GAME_DIR.path_join(info.file.validate_filename() + ".glb")


func _get_model(id: int, info: Dictionary) -> void:
	if info.key.is_empty() or FileAccess.file_exists(_path_of(info)):
		_building[_model_key(info)] = info
	elif not _loads.has(info.key):
		var parts: Array[PackedByteArray] = []
		parts.resize(ceili(info.bytes / float(CHUNK)))
		_loads[info.key] = {peer = id, bytes = info.bytes, parts = parts, asked = 0, got = 0, time = 0.0}
		message.emit("%s's car is being sent..." % friends[id].title)


## Asks the owner of a GLB file for a few parts at a time, so that the game itself stays fluid.
func _ask_for_parts(delta: float) -> void:
	for key: String in _loads:
		var load: Dictionary = _loads[key]
		load.time += delta
		if load.time > 15.0:  # the owner may have deleted the file
			_loads.erase(key)
			return
		while load.asked < load.parts.size() and load.asked - load.got < CHUNKS_AT_ONCE:
			_want_part.rpc_id(load.peer, key, load.asked)
			load.asked += 1


@rpc("any_peer", "reliable", "call_remote", 3)
func _want_part(key: String, index: int) -> void:
	if not _own_files.has(key) or index < 0 or index > CAR_MAX / CHUNK:
		return
	var file := FileAccess.open(_own_files[key], FileAccess.READ)
	if file:
		file.seek(index * CHUNK)
		_part.rpc_id(multiplayer.get_remote_sender_id(), key, index, file.get_buffer(CHUNK))


@rpc("any_peer", "reliable", "call_remote", 3)
func _part(key: String, index: int, data: PackedByteArray) -> void:
	var load: Dictionary = _loads.get(key, {})
	if load.is_empty() or load.peer != multiplayer.get_remote_sender_id() or index < 0 or index >= load.parts.size() \
			or load.parts[index] or data.is_empty() or data.size() > CHUNK:
		return
	load.parts[index] = data
	load.got += 1
	if load.parts.size() > 80 and load.got * 4 / load.parts.size() > (load.got - 1) * 4 / load.parts.size() and load.got < load.parts.size() and friends.has(load.peer):
		message.emit("%s's car: %d %%" % [friends[load.peer].title, load.got * 100 / load.parts.size()])
	load.time = 0.0
	if load.got < load.parts.size():
		return
	_loads.erase(key)
	var all := PackedByteArray()
	for part: PackedByteArray in load.parts:
		all.append_array(part)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_MD5)
	hash.update(all)
	if hash.finish().hex_encode() != key or Garage.check(all):
		return
	DirAccess.make_dir_recursive_absolute(CAR_DIR)
	var file := FileAccess.open(CAR_DIR.path_join(key + ".glb"), FileAccess.WRITE)
	if file == null or not file.store_buffer(all):
		return
	file.close()
	for id: int in _infos:
		if _infos[id].key == key:
			_show_car(id)


## Builds one car after the other in a thread.
func _keep_building() -> void:
	if _thread and not _thread.is_alive():
		var done: String = _thread.wait_to_finish()
		_thread = null
		DirAccess.remove_absolute(_path_of(_building[done]) + ".try")
		_building.erase(done)
		if _built:
			_models[done] = _built
			_built = null
			for id: int in _infos:
				if _model_key(_infos[id]) == done:
					_show_car(id)
	if _thread == null and _building:
		var key: String = _building.keys()[0]
		var info: Dictionary = _building[key]
		var path := _path_of(info)
		if info.key:
			# If the game ended while building this file, it is not tried again.
			if FileAccess.file_exists(path + ".try"):
				_building.erase(key)
				return
			FileAccess.open(path + ".try", FileAccess.WRITE)
		_thread = Thread.new()
		_thread.start(_build.bind(key, path, info.flip, info.size, 1024 if Graphics.values.detail >= 1 else 512), Thread.PRIORITY_LOW)


## Runs in the thread.
func _build(key: String, path: String, flip: bool, size: float, texture_size: int) -> String:
	_built = Garage.read_model(path, flip, size, texture_size).model
	return key


## Deletes the cars of friends when they take up too much room; they are sent again when needed.
func _tidy_up() -> void:
	DirAccess.make_dir_recursive_absolute(CAR_DIR)
	var total := 0
	for file in DirAccess.get_files_at(CAR_DIR):
		var open := FileAccess.open(CAR_DIR.path_join(file), FileAccess.READ)
		total += open.get_length() if open else 0
	if total > CAR_DIR_MAX:
		for file in DirAccess.get_files_at(CAR_DIR):
			if file.get_extension() == "glb":
				DirAccess.remove_absolute(CAR_DIR.path_join(file))
