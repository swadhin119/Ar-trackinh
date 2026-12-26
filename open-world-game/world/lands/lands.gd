class_name Lands
extends StaticBody3D
## Everything beyond the tunnel: 3072 x 4096 m east of the valley: in the north an airport, Madrid, a desert and a
## jungle, in the south a city by the sea, a snowy mountain and an island. Made by tools/build_lands.py and build_south.py. What stands on it is brought by Region nodes, piece by piece.
## While the player is in one half of the world, the other is hidden, so that size costs nothing.

const DIR := "res://world/lands/"
const CORNER := Vector2(512.0, -1024.0)
const SIZE := Vector2(3072.0, 4096.0)
const STEP := 4.0
const COLUMNS := 769
const ROWS := 1025
const CHUNK := 256.0
## The origins of the models they are made of, as in tools/build_lands.py.
const MADRID := Vector3(1180.0, 13.0, -480.0)
const DESERT := Vector3(2750.0, 24.0, -520.0)
## As in tools/build_places.py.
const AIRPORT := Vector3(1300.0, 9.0, 600.0)
const JUNGLE := Vector3(2820.0, 19.0, 650.0)
## Mountains lie between north and south; from this side of these lines (z) one does not see the other half.
const NORTH_ENDS := 1420.0
const SOUTH_BEGINS := 620.0
const MIDDLE := 1024.0
const HALF_ROAD := 5.5  # this close to a road the ground stays as it is
const TILE := 256  # cells per side of a piece of the collision shape
const BORDER := 14.0
## West of this the lands are hidden from people on the ground, and east of `VALLEY_ENDS` the valley.
const LANDS_BEGIN := 345.0
const VALLEY_ENDS := 1150.0
## Up here one sees over the mountains between them.
const HIGH := 110.0
## Parts of the valley that cannot be seen from here. Others look after themselves.
const VALLEY: Array[NodePath] = [^"../Plants", ^"../Lake", ^"../River", ^"../Bridge", ^"../House", ^"../Garden", ^"../Path", ^"../StreetLamps", ^"../MountainRoad", ^"../Village"]

## They belong to the lands and are hidden with them.
const LANDS: Array[NodePath] = [^"../LandPlants", ^"../JunglePlants", ^"../LandLamps", ^"../LandVillage"]
const DESERT_FIRST := Road.DESERT * Road.CITY
const DECK := 52.3  # height of the bridge in the desert

enum Place {LAKE_X, LAKE_Z, LAKE_RADIUS, LAKE_LEVEL, RESERVOIR, RIVER, AIRPORT, CAMP_X, CAMP_Z, CAMP_Y, HUTS_X, HUTS_Z, HUTS_Y, TRAIL}

## Numbers of tools/build_south.py.
enum South {CITY_LEFT, CITY_RIGHT, CITY_BACK, CITY_FRONT, CITY_LEVEL, TOP_X, TOP_Z, TOP_Y, ISLAND_X, ISLAND_Z, ISLAND_REACH, BRIDGE_X, BRIDGE_Z, BRIDGE_END_X, BRIDGE_END_Z, RACE_X, RACE_Z, RACE_Y}
const SEA := 0.0  # its level
const SEA_FROM := 2050.0  # no other ground lies below its level south of this

static var _road: Image
static var _places: PackedFloat32Array
static var _south: PackedFloat32Array

var heights: PackedFloat32Array
var height_texture: ImageTexture
var material := ShaderMaterial.new()
## What the wet streets of the cities mirror.
var _skylines := {"sagar": preload("res://world/lands/skyline_sagar.webp"), "madrid": preload("res://world/lands/skyline_madrid.webp")}
var _skyline := ""

var _levels: Array[Array] = [[], [], []]
var _shown := Node3D.new()  # ground, water of the north
var _shown_south := Node3D.new()


static func place(which: Place) -> float:
	if _places.is_empty():
		_places = Terrain.load_floats(DIR + "places.bin")
	return _places[which]


static func south(which: South) -> float:
	if _south.is_empty():
		_south = Terrain.load_floats(DIR + "south.bin")
	return _south[which]


## Metres to Sagar City, 0 in it.
static func city_distance(x: float, z: float) -> float:
	return Vector2(maxf(maxf(south(South.CITY_LEFT) - x, x - south(South.CITY_RIGHT)), 0.0), maxf(maxf(south(South.CITY_BACK) - z, z - south(South.CITY_FRONT) - 30.0), 0.0)).length()


