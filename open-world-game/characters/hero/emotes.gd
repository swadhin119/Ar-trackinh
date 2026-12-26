class_name Emotes
extends RefCounted
## Dances and gestures: real people's movements, made into characters/hero/emotes.bin by
##   tools/build_hero.py --emotes .  A clip is turned into an animation when somebody first needs it.

const PATH := "res://characters/hero/emotes.bin"
const LIBRARY := &"emotes"
## Id, name, price (0: everybody knows it). Their place in this list is sent to friends: only add at the end.
const ALL: Array[Dictionary] = [
	{id = "wave", title = "Wave", price = 0}, {id = "bow", title = "Bow", price = 0}, {id = "shrug", title = "Shrug", price = 0}, {id = "laugh", title = "Laugh", price = 0},
	{id = "sit", title = "Sit down", price = 0}, {id = "chicken", title = "Chicken dance", price = 300}, {id = "twist", title = "Twist", price = 500}, {id = "exercise", title = "Exercise", price = 600},
	{id = "drums", title = "Air drums", price = 700}, {id = "macarena", title = "Macarena", price = 1000}, {id = "hiphop", title = "Hip hop", price = 1500}, {id = "charleston", title = "Charleston", price = 1800},
	{id = "robot", title = "Robot", price = 2200}, {id = "moonwalk", title = "Moonwalk", price = 3000}, {id = "salsa", title = "Salsa", price = 3500}, {id = "russian", title = "Russian squat dance", price = 4500},
	{id = "backflip", title = "Backflip", price = 5000}, {id = "bollywood", title = "Bollywood", price = 6000}, {id = "bharatanatyam", title = "Bharatanatyam", price = 8000}, {id = "breakdance", title = "Breakdance", price = 10000},
	{id = "phone", title = "Phone call", price = -1},  # not for sale: he does it by himself
	{id = "swim", title = "Swim", price = -1},  # in deep water
	{id = "kick", title = "Kick", price = -1}, {id = "punch", title = "Punch", price = -1}, {id = "open", title = "Open a door", price = -1},  # at a car, see Boarding
]

static var _library: AnimationLibrary
static var _data: PackedByteArray
static var _about: Dictionary
static var _start := 0


static func find(id: String) -> int:
	for i in ALL.size():
		if ALL[i].id == id:
			return i
	return -1


static func owns(id: String) -> bool:
	return ALL[find(id)].price == 0 or Goods.owns("emote:" + id)


static func mine() -> Array[Dictionary]:
	return ALL.filter(func(emote: Dictionary) -> bool: return emote.price >= 0 and owns(emote.id))


static func _read() -> void:
	if _library:
		return
	_library = AnimationLibrary.new()
	_data = FileAccess.get_file_as_bytes(PATH)
	var size := _data.decode_u32(0)
	_about = JSON.parse_string(_data.slice(4, 4 + size).get_string_from_utf8())
	_start = 4 + size


## Gives a character the clips; all share them.
static func teach(player: AnimationPlayer) -> void:
	_read()
	if not player.has_animation_library(LIBRARY):
		player.add_animation_library(LIBRARY, _library)


static func seconds(id: String) -> float:
	_read()
	return _about.clips[id].frames / _about.rate


static func goes_round(id: String) -> bool:
	_read()
	return _about.clips[id].loop


## The name of the animation. `player`: one of those that share it, to see how its tracks are named.
static func clip(id: String, player: AnimationPlayer) -> StringName:
	if not _library.has_animation(id):
		_library.add_animation(id, _make(id, player))
	return StringName(String(LIBRARY) + "/" + id)


static func _make(id: String, player: AnimationPlayer) -> Animation:
	var usual := player.get_animation(&"walk")
	var about: Dictionary = _about.clips[id]
	var bones: Array = _about.bones
	var frames := int(about.frames)
	var made := Animation.new()
	made.length = frames / float(_about.rate)
	made.loop_mode = Animation.LOOP_LINEAR if about.loop else Animation.LOOP_NONE
	var at := _start + int(about.at)
	var skeleton := ""
	for track in usual.get_track_count():
		var path := usual.track_get_path(track)
		skeleton = String(path).get_slice(":", 0)
		# Fingers stay as they are when he walks.
		if usual.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(path.get_concatenated_subnames()) not in bones:
			var still := made.add_track(Animation.TYPE_ROTATION_3D)
			made.track_set_path(still, path)
			made.rotation_track_insert_key(still, 0.0, usual.rotation_track_interpolate(track, 0.0))
	for i in bones.size():
		var track := made.add_track(Animation.TYPE_ROTATION_3D)
		made.track_set_path(track, NodePath(skeleton + ":" + bones[i]))
		for k in frames:
			var from := at + (k * bones.size() + i) * 8
			made.rotation_track_insert_key(track, k / float(_about.rate), Quaternion(_data.decode_s16(from), _data.decode_s16(from + 2), _data.decode_s16(from + 4), _data.decode_s16(from + 6)).normalized())
	var place := made.add_track(Animation.TYPE_POSITION_3D)
	made.track_set_path(place, NodePath(skeleton + ":" + bones[0]))
	at += frames * bones.size() * 8
	for k in frames:
		made.position_track_insert_key(place, k / float(_about.rate), Vector3(_data.decode_float(at + k * 12), _data.decode_float(at + k * 12 + 4), _data.decode_float(at + k * 12 + 8)))
	return made
