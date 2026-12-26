class_name OwnHouse
extends Node3D
## A house that the player had built: walls with windows, a room or two with furniture, stairs, garden, fence,
## carport and pool as he chose them. Its front is towards +Z; y = 0 is the ground floor.

const HALF_PLOT := 11.0
const HIGH := 3.0  # of a storey
const SLAB := 0.25
const WALL := 0.25
const DOOR := 1.3
const BACK := -2.0  # the house stands a little back on its plot

var style: Dictionary
## (x, z) in metres of the house -> height of the ground there
var ground := Callable()

var night := 0.0:
	set(value):
		night = value
		if _lamp:
			_lamp.visible = value > 0.2

var _lamp: OmniLight3D
var _door: Node3D
var _open := 0.0
var _b: Blocks
var _wall: Color
var _trim: Color


func _ready() -> void:
	add_to_group(&"night_lights")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func size() -> Vector2:
	return HouseStyle.SIZES[style.size]


## Is somebody inside?
func holds(where: Vector3) -> bool:
	var at := to_local(where)
	return absf(at.x) < size().x / 2.0 and absf(at.z - BACK) < size().y / 2.0 and at.y > -0.6 and at.y < 7.0


func front() -> Vector3:
	return to_global(Vector3(0.0, 0.0, BACK + size().y / 2.0 + 2.2))


func build(new_style: Dictionary) -> void:
	style = new_style
	for old in get_children():
		remove_child(old)
		old.queue_free()
	_wall = HouseStyle.COLORS[style.walls]
	_trim = HouseStyle.ACCENTS[style.accent]
	_b = Blocks.new()
	var w := size().x
	var d := size().y
	var floors: int = style.floors + 1
	var high := HIGH * floors
	# Foundation down into the slope.
	_b.box(&"stone", Vector3(w + 0.3, 5.0, d + 0.3), Vector3(0.0, -2.5, BACK), Color(0.75, 0.74, 0.72))
	var looks: Array[StringName] = [&"floor_wood", &"tiles", &"stone"]
	_b.box(looks[style.floor], Vector3(w - 0.2, 0.04, d - 0.2), Vector3(0.0, 0.01, BACK), Color.WHITE)
	for storey in floors:
		_storey(storey, w, d)
	if floors == 2:
		_upper_floor(w, d, looks[style.floor])
	_roof(w, d, high)
	_steps(d)
	_furnish(w, d)
	_plot(w, d)
	var body := _b.finish(420.0)
	add_child(body)
	_add_door(d)
	_add_name(d)
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0.0, 2.6, BACK)
	_lamp.omni_range = 9.0
	_lamp.light_energy = 1.3
	_lamp.light_color = Color(1.0, 0.84, 0.62)
	_lamp.distance_fade_enabled = true
	_lamp.distance_fade_begin = 40.0
	_lamp.distance_fade_length = 12.0
	_lamp.visible = night > 0.2
	add_child(_lamp)
	_b = null