static func camp() -> Vector3:
	return Vector3(place(Place.CAMP_X), place(Place.CAMP_Y), place(Place.CAMP_Z))


static func huts() -> Vector3:
	return Vector3(place(Place.HUTS_X), place(Place.HUTS_Y), place(Place.HUTS_Z))


## All that is concrete at the airport: x, z, width, depth.
const APRON := Rect2(870.0, 404.0, 900.0, 339.0)


static func contains(where: Vector3) -> bool:
	return where.x > CORNER.x


static func road_image() -> Image:
	if _road == null:
		_road = Image.create_from_data(1536, 2048, false, Image.FORMAT_RGH, FileAccess.get_file_as_bytes(DIR + "road_distance.bin"))
	return _road


## Metres to the middle of the nearest paved road; 20 stands for all that is farther.
static func road_distance(x: float, z: float) -> float:
	var at := (Vector2(x, z) - CORNER) / 2.0
	return absf(road_image().get_pixel(clampi(int(at.x), 0, 1535), clampi(int(at.y), 0, 2047)).r)


## The same, but exact between the points of the map, which are 2 m apart.
static func way_distance(x: float, z: float) -> float:
	var at := (Vector2(x, z) - CORNER) / 2.0 - Vector2(0.5, 0.5)
	var i := clampi(int(at.x), 0, 1534)
	var j := clampi(int(at.y), 0, 2046)
	var u := clampf(at.x - i, 0.0, 1.0)
	var v := clampf(at.y - j, 0.0, 1.0)
	var image := road_image()
	return lerpf(lerpf(absf(image.get_pixel(i, j).r), absf(image.get_pixel(i + 1, j).r), u), lerpf(absf(image.get_pixel(i, j + 1).r), absf(image.get_pixel(i + 1, j + 1).r), u), v)


## Is a place on one of the roads that are not on the ground, which the map of the roads does not know: in the tunnel,
## on the bridges over the canyon and to the island?
static func carries(place: Vector3) -> bool:
	for lane in _lanes():
		if place.y < lane.low or place.y > lane.high or not lane.around.has_point(Vector2(place.x, place.z)):
			continue
		var line: PackedVector2Array = lane.line
		for i in line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(Vector2(place.x, place.z), line[i], line[i + 1]).distance_squared_to(Vector2(place.x, place.z)) < lane.half * lane.half:
				return true
	return false


static var _raised: Array[Dictionary] = []


static func _lanes() -> Array[Dictionary]:
	if _raised:
		return _raised
	var tunnel := Terrain.load_floats("res://world/terrain/tunnel.bin")
	var inside := PackedVector2Array()
	for i in range(2, tunnel.size(), 2):
		inside.append(Vector2(tunnel[i], tunnel[i + 1]))
	var desert := Terrain.load_floats(DIR + "nevada_road.bin")
	var deck := PackedVector2Array()
	for i in range(0, desert.size(), 3):
		if desert[i + 1] > DECK - 0.1:
			deck.append(Vector2(desert[i], desert[i + 2]))
	var sea := PackedVector2Array([Vector2(south(South.BRIDGE_X), south(South.BRIDGE_Z)), Vector2(south(South.BRIDGE_END_X), south(South.BRIDGE_END_Z))])
	for each: Array in [[inside, 6.5, tunnel[1] - 3.0, tunnel[1] + 6.0], [deck, 7.0, DECK - 2.0, DECK + 6.0], [sea, 6.0, 1.0, 40.0]]:
		var around := Rect2(each[0][0], Vector2.ZERO)
		for point: Vector2 in each[0]:
			around = around.expand(point)
		_raised.append({line = each[0], half = each[1], low = each[2], high = each[3], around = around.grow(each[1])})
	return _raised


func _enter_tree() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	heights = Terrain.load_floats(DIR + "heights.bin")
	_level_banks()
	height_texture = ImageTexture.create_from_image(
			Image.create_from_data(COLUMNS, ROWS, false, Image.FORMAT_RF, heights.to_byte_array()))
	material.shader = preload("res://world/lands/lands.gdshader")
	for parameter: Array in [[&"heights", height_texture], [&"road_distance", ImageTexture.create_from_image(road_image())],
			[&"normals", load(DIR + "normals.png")], [&"ground_map", load(DIR + "ground_map.png")],
			[&"grass", load("res://world/house/textures/grass.jpg")], [&"dirt", load("res://world/terrain/textures/dirt.jpg")],
			[&"asphalt", load("res://world/terrain/textures/asphalt.jpg")], [&"rock", load("res://world/terrain/textures/rock.jpg")]]:
		material.set_shader_parameter(parameter[0], parameter[1])
	_add_collision()
	_add_chunks()
	_add_tunnel()
	_add_deck()
	add_child(_shown)
	add_child(_shown_south)
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	terrain.lands = self


