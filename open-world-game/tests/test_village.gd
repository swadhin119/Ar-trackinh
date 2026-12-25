extends SceneTree
## Walks into every kind of house, up to the roofs, and tries the maps.
## Run: godot --headless --path . --fixed-fps 60 -s tests/test_village.gd

const DESIGNS := ["villa", "bungalow", "cottage", "shop"]
## Ways to walk in the axes of each house: into the house, then from the ground to the roof.
const INDOORS := [Vector3(-1, 0.3, 1.0), Vector3(0, 0.3, 0.5), Vector3(0, 0.3, 0.5), Vector3(-2.2, 0.3, -0.8)]
const DOOR_X := [-1.0, 0.0, 0.0, -2.2]
const ROOF := {
	0: [Vector3(5.75, 0, 5.4), Vector3(5.75, 3.5, -2.5), Vector3(3.5, 3.5, -2.5), Vector3(3.0, 3.5, 1.7), Vector3(-0.5, 3.5, 1.7), Vector3(-2.0, 3.5, 2.5), Vector3(-2.0, 3.5, 4.9)],
	1: [Vector3(-6.75, 0, 5.6), Vector3(-6.75, 3.5, -2.2), Vector3(-4.0, 3.5, -2.2), Vector3(3.0, 3.5, 3.0)],
}

var _failures := 0
var hero: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _walk(to: Vector3) -> bool:
	for i in 900:
		var way := Vector2(to.x - hero.position.x, to.z - hero.position.z)
		if way.length() < 0.3:
			Input.action_release(&"move_forward")
			return true
		hero._yaw = atan2(-way.x, -way.y)
		Input.action_press(&"move_forward")
		await physics_frame
	Input.action_release(&"move_forward")
	print("      stuck at ", hero.position, " on the way to ", to)
	return false


func _run() -> void:
	var home: Node3D = load("res://world/home.tscn").instantiate()
	home.get_node(^"Traffic").count = 0
	root.add_child(home)
	hero = home.get_node(^"Hero")
	var village: Node3D = home.get_node(^"Village")
	var terrain: Terrain = home.get_node(^"Terrain")
	await _wait(5)
	var houses: int = village.places.size() / 6
	_check(houses >= 12, "%d houses" % houses)

	var worst := 0.0
	var near_road := INF
	for i in houses:
		var p: PackedFloat32Array = village.places.slice(i * 6, i * 6 + 6)
		var there := Transform3D(Basis(Vector3.UP, p[3]), Vector3(p[0], p[1], p[2]))
		for x: float in [-5, 0, 5]:
			for z: float in [-4, 0, 4, 6]:
				var at := there * Vector3(x, 0, z)
				worst = maxf(worst, absf(terrain.height_at(at.x, at.z) - p[1]))
				near_road = minf(near_road, absf(Road.locate(at).y))
	_check(worst < 0.25, "level ground under them (%.2f m)" % worst)
	_check(near_road > 7.0, "none too close to the road (%.1f m)" % near_road)

	var plants: PackedFloat32Array = home.get_node(^"Plants")._data
	var blocked := 0
	for i in houses:
		var p: PackedFloat32Array = village.places.slice(i * 6, i * 6 + 6)
		for k in range(0, plants.size(), 6):
			blocked += int(Vector2(plants[k] - p[0], plants[k + 2] - p[2]).length() < 5.0)
	_check(blocked == 0, "no tree grows through a house")

	for kind in 4:
		for i in houses:
			if int(village.places[i * 6 + 4]) != kind:
				continue
			var p: PackedFloat32Array = village.places.slice(i * 6, i * 6 + 6)
			var there := Transform3D(Basis(Vector3.UP, p[3]), Vector3(p[0], p[1], p[2]))
			hero.global_position = there * Vector3(DOOR_X[kind], 0.2, 9.0)
			await _wait(10)
			var inside: Vector3 = there * INDOORS[kind]
			var ok := await _walk(there * Vector3(DOOR_X[kind], 0, 5.0)) and await _walk(inside)
			_check(ok and absf(hero.position.y - p[1] - 0.3) < 0.1, "%s: in through the door" % DESIGNS[kind])
			_check(await _walk(there * Vector3(DOOR_X[kind], 0, 8.0)), "%s: and out again" % DESIGNS[kind])
			if ROOF.has(kind):
				var points: Array = ROOF[kind]
				hero.global_position = there * (points[0] + Vector3(0, 0.2, 1.0))
				ok = true
				for point: Vector3 in points:
					ok = ok and await _walk(there * point)
				_check(ok and absf(hero.position.y - p[1] - 3.5) < 0.15, "%s: up the stairs and over the roof" % DESIGNS[kind])
			break

	village.night = 1.0
	_check(village._window.emission_energy_multiplier > 1.0, "windows shine at night")

	var map: CanvasLayer = home.get_node(^"MiniMap")
	map.open()
	_check(paused and map._big.visible and not map._small.visible, "the big map pauses the game")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = Vector2(465, 155)
	map._tap(tap)
	_check(map.marker.distance_to(Vector2(256, -256)) < 0.1, "a tap sets the marker there")
	map.close()
	_check(not paused and map._small.visible, "closed again")
	hero.global_position = Vector3(256, terrain.height_at(256, -256) + 0.2, -256)
	await _wait(5)
	_check(not map.marker.is_finite(), "the marker goes away on arrival")
	print("FAILED %d" % _failures if _failures else "all passed")
	quit(1 if _failures else 0)
