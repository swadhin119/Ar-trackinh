class_name Boarding
extends Node
## How the player gets into a car: he walks to the nearer front door and opens it. A stranger's parked car is locked: he
## kicks the door, smashes the window and tears the door open. From one that stands in the traffic he pulls the door open.
## Part of the Garage, which is told when he is in.

enum How {OPEN, PULL, BREAK}

const REACHED := 0.3  # metres
const PATIENCE := 1.6  # seconds that walking there may take
const FAR := 4.5  # a car that rolls away so far has escaped

## For tests and whoever is in a hurry: he sits inside at once.
var is_instant := false
var car: Car

var _garage: Garage
var _hero: Hero
var _how := How.OPEN
var _side := 0
var _time := 0.0
var _walks := true
var _steps: Array[Array] = []  # [seconds after he stands there, what to do]
var _was_shown := 0


func _init(garage: Garage) -> void:
	_garage = garage
	name = "Boarding"


func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	set_physics_process(false)


func is_busy() -> bool:
	return car != null


func how(which: Car) -> How:
	if which.unlocked or _garage.cars.values().has(which):
		return How.OPEN
	return How.PULL if which.autopilot or which.ai else How.BREAK


## False if this car has no doors, or its parts are not ready: then he gets in at once.
func begin(which: Car, hero: Hero) -> bool:
	if is_instant or hero.swimming or hero.gliding or which.sturdy >= 1.0 or absf(which.global_basis.y.y) < 0.7:
		return false
	which.harm().prepare()
	if which.harm().is_ready() and not which.harm().parts.has_doors():
		return false
	car = which
	_hero = hero
	_how = how(which)
	_side = CarDamage.Side.LEFT if car.to_local(hero.global_position).x > 0.0 else CarDamage.Side.RIGHT
	_time = 0.0
	_walks = true
	hero.perform("")
	hero.held = true
	if car.autopilot:
		car.release(car.speed)
	set_physics_process(true)
	return true


func stop() -> void:
	set_physics_process(false)
	_steps.clear()
	if _hero:
		_hero.held = false
		_hero.sent = Vector3.INF
		_hero.perform("")
	if is_instance_valid(car) and car.damage and car.driver == null:
		car.damage.shut(_side)
	car = null


## Where he stands to open or kick the door.
func _spot() -> Vector3:
	var out := 1.0 if _side == CarDamage.Side.LEFT else -1.0
	var z := 0.0
	if car.harm().is_ready() and car.harm().parts.has_doors():
		var door := car.harm().parts.door
		z = lerpf(door[0].x, door[-1].x, 0.55 if _how == How.BREAK else 0.85)
	return car.to_global(Vector3(out * (car.model.size.x / 2.0 + (0.72 if _how == How.BREAK else 0.55)), 0.0, z))


func _face_door(delta: float) -> void:
	var way := car.global_basis.x * (-1.0 if _side == CarDamage.Side.LEFT else 1.0)
	_hero.model.rotation.y = lerp_angle(_hero.model.rotation.y, atan2(way.x, way.z), 1.0 - exp(-14.0 * delta))


func _physics_process(delta: float) -> void:
	if not is_instance_valid(car) or car.is_wrecked or car.driver or _garage.ride() or _hero.fallen or car.global_position.distance_to(_hero.global_position) > FAR + car.model.size.z / 2.0:
		stop()
		return
	_time += delta
	if _walks:
		var spot := _spot()
		_hero.sent = spot
		var away := Vector2(spot.x - _hero.global_position.x, spot.z - _hero.global_position.z).length()
		if (away > REACHED or not car.harm().is_ready()) and _time < PATIENCE:
			if away < REACHED:
				_hero.sent = Vector3.INF
				_face_door(delta)
			return
		if away > 1.8 or not car.harm().is_ready() or not car.harm().has_door(_side):
			_get_in()  # something is in the way, or there is no door any more
			return
		_walks = false
		_hero.sent = Vector3.INF
		_hero.velocity = Vector3.ZERO
		_time = 0.0
		_plan()
	_face_door(delta)
	while _steps and _time >= float(_steps[0][0]):
		var step: Callable = _steps.pop_front()[1]
		step.call()
		if car == null:
			return


func _plan() -> void:
	var damage := car.harm()
	match _how:
		How.BREAK:
			var has_glass := damage.windows[_side] and not damage.parts.pieces[CarDamage.DOORS[_side][1]].is_empty()
			var second := "punch" if has_glass else "kick"
			_steps = [
				[0.12, func() -> void: _hero.perform("kick")],
				[0.76, func() -> void: _hit(damage.kick.bind(_side))],
				[1.3, func() -> void: _hero.perform(second)],
				[1.86, func() -> void:
					_hit(damage.break_window.bind(_side) if has_glass else damage.kick.bind(_side))
					car.sound("alarm", Vector3.UP, -8.0)],
				[2.35, func() -> void: _hero.perform("open")],
				[2.75, func() -> void: damage.open(_side, true)],
				[3.15, _get_in],
			]
		How.PULL:
			_steps = [[0.0, func() -> void: _hero.perform("open")], [0.42, func() -> void: damage.open(_side, true)], [0.85, _get_in]]
		_:
			_steps = [[0.0, func() -> void: _hero.perform("open")], [0.42, func() -> void: damage.open(_side)], [0.95, _get_in]]


func _hit(what: Callable) -> void:
	what.call()
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	if combat:  # people look round and run
		combat.noise.emit(car.global_position, 16.0, _hero)


func _get_in() -> void:
	var into := car
	var side := _side
	set_physics_process(false)
	_steps.clear()
	_hero.held = false
	_hero.sent = Vector3.INF
	car = null
	_garage.enter(into)
	if into.damage:
		into.damage.open(side, true, 0.35) if into.damage.hold[side] == CarDamage.Hold.OPEN else into.damage.shut(side)