func _ready() -> void:
	_add_water(Vector2(place(Place.LAKE_X), place(Place.LAKE_Z)), Vector2.ONE * place(Place.LAKE_RADIUS) * 2.8, place(Place.LAKE_LEVEL))
	_add_water(Vector2(2730.0, -190.0), Vector2(560.0, 250.0), place(Place.RESERVOIR))
	_add_water(Vector2(2745.0, -660.0), Vector2(230.0, 720.0), place(Place.RIVER))
	_add_sea()
	var inside := Terrain.load_floats("res://world/terrain/tunnel.bin")
	for each: Array in [["tunnel", Vector3(inside[0], inside[1], 300.0), 420.0, 320.0], ["madrid", MADRID, 900.0, 900.0], ["nevada", DESERT, 1100.0, 330.0],
			["airport", AIRPORT, 1100.0, 300.0], ["jungle", JUNGLE, 800.0, 200.0],
			["sagar", Vector3(1820.0, 6.0, 2127.5), 2600.0, 300.0], ["castle", Vector3(1430.0, 0.0, 2452.0), 2600.0, 230.0], ["raceway", Vector3(south(South.RACE_X), south(South.RACE_Y), south(South.RACE_Z)), 900.0, 260.0], ["windmills", Vector3(2300.0, 20.0, 2000.0), 2600.0, 260.0]]:
		var region := Region.new()
		region.name = (each[0] as String).capitalize()
		region.file = each[0]
		region.position = each[1]
		region.load_at = each[2]
		region.near_view = each[3]
		add_child(region)


## Level ground for the banks.
func _level_banks() -> void:
	for place in BankSites.PLACES:
		var there := BankSites.stand(place)
		if not contains(there.origin):
			continue
		var at := (Vector2(there.origin.x, there.origin.z) - CORNER) / STEP
		for j in range(int(at.y) - 7, int(at.y) + 9):
			for i in range(int(at.x) - 7, int(at.x) + 9):
				var away := (Vector2(i, j) - at).length() * STEP
				var k := j * COLUMNS + i
				if road_distance(CORNER.x + i * STEP, CORNER.y + j * STEP) > HALF_ROAD:
					heights[k] = lerpf(there.origin.y - 0.05, heights[k], smoothstep(16.0, 27.0, away))


func height_at(x: float, z: float) -> float:
	# The airport is a slab of concrete with the ground sunk below it.
	if APRON.has_point(Vector2(x, z)):
		return AIRPORT.y
	var u := clampf((x - CORNER.x) / STEP, 0.0, COLUMNS - 1.001)
	var v := clampf((z - CORNER.y) / STEP, 0.0, ROWS - 1.001)
	var i := int(u) + int(v) * COLUMNS
	var fu := u - floorf(u)
	var fv := v - floorf(v)
	var b := heights[i + 1]
	var c := heights[i + COLUMNS]
	if fu + fv < 1.0:
		var a := heights[i]
		return a + (b - a) * fu + (c - a) * fv
	var d := heights[i + COLUMNS + 1]
	return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)


## Metres of water above the ground at a place, 0 on land.
func depth_at(x: float, z: float) -> float:
	return maxf(water_level(x, z) - height_at(x, z), 0.0)


## Height of the lake or river that is somewhere around a place, or -INF.
func water_level(x: float, z: float) -> float:
	var level := -INF
	if Vector2(x - place(Place.LAKE_X), z - place(Place.LAKE_Z)).length() < place(Place.LAKE_RADIUS) * 1.4:
		level = place(Place.LAKE_LEVEL)
	elif z > SEA_FROM:
		level = SEA
	elif absf(x - 2745.0) < 280.0 and z < -65.0:
		level = place(Place.RESERVOIR) if z > -330.0 else place(Place.RIVER)
	return level