## A wall with openings [from, to, bottom, top] along x; it stands at `at`, turned by `turn`.
func _wall_with(length: float, at: Vector3, turn: float, inner: float, holes: Array) -> void:
	var basis_ := Basis(Vector3.UP, turn)
	var put := func(from: float, to: float, low: float, top: float) -> void:
		if to - from > 0.01 and top - low > 0.01:
			var middle := Vector3((from + to) / 2.0, (low + top) / 2.0, 0.0)
			# Straight walls keep their texture in place with the turn left out.
			if absf(turn) < 0.01:
				_b.box(&"plaster", Vector3(to - from, top - low, WALL), at + middle, _wall)
			else:
				_b.box(&"plaster", Vector3(WALL, top - low, to - from), at + basis_ * middle, _wall)
			_b.box(&"inside", Vector3(to - from, top - low, 0.03), at + basis_ * (middle + Vector3(0.0, 0.0, inner * (WALL / 2.0 + 0.014))), Color(0.96, 0.94, 0.9), false, basis_)
	var x := -length / 2.0
	for hole: Array in holes:
		put.call(x, hole[0], 0.0, HIGH)
		put.call(hole[0], hole[1], 0.0, hole[2])
		put.call(hole[0], hole[1], hole[3], HIGH)
		x = hole[1]
		var middle := Vector3((hole[0] + hole[1]) / 2.0, (hole[2] + hole[3]) / 2.0, 0.0)
		var wide: float = hole[1] - hole[0]
		var tall: float = hole[3] - hole[2]
		if hole[2] > 0.0:
			_b.box(&"glass", Vector3(wide, tall, 0.04), at + basis_ * middle, Color(0.35, 0.5, 0.58, 0.4), true, basis_)
			_b.box(&"plain", Vector3(0.05, tall, 0.09), at + basis_ * middle, _trim, false, basis_)
			_b.box(&"plain", Vector3(wide + 0.24, 0.07, 0.42), at + basis_ * (middle - Vector3(0.0, tall / 2.0 + 0.03, 0.0)), _trim, false, basis_)
		for side: float in [-1.0, 1.0]:
			_b.box(&"plain", Vector3(0.09, tall, WALL + 0.08), at + basis_ * (middle + Vector3(side * (wide / 2.0 + 0.02), 0.0, 0.0)), _trim, false, basis_)
		_b.box(&"plain", Vector3(wide + 0.22, 0.1, WALL + 0.08), at + basis_ * (middle + Vector3(0.0, tall / 2.0 + 0.04, 0.0)), _trim, false, basis_)
	put.call(x, length / 2.0, 0.0, HIGH)


func _storey(storey: int, w: float, d: float) -> void:
	var y := storey * HIGH
	var middle := w / 4.0 + 0.3
	var front: Array = [[-middle - 0.9, -middle + 0.9, 0.8, 2.3], [-DOOR / 2.0, DOOR / 2.0, 0.0 if storey == 0 else 0.8, 2.3], [middle - 0.9, middle + 0.9, 0.8, 2.3]]
	_wall_with(w, Vector3(0.0, y, BACK + d / 2.0 - WALL / 2.0), 0.0, -1.0, front)
	_wall_with(w, Vector3(0.0, y, BACK - d / 2.0 + WALL / 2.0), 0.0, 1.0, [[middle - 0.7, middle + 0.7, 1.0, 2.2]] if storey == 0 else [[-middle - 0.7, -middle + 0.7, 1.0, 2.2], [middle - 0.7, middle + 0.7, 1.0, 2.2]])
	for side: float in [-1.0, 1.0]:
		_wall_with(d - WALL * 2.0, Vector3(side * (w / 2.0 - WALL / 2.0), y, BACK), PI / 2.0, -side, [[-1.6, 0.4, 0.8, 2.3]])


## With a hole over the stairs, which go up along the back wall.
func _upper_floor(w: float, d: float, look: StringName) -> void:
	var y := HIGH - SLAB / 2.0
	var back := BACK - d / 2.0 + WALL
	var deep := d - WALL * 2.0
	var hole := Vector2(5.4, 1.35)
	var left := -w / 2.0 + WALL
	_b.box(look, Vector3(w - WALL * 2.0, SLAB, deep - hole.y), Vector3(0.0, y, back + hole.y + (deep - hole.y) / 2.0))
	_b.box(look, Vector3(w - WALL * 2.0 - hole.x, SLAB, hole.y), Vector3(left + hole.x + (w - WALL * 2.0 - hole.x) / 2.0, y, back + hole.y / 2.0))
	var count := 14
	for i in count:
		var up := HIGH * (i + 1) / count
		_b.box(&"wood", Vector3(4.4 / count + 0.03, up, hole.y - 0.15), Vector3(left + 1.0 + 4.4 / count * (i + 0.5), up / 2.0, back + hole.y / 2.0), Color(0.75, 0.6, 0.45), false)
	var slope := Vector3(4.4, HIGH, 0.0)
	var tilt := Basis(Vector3.BACK, slope.angle_to(Vector3.RIGHT))
	_b._solid(Vector3(slope.length() + 0.3, 0.2, hole.y - 0.1), Transform3D(tilt, Vector3(left + 1.0 + 2.2, HIGH / 2.0 + 0.02, back + hole.y / 2.0) - tilt.y * 0.1))
	_b.box(&"plain", Vector3(hole.x - 0.4, 0.06, 0.06), Vector3(left + hole.x / 2.0 - 0.2, HIGH + 0.95, back + hole.y + 0.05), _trim, false)
	_b._solid(Vector3(hole.x - 0.4, 1.0, 0.08), Transform3D(Basis(), Vector3(left + hole.x / 2.0 - 0.2, HIGH + 0.5, back + hole.y + 0.05)))
	for i in 9:
		_b.box(&"plain", Vector3(0.04, 0.95, 0.04), Vector3(left + 0.1 + i * (hole.x - 0.5) / 8.0, HIGH + 0.47, back + hole.y + 0.05), _trim, false)


