class_name BaseGuard
extends Node3D
## Keeps strangers out of the military base: a barrier at the gate, watchtowers, a warning first and then the
## alarm with everybody shooting and stars. Whoever comes in a vehicle of the army without stars may pass.

const WARNED := 9.0  # seconds to leave again
const HIGH := 45.0  # above this one may fly over it
const TOWERS: Array[Vector3] = [Vector3(-51.6, 0.0, -5.6), Vector3(-51.6, 0.0, 8.6)]
const TOWER := 4.6
const BARRIER := Vector3(-49.4, 0.0, -2.9)
const NEAR := 330.0

@export var garage: Garage
@export var life: Life
@export var crowd: Crowd
@export var wanted: Wanted

## Seconds since the warning, below 0: nobody is here.
var warned := -1.0
var is_alarm := false

var _next := 0.0
var _boom: Node3D
var _raised := 0.0
var _broken := 0.0
var _siren: AudioStreamPlayer3D
var _lights: Array[SpotLight3D] = []
var _posts: Array[Dictionary] = []
var _turn := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	position = MilitaryBase.middle()
	var b := Blocks.new()
	var wood := Color(0.42, 0.34, 0.25)
	var metal := Color(0.3, 0.34, 0.27)
	for tower in TOWERS:
		var foot := Vector3(tower.x, terrain.height_at(position.x + tower.x, position.z + tower.z) - position.y, tower.z)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				b.box(&"wood", Vector3(0.2, TOWER + 3.1, 0.2), foot + Vector3(x * 1.25, TOWER / 2.0 + 1.3, z * 1.25), wood)
			b.box(&"wood", Vector3(0.1, 0.14, 3.6), foot + Vector3(x * 1.25, TOWER * 0.45, 0.0), wood, false, Basis(Vector3.RIGHT, 0.75))
			b.box(&"wood", Vector3(3.6, 0.14, 0.1), foot + Vector3(0.0, TOWER * 0.45, x * 1.25), wood, false, Basis(Vector3.BACK, 0.75))
			b.box(&"plain", Vector3(0.12, 0.95, 2.9), foot + Vector3(x * 1.42, TOWER + 0.5, 0.0), metal, false)
			b.box(&"plain", Vector3(2.9, 0.95, 0.12), foot + Vector3(0.0, TOWER + 0.5, x * 1.42), metal, false)
		b.box(&"wood", Vector3(2.9, 0.14, 2.9), foot + Vector3(0.0, TOWER, 0.0), wood)
		b.box(&"plain", Vector3(3.5, 0.12, 3.5), foot + Vector3(0.0, TOWER + 2.85, 0.0), metal)
		var light := SpotLight3D.new()
		light.position = foot + Vector3(0.0, TOWER + 2.6, 0.0)
		light.spot_range = 70.0
		light.spot_angle = 9.0
		light.light_energy = 60.0
		light.light_color = Color(1.0, 0.96, 0.85)
		light.visible = false
		add_child(light)
		_lights.append(light)
	b.box(&"plain", Vector3(0.45, 1.1, 0.45), BARRIER + Vector3(0.0, 0.55, 0.0), Color(0.75, 0.6, 0.1))
	for side: float in [-1.0, 1.0]:
		var board := Label3D.new()
		board.text = "MILITARY AREA\nNO ENTRY"
		board.font_size = 80
		board.pixel_size = 0.005
		board.outline_size = 0
		board.modulate = Color(1.0, 0.95, 0.9)
		board.position = Vector3(-54.05, 2.0, 1.5 + side * 5.4)
		board.rotation.y = -PI / 2.0
		board.visibility_range_end = 90.0
		add_child(board)
		b.box(&"plain", Vector3(0.08, 1.2, 3.2), Vector3(-54.0, 2.0, 1.5 + side * 5.4), Color(0.62, 0.05, 0.04), false)
		for z: float in [-1.3, 1.3]:
			b.box(&"shiny", Vector3(0.08, 2.8, 0.08), Vector3(-53.9, 1.2, 1.5 + side * 5.4 + z), Color(0.4, 0.4, 0.42))
	add_child(b.finish(360.0))
	_boom = Node3D.new()
	_boom.position = BARRIER + Vector3(0.0, 1.0, 0.0)
	add_child(_boom)
	var bar := Blocks.new()
	for i in 9:
		bar.box(&"plain", Vector3(0.12, 0.14, 1.0), Vector3(0.0, 0.0, 0.6 + i), Color(0.8, 0.08, 0.05) if i % 2 else Color(0.95, 0.95, 0.95), false)
	var shown := bar.finish(200.0).get_node(^"Shown")
	bar.body.remove_child(shown)
	bar.body.free()
	_boom.add_child(shown)
	_siren = Sounds.add(self, "alarm", Vector3(0.0, 9.0, 0.0), 420.0, 0.0)
	_siren.unit_size = 24.0
	var here := position
	for place: Array in [[Vector3(-53.5, 0.0, -2.6), 0.6, ["rifle"]], [Vector3(-53.5, 0.0, 5.6), 0.6, ["rifle"]], [Vector3(-30.0, 0.0, -28.0), 7.0, ["rifle", "smg"]], [Vector3(36.0, 0.0, -14.0), 7.0, ["rifle", "rifle"]]]:
		_posts.append(crowd._add_post("the base", here + place[0], place[1], false, place[2]))
	for tower in TOWERS:
		var foot := terrain.height_at(here.x + tower.x, here.z + tower.z)
		var post := crowd._add_post("the base", Vector3(here.x + tower.x, foot + TOWER + 0.1, here.z + tower.z), 0.0, false, ["sniper"])
		post.floor = true
		_posts.append(post)


