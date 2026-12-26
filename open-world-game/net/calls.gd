class_name Calls
extends Node
## Phone calls between friends, with their voices: 8000 samples a second, four bits each (IMA ADPCM), about four
## kilobytes a second, and nothing at all while nobody speaks. Every packet can be understood without the one before.

signal changed

enum State {NONE, CALLING, RINGING, TALKING}

const RATE := 8000
const PACKET := 400  # samples
const PATIENCE := 25.0
const QUIET := 0.012  # softer than this is not sent
const LINGER := 8  # packets that are still sent after the last loud one
const AHEAD := 0.14  # seconds kept back, because packets come unevenly
const STEPS: Array[int] = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const TURNS: Array[int] = [-1, -1, -1, -1, 2, 4, 6, 8]

@export var party: Party
@export var hero: Hero
@export var garage: Garage

var state := State.NONE
var other := 0
var seconds := 0.0
var muted := false
## Whether the phone lets us listen; without that he can only hear.
var has_mic := false
var got_packets := 0

var _ring := AudioStreamPlayer.new()
var _voice_out := AudioStreamPlayer.new()
var _playback: AudioStreamGeneratorPlayback
var _samples := PackedFloat32Array()
var _rest := 0.0  # part of a sample left over when making fewer of them
var _step := 0
var _loud := 0
var _heard := 0.0  # how loud the other one is just now
var _retry := 0.0
var _still := 0.0


func _ready() -> void:
	add_to_group(&"calls")
	process_mode = PROCESS_MODE_ALWAYS
	_ring.volume_db = -6.0
	add_child(_ring)
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = RATE
	stream.buffer_length = 0.6
	_voice_out.stream = stream
	_voice_out.volume_db = 8.0
	add_child(_voice_out)
	party.changed.connect(_check_friends)


func name_of_other() -> String:
	return party.friends[other].title if party.friends.has(other) else ""


# ---------------------------------------------------------------- ringing

func call_friend(id: int) -> bool:
	if state != State.NONE or not party.friends.has(id):
		return false
	_begin(State.CALLING, id)
	_rings.rpc_id(id)
	return true


func answer() -> void:
	if state == State.RINGING:
		_answers.rpc_id(other)
		_begin(State.TALKING, other)


## Ends, refuses or gives up a call.
func hang_up() -> void:
	if state != State.NONE:
		if party.friends.has(other):
			_hangs_up.rpc_id(other)
		_end()


func _begin(now: State, id: int) -> void:
	state = now
	other = id
	seconds = 0.0
	_ring.stop()
	if now == State.TALKING:
		got_packets = 0
		muted = false
		_samples.clear()
		_voice_out.play()
		_playback = _voice_out.get_stream_playback()
		_open_mic()
	else:
		_ring.stream = Sounds.stream("ring" if now == State.RINGING else "dial")
		_ring.play()
	changed.emit()


func _end(text := "") -> void:
	if state == State.TALKING:
		AudioServer.set_input_device_active(false)
		_voice_out.stop()
		_playback = null
		if hero.emote == "phone":
			hero.perform("")
	has_mic = false
	state = State.NONE
	_ring.stop()
	other = 0
	if text:
		party.message.emit(text)
	changed.emit()


func _check_friends() -> void:
	if state != State.NONE and not party.friends.has(other):
		_end("The call has ended.")


@rpc("any_peer", "reliable")
func _rings() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not party.friends.has(id):
		return
	if state == State.CALLING and other == id:  # both had the same idea
		_answers.rpc_id(id)
		_begin(State.TALKING, id)
	elif state != State.NONE:
		_is_busy.rpc_id(id)
	else:
		_begin(State.RINGING, id)
		if OS.has_feature("mobile"):
			Input.vibrate_handheld(500)


@rpc("any_peer", "reliable")
func _answers() -> void:
	if state == State.CALLING and multiplayer.get_remote_sender_id() == other:
		_begin(State.TALKING, other)


@rpc("any_peer", "reliable")
func _is_busy() -> void:
	if state == State.CALLING and multiplayer.get_remote_sender_id() == other:
		_end("%s is on the phone already." % name_of_other())


@rpc("any_peer", "reliable")
func _hangs_up() -> void:
	if state != State.NONE and multiplayer.get_remote_sender_id() == other:
		_end("%s has hung up." % name_of_other() if state != State.RINGING else "You missed a call from %s." % name_of_other())


