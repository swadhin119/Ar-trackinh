class_name Bank
extends Node3D
## A bank that can be robbed, though hardly: guards inside, a vault that takes long to open while the alarm
## rings and the police arrive, and money that belongs to the robber only once he has lost them.

const SIZE := Vector3(18.0, 4.8, 14.0)
const FLOOR := 0.4  # above the ground
const VAULT := Vector3(5.0, FLOOR, -2.4)
const CLOSED_FOR := 600.0  # seconds until there is money again
const PILES := 4
const BAG := 1.1  # seconds to pack a pile
const AWAY := 22.0  # seconds outside until the vault locks itself again
const LOAD_AT := 330.0

enum State {QUIET, DRILLING, OPEN, EMPTY}

var data: Dictionary
var state := State.QUIET
## Seconds that the lock still holds.
var left := 0.0

var _inside: Node3D
var _outside: Node3D
var _door: AnimatableBody3D
var _open := 0.0
var _piles: Array[Node3D] = []
var _packed := 0.0
var _outside_for := 0.0
var _closed := 0.0
var _alarm: AudioStreamPlayer3D
var _wanted: Wanted
var _life: Life
var _garage: Garage
var _next := randf()


func _ready() -> void:
	add_to_group(&"bank")
	add_to_group(&"usable")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	transform = BankSites.stand(data)
	_life = get_tree().get_first_node_in_group(&"life")
	_wanted = get_tree().get_first_node_in_group(&"wanted")
	_garage = get_tree().get_first_node_in_group(&"garage")
	_wanted.ended.connect(func(_escaped: bool) -> void: _shut(state != State.QUIET))
	var crowd: Crowd = get_tree().get_first_node_in_group(&"crowd")
	var post := crowd._add_post("the " + (data.name as String).capitalize(), global_transform * Vector3(-1.5, FLOOR, 3.0), 4.2, false, data.guards)
	post.look = "police"
	post.crime = &"police"
	post.health = 150.0
	post.floor = true
	_build_outside()


# ---------------------------------------------------------------- the building

func _build_outside() -> void:
	var wall: Color = data.wall
	var trim: Color = data.trim
	var stone := Color(0.95, 0.93, 0.88)
	var b := Blocks.new()
	b.box(&"stone", Vector3(19.0, 1.6, 18.2), Vector3(0.0, FLOOR - 0.8, 1.6), stone)  # foundation, also under the pillars
	b.box(&"stone", Vector3(7.0, 0.3, 3.4), Vector3(0.0, FLOOR - 0.345, 12.2), stone, true, Basis(Vector3.RIGHT, 0.17))
	var high := SIZE.y
	b.box(&"plaster", Vector3(0.35, high, 14.0), Vector3(-8.83, FLOOR + high / 2.0, 0.0), wall)
	b.box(&"plaster", Vector3(0.35, high, 14.0), Vector3(8.83, FLOOR + high / 2.0, 0.0), wall)
	b.box(&"plaster", Vector3(17.4, high, 0.35), Vector3(0.0, FLOOR + high / 2.0, -6.83), wall)
	b.box(&"plaster", Vector3(17.4, 1.5, 0.35), Vector3(0.0, FLOOR + high - 0.75, 6.83), wall)
	for side: float in [-1.0, 1.0]:
		b.box(&"plaster", Vector3(1.1, 3.3, 0.35), Vector3(side * 8.2, FLOOR + 1.65, 6.83), wall)
		b.box(&"plaster", Vector3(0.9, 3.3, 0.35), Vector3(side * 2.15, FLOOR + 1.65, 6.83), wall)
		b.box(&"plaster", Vector3(5.1, 0.7, 0.35), Vector3(side * 5.1, FLOOR + 0.35, 6.83), wall)
		b.box(&"glass", Vector3(5.1, 2.6, 0.06), Vector3(side * 5.1, FLOOR + 2.0, 6.83), Color(0.4, 0.55, 0.6, 0.35))
		for x: float in [3.4, 5.1, 6.8]:
			b.box(&"shiny", Vector3(0.07, 2.6, 0.12), Vector3(side * x, FLOOR + 2.0, 6.83), Color(0.25, 0.25, 0.27), false)
		b.box(&"shiny", Vector3(0.12, 3.3, 0.42), Vector3(side * 1.66, FLOOR + 1.65, 6.83), trim, false)
	b.box(&"plaster", Vector3(18.6, 0.35, 14.6), Vector3(0.0, FLOOR + high + 0.17, 0.0), stone)
	for side: float in [-1.0, 1.0]:
		b.box(&"plaster", Vector3(0.3, 0.8, 14.6), Vector3(side * 9.15, FLOOR + high + 0.75, 0.0), wall)
		b.box(&"plaster", Vector3(18.0, 0.8, 0.3), Vector3(0.0, FLOOR + high + 0.75, side * 7.15), wall)
	# The front with its pillars.
	for x: float in [-7.6, -3.4, 3.4, 7.6]:
		b.pillar(&"plaster", 0.42, high, Vector3(x, FLOOR, 9.3), stone)
		b.box(&"plaster", Vector3(1.15, 0.3, 1.15), Vector3(x, FLOOR + 0.15, 9.3), stone, false)
		b.box(&"plaster", Vector3(1.15, 0.3, 1.15), Vector3(x, FLOOR + high - 0.15, 9.3), stone, false)
	b.box(&"plaster", Vector3(18.6, 1.25, 3.4), Vector3(0.0, FLOOR + high + 0.62, 8.9), stone)
	b.box(&"shiny", Vector3(18.7, 0.09, 3.5), Vector3(0.0, FLOOR + high + 0.1, 8.9), trim, false)
	b.box(&"shiny", Vector3(18.7, 0.09, 3.5), Vector3(0.0, FLOOR + high + 1.2, 8.9), trim, false)
	for ends: Array in [[Vector3(-9.3, 0, 0), Vector3(9.3, 0, 0)]]:  # the gable
		var low := FLOOR + high + 1.25
		for z: float in [10.6, 7.2]:
			var a := Vector3(ends[0].x, low, z)
			var c := Vector3(ends[1].x, low, z)
			var top := Vector3(0.0, low + 1.9, z)
			var tri: Array[Vector3] = [top, c, a]
			if z < 9.0:
				tri.reverse()
			b.plate(&"plaster", tri, stone)
		b.plate(&"plaster", [Vector3(-9.3, low, 7.2), Vector3(0, low + 1.9, 7.2), Vector3(0, low + 1.9, 10.6), Vector3(-9.3, low, 10.6)] as Array[Vector3], stone * 0.9)
		b.plate(&"plaster", [Vector3(0, low + 1.9, 7.2), Vector3(9.3, low, 7.2), Vector3(9.3, low, 10.6), Vector3(0, low + 1.9, 10.6)] as Array[Vector3], stone * 0.9)
	_outside = b.finish(420.0)
	add_child(_outside)
	var sign := Label3D.new()
	sign.text = data.name
	sign.font_size = 128
	sign.pixel_size = 0.0068
	sign.outline_size = 0
	sign.modulate = data.trim if data.front == 0 else Color(0.25, 0.16, 0.08)
	sign.position = Vector3(0.0, FLOOR + high + 0.65, 10.63)
	sign.visibility_range_end = 260.0
	add_child(sign)