func _roof(w: float, d: float, high: float) -> void:
	var color := HouseStyle.ROOFS[style.roof_color]
	_b.box(&"inside", Vector3(w, SLAB, d), Vector3(0.0, high + SLAB / 2.0, BACK), Color(0.95, 0.94, 0.9))
	var top := high + SLAB
	if style.roof > 0:
		_b.box(&"stone", Vector3(w - 0.1, 0.04, d - 0.1), Vector3(0.0, top + 0.02, BACK), color.lerp(Color.WHITE, 0.4), false)
		var rim := 0.35 if style.roof == 1 else 0.95
		for side: float in [-1.0, 1.0]:
			if style.roof == 1:
				_b.box(&"plaster", Vector3(0.2, rim, d + 0.3), Vector3(side * (w / 2.0 + 0.05), top + rim / 2.0 - 0.1, BACK), color)
				_b.box(&"plaster", Vector3(w + 0.3, rim, 0.2), Vector3(0.0, top + rim / 2.0 - 0.1, BACK + side * (d / 2.0 + 0.05)), color)
			else:
				_b.box(&"glass", Vector3(0.05, rim, d), Vector3(side * w / 2.0, top + rim / 2.0, BACK), Color(0.5, 0.7, 0.75, 0.35))
				_b.box(&"glass", Vector3(w, rim, 0.05), Vector3(0.0, top + rim / 2.0, BACK + side * d / 2.0), Color(0.5, 0.7, 0.75, 0.35))
				_b.box(&"shiny", Vector3(0.08, 0.06, d + 0.1), Vector3(side * w / 2.0, top + rim, BACK), color, false)
				_b.box(&"shiny", Vector3(w + 0.1, 0.06, 0.08), Vector3(0.0, top + rim, BACK + side * d / 2.0), color, false)
		if style.roof == 2:
			_b.box(&"wood", Vector3(2.4, 0.12, 2.4), Vector3(w / 4.0, top + 2.4, BACK), Color(0.7, 0.5, 0.35), false)
			for x: float in [-1.1, 1.1]:
				for z: float in [-1.1, 1.1]:
					_b.box(&"wood", Vector3(0.1, 2.4, 0.1), Vector3(w / 4.0 + x, top + 1.2, BACK + z), Color(0.6, 0.42, 0.3), false)
		return
	var over := 0.5
	var rise := d * 0.3
	var x0 := -w / 2.0 - over
	var x1 := w / 2.0 + over
	var low := top - over * rise / (d / 2.0)
	var ridge := top + rise
	for side: float in [-1.0, 1.0]:
		var edge := BACK + side * (d / 2.0 + over)
		var tiles: Array[Vector3] = [Vector3(x0, ridge, BACK), Vector3(x1, ridge, BACK), Vector3(x1, low, edge), Vector3(x0, low, edge)]
		var below: Array[Vector3] = [Vector3(x1, ridge - 0.12, BACK), Vector3(x0, ridge - 0.12, BACK), Vector3(x0, low - 0.12, edge), Vector3(x1, low - 0.12, edge)]
		if side < 0.0:
			tiles.reverse()
			below.reverse()
		_b.plate(&"roof", tiles, color.lerp(Color.WHITE, 0.25))
		_b.plate(&"wood", below, Color(0.6, 0.45, 0.35))
		_b.box(&"plain", Vector3(w + over * 2.0, 0.16, 0.05), Vector3(0.0, low - 0.06, edge), _trim, false)
		var gable: Array[Vector3] = [Vector3(side * w / 2.0, ridge - 0.05, BACK), Vector3(side * w / 2.0, top - 0.05, BACK - side * d / 2.0), Vector3(side * w / 2.0, top - 0.05, BACK + side * d / 2.0)]
		_b.plate(&"plaster", gable, _wall)
		var far := Vector3(0.0, ridge - top, d / 2.0)
		_b._solid(Vector3(w + 1.0, 0.15, far.length() + 0.5), Transform3D(Basis(Vector3.RIGHT, side * atan2(rise, d / 2.0)), Vector3(0.0, top + rise / 2.0, BACK + side * d / 4.0)))


