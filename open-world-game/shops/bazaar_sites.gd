class_name BazaarSites
extends RefCounted
## Where the rows of shops stand (see Bazaar).

## Point of the road, and on which side of it.
const SITES: Array[Dictionary] = [{s = 8, side = 1.0}, {s = 30332, side = -1.0}, {s = 20208, side = 1.0}, {s = 20476, side = -1.0}, {s = 51298, side = -1.0}]
const AWAY := 17.5  # metres from the middle of the road
const CELL := 6.5
const WIDTH := CELL * 4.0
const BACK := -5.0
const FRONT := 3.0

## Without the height of the ground; the front looks along +Z, to the road.
static var places: Array[Transform3D] = []

static var _inverse: Array[Transform3D] = []


## Somebody may have bought the land across from his house long ago: then the first row stands farther along the road.
static func find() -> Array[Transform3D]:
	if places:
		return places
	for site in SITES:
		places.append(_stand(site))
	var file := ConfigFile.new()
	file.load("user://land.cfg")
	for plot in file.get_sections():
		var at := [file.get_value(plot, "x", 0.0), file.get_value(plot, "z", 0.0)]
		if at[0] is float and at[1] is float and Vector2(at[0], at[1]).distance_to(Vector2(places[0].origin.x, places[0].origin.z)) < 30.0:
			places[0] = _stand({s = 724, side = 1.0})
			break
	for place in places:
		_inverse.append(place.affine_inverse())
	return places


static func _stand(site: Dictionary) -> Transform3D:
	var p := Road.point(site.s)
	var out: Vector3 = Road.direction(site.s).cross(Vector3.UP) * Vector3(1, 0, 1)
	out = out.normalized() * site.side
	return Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), Vector3(p.x, 0.0, p.z) + out * AWAY)


## Is a place on the ground of a row, or between it and the road?
static func covers(x: float, z: float) -> bool:
	find()
	for back in _inverse:
		var local := back * Vector3(x, 0.0, z)
		if absf(local.x) < WIDTH / 2.0 + 3.0 and local.z > BACK - 2.5 and local.z < AWAY - 4.5:
			return true
	return false
