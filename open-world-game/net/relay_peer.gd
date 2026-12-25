class_name RelayPeer
extends MultiplayerPeerExtension
## Connects players over the internet through the relay in online-server/, where the messages are
## described. Works wherever web pages work, also on mobile data. Give it to the multiplayer API
## once `welcomed` was emitted; until then call poll() yourself.

signal welcomed
## The connection is over, or never came about.
signal ended(reason: String)

## Address of the relay, like open-world-relay.NAME.workers.dev; see online-server/README.md.
const DEFAULT_SERVER := "open-world-relay.openworld-0nl7i.workers.dev"
## Packets are collected this long and sent as one message: the free relay counts messages.
const COLLECT_MSEC := 50
const PING_MSEC := 5000
const SILENCE_MSEC := 16000
const MAX_MESSAGE := 60 * 1024
## With more than this waiting to be sent, packets that may get lost are left out.
const CONGESTED := 48 * 1024
const CODE_LENGTH := 6


class Packet:
	var from := 0
	var mode := 0
	var channel := 0
	var data: PackedByteArray


var code := ""

var _socket := WebSocketPeer.new()
var _id := 0
var _status := CONNECTION_DISCONNECTED
var _peers: Array[int] = []
var _announce: Array[int] = []  # came before the multiplayer API listened
var _incoming: Array[Packet] = []
var _target := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _refusing := false
# What was put last, to send it only once when it goes to several players.
var _last_data := PackedByteArray()
var _last_receivers := PackedByteArray()
var _last_mode := 0
var _out: Array[PackedByteArray] = []
var _last_send := 0
var _last_ping := 0
var _last_heard := 0


## "" if the text cannot be a server, else its full address.
static func server_url(text: String) -> String:
	text = text.strip_edges().trim_suffix("/")
	for web: String in ["https://", "http://"]:
		text = text.replace(web, "wss://" if web == "https://" else "ws://")
	if not text.contains("://"):
		text = "wss://" + text
	var host := text.get_slice("://", 1)
	if not (text.begins_with("wss://") or text.begins_with("ws://")) or host.is_empty() or host.contains(" ") or host.contains("/") or not (host.contains(".") or host.contains(":")):
		return ""
	return text


## A code as somebody typed it, or "".
static func clean_code(text: String) -> String:
	text = text.to_upper().replace(" ", "").replace("-", "")
	if text.length() != CODE_LENGTH:
		return ""
	for letter in text:
		if not letter in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789":
			return ""
	return text


## Opens a room, or enters the one with the given code.
func start(server: String, room := "") -> Error:
	_socket.inbound_buffer_size = 1 << 20
	_socket.outbound_buffer_size = 1 << 20
	_socket.max_queued_packets = 4096
	var error := _socket.connect_to_url(server + ("/join/" + room if room else "/host"))
	if error == OK:
		_status = CONNECTION_CONNECTING
		_last_heard = Time.get_ticks_msec()
	return error


func _poll() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_socket.poll()
	var now := Time.get_ticks_msec()
	# The multiplayer API calls this only once it has the peer and listens.
	if _status == CONNECTION_CONNECTED and _announce:
		var came := _announce
		_announce = []
		for id in came:
			peer_connected.emit(id)
	while _status != CONNECTION_DISCONNECTED and _socket.get_available_packet_count() > 0:
		var data := _socket.get_packet()
		_last_heard = now
		if _socket.was_string_packet():
			_hear(data.get_string_from_utf8())
		else:
			_unpack(data)
	if _status == CONNECTION_DISCONNECTED:
		return
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		_finish("The server could not be reached. Is the internet on?" if _status == CONNECTION_CONNECTING else "The connection was lost.")
	elif state == WebSocketPeer.STATE_OPEN:
		if now - _last_ping > PING_MSEC:
			_last_ping = now
			_socket.send_text("ping")
		if now - _last_heard > SILENCE_MSEC:
			_finish("The connection was lost.")
		elif now - _last_send >= COLLECT_MSEC:
			_flush()


