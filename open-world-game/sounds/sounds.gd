class_name Sounds
extends RefCounted
## The game's sounds by name (made by tools/build_sounds.py), and how loud everything is.

const SAVE_PATH := "user://sound.cfg"
const SILENT := -60.0

static var volume := -1.0


static func stream(name: String) -> AudioStream:
	return load("res://sounds/%s.wav" % name)


## 0 to 1; saved.
static func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_apply()
	var file := ConfigFile.new()
	file.set_value("sound", "volume", volume)
	file.save(SAVE_PATH)


static func get_volume() -> float:
	if volume < 0.0:
		var file := ConfigFile.new()
		file.load(SAVE_PATH)
		volume = clampf(file.get_value("sound", "volume", 1.0), 0.0, 1.0)
		_apply()
	return volume


static func _apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
	AudioServer.set_bus_mute(0, volume <= 0.0)


## A sound that comes from a place on `parent`.
static func add(parent: Node3D, name: String, at: Vector3, reach: float, db := 0.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream(name)
	player.position = at
	player.unit_size = 6.0
	player.max_distance = reach
	player.volume_db = db
	parent.add_child(player)
	return player


## Lets a sound that repeats swell and fade; it rests while it cannot be heard.
static func fade(player: Node, strength: float, loudest: float, delta: float) -> void:
	var wanted := loudest + linear_to_db(maxf(strength, 0.0001))
	player.volume_db = lerpf(player.volume_db, maxf(wanted, SILENT), 1.0 - exp(-9.0 * delta))
	if strength > 0.01 and not player.playing:
		player.volume_db = SILENT * 0.6
		player.play(randf() * player.stream.get_length())
	elif player.playing and strength <= 0.01 and player.volume_db < -45.0:
		player.stop()
