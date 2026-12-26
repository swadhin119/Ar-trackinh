class_name HeroArms
extends Node
## The weapon in the hero's hands: drawing, aiming, shooting, reloading, grenades. Starts without one.

const RAISED := 2.5  # seconds the weapon stays up after a shot
const THROW := 14.0  # m/s
## On a phone a shot this close to somebody (radians) hits him: thumbs are not mice.
const ASSIST := 0.045

var hero: Hero
## Index into Weapon.ALL, -1: empty hands.
var current := -1
var aiming := false
var scoped := false
## True for a moment after a hit, for the cross in the middle of the screen.
var hit_mark := 0.0
var reload_left := 0.0
var pose := WeaponPose.new()

var _raised := 0.0
var _cool := 0.0
var _pulled := false  # the trigger was already pulled in the last step
var _throw_cool := 0.0
var _life: Life
var _combat: Combat
var _garage: Garage
var _touch := false


func _ready() -> void:
	hero = get_parent()
	pose.attach(hero.model)
	if hero.puppet:
		set_process_unhandled_input(false)
		set_physics_process(false)
		return
	add_to_group(&"arms")
	_touch = DisplayServer.is_touchscreen_available()
	if _touch:  # every touch also counts as a mouse button
		for action: StringName in [&"fire", &"aim"]:
			for event in InputMap.action_get_events(action):
				if event is InputEventMouseButton:
					InputMap.action_erase_event(action, event)


func weapon() -> Dictionary:
	return Weapon.ALL[current] if current >= 0 else {}


## Up at the shoulder, so that he faces where the camera looks.
func is_raised() -> bool:
	return current >= 0 and (aiming or _raised > 0.0) and not hero.fallen and not hero.swimming


## Next weapon he owns, then empty hands.
func next() -> void:
	var i := current + 1
	while i < Weapon.ALL.size() and not _life_of().owns(Weapon.ALL[i].id):
		i += 1
	choose(i if i < Weapon.ALL.size() else -1)


func choose(index: int) -> void:
	if index >= 0 and not _life_of().owns(Weapon.ALL[index].id):
		return
	current = index
	reload_left = 0.0
	_raised = 0.6 if index >= 0 else 0.0
	_cool = 0.25
	pose.hold(weapon())
	if index >= 0:
		_combat.play("reload", hero.global_position + Vector3.UP, -10.0, 1.6)
	_life_of().changed.emit()


func reload() -> void:
	var data := weapon()
	if data.is_empty() or reload_left > 0.0 or _life.loaded[data.id] >= data.magazine:
		return
	if _life.ammo[data.id] <= 0:
		_life.message.emit("No ammo. Buy some in a shop.")
		return
	reload_left = data.reload
	_combat.play("reload", hero.global_position + Vector3.UP, 0.0, 1.1 / data.reload)


func throw_grenade() -> void:
	if _life_of().grenades <= 0 or _throw_cool > 0.0 or hero.fallen:
		if _throw_cool <= 0.0:
			_life.message.emit("No grenades left.")
		return
	_throw_cool = 0.9
	_life.grenades -= 1
	_life.touch()
	var view := -hero.view_basis().z
	hero.face(view)
	_combat.throw_grenade(hero.global_position + Vector3.UP * 1.65 + view * 0.5, (view + Vector3.UP * 0.35).normalized() * THROW + hero.velocity * 0.6, hero)


func _life_of() -> Life:
	if _life == null:
		_life = get_tree().get_first_node_in_group(&"life")
		_combat = get_tree().get_first_node_in_group(&"combat")
	return _life


func _unhandled_input(event: InputEvent) -> void:
	if hero.puppet or not is_free():
		return
	if event.is_action_pressed(&"next_weapon"):
		next()
	elif event.is_action_pressed(&"reload"):
		reload()
	elif event.is_action_pressed(&"grenade"):
		throw_grenade()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_6:
		var index: int = event.physical_keycode - KEY_2  # 1: empty hands
		choose(index if index < Weapon.ALL.size() else -1)


## On his feet, with nothing open in front of him.
func is_free() -> bool:
	return _life_of() != null and hero.model.visible and not hero.held and not hero.fallen and not Session.is_held(get_tree())


func _physics_process(delta: float) -> void:
	if _life_of() == null:
		return
	if _garage == null:
		_garage = get_tree().get_first_node_in_group(&"garage")
	var ride := _garage.ride() if _garage else null
	if ride and ride.has_method(&"fire") and _listens() and not Session.is_held(get_tree()) and Input.is_action_pressed(&"fire"):
		ride.fire()
	hit_mark = maxf(hit_mark - delta, 0.0)
	_throw_cool = maxf(_throw_cool - delta, 0.0)
	_cool = maxf(_cool - delta, 0.0)
	_raised = maxf(_raised - delta, 0.0)
	var free := is_free() and current >= 0
	var listens := free and _listens()
	aiming = listens and Input.is_action_pressed(&"aim")
	var trigger := listens and Input.is_action_pressed(&"fire")
	if free and trigger:
		_raised = RAISED
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()
	elif trigger and _cool <= 0.0 and (weapon().auto or not _pulled) and pose.aim > 0.8:
		_fire()
	if not trigger or pose.aim > 0.8:  # a tap while it is still coming up fires as soon as it is
		_pulled = trigger
	_show(delta)