## Down from the door to the ground, however deep that is.
func _steps(d: float) -> void:
	var z := BACK + d / 2.0 + 0.15
	_b.box(&"stone", Vector3(2.4, 5.0, 1.1), Vector3(0.0, -2.5, z + 0.55), Color(0.85, 0.84, 0.8))
	var fall := -_ground(0.0, z + 2.2)
	var count := clampi(ceili(fall / 0.2), 1, 22)
	for i in range(1, count):
		_b.box(&"stone", Vector3(2.0, 2.0, 0.32), Vector3(0.0, -1.0 - i * 0.2, z + 1.1 + 0.3 * i - 0.15), Color(0.82, 0.81, 0.77), false)
	var run := maxf(count * 0.3, 0.45)
	var slope := Vector3(0.0, -fall - 0.06, run)
	var tilt := Basis(Vector3.RIGHT, atan2(fall + 0.06, run))
	_b._solid(Vector3(2.0, 0.3, slope.length() + 0.1), Transform3D(tilt, Vector3(0.0, 0.0, z + 1.1) + slope / 2.0 - tilt.y * 0.15))


func _ground(x: float, z: float) -> float:
	return ground.call(x, z) if ground.is_valid() else -0.35


func _furnish(w: float, d: float) -> void:
	var cloth := _trim.lerp(Color(0.6, 0.6, 0.6), 0.35)
	var wood := Color(0.7, 0.52, 0.38)
	var front := BACK + d / 2.0 - WALL
	var right := w / 2.0 - WALL
	var left := -right
	# A bed with its head to the wall on the right; upstairs if there is one.
	var up: float = HIGH * style.floors
	_b.box(&"wood", Vector3(2.0, 0.3, 1.6), Vector3(right - 1.05, up + 0.17, BACK + 1.6), wood)
	_b.box(&"plain", Vector3(1.9, 0.22, 1.5), Vector3(right - 1.05, up + 0.42, BACK + 1.6), Color(0.93, 0.92, 0.9))
	_b.box(&"plain", Vector3(1.25, 0.06, 1.54), Vector3(right - 1.4, up + 0.54, BACK + 1.6), cloth, false)
	_b.box(&"plain", Vector3(0.35, 0.12, 1.1), Vector3(right - 0.35, up + 0.58, BACK + 1.6), Color(0.98, 0.98, 0.96), false)
	_b.box(&"wood", Vector3(0.08, 0.95, 1.6), Vector3(right - 0.04, up + 0.48, BACK + 1.6), wood, false)
	_b.box(&"wood", Vector3(0.55, 1.9, 1.3), Vector3(right - 0.3, up + 0.96, BACK - d / 2.0 + WALL + 0.8), wood * 0.9)
	# Sofa and television on the left.
	_b.box(&"plain", Vector3(0.9, 0.42, 1.9), Vector3(left + 0.5, 0.22, BACK + 1.3), cloth)
	_b.box(&"plain", Vector3(0.22, 0.85, 1.9), Vector3(left + 0.14, 0.45, BACK + 1.3), cloth * 0.9, false)
	for side: float in [-1.0, 1.0]:
		_b.box(&"plain", Vector3(0.9, 0.6, 0.18), Vector3(left + 0.5, 0.32, BACK + 1.3 + side * 1.0), cloth * 0.9, false)
	_b.box(&"plain", Vector3(2.2, 0.012, 2.4), Vector3(left + 2.0, 0.037, BACK + 1.3), _wall * 0.7, false)
	_b.box(&"wood", Vector3(0.6, 0.06, 1.0), Vector3(left + 1.75, 0.4, BACK + 1.3), wood)
	for z: float in [-0.4, 0.4]:
		_b.box(&"wood", Vector3(0.5, 0.36, 0.06), Vector3(left + 1.75, 0.19, BACK + 1.3 + z), wood, false)
	_b.box(&"wood", Vector3(1.5, 0.45, 0.4), Vector3(left + 1.9, 0.23, front - 0.25), wood)
	_b.box(&"shiny", Vector3(1.3, 0.75, 0.05), Vector3(left + 1.9, 0.88, front - 0.2), Color(0.02, 0.02, 0.03), false)
	# A kitchen in the corner at the back on the right.
	if style.floors:
		_b.box(&"wood", Vector3(2.6, 0.86, 0.6), Vector3(right - 1.9, 0.43, BACK - d / 2.0 + WALL + 0.32), _trim.lerp(Color.WHITE, 0.6))
		_b.box(&"stone", Vector3(2.7, 0.05, 0.66), Vector3(right - 1.9, 0.89, BACK - d / 2.0 + WALL + 0.33), Color(0.4, 0.4, 0.42), false)
		_b.box(&"shiny", Vector3(0.65, 1.8, 0.65), Vector3(right - 0.35, 0.9, BACK - d / 2.0 + WALL + 0.35), Color(0.8, 0.82, 0.84))
		_b.box(&"wood", Vector3(0.9, 0.06, 1.5), Vector3(right - 1.3, 0.75, BACK + 1.0), wood)
		_b.pillar(&"wood", 0.07, 0.72, Vector3(right - 1.3, 0.02, BACK + 1.0), wood, false, 8)
		for z: float in [-1.05, 1.05]:
			_b.box(&"wood", Vector3(0.42, 0.46, 0.42), Vector3(right - 1.3, 0.24, BACK + 1.0 + z), wood, false)