func _hear(text: String) -> void:
	if text == "pong":
		return
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var id := int(json.data.get("id", 0))
	match json.data.get("t"):
		"welcome":
			_id = id
			code = str(json.data.get("code", ""))
			_status = CONNECTION_CONNECTED
			for peer: float in json.data.get("peers", []):
				_peers.append(int(peer))
				_announce.append(int(peer))
			welcomed.emit()
		"came":
			_peers.append(id)
			if _announce:
				_announce.append(id)
			else:
				peer_connected.emit(id)
		"left":
			_peers.erase(id)
			_incoming = _incoming.filter(func(packet: Packet) -> bool: return packet.from != id)
			if id in _announce:
				_announce.erase(id)
			else:
				peer_disconnected.emit(id)
		"error":
			_finish(str(json.data.get("text", "")).left(100))


func _unpack(data: PackedByteArray) -> void:
	var at := 0
	while at + 6 <= data.size():
		var length := data.decode_u32(at + 2)
		if at + 6 + length > data.size():
			return
		var packet := Packet.new()
		packet.from = data[at]
		packet.mode = data[at + 1] & 3
		packet.channel = data[at + 1] >> 2
		packet.data = data.slice(at + 6, at + 6 + length)
		if packet.from in _peers:
			_incoming.append(packet)
		at += 6 + length


func _finish(reason: String) -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_status = CONNECTION_DISCONNECTED
	_socket.close()
	_incoming.clear()
	_out.clear()
	_last_receivers.clear()
	ended.emit(reason)


# ---------------------------------------------------------------- sending

func _put_packet_script(data: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if _mode != TRANSFER_MODE_RELIABLE and _socket.get_current_outbound_buffered_amount() > CONGESTED:
		return OK
	var receivers: Array[int] = []
	if _target > 0:
		receivers.append(_target)
	else:
		receivers = _peers.filter(func(id: int) -> bool: return id != -_target)
	if receivers.is_empty():
		return OK
	var mode := _mode | _channel << 2
	if _last_receivers.is_empty() or mode != _last_mode or data != _last_data or receivers.any(func(id: int) -> bool: return id in _last_receivers):
		_store()
		_last_data = data
		_last_mode = mode
	for id in receivers:
		_last_receivers.append(id)
	return OK


## Adds the packet that was put last to those waiting.
func _store() -> void:
	if _last_receivers.is_empty():
		return
	var packed := PackedByteArray([_last_receivers.size()])
	packed.append_array(_last_receivers)
	packed.append(_last_mode)
	var length := packed.size()
	packed.resize(length + 4)
	packed.encode_u32(length, _last_data.size())
	packed.append_array(_last_data)
	_out.append(packed)
	_last_receivers.clear()


func _flush() -> void:
	_store()
	if _out.is_empty():
		return
	_last_send = Time.get_ticks_msec()
	var message := PackedByteArray()
	for packed in _out:
		if message and message.size() + packed.size() > MAX_MESSAGE:
			_socket.send(message)
			message = PackedByteArray()
		message.append_array(packed)
	_socket.send(message)
	_out.clear()


# ---------------------------------------------------------------- what the multiplayer API asks

func _get_packet_script() -> PackedByteArray:
	return _incoming.pop_front().data if _incoming else PackedByteArray()


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_max_packet_size() -> int:
	return MAX_MESSAGE


func _get_packet_peer() -> int:
	return _incoming[0].from if _incoming else 0


func _get_packet_mode() -> TransferMode:
	return (_incoming[0].mode if _incoming else 0) as TransferMode


func _get_packet_channel() -> int:
	return _incoming[0].channel if _incoming else 0


func _get_connection_status() -> ConnectionStatus:
	return _status


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _id == 1


## False: the relay already brings packets from everybody to everybody.
func _is_server_relay_supported() -> bool:
	return false


func _set_target_peer(id: int) -> void:
	_target = id


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode as TransferMode


func _set_refuse_new_connections(on: bool) -> void:
	_refusing = on


func _is_refusing_new_connections() -> bool:
	return _refusing


func _disconnect_peer(id: int, _force: bool) -> void:
	if _id == 1 and _status == CONNECTION_CONNECTED:
		_flush()
		_socket.send_text(JSON.stringify({t = "kick", id = id}))


func _close() -> void:
	if _status == CONNECTION_CONNECTED:
		_flush()
	_status = CONNECTION_DISCONNECTED
	_socket.close()
