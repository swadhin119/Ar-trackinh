class_name Crowd
extends Node3D
## Everybody who is about: people on the roadsides near the player, soldiers at the base and bandits in their
## camps. Only a few at a time, made and taken away where one does not see it.

const CIVILIANS: Array[String] = ["arjun", "meera", "david", "sofia", "carlos", "grace"]
## Number of people on the road per level of detail (settings).
const COUNTS: Array[int] = [4, 7, 10, 13]
## And in the cities.
const CITY_COUNTS: Array[int] = [10, 17, 23, 30]
## There houses hide what comes and goes, so the people stay closer.
const CITY_CLOSER := 0.72
const CITY_SIDE := Vector2(6.9, 7.7)  # behind the parked cars
const PAIRS := 0.35  # so many walk with somebody
const FAR := 105.0
const NEW_FROM := 55.0  # in front of the camera
const NEW_BEHIND := 22.0
const SIDE := Vector2(4.7, 5.6)  # metres from the middle of the road
const POST_NEAR := 170.0
const POST_FAR := 230.0
const BACK_AFTER := 240.0  # seconds until a camp that was cleared fills up again
const REWARD := 1500  # for clearing a camp
const HIT_GAP := 0.5  # seconds
const FINE := 100  # for hurting somebody who did nothing

@export var hero: Hero
@export var garage: Garage
@export var life: Life

var terrain: Terrain
var walkers: Array[Person] = []
## {at, reach, bandits, weapons, people, left, cleared}
var posts: Array[Dictionary] = []

var _hit_at := -10.0
var _asked := {}
var _next := 0.0
var _beat := 0
var _closer := 1.0
var _count := -1  # for tests


func _ready() -> void:
	add_to_group(&"crowd")
	terrain = get_tree().get_first_node_in_group(&"terrain")
	(get_tree().get_first_node_in_group(&"combat") as Combat).noise.connect(_hear)
	var base := MilitaryBase.middle()
	_add_post("the base", base + Vector3(-30.0, 0.0, 2.0), 9.0, false, ["rifle", "rifle"])
	_add_post("the base", base + Vector3(22.0, 0.0, 2.0), 8.0, false, ["rifle", "lmg"])
	_add_post("the bandit camp", Lands.camp(), 13.0, true, ["smg", "rifle", "smg", "lmg", "rifle", "pistol", "sniper"])
	for place: Array in HIDEOUTS:
		_add_post(place[0], Vector3(place[1].x, 0.0, place[1].y), 9.0, true, place[2])
	_add_crates()


## Crates that fill up again: at home, the base, the camp, the airport, the jungle village
## and every hideout.
func _add_crates() -> void:
	for place: Array in HIDEOUTS:
		var there: Vector2 = place[1]
		for k in 3:
			var at := there + Vector2(1.4, 0.0).rotated(k * 2.2)
			Pickup.crate(self, Vector3(at.x, terrain.height_at(at.x, at.y), at.y), [{ammo = {pistol = 24, smg = 64, rifle = 60, lmg = 60}}, {money = 400}, {grenades = 2, health = 50}][k])
	var base := MilitaryBase.middle()
	var rounds := {pistol = 24, smg = 64, rifle = 60, lmg = 60, sniper = 10}
	for crate: Array in [[Vector2(4.6, 6.5), {ammo = rounds, health = 50}], [Vector2(base.x + 26.0, base.z + 8.5), {ammo = rounds, grenades = 3}], [Vector2(base.x + 27.5, base.z + 8.5), {weapon = "rifle"}],
			[Vector2(Lands.camp().x + 4.0, Lands.camp().z - 3.0), {ammo = rounds, money = 600, grenades = 2}], [Vector2(1296.0, 426.0), {ammo = rounds, health = 100}], [Vector2(2465.0, 628.0), {ammo = rounds, health = 100}]]:
		var at: Vector2 = crate[0]
		Pickup.crate(self, Vector3(at.x, terrain.height_at(at.x, at.y) + (MilitaryBase.RISE if at.x < 500.0 and at.x > 100.0 else 0.0), at.y), crate[1])


## More bandits: name, x and z, weapons.
const HIDEOUTS: Array[Array] = [
	["the hill gang", Vector2(-477.0, 201.0), ["pistol", "smg", "pistol"]],
	["the desert gang", Vector2(2350.0, -330.0), ["smg", "rifle", "pistol", "smg"]],
	["the highway gang", Vector2(1640.0, 330.0), ["pistol", "smg", "rifle"]],
	["the beach gang", Vector2(1010.0, 2325.0), ["pistol", "smg", "pistol", "rifle"]],
	["the snow gang", Vector2(2420.0, 1560.0), ["rifle", "smg", "sniper"]],
]


