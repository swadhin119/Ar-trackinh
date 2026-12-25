class_name Pickup
extends Node3D
## Something that lies there for the player: what a bandit had with him, or a crate that fills up again.
## He takes it by walking over it.

const REACH := 1.5
const STAYS := 90.0
const REFILL := 300.0
const VISIBLE := 70.0

static var _box: Mesh
static var _bag: Mesh

## What is inside: weapon (id), ammo (id -> rounds), money, grenades, health.
var gives := {}
var is_crate := false

var _left := STAYS
var _away := 0.0  # seconds until it is full again
var _picture := MeshInstance3D.new()
var _beat := randi() % 6
var _life: Life


static func _look(color: Color, rough: float) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.roughness = rough
	return look


static func drop(parent: Node3D, where: Vector3, weapon: String) -> void:
	var pickup := Pickup.new()
	pickup.gives = {weapon = weapon, money = randi_range(8, 25) * 10, grenades = 1 if randf() < 0.3 else 0}
	parent.add_child(pickup)
	pickup.global_position = where + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))


static func crate(parent: Node3D, where: Vector3, contents: Dictionary) -> void:
	var pickup := Pickup.new()
	pickup.gives = contents
	pickup.is_crate = true
	parent.add_child(pickup)
	pickup.global_position = where


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"pickups")
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3(0.95, 0.5, 0.55)
		_box.material = _look(Color(0.2, 0.26, 0.13), 0.7)
		_bag = BoxMesh.new()
		_bag.size = Vector3(0.96, 0.09, 0.56)
		_bag.material = _look(Color(0.95, 0.75, 0.2), 0.5)
		_bag.material.emission_enabled = true
		_bag.material.emission = Color(0.9, 0.6, 0.1)
		_bag.material.emission_energy_multiplier = 0.6
	add_child(_picture)
	if is_crate:
		_picture.mesh = _box
		_picture.position.y = 0.25
		var stripe := MeshInstance3D.new()
		stripe.mesh = _bag
		stripe.position.y = 0.1
		stripe.visibility_range_end = VISIBLE
		_picture.add_child(stripe)
	else:
		_picture.mesh = Weapon.mesh(gives.weapon)
		_picture.position.y = 0.5
		_picture.scale = Vector3.ONE * 1.3
	_picture.visibility_range_end = VISIBLE


func _process(delta: float) -> void:
	if not is_crate:
		_picture.rotation.y += delta * 2.2
		_left -= delta
		if _left < 0.0:
			queue_free()
			return
	elif _away > 0.0:
		_away -= delta
		_picture.visible = _away <= 0.0
		return
	_beat += 1
	if _beat % 6:
		return
	if _life == null:
		_life = get_tree().get_first_node_in_group(&"life")
	if _life and not _life.is_down and _life.hero.model.visible and _life.hero.global_position.distance_squared_to(global_position) < REACH * REACH:
		_take()


func _take() -> void:
	var got: Array[String] = []
	var weapon: String = gives.get("weapon", "")
	if weapon:
		var data := Weapon.ALL[Weapon.find(weapon)]
		got.append(data.title if not _life.owns(weapon) else "%s ammo" % data.title)
		_life.give_weapon(weapon)
	for id: String in gives.get("ammo", {}):
		if _life.owns(id):
			_life.give_ammo(id, gives.ammo[id])
			got.append("%s ammo" % Weapon.ALL[Weapon.find(id)].title)
	if gives.get("grenades", 0):
		_life.grenades = mini(_life.grenades + gives.grenades, Weapon.GRENADE.most)
		got.append("Grenade")
	if gives.get("health", 0):
		_life.heal(gives.health)
		got.append("First aid")
	if gives.get("money", 0):
		got.append("Rs %d" % gives.money)
	_life.earn(gives.get("money", 0), " + ".join(got))
	if is_crate:
		_away = REFILL
		_picture.visible = false
	else:
		queue_free()