func set_detail(near: float, far: float) -> void:
	var ends := [near * 1.25 + 60.0, far * 1.4 + 120.0, 0.0]
	for level in 3:
		for chunk: MeshInstance3D in _levels[level]:
			chunk.visibility_range_begin = 0.0 if level == 0 else ends[level - 1]
			chunk.visibility_range_end = ends[level]


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		show_for(camera.global_position)
		var city := "sagar" if camera.global_position.z > 900.0 else "madrid"
		if city != _skyline:
			_skyline = city
			material.set_shader_parameter(&"skyline", _skylines[city])


var _is_on := true


## Hides the half of the world that the mountains hide anyway.
func show_for(where: Vector3) -> void:
	var on := where.x > LANDS_BEGIN or where.y > HIGH
	_shown.visible = on and (where.z < NORTH_ENDS or where.y > HIGH)
	_shown_south.visible = on and (where.z > SOUTH_BEGINS or where.y > HIGH)
	if _is_on != on:
		_is_on = on
		for path in LANDS:
			(get_node(path) as Node3D).visible = on
	var valley := where.x < VALLEY_ENDS or where.y > HIGH and where.x < VALLEY_ENDS + 900.0
	var plants := get_node_or_null(VALLEY[0]) as Node3D
	if plants and plants.visible != valley:
		for path in VALLEY:
			var part := get_node_or_null(path) as Node3D
			if part:
				part.visible = valley
		(get_tree().get_first_node_in_group(&"terrain") as Terrain).show_ground(valley)


func _add_collision() -> void:
	# Below the airport's concrete only the picture of the ground is sunk. The solid ground is level, otherwise
	# cars would drive in under the edge.
	var solid := heights.duplicate()
	for j in range(int((404.0 - CORNER.y) / STEP), int((743.0 - CORNER.y) / STEP) + 1):
		for i in range(int((870.0 - CORNER.x) / STEP), int((1770.0 - CORNER.x) / STEP) + 1):
			if absf(solid[j * COLUMNS + i] - AIRPORT.y) < 0.6:
				solid[j * COLUMNS + i] = AIRPORT.y
	for tz in 4:
		for tx in 3:
			var part := PackedFloat32Array()
			for j in TILE + 1:
				var from := (tz * TILE + j) * COLUMNS + tx * TILE
				part.append_array(solid.slice(from, from + TILE + 1))
			for i in part.size():
				part[i] /= STEP
			var map := HeightMapShape3D.new()
			map.map_width = TILE + 1
			map.map_depth = TILE + 1
			map.map_data = part
			var shape := CollisionShape3D.new()
			shape.shape = map
			shape.scale = Vector3.ONE * STEP
			shape.position = Vector3(CORNER.x + (tx + 0.5) * TILE * STEP, 0.0, CORNER.y + (tz + 0.5) * TILE * STEP)
			add_child(shape)
	var end := CORNER + SIZE
	add_child(Terrain.make_border([
		AABB(Vector3(CORNER.x, -100.0, CORNER.y + BORDER - 4.0), Vector3(SIZE.x, 900.0, 4.0)),
		AABB(Vector3(CORNER.x, -100.0, end.y - BORDER), Vector3(SIZE.x, 900.0, 4.0)),
		AABB(Vector3(end.x - BORDER, -100.0, CORNER.y), Vector3(4.0, 900.0, SIZE.y)),
		AABB(Vector3(CORNER.x + BORDER - 4.0, -100.0, CORNER.y), Vector3(4.0, 900.0, -CORNER.y - Terrain.HALF)),
		AABB(Vector3(CORNER.x + BORDER - 4.0, -100.0, Terrain.HALF), Vector3(4.0, 900.0, end.y - Terrain.HALF))]))


func _add_chunks() -> void:
	var grids := [Terrain.make_grid(64, CHUNK), Terrain.make_grid(32, CHUNK), Terrain.make_grid(16, CHUNK)]
	var points := int(CHUNK / STEP)
	for cz in int(SIZE.y / CHUNK):
		for cx in int(SIZE.x / CHUNK):
			var low := INF
			var high := -INF
			for j in range(0, points + 1, 2):
				for i in range(0, points + 1, 2):
					var h := heights[(cz * points + j) * COLUMNS + cx * points + i]
					low = minf(low, h)
					high = maxf(high, h)
			for level in 3:
				var chunk := MeshInstance3D.new()
				chunk.mesh = grids[level]
				chunk.material_override = material
				chunk.position = Vector3(CORNER.x + cx * CHUNK, 0.0, CORNER.y + cz * CHUNK)
				chunk.custom_aabb = AABB(Vector3(0.0, low - 9.0, 0.0), Vector3(CHUNK, high - low + 18.0, CHUNK))
				chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_levels[level].append(chunk)
				(_shown if CORNER.y + cz * CHUNK < MIDDLE else _shown_south).add_child(chunk)
	set_detail(160.0, 340.0)


