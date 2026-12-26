class_name CarParts
extends RefCounted
## The body of a CarModel cut into what can move or break: two doors with their windows, the bonnet, and the rest.
## Made in a thread when a car is first needed that way, see CarDamage.
## Plain arrays, so that a thread can bend them without asking the graphics card for anything.

enum Piece {REST, DOOR_L, WINDOW_L, DOOR_R, WINDOW_R, BONNET}
const PIECES := 6
const NAMES: Array[String] = ["Rest", "DoorL", "WindowL", "DoorR", "WindowR", "Bonnet"]

## Outline of a door from the side, as z, y in metres from the lower front corner on; height of the lower edge of the
## window; where the bonnet begins and ends (z), or nothing. `up`: it opens upwards.
const KNOWN: Dictionary[String, Dictionary] = {
	"dodge_charger_ev": {door = [0.95, 0.32, 0.95, 0.98, 0.42, 1.40, -0.46, 1.42, -0.5, 0.9, -0.5, 0.32], belt = 1.04, bonnet = [1.12, 2.3]},
	"ferrari_daytona_sp3": {door = [0.80, 0.30, 0.85, 0.72, 0.36, 1.07, -0.30, 1.08, -0.40, 0.65, -0.22, 0.30], belt = 0.80, bonnet = [1.12, 1.95], up = true},
	"kuhl_supra": {door = [0.47, 0.27, 0.47, 0.84, -0.08, 1.14, -0.85, 1.07, -0.94, 0.78, -0.75, 0.4, -0.55, 0.27], belt = 0.84, bonnet = [0.62, 1.85]},
	"toyota_supra_a91": {door = [0.46, 0.26, 0.46, 0.88, -0.08, 1.17, -0.82, 1.14, -0.91, 0.80, -0.80, 0.52, -0.45, 0.26], belt = 0.88, bonnet = [0.62, 1.8]},
	"lamborghini_aventador": {door = [0.82, 0.28, 0.86, 0.74, 0.35, 1.02, -0.28, 1.06, -0.36, 0.75, -0.26, 0.28], belt = 0.78, bonnet = [1.3, 2.0], up = true},
	"scania_touring": {door = [6.3, 0.45, 6.2, 2.6, 5.35, 2.6, 5.35, 0.45], belt = 1.5, bonnet = []},
	"jeep": {door = [0.68, 0.6, 0.66, 1.2, 0.38, 1.66, -0.32, 1.66, -0.4, 1.1, -0.4, 0.6], belt = 1.24, bonnet = [0.74, 1.6]},
	"launcher": {door = [5.95, 2.0, 5.95, 3.2, 5.7, 3.95, 4.85, 3.95, 4.85, 2.0], belt = 3.0, bonnet = []},
	"tank": {door = [], belt = 9.0, bonnet = []},
}

## Per piece the surfaces, each the arrays of a mesh with index; `where` says which surface of the body it was.
const COARSE := 4000  # a surface with fewer triangles gets more of them before it is cut
const FINE := 0.22  # metres, longest edge then

var pieces: Array[Array] = []
var where: Array[PackedInt32Array] = []
## Front lower corners: the hinges of the doors (left +x, right -x) and of the bonnet.
var door := PackedVector2Array()
var belt := 1.0
var bonnet := PackedFloat32Array()
var opens_up := false
var hinges := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
## A mesh for each piece, or null; see CarDamage.
var meshes: Array[ArrayMesh] = []
## Seats and dashboard, dark; seen when a door is open or a window broken.
var cabin: ArrayMesh
var inside: Array = []  # its arrays


