class_name ParkedCars
extends Node3D
## Cars that stand along the streets of the cities. Where they stand is always the same; only those around the player
## are shown, all with a few draw calls. They become real cars as soon as he comes up to one.

const COUNTS: Array[int] = [12, 20, 30, 42]
const REACH := 95.0  # metres
const NEAR := 26.0  # up to here the better model
const GAP := 7.4  # from one place to the next
const TAKEN := 0.62  # share of the places that are in use
const SIDE := 4.95  # from the middle of the street
const CORNER := 15.0  # free before a crossing
const REAL_AT := 13.0  # so near one sees that the others are simple
const REAL_UNTIL := 19.0
const REAL := 3  # as many at once
const SLOW := 12.0  # m/s; who is faster does not see it
const SOLID := 10  # as many are solid at once
const SOLID_AT := 45.0

class Place:
	var at := Transform3D.IDENTITY
	var look := 0
	var tint := 0
	var known := 0  # 0: not looked yet, 1: free, -1: something else stands here

var traffic: Traffic
var hero: Hero

var _cities := {}  # Road loop -> Array[Place]
var _near: Array[MultiMeshInstance3D] = []
var _far: Array[MultiMeshInstance3D] = []
var _kinds := PackedInt32Array()  # which model of the traffic each of them is
var _is_ready := false
var _shade := MultiMeshInstance3D.new()
var _boxes: Array[CollisionShape3D] = []
var _body := StaticBody3D.new()
var _next := 0.0
var _empty := {}  # Place -> the ride it has become, or null when that is gone
var _terrain: Terrain
var _lamps := PackedVector2Array()
## For tests: the places shown now.
var shown: Array[Place] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	add_child(_body)
	for i in SOLID:
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.disabled = true
		_body.add_child(box)
		_boxes.append(box)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.9, 5.9)
	plane.material = _soft()
	_shade = _add_many(plane)
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var data := Terrain.load_floats(Lands.DIR + "lamps.bin")
	for i in range(0, data.size(), 4):
		_lamps.append(Vector2(data[i], data[i + 2]))


func _soft() -> StandardMaterial3D:
	var fade := Gradient.new()
	fade.set_color(0, Color(0, 0, 0, 0.8))
	fade.set_color(1, Color(0, 0, 0, 0))
	fade.add_point(0.55, Color(0, 0, 0, 0.62))
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.fill = GradientTexture2D.FILL_SQUARE
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = spot
	return look


func _add_many(mesh: Mesh) -> MultiMeshInstance3D:
	var part := MultiMeshInstance3D.new()
	part.multimesh = MultiMesh.new()
	part.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	part.multimesh.use_colors = true  # white: without them OpenGL takes black
	part.multimesh.use_custom_data = true
	part.multimesh.mesh = mesh
	part.multimesh.instance_count = COUNTS[-1]
	for i in COUNTS[-1]:
		part.multimesh.set_instance_color(i, Color.WHITE)
	part.multimesh.visible_instance_count = 0
	add_child(part)
	return part


## Both simple models of every kind of car that the traffic has, see tools/bake_parked.gd.
func _add_models() -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://vehicles/parked.gdshader")
	for i in traffic._models.size():
		var file := "res://cars/%s_parked" % traffic._names[i]
		if not ResourceLoader.exists(file + ".res"):
			continue
		_kinds.append(i)
		_near.append(_add_many(load(file + ".res")))
		_far.append(_add_many(load(file + "_far.res")))
		_near[-1].material_override = look
		_far[-1].material_override = look
		_far[-1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_is_ready = true


## Which city somebody is in: the loop of its traffic, or -1.
func city_of(place: Vector3) -> int:
	if City.distance(place) < 40.0:
		return Road.KATA_NAGAR
	if place.x < Terrain.HALF:
		return -1
	if Lands.city_distance(place.x, place.z) < 40.0:
		return Road.SAGAR
	return Road.MADRID if Road.loop_of(Road.nearest_s(place)) == Road.MADRID else -1


func _places(city: int) -> Array:
	if _cities.has(city):
		return _cities[city]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + city
	var found: Array[Place] = []
	var add := func(at: Vector3, along: Vector3) -> void:
		for side: float in [-1.0, 1.0]:
			var place := Place.new()
			place.look = rng.randi()
			place.tint = rng.randi() % Traffic.COLORS.size()
			var is_used := rng.randf() < TAKEN
			var ahead := -along * side  # they stand as they drive, on the left
			var spot := at + along.cross(Vector3.UP) * SIDE * side
			spot += ahead * rng.randf_range(-0.7, 0.7)
			spot.y = _terrain.height_at(spot.x, spot.z)
			for lamp in _lamps:
				is_used = is_used and lamp.distance_squared_to(Vector2(spot.x, spot.z)) > 12.0
			place.at = Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)), spot)
			if is_used:
				found.append(place)
	if city == Road.MADRID:
		var each := int(GAP / Road.step(Road.MADRID * Road.CITY)) + 1
		for i in range(0, Road.count(Road.MADRID), each):
			add.call(Road.point(Road.MADRID * Road.CITY + i), Road.direction(Road.MADRID * Road.CITY + i))
	else:
		var from := Vector2(City.AREA.position)
		var to := Vector2(City.AREA.end)
		var first := Vector2(fposmod(City.CROSSING.x - from.x, City.BLOCK) + from.x, fposmod(City.CROSSING.y - from.y, City.BLOCK) + from.y)
		var pitch := City.BLOCK
		if city == Road.SAGAR:
			from = Vector2(Lands.south(Lands.South.CITY_LEFT), Lands.south(Lands.South.CITY_BACK))
			to = Vector2(Lands.south(Lands.South.CITY_RIGHT), Lands.south(Lands.South.CITY_FRONT))
			first = from
			pitch = 65.0
		for x in range(int(first.x), int(to.x) + 1, int(pitch)):
			for z in range(int(first.y), int(to.y) + 1, int(pitch)):
				var k := CORNER
				while k < pitch - CORNER + 0.1:
					if x + pitch <= to.x + 1.0:
						add.call(Vector3(x + k, 0.0, z), Vector3.RIGHT)
					if z + pitch <= to.y + 1.0:
						add.call(Vector3(x, 0.0, z + k), Vector3.BACK)
					k += GAP
	_cities[city] = found
	return found


