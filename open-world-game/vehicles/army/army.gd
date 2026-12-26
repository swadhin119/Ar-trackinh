class_name Army
extends Node3D
## The jeeps, rocket launchers and the tank of the military base, and the coach at the airport. They stand where they stood in the original model
## (tools/import_army.py) and are only there while the player is near, or as long as he uses one.

const DIR := "res://vehicles/army/"
const KINDS: Array[String] = ["jeep", "launcher", "tank"]
## The coach in front of the airport. Its licence keeps it out of the public files; without it nothing stands there.
const COACH := "res://cars/scania_touring.glb"
const COACH_SPOT := Vector3(1236.0, Lands.AIRPORT.y, 424.0)
const NEAR := 400.0
const FAR := 460.0
const LEFT := 25.0  # farther than this from its place it was moved, and stays where it is while he is near

var vehicles: Array[Car] = []  # null: not here now

var _places: PackedFloat32Array
var _next := 0.0
var _hero: Hero


func _ready() -> void:
	add_to_group(&"army")
	_places = Terrain.load_floats(DIR + "places.bin")
	vehicles.resize(_places.size() / 4 + int(ResourceLoader.exists(COACH.get_basename() + ".res")))


## Kind of vehicle -> its model, for friends' games too. Null for other cars.
static func model_of(kind: String) -> CarModel:
	return CarModel.ready_made(DIR + kind + ".glb") if kind in KINDS else null


static func make(kind: String) -> Car:
	var car: Car = Tank.new() if kind == "tank" else (Launcher.new() if kind == "launcher" else Car.new())
	car.model = model_of(kind)
	car.source = DIR + kind + ".glb"
	car.sturdy = {"jeep": 0.3, "launcher": 0.5, "tank": 1.0}[kind]
	car._build()
	return car


func spot(i: int) -> Transform3D:
	if i * 4 >= _places.size():
		return Transform3D(Basis(Vector3.UP, PI / 2.0), COACH_SPOT)
	var at := MilitaryBase.middle() + Vector3(_places[i * 4 + 1], MilitaryBase.RISE, _places[i * 4 + 2])
	return Transform3D(Basis(Vector3.UP, _places[i * 4 + 3]), at)


func _physics_process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.12
	if _hero == null:
		_hero = get_tree().get_first_node_in_group(&"player")
	for i in vehicles.size():
		var car := vehicles[i]
		var away := _hero.global_position.distance_to(MilitaryBase.middle() if i * 4 < _places.size() else COACH_SPOT)
		if car == null:
			if away < NEAR:
				_add(i)
				return  # one at a time
			continue
		if car.driver:
			continue
		var moved := car.global_position.distance_to(spot(i).origin) > LEFT or car.is_wrecked
		if away > FAR and (not moved or car.global_position.distance_to(_hero.global_position) > 250.0):
			car.queue_free()
			vehicles[i] = null


func _add(i: int) -> void:
	var car: Car
	if i * 4 < _places.size():
		car = make(KINDS[int(_places[i * 4])])
	else:
		car = Car.new()
		car.model = CarModel.ready_made(COACH)
		car.source = COACH
		car._build()
	add_child(car)
	var there := spot(i)
	car.place(there.origin - Vector3.UP * 0.3, there.basis.get_euler().y)
	car.freeze = true
	car.night = (get_tree().get_first_node_in_group(&"day_night") as DayNight).night_amount()
	for blob: Node3D in car.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0
	vehicles[i] = car