func _build_inside() -> void:
	var wood := Color(0.75, 0.55, 0.4)
	var pale := Color(0.93, 0.92, 0.88)
	var steel := Color(0.55, 0.57, 0.6)
	var b := Blocks.new()
	b.box(&"tiles", Vector3(17.3, 0.02, 13.3), Vector3(0.0, FLOOR + 0.01, 0.0), Color(0.95, 0.93, 0.9), false)
	b.box(&"inside", Vector3(17.3, 0.05, 13.3), Vector3(0.0, FLOOR + SIZE.y - 0.04, 0.0), pale, false)
	for side: float in [-1.0, 1.0]:
		b.box(&"inside", Vector3(0.04, SIZE.y, 13.3), Vector3(side * 8.63, FLOOR + SIZE.y / 2.0, 0.0), pale, false)
	# The wall with the vault behind it.
	b.box(&"plain", Vector3(12.5, SIZE.y, 0.5), Vector3(-2.45, FLOOR + SIZE.y / 2.0, VAULT.z), steel)
	b.box(&"plain", Vector3(2.45, SIZE.y, 0.5), Vector3(7.43, FLOOR + SIZE.y / 2.0, VAULT.z), steel)
	b.box(&"plain", Vector3(2.4, SIZE.y - 2.6, 0.5), Vector3(VAULT.x, FLOOR + 2.6 + (SIZE.y - 2.6) / 2.0, VAULT.z), steel)
	b.box(&"plain", Vector3(17.2, SIZE.y, 0.06), Vector3(0.0, FLOOR + SIZE.y / 2.0, -6.6), steel * 0.8, false)
	for x: float in [-7.0, -4.0, -1.0, 2.0]:  # lockers
		b.box(&"shiny", Vector3(2.6, 2.2, 0.6), Vector3(x, FLOOR + 1.1, -6.2), Color(0.5, 0.48, 0.42))
		for k in 4:
			b.box(&"plain", Vector3(2.5, 0.03, 0.02), Vector3(x, FLOOR + 0.4 + k * 0.5, -5.89), Color(0.15, 0.15, 0.15), false)
	# The counter.
	b.box(&"wood", Vector3(11.5, 1.1, 0.7), Vector3(-2.9, FLOOR + 0.55, 0.6), wood)
	b.box(&"stone", Vector3(11.7, 0.08, 0.95), Vector3(-2.9, FLOOR + 1.14, 0.6), Color(0.3, 0.32, 0.34), false)
	b.box(&"glass", Vector3(11.5, 1.0, 0.05), Vector3(-2.9, FLOOR + 1.7, 0.6), Color(0.6, 0.8, 0.85, 0.25), false)
	for x: float in [-7.4, -4.4, -1.4, 1.6]:
		b.box(&"plain", Vector3(0.5, 0.35, 0.06), Vector3(x, FLOOR + 1.4, 0.2), Color(0.05, 0.05, 0.06), false)
		b.box(&"plain", Vector3(0.08, 1.05, 0.1), Vector3(x + 1.45, FLOOR + 1.7, 0.6), Color(0.3, 0.3, 0.32), false)
	for x: float in [-7.4, -5.2]:
		b.box(&"plain", Vector3(1.9, 0.45, 0.75), Vector3(x, FLOOR + 0.25, 5.9), Color(0.35, 0.12, 0.1))
	for z: float in [2.6, 4.6]:
		for x: float in [-3.0, -0.6]:
			b.pillar(&"shiny", 0.05, 0.95, Vector3(x, FLOOR, z), Color(0.8, 0.65, 0.3), false, 8)
		b.box(&"plain", Vector3(2.4, 0.05, 0.03), Vector3(-1.8, FLOOR + 0.85, z), Color(0.55, 0.05, 0.08), false)
	for x: float in [-5.0, 0.0, 5.0]:
		for z: float in [3.6, -0.6, -4.6]:
			b.box(&"glow", Vector3(1.4, 0.03, 0.4), Vector3(x, FLOOR + SIZE.y - 0.08, z), Color(1.0, 0.97, 0.88), false)
	_inside = b.finish(70.0, false)
	add_child(_inside)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, FLOOR + 3.6, 1.5)
	lamp.omni_range = 11.0
	lamp.light_energy = 1.1
	lamp.light_color = Color(1.0, 0.95, 0.85)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 40.0
	lamp.distance_fade_length = 10.0
	_inside.add_child(lamp)
	_door = AnimatableBody3D.new()
	_door.position = VAULT + Vector3(-1.2, 0.0, 0.0)
	_door.sync_to_physics = false
	_inside.add_child(_door)
	var plug := CollisionShape3D.new()
	plug.shape = BoxShape3D.new()
	plug.shape.size = Vector3(2.4, 2.6, 0.4)
	plug.position = Vector3(1.2, 1.3, 0.0)
	_door.add_child(plug)
	var d := Blocks.new()
	d.box(&"shiny", Vector3(2.36, 2.56, 0.36), Vector3(1.2, 1.3, 0.0), Color(0.62, 0.64, 0.68), false)
	d.box(&"shiny", Vector3(1.9, 2.1, 0.1), Vector3(1.2, 1.3, 0.2), Color(0.45, 0.47, 0.5), false)
	for i in 3:  # the wheel
		d.box(&"shiny", Vector3(0.9, 0.06, 0.06), Vector3(1.2, 1.3, 0.38), Color(0.85, 0.7, 0.35), false, Basis(Vector3.BACK, i * PI / 3.0))
	d.box(&"shiny", Vector3(0.14, 0.14, 0.25), Vector3(1.2, 1.3, 0.32), Color(0.85, 0.7, 0.35), false)
	for y: float in [0.45, 2.15]:
		d.box(&"shiny", Vector3(0.35, 0.3, 0.3), Vector3(0.12, y, 0.15), Color(0.3, 0.3, 0.33), false)
	var shown := d.finish(70.0, false).get_node(^"Shown")
	shown.owner = null
	d.body.remove_child(shown)
	d.body.free()
	_door.add_child(shown)
	_alarm = Sounds.add(_inside, "alarm", Vector3(0.0, 4.0, 7.5), 220.0, -4.0)
	_alarm.unit_size = 10.0
	_fill()