## The user's tunnel, in ground that tools/build_tunnel.py cut out, and the hill above it.
func _add_tunnel() -> void:
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	for half: Array in [["res://world/terrain/cap.bin", terrain.light_material], [DIR + "cap.bin", material]]:
		var data := Terrain.load_floats(half[0])
		var corners := PackedVector3Array()
		for i in range(0, data.size(), 3):
			corners.append(Vector3(data[i], data[i + 1], data[i + 2]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = corners
		var hill := ArrayMesh.new()
		hill.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var look: ShaderMaterial = half[1].duplicate()
		look.set_shader_parameter(&"is_lifted", false)
		var part := MeshInstance3D.new()
		part.mesh = hill
		part.material_override = look
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 700.0
		add_child(part)
		_add_faces(corners)
	var line := Terrain.load_floats("res://world/terrain/tunnel.bin")
	var last := line.size() - 2
	_add_portal(Vector3(line[2], line[1], line[3]), Vector3(line[2] - line[4], 0.0, line[3] - line[5]).normalized())
	_add_portal(Vector3(line[last], line[1], line[last + 1]), Vector3(line[last] - line[last - 2], 0.0, line[last + 1] - line[last - 1]).normalized())


## A wall of concrete around the mouth of the tunnel; `out` points away from the hill.
## `back`: how far its sides reach behind the wall.
func _add_portal(mouth: Vector3, out: Vector3, back := -9.0) -> void:
	const ARCH: Array[Vector2] = [Vector2(-8.0, 0.0), Vector2(-8.0, 3.6), Vector2(-6.8, 5.2), Vector2(-4.9, 6.4), Vector2(-2.4, 7.2), Vector2(0.0, 7.5),
			Vector2(2.4, 7.2), Vector2(4.9, 6.4), Vector2(6.8, 5.2), Vector2(8.0, 3.6), Vector2(8.0, 0.0)]
	const FRAME: Array[Vector2] = [Vector2(-16.0, -1.0), Vector2(-16.0, 3.6), Vector2(-15.0, 12.0), Vector2(-4.9, 12.6), Vector2(-2.4, 12.8), Vector2(0.0, 12.9),
			Vector2(2.4, 12.8), Vector2(4.9, 12.6), Vector2(15.0, 12.0), Vector2(16.0, 3.6), Vector2(16.0, -1.0)]
	var right := out.cross(Vector3.UP)
	var corners := PackedVector3Array()
	for i in ARCH.size() - 1:
		for strip: Array in [[ARCH[i], ARCH[i + 1], FRAME[i], FRAME[i + 1], 1.2, 1.2], [ARCH[i], ARCH[i + 1], ARCH[i], ARCH[i + 1], 1.2, -2.0], [FRAME[i], FRAME[i + 1], FRAME[i], FRAME[i + 1], 1.2, back]]:
			var p: Array[Vector3] = []
			for k in 4:
				p.append(mouth + right * strip[k].x + Vector3.UP * strip[k].y + out * (strip[4] if k < 2 else strip[5]))
			corners.append_array([p[0], p[1], p[2], p[1], p[3], p[2]])
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in corners:
		builder.add_vertex(corner)
	builder.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = builder.commit()
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.42, 0.41, 0.39)
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	concrete.uv1_triplanar = true
	concrete.uv1_scale = Vector3.ONE * 0.2
	concrete.albedo_texture = preload("res://world/house/textures/plaster.jpg")
	part.material_override = concrete
	part.visibility_range_end = 700.0
	add_child(part)
	_add_faces(corners)


## Between an end of the bridge, which is much wider, and the road. `first`: last point of the road on the bridge;
## `way`: where the road leads off; `left`, `right`: metres of bridge beside it.
func _add_approach(first: int, way: int, left: float, right: float) -> void:
	const ROWS_ := 17
	const ACROSS := 10
	var corners := PackedVector3Array()
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var before: Array[Vector3] = []
	for k in ROWS_:
		var step := k - 1
		var i := DESERT_FIRST + first + way * step
		var middle := Road.point(i)
		var across := Road.direction(i).cross(Vector3.UP).normalized()
		var wide := smoothstep(1.0, 0.0, maxf(step, 0.0) / (ROWS_ - 2.0))
		var row: Array[Vector3] = []
		for c in ACROSS + 1:
			var side := lerpf(-lerpf(4.2, left, wide), lerpf(4.2, right, wide), c / float(ACROSS))
			var corner := middle + across * side
			var ground := height_at(corner.x, corner.z)
			# A little higher than the ground, down into it at the last row.
			corner.y = DECK + 0.03 if step < 0 else (ground - 0.1 if k == ROWS_ - 1 else (maxf(ground, middle.y) if absf(side) < 4.0 else ground) + 0.14)
			row.append(corner)
			builder.set_uv(Vector2(side, step * 2.0))
			builder.set_normal(Vector3.UP)
			builder.add_vertex(corner)
			if c > 0 and before:
				var quad: Array[int] = [-ACROSS - 2, -1, -ACROSS - 1, -ACROSS - 1, -1, 0]
				if way < 0:
					quad.reverse()
				for index in quad:
					builder.add_index(k * (ACROSS + 1) + c + index)
				corners.append_array([before[c - 1], row[c - 1], before[c], before[c], row[c - 1], row[c]])
		before = row
	_add_road(builder.commit(), corners)


## The road over the big bridge of the desert, whose model has a gap.
func _add_deck() -> void:
	const HALF := 7.0
	var data := Terrain.load_floats(DIR + "nevada_road.bin")
	var middle := PackedVector3Array()
	for i in range(0, data.size(), 3):
		if data[i + 1] > DECK - 0.05:
			middle.append(Vector3(data[i], data[i + 1] + 0.06, data[i + 2]))
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := PackedVector3Array()
	var before: Array[Vector3] = []
	for i in middle.size():
		var way := (middle[mini(i + 1, middle.size() - 1)] - middle[maxi(i - 1, 0)]).normalized()
		var right := way.cross(Vector3.UP)
		var row: Array[Vector3] = [middle[i] - right * HALF, middle[i] + right * HALF]
		if before and middle[i].distance_to(middle[i - 1]) < 6.0:
			corners.append_array([before[0], row[0], before[1], before[1], row[0], row[1]])
		before = row
		for side in 2:
			builder.set_uv(Vector2(HALF * (side * 2 - 1), i * 2.0))
			builder.set_normal(Vector3.UP)
			builder.add_vertex(row[side])
		if i > 0 and middle[i].distance_to(middle[i - 1]) < 6.0:
			for k: int in [-2, 0, -1, -1, 0, 1]:
				builder.add_index(i * 2 + k)
	_add_road(builder.commit(), corners)
	_add_approach(53, -1, 10.6, 19.4)
	_add_approach(279, 1, 19.6, 10.4)


func _add_road(mesh: Mesh, corners: PackedVector3Array) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	var look := ShaderMaterial.new()
	look.shader = preload("res://world/lands/deck.gdshader")
	look.set_shader_parameter(&"asphalt", load("res://world/terrain/textures/asphalt.jpg"))
	part.material_override = look
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = 900.0
	add_child(part)
	_add_faces(corners)


func _add_faces(corners: PackedVector3Array) -> void:
	var faces := ConcavePolygonShape3D.new()
	faces.backface_collision = true
	faces.set_faces(corners)
	var shape := CollisionShape3D.new()
	shape.shape = faces
	add_child(shape)


## The sea goes on beyond the end of the ground.
func _add_sea() -> void:
	var sea := _add_water(Vector2(2048.0, 5050.0), Vector2(9000.0, 6000.0), SEA)
	sea.visibility_range_end = 0.0
	(sea.mesh as PlaneMesh).subdivide_width = 44
	(sea.mesh as PlaneMesh).subdivide_depth = 30
	(sea.material_override as ShaderMaterial).set_shader_parameter(&"open", 1.0)
	sea.reparent(_shown_south)


func _add_water(middle: Vector2, size: Vector2, level: float) -> MeshInstance3D:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	water.mesh = plane
	water.position = Vector3(middle.x, level, middle.y)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = preload("res://world/lake/water.gdshader")
	look.set_shader_parameter(&"heights", height_texture)
	look.set_shader_parameter(&"noise", preload("res://world/terrain/textures/clouds.png"))
	look.set_shader_parameter(&"level", level)
	look.set_shader_parameter(&"corner", CORNER)
	look.set_shader_parameter(&"cell", STEP)
	water.material_override = look
	water.visibility_range_end = 1500.0
	water.add_to_group(&"water")
	_shown.add_child(water)
	return water