func _physics_process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.25
	if not _is_ready:
		if traffic._thread:
			return
		_add_models()
	refresh()


func refresh() -> void:
	var garage: Garage = get_tree().get_first_node_in_group(&"garage")
	var ride: Node3D = garage.ride() if garage else null
	var here := ride.global_position if ride else hero.global_position
	var city := city_of(here) if traffic.count < 0 and _near else -1
	shown.clear()
	if city >= 0:
		_give_back(here)
		var close: Array[Array] = []
		for place: Place in _places(city):
			var away := place.at.origin.distance_squared_to(here)
			if away < REACH * REACH and place.known >= 0 and not _empty.has(place):
				close.append([away, place])
		close.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var most := ceili(COUNTS[Graphics.values.detail] * Graphics.bustle())
		for each in close:
			if shown.size() >= most:
				break
			var place: Place = each[1]
			if place.known == 0:
				place.known = 1 if _is_free(place) else -1
			if place.known > 0 and not _is_in_use(place):
				shown.append(place)
		var real := _empty.values().filter(func(each: Traffic.Ride) -> bool: return each != null).size()
		var is_slow := ride == null or ride is Car and absf((ride as Car).speed) < SLOW
		if shown and is_slow and real < REAL and shown[0].at.origin.distance_to(here) < REAL_AT:
			_make_real(shown.pop_front())
	_draw_all(here)


## Nothing else may stand there.
func _is_free(place: Place) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	(query.shape as BoxShape3D).size = Vector3(2.3, 1.2, 5.4)
	query.transform = place.at.translated(Vector3.UP * 1.1)
	query.collision_mask = 1
	query.exclude = [_body.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## A real car stands there, the player's own for example.
func _is_in_use(place: Place) -> bool:
	for car: Car in get_tree().get_nodes_in_group(&"cars"):
		if car.global_position.distance_squared_to(place.at.origin) < 12.0 and absf(car.speed) < 1.0 and not car.autopilot:
			return true
	return false


func _model_of(place: Place) -> int:
	return place.look % _near.size()


func _make_real(place: Place) -> void:
	_empty[place] = traffic.add_parked(_kinds[_model_of(place)], place.tint, place.at)


## Those that nobody has touched become part of the scenery again.
func _give_back(here: Vector3) -> void:
	for place: Place in _empty.keys():
		var ride: Traffic.Ride = _empty[place]
		var away := place.at.origin.distance_to(here)
		if ride and not traffic.holds(ride):
			_empty[place] = null
			ride = null
		if ride and away > REAL_UNTIL and ride.car.driver == null and ride.car.global_position.distance_to(place.at.origin) < 0.6 and not ride.car.is_wrecked and not ride.car.is_damaged():
			traffic.take_back(ride)
			_empty.erase(place)
		elif ride == null and away > REACH + 30.0:
			_empty.erase(place)


func _draw_all(here: Vector3) -> void:
	var used_near := PackedInt32Array()
	var used_far := PackedInt32Array()
	used_near.resize(_near.size())
	used_far.resize(_near.size())
	for i in shown.size():
		var place := shown[i]
		var kind := _model_of(place)
		var is_near := place.at.origin.distance_squared_to(here) < NEAR * NEAR
		var used := used_near if is_near else used_far
		var many := (_near if is_near else _far)[kind].multimesh
		many.set_instance_transform(used[kind], place.at)
		many.set_instance_custom_data(used[kind], Traffic.COLORS[place.tint].srgb_to_linear())
		used[kind] += 1
		if is_near:
			used_near = used
		else:
			used_far = used
		_shade.multimesh.set_instance_transform(i, place.at.translated(Vector3.UP * 0.04))
	for i in _near.size():
		_near[i].multimesh.visible_instance_count = used_near[i]
		_far[i].multimesh.visible_instance_count = used_far[i]
		_near[i].visible = used_near[i] > 0
		_far[i].visible = used_far[i] > 0
	_shade.multimesh.visible_instance_count = shown.size()
	_shade.visible = not shown.is_empty()
	for i in SOLID:
		var is_solid := i < shown.size() and shown[i].at.origin.distance_squared_to(here) < SOLID_AT * SOLID_AT
		_boxes[i].disabled = not is_solid
		if is_solid:
			var size: Vector3 = traffic._models[_kinds[_model_of(shown[i])]].size
			(_boxes[i].shape as BoxShape3D).size = size
			_boxes[i].global_transform = shown[i].at.translated(Vector3.UP * size.y / 2.0)
