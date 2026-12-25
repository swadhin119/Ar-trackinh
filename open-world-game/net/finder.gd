class_name Finder
extends Node
## Finds games in the same Wi-Fi without anybody typing an address: the guest calls out, the host
## answers. Some routers and phones swallow calls to everybody, so it also asks each address.

const PORT := 24566
const CALL := "OPEN WORLD GAME?"
const FORGET := 6.0

## Address -> {name, players, port, version, time}
var games := {}
## What a host answers; empty: nobody is hosted here.
var answer := {}

var _ear: PacketPeerUDP
var _mouth: PacketPeerUDP
var _wait := 0.0
var _calls := 0


func host(info: Dictionary) -> void:
	stop()
	answer = info
	_ear = PacketPeerUDP.new()
	if _ear.bind(PORT) != OK:
		_ear = null  # another game on this device; friends can still type the address


func search() -> void:
	stop()
	_mouth = PacketPeerUDP.new()
	_mouth.bind(0)
	_mouth.set_broadcast_enabled(true)
	_wait = 0.0
	_calls = 0


func is_searching() -> bool:
	return _mouth != null


func stop() -> void:
	for peer: PacketPeerUDP in [_ear, _mouth]:
		if peer:
			peer.close()
	_ear = null
	_mouth = null
	answer = {}
	games.clear()


## This device's addresses that friends could reach.
static func addresses() -> PackedStringArray:
	var found := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			found.append(address)
	# Home networks first; others are often the mobile network.
	var sorted := Array(found)
	sorted.sort_custom(func(a: String, b: String) -> bool: return int(a.begins_with("192.168.")) > int(b.begins_with("192.168.")))
	return PackedStringArray(sorted)


func _process(delta: float) -> void:
	if _ear:
		for i in 20:
			if _ear.get_available_packet_count() == 0:
				break
			var text := _ear.get_packet().get_string_from_utf8()
			if text == CALL and _ear.get_packet_ip():
				_ear.set_dest_address(_ear.get_packet_ip(), _ear.get_packet_port())
				_ear.put_packet(JSON.stringify(answer).to_utf8_buffer())
	if _mouth:
		_wait -= delta
		if _wait <= 0.0:
			_wait = 1.5
			_call_out()
			_calls += 1
		for i in 40:
			if _mouth.get_available_packet_count() == 0:
				break
			_hear(_mouth.get_packet(), _mouth.get_packet_ip())
		for address: String in games.keys():
			games[address].time -= delta
			if games[address].time <= 0.0:
				games.erase(address)


func _call_out() -> void:
	var targets := {"255.255.255.255": true}
	for own in addresses():
		var net := own.get_slice(".", 0) + "." + own.get_slice(".", 1) + "." + own.get_slice(".", 2) + "."
		targets[net + "255"] = true
		if games.is_empty() and _calls % 3 == 0:
			for i in range(1, 255):
				targets[net + str(i)] = true
	for address: String in games:
		targets[address] = true
	var data := CALL.to_utf8_buffer()
	for target: String in targets:
		_mouth.set_dest_address(target, PORT)
		_mouth.put_packet(data)


func _hear(data: PackedByteArray, address: String) -> void:
	if data.size() > 500 or address.is_empty():
		return
	var json := JSON.new()
	if json.parse(data.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return
	var info: Dictionary = json.data
	if not (info.get("name") is String and info.get("players") is float and info.get("port") is float and info.get("version") is float):
		return
	games[address] = {name = Party.clean(info.name), players = int(info.players), port = int(info.port), version = int(info.version), time = FORGET}