func _plot(w: float, d: float) -> void:
	var green := Color(0.2, 0.42, 0.13)
	var gate := 1.7
	var car_side := 1.0
	if style.garden >= 1:
		var from := BACK + d / 2.0 + 1.6
		var z := from + 0.5
		while z < HALF_PLOT:
			_b.box(&"stone", Vector3(1.5, 0.5, 0.8), Vector3(0.0, _ground(0.0, z) - 0.19, z), Color(0.8, 0.78, 0.74), false)
			z += 0.95
	if style.garden >= 2:
		for side: float in [-1.0, 1.0]:
			var x := side * (w / 4.0 + 0.6)
			var z := BACK + d / 2.0 + 0.75
			var y := _ground(x, z)
			_b.box(&"wood", Vector3(w / 2.0 - 1.9, 0.6, 0.8), Vector3(x, y, z), Color(0.5, 0.36, 0.26))
			for i in 16:
				var at := Vector3(x + (i / 15.0 - 0.5) * (w / 2.0 - 2.2), y + 0.36, z + 0.22 * sin(i * 2.4))
				_b.box(&"plain", Vector3(0.2, 0.3, 0.2), at, green, false, Basis(Vector3.UP, i))
				_b.box(&"plain", Vector3(0.13, 0.1, 0.13), at + Vector3(0.0, 0.2, 0.0), [Color(0.9, 0.15, 0.2), Color(1.0, 0.8, 0.1), Color(0.95, 0.95, 0.95), Color(0.8, 0.25, 0.8)][i % 4], false, Basis(Vector3.UP, i * 1.7))
	if style.garden == 3:
		_along(0.9, 0.9, func(at: Vector3, turn: Basis, long: float) -> void: _b.box(&"grass", Vector3(long + 0.02, 1.5, 0.7), at + Vector3(0.0, 0.3, 0.0), Color(0.45, 0.6, 0.35), true, turn), gate)
	match style.fence:
		1:
			_along(1.6, 0.0, func(at: Vector3, turn: Basis, long: float) -> void:
				_b.box(&"wood", Vector3(0.1, 1.5, 0.1), at + turn * Vector3(-long / 2.0, 0.35, 0.0), _trim.lerp(Color(0.8, 0.65, 0.5), 0.5), false, turn)
				for y: float in [0.45, 0.85]:
					_b.box(&"wood", Vector3(long, 0.12, 0.04), at + Vector3(0.0, y, 0.0), _trim.lerp(Color(0.8, 0.65, 0.5), 0.5), false, turn)
				_b._solid(Vector3(long, 2.0, 0.08), Transform3D(turn, at)), gate)
		2:
			_along(2.4, 0.0, func(at: Vector3, turn: Basis, long: float) -> void:
				_b.box(&"plaster", Vector3(long + 0.02, 2.9, 0.22), at + Vector3(0.0, 0.2, 0.0), _wall, true, turn)
				_b.box(&"stone", Vector3(long + 0.06, 0.09, 0.34), at + Vector3(0.0, 1.69, 0.0), Color(0.85, 0.84, 0.8), false, turn), gate)
		3:
			_along(2.4, 0.0, func(at: Vector3, turn: Basis, long: float) -> void:
				_b.box(&"stone", Vector3(long + 0.02, 1.6, 0.28), at + Vector3(0.0, -0.4, 0.0), Color(0.8, 0.79, 0.76), false, turn)
				for y: float in [0.6, 1.5]:
					_b.box(&"shiny", Vector3(long, 0.04, 0.04), at + Vector3(0.0, y, 0.0), Color(0.05, 0.05, 0.06), false, turn)
				for i in 12:
					_b.box(&"shiny", Vector3(0.025, 1.3, 0.025), at + turn * Vector3((i / 12.0 - 0.5) * long, 1.0, 0.0), Color(0.05, 0.05, 0.06), false, turn)
				_b._solid(Vector3(long, 3.4, 0.2), Transform3D(turn, at)), gate)
	if style.fence:
		for side: float in [-1.0, 1.0]:
			for x: float in [gate, 8.6 if style.extra in [1, 3] else gate]:
				var y := _ground(side * x, HALF_PLOT)
				if x == gate or side == car_side:
					_b.box(&"stone", Vector3(0.36, 2.6, 0.36), Vector3(side * x, y + 0.7, HALF_PLOT), Color(0.85, 0.84, 0.8))
	if style.extra in [1, 3]:
		var x := 6.4
		var z := HALF_PLOT - 3.6
		var y := maxf(_ground(x - 1.6, z - 2.6), maxf(_ground(x + 1.6, z + 2.6), maxf(_ground(x + 1.6, z - 2.6), _ground(x - 1.6, z + 2.6)))) + 0.04
		_b.box(&"stone", Vector3(4.0, 1.2, 6.0), Vector3(x, y - 0.6, z), Color(0.6, 0.6, 0.6))
		var out := y - _ground(x, z + 4.4)
		_b.box(&"stone", Vector3(3.4, 0.2, 2.9), Vector3(x, y - out / 2.0 - 0.1, z + 4.3), Color(0.6, 0.6, 0.6), true, Basis(Vector3.RIGHT, atan2(out, 2.8)))
		if z - 3.0 > BACK + d / 2.0 or w / 2.0 < x - 2.2:
			for px: float in [-1.85, 1.85]:
				for pz: float in [-2.6, 2.6]:
					_b.box(&"plain", Vector3(0.12, 2.5, 0.12), Vector3(x + px, y + 1.25, z + pz), _trim)
			_b.box(&"plain", Vector3(4.3, 0.14, 6.2), Vector3(x, y + 2.55, z), HouseStyle.ROOFS[style.roof_color])
	if style.extra >= 2:
		var x := -6.2
		var z := HALF_PLOT - 4.0
		var y := maxf(maxf(_ground(x - 2.4, z - 2.6), _ground(x + 2.4, z + 2.6)), maxf(_ground(x + 2.4, z - 2.6), _ground(x - 2.4, z + 2.6))) + 0.45
		for side: float in [-1.0, 1.0]:
			_b.box(&"tiles", Vector3(0.5, 1.8, 5.6), Vector3(x + side * 2.25, y - 0.88, z), Color(0.95, 0.95, 0.92))
			_b.box(&"tiles", Vector3(4.0, 1.8, 0.5), Vector3(x, y - 0.88, z + side * 2.55), Color(0.95, 0.95, 0.92))
		_b.box(&"shiny", Vector3(4.0, 0.1, 4.6), Vector3(x, y - 0.1, z), Color(0.12, 0.55, 0.68))
		_b.box(&"wood", Vector3(0.7, 0.3, 1.8), Vector3(x + 0.4, y + 0.1, z - 2.5), Color(0.9, 0.85, 0.75), false, Basis(Vector3.UP, PI / 2.0))