static func plan(model: CarModel, name: String, factor := 1.0, flipped := false) -> Dictionary:
	if KNOWN.has(name) and not flipped:
		var known: Dictionary = KNOWN[name].duplicate(true)
		known.door = known.door.map(func(v: float) -> float: return v * factor)
		known.bonnet = known.bonnet.map(func(v: float) -> float: return v * factor)
		known.belt *= factor
		return known
	# Unknown: behind the front wheel, as on nearly every car.
	var axle := model.wheel_positions[0].z
	var r := model.wheel_radii[0]
	var high := model.size.y
	var front := axle - r * 1.35
	var back := front - clampf((axle - model.wheel_positions[-1].z) * 0.4, 0.7, 1.35)
	return {door = [front, r * 0.9, front, high * 0.62, front - high * 0.3, high * 0.93, back, high * 0.93, back, r * 0.9], belt = high * 0.64,
			bonnet = [front + high * 0.16, model.headlight.z - 0.3] if model.headlight.z - front > 0.9 else []}


## Cuts a body up. May run in a thread.
static func cut(model: CarModel, about: Dictionary) -> CarParts:
	var parts := CarParts.new()
	for i in PIECES:
		parts.pieces.append([])
		parts.where.append(PackedInt32Array())
	for i in range(0, about.door.size(), 2):
		parts.door.append(Vector2(about.door[i], about.door[i + 1]))
	parts.belt = about.belt
	parts.bonnet = PackedFloat32Array(about.bonnet)
	parts.opens_up = about.get("up", false)
	for surface in model.body.get_surface_count():
		var material := model.body.surface_get_material(surface)
		parts._cut_surface(model, surface, material.resource_name if material else "")
	parts._find_hinges(model)
	parts._build_cabin(model)
	return parts


func has_doors() -> bool:
	return not door.is_empty()


func has_bonnet() -> bool:
	return not bonnet.is_empty() and not pieces[Piece.BONNET].is_empty()


## Middle and size of a door (0 left, 1 right) or the bonnet (2), seen from its hinge.
func span(side: int) -> AABB:
	var box := AABB()
	var first := true
	for arrays: Array in pieces[[Piece.DOOR_L, Piece.DOOR_R, Piece.BONNET][side]]:
		for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	box.position -= hinges[side]
	return box


# ---------------------------------------------------------------- cutting

func _cut_surface(model: CarModel, surface: int, title: String) -> void:
	var arrays := model.body.surface_get_arrays(surface)
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lists: Array[PackedInt32Array] = []
	for i in PIECES:
		lists.append(PackedInt32Array())
	var added := []  # new corners: [a, b, share]
	var count := places.size()
	if index.size() < COARSE * 3:
		index = _refine(index, places, added, count)
	var half := model.size.x / 2.0
	var least := half * 0.4
	var area := Rect2(door[0], Vector2.ZERO) if door else Rect2()
	for p in door:
		area = area.expand(p)
	var has_paint := title == "paint"
	var short := lerpf(bonnet[0], bonnet[1], 0.7) if bonnet else 0.0
	var nearest: float = minf(bonnet[0], bonnet[1]) if bonnet else INF
	for t in range(0, index.size(), 3):
		var three := PackedInt32Array([index[t], index[t + 1], index[t + 2]])
		var a := _place(three[0], places, added, count)
		var b := _place(three[1], places, added, count)
		var c := _place(three[2], places, added, count)
		var low := Vector2(minf(a.z, minf(b.z, c.z)), minf(a.y, minf(b.y, c.y)))
		var high := Vector2(maxf(a.z, maxf(b.z, c.z)), maxf(a.y, maxf(b.y, c.y)))
		var side := signf(a.x + b.x + c.x)
		if door and minf(a.x * side, minf(b.x * side, c.x * side)) > least and high.x > area.position.x and low.x < area.end.x and high.y > area.position.y and low.y < area.end.y:
			var inside := three
			var rest := lists[Piece.REST]
			for k in door.size():
				var from := door[k]
				var along := door[(k + 1) % door.size()] - from
				# Positive inside: the outline runs up at the front and back towards the rear.
				var split := _split(inside, places, added, count, Vector3(0.0, along.x, -along.y), Vector3(0.0, from.y, from.x))
				rest.append_array(split[1])
				inside = split[0]
				if inside.is_empty():
					break
			lists[Piece.REST] = rest
			for i in range(0, inside.size(), 3):
				var middle := (_place(inside[i], places, added, count) + _place(inside[i + 1], places, added, count) + _place(inside[i + 2], places, added, count)) / 3.0
				var piece := (Piece.WINDOW_L if side > 0.0 else Piece.WINDOW_R) if middle.y > belt and title != "paint" else (Piece.DOOR_L if side > 0.0 else Piece.DOOR_R)
				for k in 3:
					lists[piece].append(inside[i + k])
			continue
		if bonnet and high.x > nearest and (has_paint or high.x < short) and (b - a).cross(c - a).normalized().abs().y > 0.35 and minf(a.y, minf(b.y, c.y)) > model.size.y * 0.33:
			var inside := three
			var rest := lists[Piece.REST]
			for plane: Array in [[Vector3(0, 0, 1), Vector3(0, 0, bonnet[0])], [Vector3(0, 0, -1), Vector3(0, 0, bonnet[1])], [Vector3(1, 0, 0), Vector3(-half * 0.68, 0, 0)], [Vector3(-1, 0, 0), Vector3(half * 0.68, 0, 0)]]:
				var split := _split(inside, places, added, count, plane[0], plane[1])
				rest.append_array(split[1])
				inside = split[0]
				if inside.is_empty():
					break
			lists[Piece.REST] = rest
			lists[Piece.BONNET].append_array(inside)
			continue
		lists[Piece.REST].append_array(three)
	for piece in PIECES:
		if not lists[piece].is_empty() or piece == Piece.REST:
			var got := _gather(arrays, lists[piece], added, count)
			pieces[piece].append(got)
			where[piece].append(surface)


