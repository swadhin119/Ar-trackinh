class_name Airfield
extends Node3D
## The aeroplanes of the airport. They stand there while the player is near, and come back to their places when
## they were left behind or destroyed.

const NEAR := 900.0
const FAR := 1000.0
## Kind (see Airplane.KINDS), place, turn.
const SPOTS: Array[Array] = [
	[0, Vector3(970.0, 0.0, 720.0), PI / 2.0], [1, Vector3(1570.0, 0.0, 474.0), 0.0], [2, Vector3(1640.0, 0.0, 480.0), 0.0],
	[0, Vector3(1190.0, 0.0, 543.0), PI], [0, Vector3(1270.0, 0.0, 543.0), PI], [0, Vector3(1430.0, 0.0, 543.0), PI],
]

var planes: Array[Airplane] = []  # null: not here now

var _hero: Hero
var _next := 0.0
var _is_asked := false


func _ready() -> void:
	planes.resize(SPOTS.size())


static func spot(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, SPOTS[i][2]), SPOTS[i][1] + Vector3.UP * (Lands.AIRPORT.y + 0.05))


func _physics_process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.2
	if _hero == null:
		_hero = get_tree().get_first_node_in_group(&"player")
	var here := _hero.global_position
	var away := here.distance_to(Lands.AIRPORT)
	if away < NEAR + 200.0 and not _is_asked:
		_is_asked = true
		for kind in Airplane.KINDS:
			ResourceLoader.load_threaded_request(kind.file)
	# The one on the runway makes room for whoever comes in to land.
	var garage: Garage = get_tree().get_first_node_in_group(&"garage")
	var is_clear := garage.flown is Airplane and garage.flown.height > 20.0
	if is_clear and planes[0] and planes[0].driver == null and planes[0].freeze and planes[0].global_position.distance_to(spot(0).origin) < 5.0:
		planes[0].queue_free()
		planes[0] = null
	for i in planes.size():
		var plane := planes[i]
		if plane == null:
			if away < NEAR and _is_free(i) and not (i == 0 and garage.flown is Airplane):
				_add(i)
				return  # one at a time
			continue
		if plane.driver:
			continue
		var moved := plane.global_position.distance_to(spot(i).origin) > 30.0 or plane.broken
		var left := plane.global_position.distance_to(here)
		if plane.broken and plane.wrecked_for > Airplane.CLEANED_AFTER and left > 40.0 or away > FAR and (not moved or left > 500.0) or moved and left > 1200.0:
			plane.queue_free()
			planes[i] = null


## Nothing in the way, such as another aeroplane.
func _is_free(i: int) -> bool:
	if ResourceLoader.load_threaded_get_status(Airplane.KINDS[SPOTS[i][0]].file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	return planes.all(func(other: Airplane) -> bool: return other == null or other.global_position.distance_to(spot(i).origin) > 45.0)


func _add(i: int) -> void:
	var plane := Airplane.create(SPOTS[i][0])
	add_child(plane)
	plane.place(spot(i))
	plane.night = (get_tree().get_first_node_in_group(&"day_night") as DayNight).night_amount()
	plane.message.connect((get_tree().get_first_node_in_group(&"garage") as Garage).message.emit)
	planes[i] = plane
