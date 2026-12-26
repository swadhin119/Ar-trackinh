class_name Road
extends RefCounted
## The roads that the traffic drives: the ring, the loop through Kata Nagar, the highway, Madrid, the
## desert, the south and the inner streets of Sagar City, each a closed line of points about 2 m apart. Places are given by `s`, the number of points
## along the line (with a fraction), and `side`, the metres to the right of its middle. The points of
## each loop start CITY after those of the one before.

const PATHS: Array[String] = ["res://world/terrain/road.bin", "res://world/city/road.bin", "res://world/lands/highway.bin", "res://world/lands/madrid_road.bin", "res://world/lands/nevada_road.bin", "res://world/lands/south_road.bin", "res://world/lands/sagar_road.bin"]
const CITY := 10000  # points of one loop at most
enum {RING, KATA_NAGAR, HIGHWAY, MADRID, DESERT, SOUTH, SAGAR}
const HALF_WIDTH := 3.6
## So far beside the asphalt the wheels of one side still roll on it.
const SHOULDER := 1.2
## Middle of a lane. People drive on the left.
const LANE := 1.85

static var _loops: Array[PackedVector3Array] = []
static var _steps: Array[float] = []
static var _distances: Image


static func _load() -> void:
	for path in PATHS:
		var points := PackedVector3Array()
		var data := Terrain.load_floats(path)
		for i in range(0, data.size(), 3):
			points.append(Vector3(data[i], data[i + 1], data[i + 2]))
		var length := 0.0
		for i in points.size():
			length += points[i].distance_to(points[(i + 1) % points.size()])
		_loops.append(points)
		_steps.append(length / points.size())


static func loop_of(s: float) -> int:
	return clampi(roundi(s / CITY), 0, PATHS.size() - 1)


static func count(loop := 0) -> int:
	if _loops.is_empty():
		_load()
	return _loops[loop].size()


## Metres between two points.
static func step(s := 0.0) -> float:
	count()
	return _steps[loop_of(s)]


## Brings `s` back into its loop.
static func around(s: float) -> float:
	var loop := loop_of(s)
	return loop * CITY + fposmod(s - loop * CITY, count(loop))


static func point(i: int) -> Vector3:
	var loop := loop_of(i)
	return _loops[loop][posmod(i - loop * CITY, count(loop))] if _loops else _first(i)


## Metres to the middle of the ring road or the mountain road, for every square metre.
static func distances() -> Image:
	if _distances == null:
		_distances = Image.create_from_data(1024, 1024, false, Image.FORMAT_RH, FileAccess.get_file_as_bytes(Terrain.DIR + "road_distance.bin"))
	return _distances


## Is a place on a road, on a bridge, in the tunnel or in the city?
static func is_paved(place: Vector3) -> bool:
	if City.distance(place) == 0.0 or Bridge.carries(place) or MilitaryBase.contains(place):
		return true
	if place.x > Terrain.HALF:
		return Lands.APRON.has_point(flat(place)) or Lands.way_distance(place.x, place.z) < HALF_WIDTH + SHOULDER or Lands.carries(place)
	return absf(distances().get_pixel(clampi(int(place.x + 512.0), 0, 1023), clampi(int(place.z + 512.0), 0, 1023)).r) < HALF_WIDTH + SHOULDER or Lands.carries(place)


static func _first(i: int) -> Vector3:
	_load()
	return point(i)


static func direction(i: int) -> Vector3:
	return (point(i + 1) - point(i - 1)).normalized()


static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func at(s: float, side: float) -> Vector3:
	var i := floori(s)
	return point(i).lerp(point(i + 1), s - i) + heading(s).cross(Vector3.UP).normalized() * side


static func heading(s: float) -> Vector3:
	var i := floori(s)
	return direction(i).lerp(direction(i + 1), s - i)


## Signed way from one place to another, the short way round, in metres. INF between different roads.
static func way(from: float, to: float) -> float:
	var loop := loop_of(from)
	if loop != loop_of(to):
		return INF
	var n := float(count(loop))
	return (fposmod(to - from + n / 2.0, n) - n / 2.0) * _steps[loop]


## The point that is nearest to a place, as `s`, of one loop or (-1) of all.
static func nearest_s(place: Vector3, only := -1) -> int:
	const LEAP := 16  # first every 16th point, then all around those that may win
	var here := flat(place)
	var least := INF
	var rough := {}
	for loop: int in (range(PATHS.size()) if only < 0 else [only]):
		for i in range(0, count(loop), LEAP):
			var away := flat(_loops[loop][i]).distance_to(here)
			rough[loop * CITY + i] = away
			least = minf(least, away)
	var best := INF
	var found := 0
	for i: int in rough:
		if rough[i] < least + LEAP * 2.2:
			for k in range(i - LEAP / 2, i + LEAP / 2 + 1):
				var s := int(around(k)) if k >= 0 else posmod(k, count(0))
				var away := flat(point(s)).distance_squared_to(here)
				if away < best:
					best = away
					found = s
	return found


## Where the roads pass that somebody at a place could see traffic and people on.
static func ways_near(place: Vector3) -> Array[int]:
	var found: Array[int] = [nearest_s(place)]
	var loop := loop_of(found[0])
	if loop >= SOUTH and Lands.city_distance(place.x, place.z) < 40.0:
		found.append(nearest_s(place, SAGAR if loop == SOUTH else SOUTH))
	return found


## (s, side) of a place. `near` is where it was a moment ago, or -1 to search all roads.
static func locate(place: Vector3, near := -1.0) -> Vector2:
	var found := 0
	if near < 0.0:
		found = nearest_s(place)
	else:
		var best := INF
		for i in range(int(near) - 12, int(near) + 13):
			var away := flat(point(i)).distance_squared_to(flat(place))
			if away < best:
				best = away
				found = i
		if best > 900.0:
			return locate(place)
	var along := direction(found)
	var offset := place - point(found)
	return Vector2(around(found + offset.dot(along) / step(found)), offset.dot(along.cross(Vector3.UP)))
