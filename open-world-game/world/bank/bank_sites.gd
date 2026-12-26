class_name BankSites
extends RefCounted
## Where the banks are and what they are like.

const PLACES: Array[Dictionary] = [
	{name = "KATA NAGAR BANK", at = Vector2(22.5, -241.0), front = 0, seconds = 75.0, money = 60000, crime = &"big_bank", guards = ["smg", "rifle", "smg", "rifle", "lmg"], wall = Color(0.32, 0.34, 0.42), trim = Color(0.2, 0.9, 1.0)},
	{name = "CITY BANK", at = Vector2(1424.0, -386.4), front = -1, seconds = 55.0, money = 35000, crime = &"bank", guards = ["pistol", "smg", "rifle", "smg"], wall = Color(0.93, 0.87, 0.74), trim = Color(0.75, 0.55, 0.25)},
	{name = "HIGHWAY BANK", at = Vector2(2128.0, 220.0), front = -1, seconds = 45.0, money = 22000, crime = &"bank", guards = ["pistol", "rifle", "smg"], wall = Color(0.82, 0.68, 0.52), trim = Color(0.5, 0.2, 0.12)},
	{name = "SAGAR BANK", at = Vector2(2216.0, 2250.0), front = -1, seconds = 60.0, money = 42000, crime = &"bank", guards = ["smg", "rifle", "smg", "rifle"], wall = Color(0.78, 0.86, 0.88), trim = Color(0.1, 0.42, 0.6)},
]


## Where one stands: on level ground beside the road, its front to the road. Lands makes the ground level.
static func stand(place: Dictionary) -> Transform3D:
	var at := Vector3(place.at.x, 0.0, place.at.y)
	if place.front == 0:
		return Transform3D(Basis.IDENTITY, at)
	var road := Road.point(Road.nearest_s(at))
	var out := Vector3(at.x - road.x, 0.0, at.z - road.z).normalized() * 18.7  # room for the way up
	return Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), Vector3(road.x + out.x, road.y - 0.1, road.z + out.z))