## Money on the tables of the vault.
func _fill() -> void:
	for pile in _piles:
		if is_instance_valid(pile):
			pile.queue_free()
	_piles.clear()
	if state == State.EMPTY or _inside == null:
		return
	for i in PILES:
		var b := Blocks.new()
		b.box(&"wood", Vector3(1.2, 0.8, 0.8), Vector3(0.0, 0.4, 0.0), Color(0.5, 0.4, 0.35))
		for k in 9:
			b.box(&"plain", Vector3(0.3, 0.12, 0.16), Vector3((k % 3 - 1) * 0.34, 0.86 + (k / 6) * 0.13, (k / 3 % 2 - 0.5) * 0.3), Color(0.45, 0.62, 0.4) if k % 2 else Color(0.62, 0.55, 0.75), false)
		if i % 2:
			b.box(&"shiny", Vector3(0.5, 0.16, 0.2), Vector3(0.0, 1.05, 0.1), Color(1.0, 0.78, 0.25), false)
		var pile := b.finish(50.0, false)
		pile.position = Vector3(5.6 - i * 3.1, FLOOR, -4.7)
		_inside.add_child(pile)
		_piles.append(pile)


# ---------------------------------------------------------------- what happens

## Is a place inside?
func holds(where: Vector3) -> bool:
	var local := to_local(where)
	return absf(local.x) < 8.9 and absf(local.z) < 7.2 and local.y > -0.5 and local.y < 5.0