func _add_post(title: String, at: Vector3, reach: float, bandits: bool, weapons: Array) -> Dictionary:
	posts.append({title = title, at = at, reach = reach, bandits = bandits, weapons = weapons, people = [] as Array[Fighter], is_here = false, back = 0.0,
			look = "bandit" if bandits else "soldier", health = 70.0 if bandits else 110.0, crime = &"soldier", floor = false})
	return posts[-1]


## However many shoot at the hero, they hit him only so often.
func may_hit() -> bool:
	if _hit_at + HIT_GAP > Engine.get_physics_frames() / float(Engine.physics_ticks_per_second):
		return false
	_hit_at = Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	return true


# ---------------------------------------------------------------- coming and going

func _physics_process(delta: float) -> void:
	_beat += 1
	if _beat % 6 == 0:
		_run_over()
	for post in posts:
		post.back = maxf(post.back - delta, 0.0)
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.25
	var place := hero.global_position
	for i in range(walkers.size() - 1, -1, -1):
		var person := walkers[i]
		if person.global_position.distance_to(place) > FAR * (_closer + 0.1) or person.down_for > Person.STAYS and not _is_seen(person.global_position):
			person.queue_free()
			walkers.remove_at(i)
	_closer = CITY_CLOSER if Traffic.is_city(place) else 1.0
	if walkers.size() < wanted(place):
		_add_walker(place)
	for post in posts:
		_keep_post(post, place)


## How many should be about here: more in towns than out in the country.
func wanted(place: Vector3) -> int:
	if _count >= 0:
		return _count
	var most := ceili(COUNTS[Graphics.values.detail] * Graphics.bustle())
	var s := Road.nearest_s(place)
	if Road.flat(Road.point(s)).distance_to(Road.flat(place)) > 70.0 or MilitaryBase.contains(place):
		return 0
	var loop := Road.loop_of(s)
	if Traffic.is_city(place):
		return ceili(CITY_COUNTS[Graphics.values.detail] * Graphics.bustle())
	if loop == Road.DESERT:
		return most / 4
	for village: Village in get_tree().get_nodes_in_group(&"village"):
		for i in range(0, village.places.size(), Village.FLOATS):
			if Vector2(village.places[i] - place.x, village.places[i + 2] - place.z).length_squared() < 8100.0:
				return most * 3 / 4
	return most / 4


## The scene of somebody, or null while it is still being read.
func _scene(name: String) -> PackedScene:
	if Person.scenes.has(name):
		return Person.scenes[name]
	var file := Person.DIR + name + ".glb"
	if not _asked.has(name):
		_asked[name] = true
		ResourceLoader.load_threaded_request(file)
	if ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return null
	Person.scenes[name] = ResourceLoader.load_threaded_get(file)
	return Person.scenes[name]


func _is_seen(where: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and (where - camera.global_position).normalized().dot(-camera.global_basis.z) > 0.35


func _add_walker(place: Vector3) -> void:
	# Whoever is about least often.
	var used := {}
	for person in walkers:
		used[person.kind] = used.get(person.kind, 0) + 1
	var pick := CIVILIANS[randi() % CIVILIANS.size()]
	for name in CIVILIANS:
		if used.get(name, 0) < used.get(pick, 0):
			pick = name
	if _scene(pick) == null:
		return
	var ways := Road.ways_near(place)
	var here: int = ways[randi() % ways.size()]
	var far := FAR * _closer
	var step := Road.step(here)
	for attempt in 8:
		var s := Road.around(here + randf_range(NEW_BEHIND, far - 12.0) / step * (1.0 if randf() < 0.5 else -1.0))
		var side := (randf_range(SIDE.x, SIDE.y) if _closer == 1.0 else randf_range(CITY_SIDE.x, CITY_SIDE.y)) * (1.0 if randf() < 0.5 else -1.0)
		var at := Road.at(s, side)
		var away := at.distance_to(place)
		if away > far - 6.0 or away < (NEW_FROM * _closer if _is_seen(at) else NEW_BEHIND) or not _is_clear(s, side):
			continue
		if walkers.any(func(other: Person) -> bool: return other.global_position.distance_squared_to(at) < 9.0):
			continue
		var person := _put(pick, s, side, 1.0 if randf() < 0.5 else -1.0)
		if _closer < 1.0 and randf() < PAIRS and _count < 0:
			var other := CIVILIANS[randi() % CIVILIANS.size()]
			if _scene(other):
				_put(other, s, side - signf(side) * 0.75, person.way).keep_with(person)
		return


func _put(name: String, s: float, side: float, way: float) -> Person:
	var person := Person.create(name)
	person.crowd = self
	person.s = s
	person.side = side
	person.way = way
	add_child(person)
	var ahead := Road.heading(s) * way
	person.place(Road.at(s, side), atan2(ahead.x, ahead.z))
	walkers.append(person)
	return person


## Nothing stands on the roadside for some metres. The road itself may be a bridge, with rails there.
func _is_clear(s: float, side: float) -> bool:
	var space := get_world_3d().direct_space_state
	var up := Vector3.UP * 1.1
	for k in 3:
		var a := Road.at(s + (k - 1.5) * 4.0, side) + up
		var b := Road.at(s + (k - 0.5) * 4.0, side) + up
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 3)):
			return false
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Road.at(s, side) + up, Road.at(s, side) - up * 2.0, 1))
	return not down.is_empty() and down.normal.y > 0.8