## Calls `make` for pieces of the border of the plot, `inside` metres within it; there is a way in at the front.
func _along(piece: float, inside: float, make: Callable, gate: float) -> void:
	var half := HALF_PLOT - inside
	for edge in 4:
		var turn := Basis(Vector3.UP, edge * PI / 2.0)
		var count := roundi(half * 2.0 / piece)
		var long := half * 2.0 / count
		for i in count:
			var at := turn * Vector3((i + 0.5) * long - half, 0.0, half)
			if edge == 0 and (absf(at.x) < gate + long * 0.4 or style.extra in [1, 3] and at.x > 4.0 and at.x < 8.7):
				continue
			at.y = _ground(at.x, at.z)
			make.call(at, turn, long)


func _add_door(d: float) -> void:
	_door = Node3D.new()
	_door.position = Vector3(-DOOR / 2.0, 0.0, BACK + d / 2.0 - WALL / 2.0)
	var b := Blocks.new()
	b.box(&"wood", Vector3(DOOR, 2.28, 0.06), Vector3(DOOR / 2.0, 1.15, 0.0), _trim.lerp(Color.WHITE, 0.15), false)
	b.box(&"shiny", Vector3(0.04, 0.2, 0.14), Vector3(DOOR - 0.12, 1.05, 0.0), Color(0.8, 0.7, 0.4), false)
	var body := b.finish(90.0, false)
	var shown := body.get_node(^"Shown")
	body.remove_child(shown)
	body.free()
	_door.add_child(shown)
	add_child(_door)


