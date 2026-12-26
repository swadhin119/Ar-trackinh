class_name Officer
extends Fighter
## Somebody of a patrol who got out. With one star he runs up to the player to arrest him, later he shoots.

var unit: Patrol


func is_hostile() -> bool:
	return unit._wanted.stars > 0


func scare(_from := Vector3.INF) -> void:
	pass


func _think(delta: float) -> void:
	var wanted := unit._wanted
	home = global_position  # goes wherever it takes him
	if unit.wants_back():
		_go_back(delta)
		return
	if wanted.stars == 0 or crowd.life.is_down:
		_guard(delta)
		return
	_alert = ANGRY
	if _go_in(delta):
		return
	if wanted.stars == 1:
		_arrest(delta)
	else:
		super(delta)


## Through the door of the bank that the player is in, or out of it after him.
func _go_in(delta: float) -> bool:
	var banks: Banks = get_tree().get_first_node_in_group(&"banks")
	if banks == null:
		return false
	var there := banks.around(_target())
	var here := banks.around(global_position)
	if there == here:
		return false
	var bank := there if there else here
	var local := bank.to_local(global_position)
	if absf(local.x) > 1.2 or not (absf(local.z) > 6.0 and absf(local.z) < 10.0 and local.z > 0.0):
		_goal = bank.doorstep(here != null)
	if _goal == Vector3.INF or absf(local.x) <= 1.2:
		_goal = bank.doorstep(there != null)
	if _sees_now(delta):
		return false
	_walk(JOG * 1.2, delta)
	return true


func _sees_now(delta: float) -> bool:
	_look -= delta
	if _look <= 0.0:
		_look = 0.4
		_sees = _target().distance_to(global_position) < 16.0 and _is_free(_target() + Vector3.UP * 1.3)
	return _sees


func _go_back(delta: float) -> void:
	pose.aim = move_toward(pose.aim, 0.0, delta * 3.0)
	_goal = unit.where()
	if global_position.distance_to(_goal) < 3.4:
		unit.got_in(self)
		return
	_walk(JOG * 1.35, delta)


func _arrest(delta: float) -> void:
	var there := unit._wanted.goal()
	pose.aim = move_toward(pose.aim, 0.8, delta * 2.0)
	pose.pitch = 0.0
	if global_position.distance_to(there) < (1.5 if unit._wanted.garage.ride() == null else 3.2):
		_goal = Vector3.INF
		speed = 0.0
		_face(there - global_position, delta)
		return
	_goal = there
	_walk(JOG * 1.3, delta)