## The first click on a computer only catches the mouse.
func _listens() -> bool:
	return _touch or DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not Input.get_connected_joypads().is_empty()


func _finish_reload() -> void:
	reload_left = 0.0
	var data := weapon()
	if data.is_empty():
		return
	var rounds := mini(data.magazine - _life.loaded[data.id], _life.ammo[data.id])
	_life.loaded[data.id] += rounds
	_life.ammo[data.id] -= rounds
	_life.touch()


func _show(delta: float) -> void:
	var has := current >= 0 and not hero.fallen and hero.emote.is_empty()
	pose.influence = move_toward(pose.influence, 1.0 if has else 0.0, delta * 5.0)
	pose.weapon.visible = has and not scoped
	pose.active = pose.influence > 0.0
	if not has:
		scoped = false
		return
	var up := is_raised()
	pose.aim = move_toward(pose.aim, 1.0 if up else 0.0, delta * (6.0 if up else 3.0))
	pose.turn = clampf(wrapf(hero.view_yaw() + PI - hero.model.rotation.y, -PI, PI), -1.3, 1.3) * pose.aim
	pose.pitch = clampf(hero.view_pitch(), -0.9, 0.9)
	pose.recoil = move_toward(pose.recoil, 0.0, delta * 0.5)
	pose.busy = 1.0 - reload_left / weapon().reload if reload_left > 0.0 else 0.0
	scoped = aiming and weapon().zoom < 30.0 and pose.aim > 0.9 and reload_left <= 0.0


## A friend's weapon, as he sent it.
func show_as(index: int, up: bool, pitch: float, delta: float) -> void:
	if index != current:
		current = index
		pose.hold(weapon())
	pose.influence = 1.0 if index >= 0 else 0.0
	pose.weapon.visible = index >= 0 and hero.visible
	pose.aim = move_toward(pose.aim, 1.0 if up else 0.0, delta * 5.0)
	pose.pitch = pitch


func _fire() -> void:
	var data := weapon()
	if _life.loaded[data.id] <= 0:
		_cool = 0.3
		_pulled = true
		_combat.play("empty", hero.global_position + Vector3.UP)
		reload()
		return
	_cool = 1.0 / data.rate
	_life.loaded[data.id] -= 1
	_life.touch()
	var view := hero.view_basis()
	var eye := hero.eye()
	var start := eye - view.z * (hero.global_position + Vector3.UP * 1.5).distance_to(eye)
	var steady: float = data.spread * (0.45 if aiming else 1.0) * (1.0 + minf(hero.velocity.length() * 0.25, 1.0))
	var way := -view.z.rotated(view.x, randfn(0.0, steady * 0.5)).rotated(view.y, randfn(0.0, steady * 0.5))
	if _touch:
		way = _assist(start, way, data.reach)
	# What the middle of the screen shows, then the way there from the weapon.
	var leave_out: Array[RID] = [hero.get_rid()]
	var target := _look_along(start, start + way * data.reach, leave_out) + way * 0.4
	var from := hero.global_position + Vector3.UP * 1.45
	var met := _combat.shoot(from, target, data.damage, hero, leave_out)
	_combat.show_shot(pose.muzzle(), met.position, data.sound, hero)
	if met.person or met.car:
		hit_mark = 0.12
	pose.recoil = 0.05
	hero.look(Vector2(randf_range(-0.4, 0.4), -1.0) * data.kick)
	if _life.loaded[data.id] == 0:
		reload()


func _look_along(from: Vector3, to: Vector3, leave_out: Array[RID]) -> Vector3:
	var hit := hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 3, leave_out))
	var way := (to - from).normalized()
	var reach := from.distance_to(hit.position) if hit else from.distance_to(to)
	for person: Person in get_tree().get_nodes_in_group(&"persons"):
		var at := person.hit_by_ray(from, way, reach) if not person.is_down() else -1.0
		if at >= 0.0:
			reach = at
	return from + way * reach


## Bends a shot towards somebody dangerous right beside it.
func _assist(from: Vector3, way: Vector3, reach: float) -> Vector3:
	var best := ASSIST
	var result := way
	for person: Person in get_tree().get_nodes_in_group(&"persons"):
		if person.is_down() or not person is Fighter or not (person as Fighter).is_hostile():
			continue
		var there := person.global_position + Vector3.UP * 1.15 - from
		var off := way.angle_to(there)
		if off < best and there.length() < reach:
			best = off
			result = there.normalized()
	return result