func _add_name(d: float) -> void:
	if style.name.is_empty():
		return
	var board := MeshInstance3D.new()
	board.mesh = BoxMesh.new()
	var wide := clampf(0.5 + (style.name as String).length() * 0.24, 1.4, 4.6)
	board.mesh.size = Vector3(wide, 0.5, 0.06)
	board.material_override = StandardMaterial3D.new()
	board.material_override.albedo_color = _trim
	board.material_override.roughness = 0.6
	board.position = Vector3(0.0, 2.66, BACK + d / 2.0 + 0.06)
	board.visibility_range_end = 200.0
	add_child(board)
	var letters := Label3D.new()
	letters.text = style.name
	letters.font_size = 96
	letters.pixel_size = minf(0.0034, (wide - 0.25) / ((style.name as String).length() * 58.0))
	letters.outline_size = 0
	letters.modulate = Color(0.05, 0.05, 0.05) if _trim.get_luminance() > 0.55 else Color(1.0, 0.95, 0.8)
	letters.position.z = 0.034
	letters.visibility_range_end = 120.0
	board.add_child(letters)


## Opens for whoever is near.
func swing(delta: float, near: bool) -> void:
	if _door == null:
		return
	var goal := 1.0 if near else 0.0
	if _open != goal:
		_open = move_toward(_open, goal, delta * 2.6)
		_door.rotation.y = smoothstep(0.0, 1.0, _open) * 1.75