## Halves long edges: large flat triangles cannot be dented. Both neighbours of an edge halve it, so that no gaps appear.
func _refine(index: PackedInt32Array, places: PackedVector3Array, added: Array, count: int) -> PackedInt32Array:
	var middles := {}
	for turn in 4:
		var out := PackedInt32Array()
		for t in range(0, index.size(), 3):
			var middle := PackedInt32Array([-1, -1, -1])  # of the edge that starts at this corner
			var halved := 0
			for k in 3:
				var a := index[t + k]
				var b := index[t + (k + 1) % 3]
				if _place(a, places, added, count).distance_to(_place(b, places, added, count)) > FINE:
					var key := Vector2i(mini(a, b), maxi(a, b))
					if not middles.has(key):
						middles[key] = _between(key.x, key.y, 0.5, places, added, count)
					middle[k] = middles[key]
					halved += 1
			# Begin at a corner that makes the cases alike: one halved edge comes first, one whole edge comes last.
			var first := 0
			for k in 3:
				if (halved == 1 and middle[k] >= 0) or (halved == 2 and middle[(k + 2) % 3] < 0):
					first = k
			var a := index[t + first]
			var b := index[t + (first + 1) % 3]
			var c := index[t + (first + 2) % 3]
			var ab := middle[first]
			var bc := middle[(first + 1) % 3]
			var ca := middle[(first + 2) % 3]
			match halved:
				0: out.append_array(PackedInt32Array([a, b, c]))
				1: out.append_array(PackedInt32Array([a, ab, c, ab, b, c]))
				2: out.append_array(PackedInt32Array([ab, b, bc, a, ab, bc, a, bc, c]))
				3: out.append_array(PackedInt32Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]))
		if out.size() == index.size():
			break
		index = out
	return index


func _place(i: int, places: PackedVector3Array, added: Array, count: int) -> Vector3:
	if i < count:
		return places[i]
	var made: Array = added[i - count]
	return made[3]