## In front of the door, for those who want to get in.
func doorstep(inside: bool) -> Vector3:
	return to_global(Vector3(0.0, FLOOR, 5.2 if inside else 8.4))


func _robber() -> Vector3:
	return _garage.hero.global_position


func offer() -> String:
	if state != State.QUIET or _garage.ride() or _life.is_down or _inside == null:
		return ""
	return "ROB" if to_local(_robber()).distance_to(VAULT + Vector3(0.0, 0.0, 1.4)) < 2.2 else ""


func use() -> void:
	if state != State.QUIET:
		return
	if _garage.hero.arms.current < 0:
		_life.message.emit("Take a weapon in your hands first.")
		return
	state = State.DRILLING
	left = data.seconds
	_outside_for = 0.0
	_alarm.play()
	_life.message.emit("ALARM! Stay in the bank until the vault is open.")
	_wanted.crime(data.crime)
	for post in (get_tree().get_first_node_in_group(&"crowd") as Crowd).posts:
		if post.at.distance_to(global_position) < 20.0:
			for guard: Fighter in post.people:
				guard.alarm()


## What the screen shows about it.
func state_text() -> String:
	match state:
		State.DRILLING:
			return "Vault opens in %d s" % ceili(left) if holds(_robber()) else "GO BACK IN! %d s" % ceili(AWAY - _outside_for)
		State.OPEN:
			return "Take the money in the vault!" if _piles else ""
	return ""


## After the robbery, `closed` for some time.
func _shut(closed: bool) -> void:
	if not closed:
		return
	state = State.EMPTY
	_closed = CLOSED_FOR
	if _alarm:
		_alarm.stop()
	_fill()


func _physics_process(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = 0.5
		var camera := get_viewport().get_camera_3d()
		var away := camera.global_position.distance_to(global_position) if camera else INF
		if _inside == null and away < 90.0:
			_build_inside()
		elif _inside and away > 130.0 and state != State.DRILLING and state != State.OPEN:
			_inside.queue_free()
			_inside = null
			_piles.clear()
	if _closed > 0.0:
		_closed -= delta
		if _closed <= 0.0 and state == State.EMPTY:
			state = State.QUIET
			_fill()
	if _inside == null:
		return
	var goal := 1.0 if state == State.OPEN or state == State.EMPTY and _open > 0.0 and holds(_robber()) else 0.0
	if _open != goal:
		_open = move_toward(_open, goal, delta * 0.4)
		(_door.get_child(0) as CollisionShape3D).disabled = _open > 0.02  # or it would push him around
		_door.rotation.y = -smoothstep(0.0, 1.0, _open) * 1.75
	if state == State.DRILLING or state == State.OPEN:
		_rob(delta)


func _rob(delta: float) -> void:
	var here := _robber()
	var in_here := holds(here) and not _life.is_down
	if in_here:  # the cameras see him
		_outside_for = 0.0
		_wanted.unseen = 0.0
		_wanted.last_seen = here
	else:
		_outside_for += delta
	if state == State.DRILLING:
		if in_here:
			left -= delta
			if left <= 0.0:
				state = State.OPEN
				_life.message.emit("The vault is open. Pack the money and get away!")
		elif _outside_for > AWAY:
			_life.message.emit("The vault has locked itself again.")
			_shut(true)
		return
	if not in_here:
		if _outside_for > 3.0 and _wanted.loot > 0 or _outside_for > AWAY:
			_shut(true)
		return
	for pile in _piles:
		if to_local(here).distance_to(pile.position) < 1.75:
			_packed += delta
			if _packed > BAG:
				_packed = 0.0
				_wanted.loot += int(data.money) / PILES
				_wanted.changed.emit()
				(get_tree().get_first_node_in_group(&"combat") as Combat).play("money", here)
				_piles.erase(pile)
				pile.queue_free()
				if _piles.is_empty():
					_life.message.emit("That is all. Lose the police and it is yours!")
			return
	_packed = 0.0
