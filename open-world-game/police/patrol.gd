class_name Patrol
extends RefCounted
## One vehicle of the police or the army with its crew. It takes the road as long as that leads to the
## player, otherwise straight over land around what stands in the way; stops near him and lets the crew out.

const LOOKS := 5  # physics frames between two looks at the way
const POLICE_CARS: Array[String] = ["res://cars/dodge_charger_ev.glb", "res://cars/toyota_supra_a91.glb"]
const STUCK := 1.4  # seconds
const REACH := 60.0  # metres they shoot from the car

static var _model: CarModel
static var _thread: Thread

var kind: StringName
var car: Car
var officers: Array[Officer] = []
var crew := 2
## Nobody is left to drive it.
var is_done := false
## Seconds without getting closer to him.
var lost_for := 0.0

var _wanted: Wanted
var _beat := randi() % LOOKS
var _pedal := 0.0
var _turn := 0.0
var _brake := false
var _stuck := 0.0
var _back := 0.0
var _side := 1.0
var _way := Vector3.ZERO  # next point to drive to
var _s := -1.0  # on the road
var _nearest := INF
var _cool := 2.0
var _siren: AudioStreamPlayer3D
var _lamps: Array[MeshInstance3D] = []
var _flash := randf()


## Loads what it needs in the background. True once all is there.
static func is_ready(what: StringName, crowd: Crowd) -> bool:
	if crowd._scene("police" if what == &"police" else "soldier") == null:
		return false
	if what != &"police":
		return true
	if _model == null and _thread == null:
		_thread = Thread.new()
		_thread.start(func() -> CarModel:
			for path in POLICE_CARS:
				if ResourceLoader.exists(path.get_basename() + ".res"):
					return CarModel.ready_made(path)
			return null, Thread.PRIORITY_LOW)
	if _thread and not _thread.is_alive():
		_model = _thread.wait_to_finish()
		_thread = null
	return _model != null


func _init(wanted: Wanted, what: StringName, there: Transform3D) -> void:
	_wanted = wanted
	kind = what
	if kind == &"police":
		car = Car.create(_model)
		car.paint(Color(0.92, 0.93, 0.95))
		car.drive.top_speed = 43.0
		car.extra_power = 1.35
		car.extra_grip = 1.2
		car.health = 420.0
		car.most_health = 420.0
		_dress()
	else:
		car = Army.make("tank" if kind == &"tank" else "jeep")
		crew = 0 if kind == &"tank" else 3
		car.extra_power = 1.3
	car.set_meta(&"police", true)
	car.ai = true
	wanted.add_child(car)
	car.night = (wanted.get_tree().get_first_node_in_group(&"day_night") as DayNight).night_amount()
	for blob: Node3D in car.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0
	car.place(there.origin, there.basis.get_euler().y)
	car.linear_velocity = there.basis.z * 14.0
	car._last_velocity = car.linear_velocity
	car.set_manned(true)
	_siren = Sounds.add(car, "siren", Vector3.UP * 1.5, 260.0, -7.0)
	_siren.unit_size = 9.0
	if kind == &"police":
		_siren.play(randf() * 3.0)


## Lights on the roof and the writing on the doors.
func _dress() -> void:
	var size := car.model.size
	var top := 0.0
	for point in car.model.hull:
		if absf(point.z) < size.z * 0.16:
			top = maxf(top, point.y)
	for side: float in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		lamp.mesh = BoxMesh.new()
		lamp.mesh.size = Vector3(0.52, 0.13, 0.26)
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.5, 0.02, 0.02) if side < 0.0 else Color(0.02, 0.05, 0.55)
		glass.emission_enabled = true
		glass.emission = Color(1.0, 0.05, 0.03) if side < 0.0 else Color(0.08, 0.2, 1.0)
		glass.emission_energy_multiplier = 0.0
		lamp.material_override = glass
		lamp.position = Vector3(side * 0.29, top + 0.02, -size.z * 0.03)
		lamp.visibility_range_end = Car.VISIBLE_DISTANCE
		car.add_child(lamp)
		_lamps.append(lamp)
		var text := Label3D.new()
		text.text = "POLICE"
		text.font_size = 64
		text.outline_size = 0
		text.pixel_size = 0.0042
		text.modulate = Color(0.04, 0.09, 0.32)
		text.position = Vector3(side * (size.x * 0.5 + 0.012), size.y * 0.52, 0.05)
		text.rotation.y = side * PI / 2.0
		text.visibility_range_end = 45.0
		text.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		car.add_child(text)