## Divides triangles by a plane: [those on the side its normal points to, the others].
func _split(corners: PackedInt32Array, places: PackedVector3Array, added: Array, count: int, normal: Vector3, at: Vector3) -> Array[PackedInt32Array]:
	var front := PackedInt32Array()
	var back := PackedInt32Array()
	for t in range(0, corners.size(), 3):
		var away: Array[float] = []
		var over := 0
		for k in 3:
			var d := (_place(corners[t + k], places, added, count) - at).dot(normal)
			away.append(d)
			over += int(d >= 0.0)
		if over == 3 or over == 0:
			for k in 3:
				(front if over else back).append(corners[t + k])
			continue
		# One corner lies alone on its side.
		var alone := 0
		for k in 3:
			if (away[k] >= 0.0) == (over == 1):
				alone = k
		var a := corners[t + alone]
		var b := corners[t + (alone + 1) % 3]
		var c := corners[t + (alone + 2) % 3]
		var ab := _between(a, b, away[alone] / (away[alone] - away[(alone + 1) % 3]), places, added, count)
		var ac := _between(a, c, away[alone] / (away[alone] - away[(alone + 2) % 3]), places, added, count)
		var small := front if over == 1 else back
		var large := back if over == 1 else front
		small.append_array(PackedInt32Array([a, ab, ac]))
		large.append_array(PackedInt32Array([ab, b, c, ab, c, ac]))
		if over == 1:
			front = small
			back = large
		else:
			front = large
			back = small
	return [front, back]


func _between(a: int, b: int, share: float, places: PackedVector3Array, added: Array, count: int) -> int:
	added.append([a, b, share, _place(a, places, added, count).lerp(_place(b, places, added, count), share)])
	return count + added.size() - 1


## The arrays of a surface with only these corners.
static func _gather(arrays: Array, corners: PackedInt32Array, added: Array, count: int) -> Array:
	var number := {}
	var order: Array[int] = []
	var index := PackedInt32Array()
	index.resize(corners.size())
	for i in corners.size():
		var corner := corners[i]
		if not number.has(corner):
			number[corner] = order.size()
			order.append(corner)
		index[i] = number[corner]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if arrays[slot] == null:
			continue
		var from: Variant = arrays[slot]
		var known := {}
		var to: Variant = from.duplicate()
		to.resize(order.size())
		for i in order.size():
			to[i] = _value(order[i], from, added, count, known)
		out[slot] = to
	if arrays[Mesh.ARRAY_TANGENT]:  # four numbers per corner; a new one takes those of its nearer end
		var from: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var to := PackedFloat32Array()
		to.resize(order.size() * 4)
		for i in order.size():
			var corner := order[i]
			while corner >= count:
				var made: Array = added[corner - count]
				corner = made[0] if made[2] < 0.5 else made[1]
			for k in 4:
				to[i * 4 + k] = from[corner * 4 + k]
		out[Mesh.ARRAY_TANGENT] = to
	out[Mesh.ARRAY_INDEX] = index
	return out


static func _value(i: int, from: Variant, added: Array, count: int, known: Dictionary) -> Variant:
	if i < count:
		return from[i]
	if not known.has(i):
		var made: Array = added[i - count]
		known[i] = lerp(_value(made[0], from, added, count, known), _value(made[1], from, added, count, known), made[2])
	return known[i]


# ---------------------------------------------------------------- hinges and cabin

func _find_hinges(model: CarModel) -> void:
	for side in 2:
		if not has_doors():
			break
		var x := 0.0
		for arrays: Array in pieces[Piece.DOOR_L if side == 0 else Piece.DOOR_R]:
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				if absf(p.z - door[0].x) < 0.3:
					x = maxf(x, absf(p.x))
		x = (x if x > 0.0 else model.size.x / 2.0) - 0.04
		hinges[side] = Vector3(x * (1.0 if side == 0 else -1.0), belt * 0.8 if opens_up else door[0].y, door[0].x)
	if bonnet:
		var y := 0.0
		for arrays: Array in pieces[Piece.BONNET]:
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				if absf(p.z - bonnet[0]) < 0.25:
					y = maxf(y, p.y)
		hinges[2] = Vector3(0.0, y, bonnet[0])


