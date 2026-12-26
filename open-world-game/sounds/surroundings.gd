class_name Surroundings
extends Node
## What one hears of the world: birds or crickets, the city, the water, the hero's steps, and a
## click for every button.

const LOUD := {&"day": -9.0, &"night": -13.0, &"city": -8.0, &"water": -7.0}

@export var hero: Hero
@export var garage: Garage

var _around := {}  # name -> player
var _steps := {}  # &"step" / &"grass" -> streams
var _step := AudioStreamPlayer3D.new()
var _click := AudioStreamPlayer.new()
var _day: DayNight
var _walked := 0.0
var _was_on_floor := true
var _wait := 0.0
var _strength := {}


func _ready() -> void:
	Sounds.get_volume()
	_day = get_tree().get_first_node_in_group(&"day_night")
	for name: StringName in LOUD:
		var player := AudioStreamPlayer.new()
		player.stream = Sounds.stream(name)
		player.volume_db = Sounds.SILENT
		add_child(player)
		_around[name] = player
		_strength[name] = 0.0
	for ground: StringName in [&"step", &"grass"]:
		_steps[ground] = [1, 2, 3].map(func(i: int) -> AudioStream: return Sounds.stream("%s_%d" % [ground, i]))
	_step.unit_size = 4.0
	_step.max_distance = 30.0
	_step.max_polyphony = 3
	hero.add_child.call_deferred(_step)
	_click.stream = Sounds.stream("click")
	_click.process_mode = PROCESS_MODE_ALWAYS
	_click.volume_db = -6.0
	add_child(_click)
	get_tree().node_added.connect(_listen_to)
	for button in get_tree().root.find_children("*", "BaseButton", true, false):
		_listen_to(button)


func _listen_to(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_click.play):
		node.pressed.connect(_click.play)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.25
		_look_around()
	for name: StringName in _around:
		Sounds.fade(_around[name], _strength[name], LOUD[name], delta * 0.15)


func _look_around() -> void:
	var here := garage.ride().global_position if garage.ride() else hero.global_position
	var city := smoothstep(90.0, 0.0, City.distance(here))
	var night := _day.night_amount()
	var inside := 0.4 if garage.ride() else 1.0  # windows are closed
	_strength[&"city"] = city * inside
	_strength[&"day"] = (1.0 - night) * (1.0 - city * 0.9) * inside
	_strength[&"night"] = maxf(night * (1.0 - city), 0.45 * Jungle.depth(here.x, here.z)) * inside  # insects are always there
	var shore := minf(maxf(Road.flat(here).distance_to(Vector2(Lake.place[0], Lake.place[1])) - 25.0, 0.0), River.distance(here)) if Lake.place else INF
	_strength[&"water"] = smoothstep(50.0, 0.0, shore) * inside


func _physics_process(delta: float) -> void:
	if not hero.model.visible:
		return
	var on_floor := hero.is_on_floor()
	var speed := hero.shown_speed()
	if on_floor:
		_walked += speed * delta
		if not _was_on_floor:
			_walked = 0.0
			_play_step(3.0)
		elif _walked > hero.stride() * 0.5 and speed > 0.4:
			_walked = 0.0
			_play_step(lerpf(-9.0, 1.0, clampf(speed / hero.sprint_speed, 0.0, 1.0)))
	_was_on_floor = on_floor


func _play_step(db: float) -> void:
	var sounds: Array = _steps[&"step" if is_hard(hero.global_position) else &"grass"]
	_step.stream = sounds.pick_random()
	_step.pitch_scale = randf_range(0.92, 1.1)
	_step.volume_db = db
	_step.play()


## Is a place paved, or a floor?
static func is_hard(place: Vector3) -> bool:
	return Road.is_paved(place) or absf(place.x) < 6.2 and absf(place.z + 13.4) < 5.8 or absf(place.x + 2.05) < 1.0 and place.z < 1.6 and place.z > -9.0