func _keep_post(post: Dictionary, place: Vector3) -> void:
	var at: Vector3 = post.at
	var away := Vector2(at.x - place.x, at.z - place.z).length()
	if post.is_here and away > POST_FAR:
		post.is_here = false
		for person: Fighter in post.people:
			if is_instance_valid(person):
				person.queue_free()
		post.people.clear()
	elif not post.is_here and away < POST_NEAR and post.back <= 0.0:
		var name: String = post.look
		if _scene(name) == null:
			return
		post.is_here = true
		if not post.floor:  # something else than the ground
			at.y = terrain.height_at(at.x, at.z)
			post.at = at
		for id: String in post.weapons:
			var person := Fighter.new()
			person._build(name)
			person.crowd = self
			person.is_bandit = post.bandits
			person.home = at
			person.reach = post.reach
			person.health = post.health
			add_child(person)
			person.arm(id)
			var spot := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.0) * float(post.reach)
			var there := at + Vector3(spot.x, 0.0, spot.y)
			if not post.floor:
				there.y = terrain.height_at(there.x, there.z)
			person.place(there, randf() * TAU)
			post.people.append(person)
	elif post.is_here:
		for i in range(post.people.size() - 1, -1, -1):
			var person: Fighter = post.people[i]
			if person.down_for > Person.STAYS and not _is_seen(person.global_position):
				person.queue_free()
				post.people.remove_at(i)


# ---------------------------------------------------------------- what happens to them

func _hear(where: Vector3, reach: float, by: Node3D) -> void:
	for person in walkers:
		if person.global_position.distance_to(where) < reach * 0.6:
			person.scare(where)
	if by is Fighter:
		return
	for post in posts:
		for person: Fighter in post.people:
			if post.bandits and person.global_position.distance_to(where) < reach:
				person.scare()


## Cars that go fast knock down whoever is in front of them.
func _run_over() -> void:
	var car := garage.driven
	if car == null or absf(car.speed) < 4.0:
		return
	var inverse := car.global_transform.affine_inverse()
	var half := car.model.size / 2.0
	for person: Person in get_tree().get_nodes_in_group(&"persons"):
		if person.is_down():
			continue
		var local := inverse * person.global_position
		if absf(local.x) < half.x + 0.25 and absf(local.z) < half.z + 0.3 + absf(car.speed) * 0.05 and absf(local.y) < 2.0:
			person.hurt(absf(car.speed) * 14.0, hero)
			(get_tree().get_first_node_in_group(&"combat") as Combat).play("hit", person.global_position + Vector3.UP)


## Somebody went down.
func fell(person: Person, by: Node3D) -> void:
	var mine := by == hero or by != null and by == garage.ride()
	if not mine:
		return
	var wanted: Wanted = get_tree().get_first_node_in_group(&"wanted")
	if person is Officer:
		if wanted:
			wanted.crime(&"police")
		return
	if not person is Fighter:
		if wanted:
			wanted.crime(&"kill")
		life.earn(-mini(FINE, life.money), "That was an innocent person: fine Rs %d." % FINE)
		return
	var fighter := person as Fighter
	for post in posts:
		if fighter not in post.people:
			continue
		if not post.bandits:
			for other: Fighter in post.people:
				other.alarm()
			life.earn(-mini(FINE, life.money), "Do not attack %s: fine Rs %d." % ["guards" if post.look == "police" else "soldiers", FINE])
			if wanted:
				wanted.crime(post.crime)
			return
		Pickup.drop(self, fighter.global_position, fighter.weapon.id)
		if post.people.all(func(other: Fighter) -> bool: return other.is_down()):
			post.back = BACK_AFTER
			life.earn(REWARD, "You cleared %s! Reward Rs %d" % [post.title, REWARD])