func _process(delta: float) -> void:
	if state == State.NONE:
		return
	seconds += delta
	if state != State.TALKING:
		if seconds > PATIENCE:
			var text := "%s does not answer." % name_of_other() if state == State.CALLING else ""
			hang_up()
			if text:
				party.message.emit(text)
		elif state == State.RINGING and not _ring.playing or state == State.CALLING and not _ring.playing:
			_ring.play()
		return
	_heard = maxf(_heard - delta * 3.0, 0.0)
	_listen(delta)
	# Standing still, he holds the phone to his ear.
	_still = _still + delta if hero.emote.is_empty() and hero.velocity.length() < 0.2 and not garage.ride() and not Session.reading else 0.0
	if _still > 0.4:
		_still = 0.0
		hero.perform("phone")


# ---------------------------------------------------------------- voices

func _open_mic() -> void:
	_retry = 1.0
	if OS.get_name() == "Android" and not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
		OS.request_permission("RECORD_AUDIO")
		return
	has_mic = AudioServer.set_input_device_active(true) == OK
	if has_mic:  # what waits there is old
		AudioServer.get_input_frames(AudioServer.get_input_frames_available())


func _listen(delta: float) -> void:
	if not has_mic:
		_retry -= delta
		if _retry < 0.0 and seconds < 60.0:
			_open_mic()
		return
	var count := AudioServer.get_input_frames_available()
	if count > 0:
		take(AudioServer.get_input_frames(mini(count, 8192)), AudioServer.get_input_mix_rate())


## Makes fewer samples out of those of the microphone and sends them whenever there are enough.
func take(frames: PackedVector2Array, rate: float) -> void:
	var every := rate / RATE
	var at := _rest
	while at < frames.size():
		var i := int(at)
		var j := mini(i + int(every / 2.0), frames.size() - 1)
		_samples.append((frames[i].x + frames[j].x) * 0.5)
		at += every
	_rest = at - frames.size()
	while _samples.size() >= PACKET:
		var part := _samples.slice(0, PACKET)
		_samples = _samples.slice(PACKET)
		var loudest := 0.0
		for i in range(0, PACKET, 3):
			loudest = maxf(loudest, absf(part[i]))
		# While the other one speaks, the loudspeaker is in the microphone too.
		if loudest > QUIET + _heard * 0.25:
			_loud = LINGER
		_loud -= 1
		if _loud >= 0 and not muted:
			_speaks.rpc_id(other, encode(part))


@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func _speaks(data: PackedByteArray) -> void:
	if state != State.TALKING or multiplayer.get_remote_sender_id() != other or _playback == null or data.size() < 4 or data.size() > 1200:
		return
	var voice := decode(data)
	got_packets += 1
	var room := _playback.get_frames_available()
	var waiting := int(_voice_out.stream.buffer_length * RATE) - room
	if waiting < RATE * 0.01:  # he has just begun: keep a little back
		var pause := PackedVector2Array()
		pause.resize(mini(int(AHEAD * RATE), room))
		_playback.push_buffer(pause)
	var frames := PackedVector2Array()
	frames.resize(mini(voice.size(), _playback.get_frames_available()))
	for i in frames.size():
		frames[i] = Vector2(voice[i], voice[i])
		if i % 8 == 0:
			_heard = maxf(_heard, absf(voice[i]))
	_playback.push_buffer(frames)


## First sample (16 bits), step (8 bits), then four bits for each further one.
func encode(voice: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(3 + voice.size() / 2)
	var value := clampi(int(voice[0] * 32767.0), -32768, 32767)
	var index := _step
	out.encode_s16(0, value)
	out[2] = index
	for i in range(1, voice.size()):
		var step := STEPS[index]
		var away := clampi(int(voice[i] * 32767.0), -32768, 32767) - value
		var code := 0
		if away < 0:
			code = 8
			away = -away
		code |= mini(away * 4 / step, 7)
		var change := (2 * (code & 7) + 1) * step / 8
		value = clampi(value - change if code & 8 else value + change, -32768, 32767)
		index = clampi(index + TURNS[code & 7], 0, 88)
		var place := 3 + (i - 1) / 2
		out[place] |= code << 4 if i % 2 == 0 else code
	_step = index
	return out


static func decode(data: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(1 + (data.size() - 3) * 2)
	var value := data.decode_s16(0)
	var index := mini(data[2], 88)
	out[0] = value / 32768.0
	for i in range(1, out.size()):
		var code := data[3 + (i - 1) / 2] >> (4 if i % 2 == 0 else 0) & 15
		var change := (2 * (code & 7) + 1) * STEPS[index] / 8
		value = clampi(value - change if code & 8 else value + change, -32768, 32767)
		index = clampi(index + TURNS[code & 7], 0, 88)
		out[i] = value / 32768.0
	return out