## May he be here?
func _is_stranger(where: Vector3) -> bool:
	if not MilitaryBase.contains(where) or where.y > position.y + HIGH or life.is_down:
		return false
	return wanted.stars > 0 or not is_of_army(garage.ride())


static func is_of_army(ride: Node3D) -> bool:
	return ride is Helicopter or ride != null and ride.get_parent() is Army


func _process(delta: float) -> void:
	var here := wanted.target()
	if here.distance_squared_to(position) > NEAR * NEAR:
		if _siren.playing:
			_siren.stop()
		return
	_move_barrier(delta, here)
	_sweep(delta)
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.25
	if wanted.asleep:
		return
	if not _is_stranger(here):
		warned = -1.0
		if is_alarm and (wanted.stars == 0 or life.is_down):
			is_alarm = false
			_siren.stop()
		return
	if is_alarm:
		_rouse()
		return
	if warned < 0.0:
		warned = 0.0
		life.message.emit("MILITARY AREA! Turn round or we shoot!")
		_combat().play("click", here)
	warned += 0.25
	if warned > WARNED or wanted.stars > 0 and warned > 1.0:
		is_alarm = true
		_siren.play()
		_rouse()
		wanted.crime(&"trespass", "ALARM! The base is shooting at you.")


func _combat() -> Combat:
	return get_tree().get_first_node_in_group(&"combat")


func _rouse() -> void:
	for post in crowd.posts:
		if post.title == "the base":
			for person: Fighter in post.people:
				person.alarm()


## Opens for the army, breaks when somebody drives through it.
func _move_barrier(delta: float, here: Vector3) -> void:
	var ride := garage.ride()
	var local := to_local(here)
	var near := absf(local.x - BARRIER.x) < 16.0 and absf(local.z - 1.5) < 6.0
	_broken = maxf(_broken - delta, 0.0)
	if ride and near and absf(local.x - BARRIER.x) < 2.6 and _raised < 0.7 and _broken <= 0.0:
		_broken = 25.0
		_combat().play("hit", here)
	var goal := 1.0 if _broken > 0.0 or near and wanted.stars == 0 and is_of_army(ride) else 0.0
	if _raised != goal:
		_raised = move_toward(_raised, goal, delta * (4.0 if _broken > 0.0 else 0.8))
		_boom.rotation.x = -_raised * 1.35


func _sweep(delta: float) -> void:
	var night := (get_tree().get_first_node_in_group(&"day_night") as DayNight).night_amount() > 0.4
	_turn += delta * 0.35
	for i in _lights.size():
		var light := _lights[i]
		light.visible = night and Graphics.values.detail > 0
		if light.visible:
			var spot := wanted.target() if is_alarm else to_global(Vector3(-62.0 + sin(_turn + i) * 14.0, 0.0, 1.5 + cos(_turn * 0.7 + i * 2.0) * 26.0))
			light.look_at(spot, Vector3.UP)
