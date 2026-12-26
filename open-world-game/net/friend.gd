class_name Friend
extends Node3D
## Another player as seen on this device: his character, the car he last drove and his name.
## Shows everything a moment late, so that there are always two known places to move between.

const LATE := 0.13  # seconds, in the same Wi-Fi
const LATE_ONLINE := 0.26  # over the internet packets come less evenly
const JUMP := 15.0  # farther than this he did not walk but was put somewhere
const COLORS: Array[Color] = [Color(0.3, 0.75, 1.0), Color(1.0, 0.55, 0.2), Color(0.55, 0.95, 0.35), Color(1.0, 0.45, 0.75), Color(0.75, 0.6, 1.0), Color(1.0, 0.9, 0.35)]


var peer := 0
var title := "Player"
var color := COLORS[0]
var hero: Hero
var car: Car
var driving := false
var flying := false
## Whose car he sits in (0: nobody's) and on which seat.
var host := 0
var seat := 0
var helicopter: Helicopter  # the only one there is
var plane: Airplane  # the one he flies
var late := LATE

var _moments: Array[Moment] = []
var _behind := INF  # his clock against ours
var _label := Label3D.new()


func _ready() -> void:
	add_to_group(&"friends")
	hero = preload("res://characters/hero/hero.tscn").instantiate()
	hero.puppet = true
	hero.visible = false
	add_child(hero)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0011
	_label.font_size = 32
	_label.outline_size = 10
	_label.no_depth_test = true
	_label.visibility_range_end = 220.0
	_label.visible = false
	add_child(_label)


func introduce(new_title: String, new_color: Color) -> void:
	title = new_title
	color = new_color
	_label.text = title
	_label.modulate = color


## What he wears, as his device sent it.
func dress(look: PackedByteArray) -> void:
	HeroLook.apply(hero.model, HeroLook.unpack(look))


## Where he is, on foot or in the car.
func place() -> Vector3:
	if flying and plane:
		return plane.global_position
	if flying and helicopter:
		return helicopter.global_position
	var with := ride_with()
	if with:
		return with.global_position
	return car.global_position if driving and car else hero.global_position


## The car that somebody else drives and he sits in, or null.
func ride_with() -> Car:
	if host == 0:
		return null
	var party: Party = get_parent()
	if host == multiplayer.get_unique_id():
		return party.garage.driven
	var friend: Friend = party.friends.get(host)
	return friend.car if friend and friend.driving else null


func is_here() -> bool:
	return not _moments.is_empty()


func add_moment(moment: Moment) -> void:
	if _moments and moment.time <= _moments[-1].time:
		return
	var behind := Time.get_ticks_msec() / 1000.0 - moment.time
	# The quickest packets tell the difference of the clocks best; drifts slowly in case that changes.
	_behind = minf(behind, _behind + 0.0005)
	if absf(behind - _behind) > 5.0:
		_behind = behind
	_moments.append(moment)
	if _moments.size() > 30:
		_moments.pop_front()


## Swaps his car for another one, or none.
func set_car(new_car: Car) -> void:
	if car:
		car.queue_free()
	car = new_car
	if car:
		car.puppet = true
		add_child(car)
		car.start_autopilot()
		if _moments and _moments[-1].has_car:
			car.global_transform = _moments[-1].car
			car.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if _moments.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0 - _behind - late
	while _moments.size() > 2 and _moments[1].time <= now:
		_moments.pop_front()
	var a := _moments[0]
	var b := _moments[1] if _moments.size() > 1 else a
	# When packets are late he goes on a little in the same direction.
	var t := clampf((now - a.time) / maxf(b.time - a.time, 0.001), 0.0, 1.0 + 0.2 / maxf(b.time - a.time, 0.001)) if a != b else 1.0
	driving = b.driving and b.has_car
	_show_helicopter(a, b, t, delta)
	host = b.host
	seat = b.seat
	hero.visible = not driving and not flying and host == 0
	if a.place.distance_to(b.place) > JUMP:
		t = 1.0
	var before := hero.global_position
	hero.pose(a.place.lerp(b.place, t), lerp_angle(a.yaw, b.yaw, minf(t, 1.0)), lerpf(a.speed, b.speed, minf(t, 1.0)), b.lean, &"die" if b.fallen else Moment.STATES[b.state], delta, Emotes.ALL[b.emote].id if b.emote >= 0 and not b.fallen else "")
	hero.arms.show_as(b.weapon if not b.fallen else -1, b.aiming, clampf(b.pitch, -1.2, 1.2), delta)
	if before.distance_to(hero.global_position) > JUMP:
		hero.reset_physics_interpolation()
	if car:
		car.visible = b.has_car
		if b.has_car:
			var there := b.car
			if a.has_car and a.car.origin.distance_to(b.car.origin) < JUMP:
				there = Transform3D(a.car.basis.slerp(b.car.basis, minf(t, 1.0)), a.car.origin.lerp(b.car.origin, t))
			var jumped := car.global_position.distance_to(there.origin) > JUMP
			car.follow(there, lerpf(a.car_speed, b.car_speed, minf(t, 1.0)), b.steer, delta)
			car.set_manned(driving)
			if jumped:
				car.reset_physics_interpolation()
	_label.visible = true
	var with := ride_with()
	_label.global_position = place() + Vector3.UP * (5.0 if flying else ((with.model.size.y + 0.7 + 0.45 * seat) if with else ((car.model.size.y + 0.7) if driving and car else 2.15)))


## While he flies it, the helicopter goes where he says.
func _show_helicopter(a: Moment, b: Moment, t: float, delta: float) -> void:
	if helicopter == null:
		helicopter = get_tree().get_first_node_in_group(&"helicopters")
	if helicopter == null:
		return
	if flying and plane == null and not (b.flying and b.craft == 0):
		helicopter.release()
	if plane and (not b.flying or b.craft != plane.kind + 1):
		plane.queue_free()
		plane = null
	flying = b.flying and (b.craft > 0 or helicopter.driver == null)
	if flying and b.craft > 0 and plane == null:
		plane = Airplane.create(b.craft - 1)
		add_child(plane)
		plane.remove_from_group(&"aircraft")
		plane.follow(b.helicopter, b.rotor, delta)
	if flying:
		var there := b.helicopter
		if a.flying and a.helicopter.origin.distance_to(b.helicopter.origin) < JUMP:
			there = Transform3D(a.helicopter.basis.slerp(b.helicopter.basis, minf(t, 1.0)), a.helicopter.origin.lerp(b.helicopter.origin, t))
		if plane:
			plane.throttle = 0.7
			plane.follow(there, b.rotor, delta)
		else:
			helicopter.follow(there, b.rotor, delta)


func _exit_tree() -> void:
	if flying and plane == null and is_instance_valid(helicopter):
		helicopter.release()
