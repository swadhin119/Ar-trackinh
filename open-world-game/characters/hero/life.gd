class_name Life
extends Node
## What the player has: health, money, weapons and ammunition. All but the health is kept in a file.

signal changed
signal message(text: String)
## `from`: where it came from.
signal hit(amount: float, from: Vector3)

const SAVE_PATH := "user://life.cfg"
const MOST := 100.0
const HEAL_AFTER := 6.0  # seconds without being hurt
const HEAL := 9.0  # per second
const START_MONEY := 500
const DOWN_SECONDS := 4.5
const HARD_LANDING := 9.5  # m/s that hurt

@export var hero: Hero
@export var garage: Garage

var health := MOST
var money := START_MONEY
## Id of the weapon -> rounds that are not in the magazine.
var ammo := {}
## Id -> rounds in the magazine.
var loaded := {}
var grenades := 2
var is_down := false
## What stands on the screen while he is down.
var down_text := ""

var _since_hurt := 100.0
var _down_for := 0.0
var _dirty := false
var _save_in := 0.0
var _falling := 0.0


func _ready() -> void:
	add_to_group(&"life")
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	money = clampi(int(file.get_value("life", "money", START_MONEY)), 0, 9999999)
	grenades = clampi(int(file.get_value("life", "grenades", 2)), 0, Weapon.GRENADE.most)
	for weapon in Weapon.ALL:
		if weapon.price == 0 or file.has_section_key("ammo", weapon.id):
			ammo[weapon.id] = maxi(int(file.get_value("ammo", weapon.id, 40)), 0)
			loaded[weapon.id] = clampi(int(file.get_value("loaded", weapon.id, weapon.magazine)), 0, weapon.magazine)


## The money in the file, for the lobby, where nobody has a Life yet.
static func saved_money() -> int:
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	return clampi(int(file.get_value("life", "money", START_MONEY)), 0, 9999999)


static func save_money(amount: int) -> void:
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	file.set_value("life", "money", amount)
	file.save(SAVE_PATH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		save()


func _exit_tree() -> void:
	save()


func save() -> void:
	if not _dirty:
		return
	_dirty = false
	var file := ConfigFile.new()
	file.set_value("life", "money", money)
	file.set_value("life", "grenades", grenades)
	for id: String in ammo:
		file.set_value("ammo", id, ammo[id])
		file.set_value("loaded", id, loaded[id])
	file.save(SAVE_PATH)


## Something was won, spent or fired.
func touch() -> void:
	_dirty = true
	changed.emit()


func owns(id: String) -> bool:
	return ammo.has(id)


func earn(amount: int, text := "") -> void:
	money = maxi(money + amount, 0)
	if amount > 0:
		_sound("money")
	if text:
		message.emit(text)
	touch()


## Buys something if there is enough money.
func pay(price: int) -> bool:
	if money < price:
		message.emit("Not enough money.")
		return false
	money -= price
	_sound("money")
	touch()
	return true


func give_weapon(id: String) -> void:
	var data := Weapon.ALL[Weapon.find(id)]
	if not owns(id):
		ammo[id] = data.magazine
		loaded[id] = data.magazine
	else:
		ammo[id] += data.magazine
	touch()


## A pack of rounds for a weapon he has.
func give_ammo(id: String, rounds: int) -> void:
	if owns(id):
		ammo[id] = mini(ammo[id] + rounds, 999)
		touch()


func _sound(name: String) -> void:
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	if combat:
		combat.play(name, hero.global_position + Vector3.UP, -4.0)


func heal(amount: float) -> void:
	health = minf(health + amount, MOST)
	changed.emit()


func hurt(amount: float, from := Vector3.INF) -> void:
	if is_down or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_since_hurt = 0.0
	hit.emit(amount, from)
	changed.emit()
	if health <= 0.0:
		_fall()


## The police have got him.
func arrest() -> void:
	if is_down:
		return
	_fall("BUSTED")
	message.emit("The police have arrested you.")


func _fall(text := "YOU ARE DOWN") -> void:
	is_down = true
	down_text = text
	_down_for = 0.0
	if garage and garage.ride():
		garage.leave()
	if text != "BUSTED":
		hero.fall_down()
		message.emit("You are down!")
	else:
		hero.fallen = true
	hit.emit(0.0, Vector3.INF)


func _physics_process(delta: float) -> void:
	_save_in += delta
	if _save_in > 10.0:
		_save_in = 0.0
		save()
	if is_down:
		_down_for += delta
		if _down_for > DOWN_SECONDS:
			_wake_up()
		return
	_since_hurt += delta
	if _since_hurt > HEAL_AFTER and health < MOST:
		var before := int(health)
		health = minf(health + HEAL * delta, MOST)
		if int(health) != before:
			changed.emit()
	# A fall from high up.
	if hero.model.visible:
		if hero.is_on_floor() and not hero.swimming and _falling > HARD_LANDING:
			hurt((_falling - HARD_LANDING) * 9.0, hero.global_position)
		_falling = -hero.velocity.y if not hero.is_on_floor() and not hero.swimming else 0.0
	else:
		_falling = 0.0


## Where help is, closest first.
func _refuge() -> Vector3:
	var places: Array[Vector3] = [Vector3(-2.0, 0.3, 5.0)]
	var estate: Estate = get_tree().get_first_node_in_group(&"estate")
	if estate:
		places.append_array(estate.doors())
	var lands: Lands = (get_tree().get_first_node_in_group(&"terrain") as Terrain).lands
	if lands:
		for place: Vector2 in [Vector2(1300.0, 672.0), Vector2(1960.0, 60.0), Vector2(2465.0, 612.0), Vector2(1820.0, 2300.0), Vector2(1100.0, 1320.0), Vector2(3300.0, 1700.0)]:
			var road := Road.point(Road.nearest_s(Vector3(place.x, 0.0, place.y)))
			var side := Road.heading(Road.nearest_s(road)).cross(Vector3.UP) * 5.5
			places.append(Vector3(road.x + side.x, lands.height_at(road.x + side.x, road.z + side.z) + 0.3, road.z + side.z))
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(hero.global_position) < b.distance_to(hero.global_position))
	return places[0]


func _wake_up() -> void:
	is_down = false
	health = MOST
	_since_hurt = 100.0
	_falling = 0.0
	var is_busted := down_text == "BUSTED"
	var bill := mini(money / (5 if is_busted else 10), 2000 if is_busted else 500)
	money -= bill
	hero.get_up(_refuge())
	if is_busted:
		message.emit("You are free again. The fine was Rs %d." % bill)
		touch()
		return
	message.emit("You were helped. The doctor took Rs %d." % bill if bill else "You were helped.")
	touch()