## Boxes with their colours in the corners.
func _build_cabin(model: CarModel) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := model.size.x / 2.0
	if has_doors():
		var front := door[0].x
		var back := front
		for p in door:
			back = minf(back, p.x)
		var low := door[0].y
		var wide := half * 0.74
		var dark := Color(0.022, 0.022, 0.026)
		_box(tool, Vector3(-wide, low, back - 0.25), Vector3(wide, low + 0.05, front + 0.2), dark)  # floor
		_box(tool, Vector3(-wide, low, front), Vector3(wide, belt - 0.02, front + 0.12), dark)  # dashboard
		_box(tool, Vector3(-wide, low, back - 0.3), Vector3(wide, belt, back - 0.24), dark)
		_box(tool, Vector3(-0.13, low, back), Vector3(0.13, low + 0.32, front), Color(0.035, 0.035, 0.04))
		var seat := Color(0.11, 0.045, 0.03)
		for side: float in [-1.0, 1.0]:
			var x := side * wide * 0.53
			var z := lerpf(back, front, 0.28)
			var w := wide * 0.3
			_box(tool, Vector3(x - w, low + 0.05, z), Vector3(x + w, low + 0.24, minf(z + 0.52, front - 0.15)), seat)
			_box(tool, Vector3(x - w, low + 0.2, z - 0.14), Vector3(x + w, belt + 0.06, z + 0.02), seat)
			_box(tool, Vector3(x - w * 0.5, belt + 0.05, z - 0.13), Vector3(x + w * 0.5, minf(belt + 0.2, model.size.y * 0.88), z - 0.03), seat)
		if model.size.y > 2.4:  # one would see through to the other side
			_box(tool, Vector3(-0.02, low, back - 0.3), Vector3(0.02, model.size.y * 0.8, front + 0.1), dark)
		# The steering wheel, on the right as in India.
		var hub := Vector3(-wide * 0.53, belt - 0.12, front - 0.16)
		for i in 10:
			var out := Vector3(cos(i * TAU / 10.0), sin(i * TAU / 10.0) * 0.92, sin(i * TAU / 10.0) * 0.38) * 0.17
			_box(tool, hub + out - Vector3.ONE * 0.035, hub + out + Vector3.ONE * 0.035, Color(0.05, 0.05, 0.055))
	if has_bonnet():
		# What is below the bonnet: its own shape a little lower, black, and the engine.
		for arrays: Array in pieces[Piece.BONNET]:
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				tool.set_color(Color(0.012, 0.012, 0.014))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][i] * Vector3(1.04, 1.0, 1.0) - Vector3.UP * 0.13)
		var y := hinges[2].y - 0.13
		var z := lerpf(bonnet[0], bonnet[1], 0.36)
		_box(tool, Vector3(-half * 0.3, y - 0.25, z - 0.22), Vector3(half * 0.3, y + 0.02, z + 0.2), Color(0.16, 0.165, 0.17))
		_box(tool, Vector3(-half * 0.2, y, z - 0.15), Vector3(half * 0.2, y + 0.05, z + 0.12), Color(0.3, 0.03, 0.025))
		_box(tool, Vector3(half * 0.36, y - 0.2, z - 0.15), Vector3(half * 0.55, y, z + 0.1), Color(0.05, 0.05, 0.06))
	tool.index()
	cabin = tool.commit()
	inside = cabin.surface_get_arrays(0) if cabin.get_surface_count() else []
	if cabin.get_surface_count():
		var look := StandardMaterial3D.new()
		look.vertex_color_use_as_albedo = true
		look.roughness = 0.8
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		cabin.surface_set_material(0, look)


static func _box(tool: SurfaceTool, low: Vector3, high: Vector3, color: Color) -> void:
	var middle := (low + high) / 2.0
	var half := (high - low) / 2.0
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := out.cross(u)
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				tool.set_color(color)
				tool.set_normal(out)
				tool.add_vertex(middle + (out + u * q.x + v * q.y) * half)
