class_name Road
extends RefCounted
## The ring road as a line of points about 2 m apart. Places on it are given by `s`, the number of
## points along the line (with a fraction), and `side`, the metres to the right of its middle.

const PATH := "res://world/terrain/road.bin"
const HALF_WIDTH := 3.6
## Middle of a lane. People drive on the left.
const LANE := 1.85

static var _points: PackedVector3Array
static var _step := 0.0


static func _load() -> void:
	var data := Terrain.load_floats(PATH)
	for i in range(0, data.size(), 3):
		_points.append(Vector3(data[i], data[i + 1], data[i + 2]))
	for i in _points.size():
		_step += _points[i].distance_to(_points[(i + 1) % _points.size()]) / _points.size()


static func count() -> int:
	if _points.is_empty():
		_load()
	return _points.size()


## Metres between two points.
static func step() -> float:
	count()
	return _step


static func point(i: int) -> Vector3:
	return _points[posmod(i, count())]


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


## Signed way from one place to another, the short way round, in metres.
static func way(from: float, to: float) -> float:
	var n := float(count())
	return (fposmod(to - from + n / 2.0, n) - n / 2.0) * _step


## (s, side) of a place. `near` is where it was a moment ago, or -1 to search the whole road.
static func locate(place: Vector3, near := -1.0) -> Vector2:
	var best := INF
	var found := 0
	var from := 0 if near < 0.0 else int(near) - 12
	for i in range(from, count() if near < 0.0 else from + 25):
		var away := flat(point(i)).distance_squared_to(flat(place))
		if away < best:
			best = away
			found = i
	if near >= 0.0 and best > 900.0:
		return locate(place)
	var along := direction(found)
	var offset := place - point(found)
	return Vector2(fposmod(found + offset.dot(along) / _step, count()), offset.dot(along.cross(Vector3.UP)))