func where() -> Vector3:
	return car.global_position


func is_alive() -> bool:
	return not car.is_wrecked


func has_player() -> bool:
	return car.driver != null


func remove() -> void:
	for officer in officers:
		if is_instance_valid(officer):
			officer.queue_free()
	officers.clear()
	car.queue_free()


func _blink(delta: float) -> void:
	if _lamps.is_empty():
		return
	_flash = fposmod(_flash + delta * 2.2, 1.0)
	var on := car.ai or not is_done
	for i in 2:
		var lit := on and fposmod(_flash + i * 0.5, 1.0) < 0.5 and fposmod(_flash * 4.0, 1.0) < 0.65
		(_lamps[i].material_override as StandardMaterial3D).emission_energy_multiplier = 5.0 if lit else 0.15


# ---------------------------------------------------------------- driving

func drive(delta: float) -> void:
	_blink(delta)
	if car.driver:  # the player took it
		car.ai = false
		is_done = true
		return
	if car.is_wrecked or car.is_drowned:
		if not is_done:
			_give_up()
		return
	if is_done:
		return
	officers = officers.filter(func(officer: Variant) -> bool: return is_instance_valid(officer))
	var alive := officers.filter(func(officer: Officer) -> bool: return not officer.is_down())
	if crew <= 0 and kind != &"tank":
		car.ai = false
		if alive.is_empty():
			_give_up()
		return
	car.ai = true
	var goal := _wanted.goal()
	var away := where().distance_to(goal)
	if away < _nearest - 4.0:
		_nearest = away
		lost_for = 0.0
	else:
		lost_for += delta if away > 40.0 else 0.0
		_nearest = minf(_nearest + delta * 3.0, away + 8.0)
	var still := _wanted.garage.ride() == null or _wanted.motion().length() < 3.0
	var near := 11.0 if kind == &"police" else 20.0
	if kind == &"tank":
		near = 38.0
	if _wanted.stars == 0:
		car.steer_by(0.0, 0.0, true)
		if _siren.playing:
			_siren.stop()
		return
	if still and away < near and (_wanted.is_seen() or away < 7.0):
		car.steer_by(0.0, 0.0, true)
		if absf(car.speed) < 1.2 and kind != &"tank":
			_let_out()
	else:
		_beat += 1
		if _beat >= LOOKS:
			_beat = 0
			_find_way(goal, away)
		_follow(delta, away)
	_shoot(delta, away)


func _give_up() -> void:
	is_done = true
	car.ai = false
	car._engine.stop()
	if car.is_wrecked:
		_siren.stop()
	if car.is_wrecked and crew > 0 and _wanted.stars > 0:
		_wanted.crime(&"wreck")


## The next point to drive to.
func _find_way(goal: Vector3, away: float) -> void:
	_way = goal
	if away > 40.0:
		var here := Road.locate(where(), _s)
		_s = here.x
		var there := _goal_on_road(goal)
		if absf(here.y) < 16.0 and absf(there.y) < 30.0:
			var along := Road.way(here.x, there.x)
			if is_finite(along) and absf(along) > 14.0 and absf(along) < away * 3.0 + 60.0:
				var on := Road.around(here.x + signf(along) * (9.0 + maxf(car.speed, 0.0) * 0.55) / Road.step(here.x))
				_way = Road.at(on, -Road.LANE * 0.55 * signf(along))
		elif absf(there.y) < 16.0 and absf(here.y) > 16.0 and absf(here.y) < 60.0 and away > 90.0:
			_way = Road.point(int(here.x))
	else:
		_way += _wanted.motion() * clampf(away / 40.0, 0.0, 1.0) * 0.8
	# What stands in the way?
	var local := car.global_transform.affine_inverse() * _way
	var angle := atan2(local.x, local.z)
	var reach := clampf(7.0 + absf(car.speed) * 0.75, 7.0, 26.0)
	var room := [_room(0.0, reach), _room(0.42, reach * 0.75), _room(-0.42, reach * 0.75)]
	var blocked: bool = room[0] < reach - 0.1 and room[0] < away - 3.0
	if blocked:
		if absf(room[1] - room[2]) > 1.0:
			_side = 1.0 if room[1] > room[2] else -1.0
		angle = _side * lerpf(1.0, 0.45, room[0] / reach)
	elif room[1] < 3.0:
		angle = minf(angle, -0.15)
	elif room[2] < 3.0:
		angle = maxf(angle, 0.15)
	_turn = clampf(angle * 1.7, -1.0, 1.0)
	var fast := lerpf(36.0, 7.0, smoothstep(0.08, 1.0, absf(angle)))
	if _way != goal:  # a bend ahead
		var on := Road.around(_s)
		var ahead := signf(Road.way(on, _goal_on_road(goal).x))
		var bend := Road.heading(on + 4.0 * ahead).angle_to(Road.heading(on + 14.0 * ahead)) / (10.0 * Road.step(on))
		fast = minf(fast, sqrt(7.5 / maxf(bend, 0.004)))
	if blocked:
		fast = minf(fast, 5.0 + room[0] * 0.7)
	if away < 30.0:
		fast = minf(fast, _wanted.motion().length() + 3.0 + away * 0.45)
	_pedal = clampf((fast - car.speed) * 0.35, -1.0, 1.0)
	_brake = false


static var _goal_was := Vector3.INF
static var _goal_place := Vector2.ZERO

## The same for all units, so it is calculated once.
func _goal_on_road(goal: Vector3) -> Vector2:
	if goal.distance_squared_to(_goal_was) > 4.0:
		_goal_place = Road.locate(goal, _goal_place.x if goal.distance_to(_goal_was) < 15.0 else -1.0)
		_goal_was = goal
	return _goal_place


func _room(turn: float, reach: float) -> float:
	var ahead := car.global_basis.z.rotated(car.global_basis.y, turn)
	var from := car.global_transform * Vector3(0.0, 0.85, car.model.size.z * 0.42)
	var out: Array[RID] = [car.get_rid()]
	if _wanted.garage.ride():
		out.append((_wanted.garage.ride() as CollisionObject3D).get_rid())
	var hit := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * reach, 3, out))
	if hit and hit.normal.y < 0.72:
		return from.distance_to(hit.position)
	return reach


func _follow(delta: float, away: float) -> void:
	if _back > 0.0:
		_back -= delta
		car.steer_by(-1.0, -_turn if absf(_turn) > 0.2 else _side, false)
		return
	_stuck = _stuck + delta if absf(car.speed) < 0.9 and _pedal > 0.2 else 0.0
	if _stuck > STUCK:
		_stuck = 0.0
		_back = randf_range(0.9, 1.7)
		if away > 25.0:
			lost_for += 2.0
	car.steer_by(_pedal, _turn, _brake)


# ---------------------------------------------------------------- the crew

func _let_out() -> void:
	if officers.size() >= 3 or crew <= 0:
		return
	var crowd := _wanted.crowd
	for side: float in [1.0, -1.0, 1.0].slice(0, crew):
		var officer := Officer.new()
		officer._build("police" if kind == &"police" else "soldier")
		officer.crowd = crowd
		officer.unit = self
		officer.is_bandit = false
		officer.health = 80.0 if kind == &"police" else 110.0
		crowd.add_child(officer)
		officer.arm(("pistol" if _wanted.stars < 3 else ("smg" if side > 0.0 else "rifle")) if kind == &"police" else "rifle")
		var spot := car.global_transform * Vector3(side * (car.model.size.x * 0.5 + 0.8), 0.0, 0.3 - officers.size() * 0.5)
		officer.place(spot, car.global_rotation.y)
		officers.append(officer)
	crew = 0


## An officer is back in the car.
func got_in(officer: Officer) -> void:
	officers.erase(officer)
	officer.queue_free()
	crew += 1


## Should those on foot come back, because he drives away?
func wants_back() -> bool:
	return not car.is_wrecked and not car.driver and not car.is_drowned and (_wanted.stars == 0 or _wanted.goal().distance_to(where()) > 38.0 or _wanted.garage.ride() != null and _wanted.motion().length() > 7.0)


func _shoot(delta: float, away: float) -> void:
	_cool -= delta
	if _cool > 0.0 or _wanted.stars < 3 or not _wanted.is_seen():
		return
	if kind == &"tank":
		_cool = 0.1
		(car as Tank).attack(_wanted.target() + _wanted.motion() * clampf(away / Tank.SHELL, 0.0, 0.8), away)
		return
	if away > REACH or crew <= 0 or not _wanted.spots(where(), REACH, car):
		_cool = 0.6
		return
	_cool = randf_range(0.7, 1.6)
	_wanted.fire_at(car.global_transform * Vector3(0.9, 1.15, 0.6), away, 0.34, 9.0, car)
