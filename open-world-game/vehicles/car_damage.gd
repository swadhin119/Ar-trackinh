class_name CarDamage
extends Node3D
## What crashes, shots and burglars do to a car: dents, scratches, bullet holes, broken windows, doors and a bonnet
## that swing open or fly off, smoke and fire. A car gets one of these when it is first needed, and until something
## moves or breaks its body stays one piece, so cars that nobody touches cost nothing.

## Friends should see it too.
signal changed

enum Side {LEFT, RIGHT, FRONT}  # the two doors and the bonnet
enum Hold {SHUT, OPEN, LOOSE, GONE}

const MOST_DENTS := 14
const MOST_MARKS := 14
const MOST_KEPT := 8
const DEEPEST := 0.5  # metres that any corner can be pushed away
const SMOKES := 0.45  # of its health
const BURNS := 0.14
const BURN_TIME := 8.0
const WRECK_BURNS := 22.0
const WIDE: Array[float] = [1.12, 1.12, 0.85]  # how far they open, in radians
const DOORS: Array[Array] = [[CarParts.Piece.DOOR_L, CarParts.Piece.WINDOW_L], [CarParts.Piece.DOOR_R, CarParts.Piece.WINDOW_R], [CarParts.Piece.BONNET]]
const NUMBERS := 7  # per dent: place, push, reach

static var _kept := {}  # body of a model -> CarParts; the newest last
static var _dark: StandardMaterial3D
static var _marks_look: StandardMaterial3D

var car: Car
var parts: CarParts
## Something only a mechanic can put right.
var is_broken := false
var hold: Array[int] = [Hold.SHUT, Hold.SHUT, Hold.SHUT]
var windows: Array[bool] = [true, true]  # still whole
var dents := PackedFloat32Array()
var marks: Array[Dictionary] = []  # at, normal, size, tile
var burning := 0.0  # seconds until it blows up
var tears := 0  # which windows a shot has cracked

var _asked := false
var _later: Array[Callable] = []  # waits until it is known where the doors are
var _working := false
var _stale := 0  # pieces that must be made anew, as bits
var _done := 0  # how many numbers of `dents` the shapes contain
var _bent: Array = []  # as CarParts.pieces
var _shown: Array[MeshInstance3D] = []
var _stickers: Array[MeshInstance3D] = []
var _hinges: Array[Node3D] = []
var _cabin: MeshInstance3D
var _angle: Array[float] = [0.0, 0.0, 0.0]
var _speed: Array[float] = [0.0, 0.0, 0.0]
var _shuts: Array[float] = [0.0, 0.0, 0.0]  # seconds until an open door is shut
var _moved := {}  # labels on the doors -> their place on the car
var _rest := 0.0
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _crackle: AudioStreamPlayer3D
var _by: Node3D
var _wreck_left := 0.0
var _was := Vector3.ZERO
var _look := 0.0


static func of(which: Car) -> CarDamage:
	var damage := CarDamage.new()
	damage.car = which
	damage.name = "Damage"
	which.add_child(damage)
	damage.set_process(false)
	return damage


## Has the body cut up in the background, so that it is ready when a door is opened.
func prepare() -> void:
	if parts or _asked:
		return
	var model := car.model
	if _kept.has(model.body):
		parts = _kept[model.body]
		return
	_asked = true
	var name := (model.resource_path if model.resource_path else car.source).get_file().get_basename()
	var about := CarParts.plan(model, name, car.size_factor, car.flipped)
	Bodyshop.of(self).ask(self, func() -> CarParts:
		var cut := CarParts.cut(model, about)
		for piece in CarParts.PIECES:
			cut.meshes.append(_make(cut.pieces[piece], piece, cut.where[piece]))
		return cut, _on_cut)


func _on_cut(cut: CarParts) -> void:
	_asked = false
	parts = cut
	_kept[car.model.body] = cut
	for what in _later:
		what.call()
	_later.clear()
	while _kept.size() > MOST_KEPT:
		_kept.erase(_kept.keys()[0])
	if is_broken or hold.any(func(how: int) -> bool: return how != Hold.SHUT):
		_come_apart()
		_renew()


func is_ready() -> bool:
	return parts != null


## In pieces now, which one could open.
func is_apart() -> bool:
	return not _shown.is_empty()


# ---------------------------------------------------------------- the pieces

## Shows the pieces in place of the whole body.
func _come_apart() -> void:
	if parts == null:
		prepare()
	if parts == null or is_apart():
		return
	_bent = parts.pieces.duplicate()
	_bent.append(parts.inside)
	_done = 0
	for i in 3:
		var hinge := Node3D.new()
		hinge.position = parts.hinges[i]
		add_child(hinge)
		_hinges.append(hinge)
	for piece in CarParts.PIECES:
		var instance := _instance(parts.meshes[piece])
		instance.name = CarParts.NAMES[piece]
		var side := _side_of(piece)
		if side >= 0:
			_hinges[side].add_child(instance)
			instance.position = -parts.hinges[side]
		else:
			add_child(instance)
		_shown.append(instance)
		var sticker := _instance(null)
		instance.add_child(sticker)
		_stickers.append(sticker)
	_cabin = _instance(parts.cabin)
	add_child(_cabin)
	_take_labels()
	dress()
	car.show_body(false)
	set_process(true)


func _instance(mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = Car.DETAILED if car.model.far else Car.VISIBLE_DISTANCE
	return instance


static func _side_of(piece: int) -> int:
	return -1 if piece == CarParts.Piece.REST else (piece - 1) / 2


## One piece again, if nothing is broken.
func _come_together() -> void:
	for label: Node3D in _moved:
		if is_instance_valid(label):
			label.reparent(car, false)
			label.transform = _moved[label]
	_moved.clear()
	for node: Node in _hinges + _shown + [_cabin]:
		if is_instance_valid(node):
			node.queue_free()
	_hinges.clear()
	_shown.clear()
	_stickers.clear()
	_cabin = null
	_bent = []
	_angle.fill(0.0)
	_speed.fill(0.0)
	car.show_body(true)


## Gives the pieces the paint of the car.
func dress() -> void:
	for piece in _shown.size():
		var instance := _shown[piece]
		if not is_instance_valid(instance) or instance.mesh == null:
			continue
		if car.is_wrecked:
			instance.material_override = Car.burnt()
			_stickers[piece].visible = false
			continue
		for surface in instance.mesh.get_surface_count():
			var of_body: int = instance.mesh.surface_get_name(surface).to_int() - 1
			if of_body >= 0:
				instance.set_surface_override_material(surface, car.surface_look(of_body))
	if _cabin and car.is_wrecked:
		_cabin.material_override = Car.burnt()


## Writing on a door goes with the door.
func _take_labels() -> void:
	for label in car.find_children("*", "Label3D", false, false):
		var at := (label as Label3D).position
		if parts.has_doors() and absf(at.x) > car.model.size.x * 0.4 and at.z < parts.door[0].x and at.z > parts.door[-1].x:
			_moved[label] = label.transform
			var side := Side.LEFT if at.x > 0.0 else Side.RIGHT
			label.reparent(_hinges[side], false)
			(label as Node3D).position = at - parts.hinges[side]


# ---------------------------------------------------------------- shapes, made in the workshop

func _renew(pieces := 0) -> void:
	_stale |= pieces
	if _working or not is_apart():
		return
	var fresh := dents.slice(_done)
	if fresh.is_empty() and _stale == 0:
		return
	_working = true
	var todo := _stale
	_stale = 0
	_done = dents.size()
	var bent := _bent
	var shapes := parts
	var stickers := marks.duplicate()
	Bodyshop.of(self).ask(self, func() -> Dictionary: return _work(bent, shapes, fresh, stickers, todo), _on_work)


func _on_work(result: Dictionary) -> void:
	_working = false
	if not is_apart():
		return
	_bent = result.bent
	for piece: int in result.meshes:
		if is_instance_valid(_shown[piece]):
			_shown[piece].mesh = result.meshes[piece]
	if result.has("cabin") and _cabin:
		_cabin.mesh = result.cabin
	for piece: int in result.stickers:
		if is_instance_valid(_shown[piece]):
			_stickers[piece].mesh = result.stickers[piece]
	dress()
	_renew()


## Runs in the thread.
static func _work(bent: Array, shapes: CarParts, fresh: PackedFloat32Array, stickers: Array[Dictionary], todo: int) -> Dictionary:
	var result := {bent = bent.duplicate(), meshes = {}, stickers = {}}
	for piece in CarParts.PIECES:
		var moved := false
		var surfaces := []
		for k in bent[piece].size():
			var arrays: Array = bent[piece][k]
			for i in range(0, fresh.size(), NUMBERS):
				var next := _bend(arrays, shapes.pieces[piece][k], Vector3(fresh[i], fresh[i + 1], fresh[i + 2]), Vector3(fresh[i + 3], fresh[i + 4], fresh[i + 5]), fresh[i + 6])
				moved = moved or not is_same(next, arrays)
				arrays = next
			surfaces.append(arrays)
		if moved:
			result.bent[piece] = surfaces
			result.meshes[piece] = _make(surfaces, piece, shapes.where[piece])
		if stickers and (moved or todo & 1 << piece):
			result.stickers[piece] = _stick(surfaces, stickers)
	var inside: Array = bent[CarParts.PIECES]
	for i in range(0, fresh.size() if inside else 0, NUMBERS):
		inside = _bend(inside, shapes.inside, Vector3(fresh[i], fresh[i + 1], fresh[i + 2]), Vector3(fresh[i + 3], fresh[i + 4], fresh[i + 5]) * 1.1, fresh[i + 6] + 0.1)
	if not is_same(inside, bent[CarParts.PIECES]):
		result.bent[CarParts.PIECES] = inside
		result.cabin = ArrayMesh.new()
		result.cabin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, inside)
		result.cabin.surface_set_material(0, shapes.cabin.surface_get_material(0))
	return result


## Pushes the corners around a place away; returns the same arrays if there are none.
static func _bend(arrays: Array, shape: Array, at: Vector3, push: Vector3, reach: float) -> Array:
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var before: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var moved := PackedByteArray()
	var any := false
	var colors := PackedColorArray()
	for i in places.size():
		var p := places[i]
		var away := absf(p.x - at.x)
		if away > reach or absf(p.z - at.z) > reach or absf(p.y - at.y) > reach * 0.8:
			continue
		var d := Vector3(p.x - at.x, (p.y - at.y) * 1.25, p.z - at.z).length() / reach
		if d >= 1.0:
			continue
		if not any:
			any = true
			places = places.duplicate()
			moved.resize(places.size())
			if arrays[Mesh.ARRAY_COLOR]:
				colors = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
		var share := (1.0 - d) * (1.0 - d) * (1.0 + 2.0 * d)
		# Sheet metal folds: neighbours do not go equally far.
		var fold := sin(p.x * 23.0 + p.y * 31.0) * sin(p.z * 19.0 - p.y * 27.0) + 0.5 * sin(p.z * 47.0 + p.x * 41.0)
		var there := p + push * share * (0.85 + 0.3 * fold) + Vector3(sin(p.z * 37.0), sin(p.x * 29.0 + p.z * 17.0), sin(p.y * 43.0)) * push.length() * share * 0.13
		there = before[i] + (there - before[i]).limit_length(DEEPEST)
		there.y = maxf(there.y, minf(before[i].y, 0.14))
		places[i] = there
		moved[i] = 1
		if colors:
			var dark := 1.0 - 0.35 * share * minf(push.length() * 4.0, 1.0)
			colors[i] = Color(colors[i].r * dark, colors[i].g * dark, colors[i].b * dark, colors[i].a)
	if not any:
		return arrays
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = places
	if colors:
		out[Mesh.ARRAY_COLOR] = colors
	# New normals for what has moved.
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals := (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	var sums := {}
	for t in range(0, index.size(), 3):
		var a := index[t]
		var b := index[t + 1]
		var c := index[t + 2]
		if moved[a] or moved[b] or moved[c]:
			var flat := (places[c] - places[a]).cross(places[b] - places[a])
			for corner: int in [a, b, c]:
				if moved[corner]:
					sums[corner] = sums.get(corner, Vector3.ZERO) + (flat if flat.dot(normals[corner]) >= 0.0 else -flat)
	for corner: int in sums:
		var sum: Vector3 = sums[corner]
		if sum.length_squared() > 1e-14:
			normals[corner] = (normals[corner] * 0.25 + sum.normalized()).normalized()
	out[Mesh.ARRAY_NORMAL] = normals
	return out


## The mesh of a piece. A surface is named after the one of the body whose material it has, counted from 1. Doors
## and the bonnet get a dark inner side.
static func _make(surfaces: Array, piece: int, numbers: PackedInt32Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var inside := Vector3(0.0, -0.03, 0.0)
	if piece == CarParts.Piece.DOOR_L or piece == CarParts.Piece.DOOR_R:
		inside = Vector3(-0.045 if piece == CarParts.Piece.DOOR_L else 0.045, 0.0, 0.0)
	var lining: Array = []
	for k in surfaces.size():
		var arrays: Array = surfaces[k]
		if arrays[Mesh.ARRAY_INDEX].is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, str(numbers[k] + 1))
		if lining.is_empty():
			lining = arrays
	if piece in [CarParts.Piece.DOOR_L, CarParts.Piece.DOOR_R, CarParts.Piece.BONNET] and lining:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var places := (lining[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for i in places.size():
			places[i] += inside
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = lining[Mesh.ARRAY_NORMAL]
		arrays[Mesh.ARRAY_INDEX] = lining[Mesh.ARRAY_INDEX]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "0")
		mesh.surface_set_material(mesh.get_surface_count() - 1, _lining())
	return mesh if mesh.get_surface_count() else null


static func _lining() -> StandardMaterial3D:
	if _dark == null:
		_dark = StandardMaterial3D.new()
		_dark.albedo_color = Color(0.09, 0.085, 0.085)
		_dark.roughness = 0.85
		_dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _dark


## Scratches, cracks and bullet holes lie on the surface: the triangles below them, with a picture.
static func _stick(surfaces: Array, stickers: Array[Dictionary]) -> ArrayMesh:
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for sticker in stickers:
		var out: Vector3 = sticker.normal
		var right := Vector3.UP.cross(out).normalized() if absf(out.y) < 0.95 else Vector3.RIGHT
		var up := out.cross(right)
		var at: Vector3 = sticker.at
		var half: float = sticker.size / 2.0
		var corner := Vector2(sticker.tile % 2, sticker.tile / 2) * 0.5
		for arrays: Array in surfaces:
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, index.size(), 3):
				var a := points[index[t]] - at
				if absf(a.z) > half + 1.5 or absf(a.x) > half + 1.5:
					continue
				var shape: PackedVector2Array = []
				var deep := PackedFloat32Array()
				for k in 3:
					var p := points[index[t + k]] - at
					shape.append(Vector2(p.dot(right), p.dot(up)) / half)
					deep.append(p.dot(out))
				if minf(deep[0], minf(deep[1], deep[2])) < -0.3 or maxf(deep[0], maxf(deep[1], deep[2])) > 0.3:
					continue
				if minf(shape[0].x, minf(shape[1].x, shape[2].x)) > 1.0 or maxf(shape[0].x, maxf(shape[1].x, shape[2].x)) < -1.0 or minf(shape[0].y, minf(shape[1].y, shape[2].y)) > 1.0 or maxf(shape[0].y, maxf(shape[1].y, shape[2].y)) < -1.0:
					continue
				var b := points[index[t + 1]] - at
				var c := points[index[t + 2]] - at
				var flat := (c - a).cross(b - a).normalized()
				if absf(flat.dot(out)) < 0.35:
					continue
				flat *= signf(flat.dot(out))
				var cut := _clip(shape)
				for k in range(1, cut.size() - 1):
					for q: Vector2 in [cut[0], cut[k], cut[k + 1]]:
						# Where on the triangle's plane this point of the picture is.
						var flat_place := at + (right * q.x + up * q.y) * half
						flat_place += out * ((at + a - flat_place).dot(flat) / out.dot(flat) + 0.008)
						places.append(flat_place)
						normals.append(flat)
						uvs.append(corner + Vector2(q.x + 1.0, 1.0 - q.y) * 0.25)
	if places.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _sticker_look())
	return mesh


## What of a shape lies within the square from -1 to 1.
static func _clip(shape: PackedVector2Array) -> PackedVector2Array:
	for edge: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var out := PackedVector2Array()
		for i in shape.size():
			var a := shape[i]
			var b := shape[(i + 1) % shape.size()]
			var da := 1.0 - a.dot(edge)
			var db := 1.0 - b.dot(edge)
			if da >= 0.0:
				out.append(a)
			if (da >= 0.0) != (db >= 0.0):
				out.append(a.lerp(b, da / (da - db)))
		shape = out
		if shape.is_empty():
			break
	return shape


static func _sticker_look() -> StandardMaterial3D:
	if _marks_look == null:
		_marks_look = StandardMaterial3D.new()
		_marks_look.albedo_texture = load("res://vehicles/damage.png")
		_marks_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_marks_look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_marks_look.roughness = 0.7
		_marks_look.disable_receive_shadows = true
	return _marks_look


# ---------------------------------------------------------------- what happens to it

## A crash pushed the car by `change` (its own directions, m/s) and turned it by `turned` (radians per second).
## Returns the place on the outline.
func crash(change: Vector3, turned: float) -> Vector3:
	var half := car.model.size / 2.0
	var hard := Vector2(change.x, change.z).length()
	var at := Vector3(0.0, car.model.size.y * 0.42, 0.0)
	if hard < 0.01:
		return at
	# Off the middle, a blow also turns the car: that tells where it was.
	var lever := (half.x * half.x + half.z * half.z) / 3.0 * turned
	if absf(change.z) / half.z > absf(change.x) / half.x * 0.8:
		at.z = -signf(change.z) * half.z * 0.96
		at.x = clampf(-lever / change.z, -half.x * 0.75, half.x * 0.75)
	else:
		at.x = -signf(change.x) * half.x * 0.94
		at.z = clampf(lever / change.x, -half.z * 0.8, half.z * 0.8)
	hit(at, Vector3(change.x, 0.0, change.z) / hard, hard)
	return at


## Something hit it at `at` in the direction `way` with `hard` metres per second.
func hit(at: Vector3, way: Vector3, hard: float) -> void:
	if car.is_wrecked or car.sturdy >= 1.0:
		return
	var soft := 1.0 - car.sturdy
	is_broken = true
	var deep := clampf((hard - 2.0) * 0.036, 0.05, 0.42) * soft
	_dent(at, way * deep, clampf(0.45 + hard * 0.045, 0.5, 1.25))
	_mark(at + way * deep * 0.8, -way, clampf(0.4 + hard * 0.05, 0.5, 1.1), 1)
	if hard > 5.0:
		Bodyshop.of(self).burst(&"sparks", car.to_global(at), -(car.global_basis * way) * 2.0 + car.linear_velocity * 0.5)
	if parts:
		_break_parts(at, way, hard)
	else:
		_later.append(_break_parts.bind(at, way, hard))
	_come_apart()
	_renew()
	changed.emit()


## Glass, doors and the bonnet do not stand everything.
func _break_parts(at: Vector3, way: Vector3, hard: float) -> void:
	var side := Side.LEFT if at.x > 0.0 else Side.RIGHT
	if parts.has_doors() and absf(way.x) > 0.6 and at.z < parts.door[0].x + 0.4 and at.z > parts.door[-1].x - 0.4:
		if hard > 6.0:
			break_window(side)
		if hard > 13.0:
			tear_off(side)
		elif hard > 8.0:
			loosen(side)
	elif way.z < -0.5:
		if hard > 6.5:
			_crack_windscreen()
		if hard > 17.0 and car.sturdy < 0.3:
			tear_off(Side.FRONT)
		elif hard > 8.5:
			loosen(Side.FRONT)
	if hard > 10.0:
		for i in 2:
			break_window(i)
	changed.emit()


## A bullet hit it.
func shot(where: Vector3, normal: Vector3) -> void:
	if car.is_wrecked:
		return
	var at := car.to_local(where)
	var out := (car.global_basis.inverse() * normal).normalized()
	var on_glass := false
	if parts == null:
		prepare()
	elif at.y > parts.belt and parts.has_doors():
		on_glass = true
		if absf(out.x) > 0.5 and at.z < parts.door[0].x and at.z > parts.door[-1].x:
			var side := Side.LEFT if at.x > 0.0 else Side.RIGHT
			if not windows[side]:
				return
			if tears & 1 << side:
				break_window(side)
				return
			tears |= 1 << side
	is_broken = true
	# The solid shape is rounder than the car: the mark lies on what one sees.
	_mark(at, out, 0.42 if on_glass else randf_range(0.2, 0.26), 3 if on_glass else 2)
	_come_apart()
	_renew((1 << CarParts.PIECES) - 1)


func _dent(at: Vector3, push: Vector3, reach: float) -> void:
	if dents.size() >= MOST_DENTS * NUMBERS:
		return
	dents.append_array(PackedFloat32Array([at.x, at.y, at.z, push.x, push.y, push.z, reach]))


func _mark(at: Vector3, normal: Vector3, size: float, tile: int) -> void:
	if marks.size() >= MOST_MARKS:
		marks.pop_front()
	marks.append({at = at, normal = normal, size = size, tile = tile})


func _crack_windscreen() -> void:
	if parts == null or not parts.has_doors() or tears & 4:
		return
	tears |= 4
	var foot := parts.door[1].x if parts.door.size() > 4 else parts.door[0].x
	var at := Vector3(car.model.size.x * 0.17, (parts.belt + car.model.size.y) / 2.0, foot)
	_mark(at, Vector3(0.0, 0.75, 0.66), 0.95, 0)


## The glass of a door falls out. False if there is none any more.
func break_window(side: int) -> bool:
	if side > 1 or not windows[side] or parts != null and parts.pieces[DOORS[side][1]].is_empty() or car.sturdy >= 1.0:
		return false
	windows[side] = false
	is_broken = true
	_come_apart()
	if is_apart() and is_instance_valid(_shown[DOORS[side][1]]):
		_shown[DOORS[side][1]].visible = false
	var at := Vector3(car.model.size.x * (0.42 if side == Side.LEFT else -0.42), car.model.size.y * 0.75, 0.1)
	if parts and parts.has_doors():
		at.z = (parts.door[0].x + parts.door[-1].x) / 2.0
		at.y = (parts.belt + car.model.size.y) / 2.0
	Bodyshop.of(self).burst(&"glass", car.to_global(at), car.linear_velocity * 0.6 + car.global_basis.x * signf(at.x) * 0.8)
	car.sound("glass", at, 2.0)
	changed.emit()
	return true


## A blow against a door from outside.
func kick(side: int) -> void:
	if parts == null or not parts.has_doors():
		return
	is_broken = true
	var out := 1.0 if side == Side.LEFT else -1.0
	var z := lerpf(parts.door[0].x, parts.door[-1].x, randf_range(0.45, 0.7))
	_dent(Vector3(out * car.model.size.x * 0.46, lerpf(parts.door[0].y, parts.belt, 0.6), z), Vector3(-out * 0.09, 0.0, 0.0), 0.42)
	_come_apart()
	_renew()
	car.sound("bump", Vector3(out * car.model.size.x * 0.4, 0.7, z), 3.0)
	changed.emit()


# ---------------------------------------------------------------- doors

func has_door(side: int) -> bool:
	return parts != null and hold[side] != Hold.GONE and (parts.has_doors() if side < Side.FRONT else parts.has_bonnet())


## Lets a door swing open. `shuts_in`: seconds until it is shut again, 0: not by itself.
func open(side: int, violent := false, shuts_in := 0.0) -> void:
	if not has_door(side):
		return
	_come_apart()
	_shuts[side] = shuts_in
	if hold[side] == Hold.SHUT:
		hold[side] = Hold.OPEN
	_speed[side] = 9.0 if violent else 1.0
	_rest = 0.0
	set_process(true)
	car.sound("door", parts.hinges[side], 0.0 if not violent else 4.0)
	changed.emit()


func shut(side: int) -> void:
	if hold[side] == Hold.OPEN:
		hold[side] = Hold.SHUT
		_rest = 0.0
		set_process(true)
		changed.emit()


## Its lock is broken: it swings as the car moves.
func loosen(side: int) -> void:
	if not has_door(side):
		return
	is_broken = true
	hold[side] = Hold.LOOSE
	_speed[side] = 4.0
	_come_apart()
	set_process(true)


## It comes off and lies on the road.
func tear_off(side: int, throw := Vector3.ZERO) -> void:
	if not has_door(side):
		return
	_come_apart()
	is_broken = true
	hold[side] = Hold.GONE
	var pieces: Array[MeshInstance3D] = []
	for piece: int in DOORS[side]:
		if is_instance_valid(_shown[piece]):
			pieces.append(_shown[piece])
	for label: Node3D in _moved:
		if is_instance_valid(label) and label.get_parent() == _hinges[side]:
			label.visible = false
	var out := car.global_basis * ([Vector3.RIGHT, Vector3.LEFT, Vector3.UP + Vector3.BACK * 0.3][side] as Vector3)
	Bodyshop.of(self).drop(pieces, _hinges[side].global_transform, car.linear_velocity * 0.75 + out * 2.5 + throw, parts.span(side))
	car.sound("crash_2", parts.hinges[side], 0.0)
	changed.emit()


func _swing(delta: float) -> bool:
	var pushed := car.global_basis.inverse() * ((car.motion() - _was) / maxf(delta, 0.001)).limit_length(30.0)
	_was = car.motion()
	var moves := false
	for side in 3:
		var before := _angle[side]
		if _shuts[side] > 0.0:
			_shuts[side] -= delta
			moves = true
			if _shuts[side] <= 0.0:
				shut(side)
		match hold[side]:
			Hold.SHUT:
				if before > 0.0:
					_angle[side] = move_toward(before, 0.0, delta * 4.2)
					if _angle[side] == 0.0:
						car.sound("door", parts.hinges[side], 1.0)
			Hold.OPEN:
				_speed[side] = lerpf(_speed[side], 3.5 if before < WIDE[side] * 0.9 else 0.0, 1.0 - exp(-5.0 * delta))
				_angle[side] = minf(before + _speed[side] * delta, WIDE[side])
			Hold.LOOSE:
				# Wind and brakes swing it; the hinge rubs.
				var rest := 0.16 if side < Side.FRONT else 0.12 + clampf(car.speed / 30.0, 0.0, 0.5)
				var push := (rest - before) * 14.0 - pushed.z * (0.7 if side < Side.FRONT else 0.0) + (pushed.x * (0.6 if side == Side.RIGHT else -0.6) if side < Side.FRONT else absf(pushed.y) * 0.4)
				if absf(car.speed) > 3.0:
					push += sin(Time.get_ticks_msec() * 0.011 + side) * 2.5
				_speed[side] = (_speed[side] + push * delta) * exp(-2.2 * delta)
				_angle[side] = before + _speed[side] * delta
				if _angle[side] < 0.02 or _angle[side] > WIDE[side]:
					_angle[side] = clampf(_angle[side], 0.02, WIDE[side])
					_speed[side] *= -0.35
				moves = moves or absf(car.speed) > 1.0 or absf(_speed[side]) > 0.05
		if _angle[side] != before:
			moves = true
			_hinges[side].rotation = _turned(side, _angle[side])
	return moves


func _turned(side: int, angle: float) -> Vector3:
	if side == Side.FRONT:
		return Vector3(-angle, 0.0, 0.0)
	if parts.opens_up:
		return Vector3(angle * 0.9, (-0.25 if side == Side.LEFT else 0.25) * angle, 0.0)
	return Vector3(0.0, -angle if side == Side.LEFT else angle, 0.0)


# ---------------------------------------------------------------- smoke and fire

## Looks after a car that has taken much. `by` gets the credit if it blows up.
func ail(by: Node3D) -> void:
	_by = by
	if car.health < car.most_health * BURNS and burning <= 0.0 and not car.is_wrecked and car.health > 0.0:
		burning = BURN_TIME
		if car.driver:
			car.message.emit("The car is on fire! Get out!")
	changed.emit()
	set_process(true)


## Everything flies apart.
func blow_up() -> void:
	burning = 0.0
	is_broken = true
	_wreck_left = WRECK_BURNS
	prepare()
	_come_apart()
	windows.fill(false)
	if is_apart():
		for side in 3:
			if randf() < 0.75:
				tear_off(side, (Vector3(randfn(0.0, 1.0), 2.0, randfn(0.0, 1.0)) + Vector3.UP * 2.0) * 1.6)
		for piece: int in [CarParts.Piece.WINDOW_L, CarParts.Piece.WINDOW_R]:
			if is_instance_valid(_shown[piece]):
				_shown[piece].visible = false
		dress()
	set_process(true)
	changed.emit()


func _smoulder(delta: float) -> bool:
	_look -= delta
	if burning > 0.0 and not car.puppet:
		burning -= delta
		if burning <= 0.0:
			burning = 0.0
			car.hurt((car.health + 1.0) * car.armour, _by if is_instance_valid(_by) else null)
			return true
	_wreck_left = maxf(_wreck_left - delta, 0.0)
	var ill := 1.0 - car.health / car.most_health / SMOKES if not car.is_wrecked else minf(_wreck_left / 6.0, 1.0)
	var flames := burning > 0.0 or _wreck_left > 4.0
	if _look <= 0.0:
		_look = 0.4
		var camera := get_viewport().get_camera_3d()
		var is_seen := camera != null and camera.global_position.distance_squared_to(global_position) < 110.0 * 110.0
		if ill > 0.0 and is_seen and _smoke == null:
			_smoke = Bodyshop.smoke()
			_smoke.position = _engine_place()
			add_child(_smoke)
		if flames and is_seen and _fire == null:
			_fire = Bodyshop.fire()
			_fire.position = _engine_place()
			add_child(_fire)
			_crackle = Sounds.add(self, "fire", _fire.position, 45.0, 0.0)
			_crackle.play()
		if _smoke:
			_smoke.emitting = ill > 0.0 and is_seen
			var tone := lerpf(0.6, 0.07, clampf(ill * 1.3, 0.0, 1.0))
			_smoke.color = Color(tone, tone, tone, lerpf(0.25, 0.75, clampf(ill, 0.0, 1.0)))
		if _fire:
			_fire.emitting = flames and is_seen
			if not flames and _crackle.playing:
				_crackle.stop()
	return ill > 0.0 or flames


func _engine_place() -> Vector3:
	if parts and parts.has_bonnet():
		return parts.hinges[2].lerp(Vector3(0.0, parts.hinges[2].y, parts.bonnet[1]), 0.35)
	return Vector3(0.0, car.model.size.y * 0.55, car.model.size.z * 0.36)


func _process(delta: float) -> void:
	var moves := is_apart() and _swing(delta)
	var smokes := _smoulder(delta)
	if moves or smokes or _working:
		_rest = 0.0
		return
	_rest += delta
	if _rest > 0.8:
		if is_apart() and not is_broken and hold.all(func(how: int) -> bool: return how == Hold.SHUT):
			_come_together()
		if not (Hold.LOOSE in hold):
			set_process(false)


## As good as new.
func reset() -> void:
	is_broken = false
	hold.fill(Hold.SHUT)
	_shuts.fill(0.0)
	windows.fill(true)
	dents.clear()
	marks.clear()
	_later.clear()
	tears = 0
	burning = 0.0
	_wreck_left = 0.0
	_stale = 0
	for node: Node in [_smoke, _fire, _crackle]:
		if node:
			node.queue_free()
	_smoke = null
	_fire = null
	_crackle = null
	if is_apart():
		_come_together()
	changed.emit()


# ---------------------------------------------------------------- for friends

func pack() -> PackedFloat32Array:
	var bits := 0
	for side in 3:
		bits |= hold[side] << side * 2
	for side in 2:
		bits |= int(windows[side]) << 6 + side
	bits |= int(burning > 0.0) << 8 | int(car.is_wrecked) << 9 | (tears & 4) << 8
	var data := PackedFloat32Array([bits, clampf(car.health / car.most_health, 0.0, 1.0)])
	data.append_array(dents)
	return data


## Shows what a friend's car has been through.
func show_state(data: PackedFloat32Array) -> void:
	if data.size() < 2 or (data.size() - 2) % NUMBERS or data.size() > 2 + MOST_DENTS * NUMBERS:
		return
	for number in data:
		if not is_finite(number) or absf(number) > 1024.0 * 4.0:
			return
	var bits := int(data[0])
	var sent := data.slice(2)
	if not bits & 512 and car.is_wrecked:
		return  # he gets another one
	if sent.size() < dents.size() or bits >> 6 & 3 == 3 and not windows.all(func(whole: bool) -> bool: return whole):
		reset()  # mended
	prepare()
	car.health = car.most_health * clampf(data[1], 0.0, 1.0)
	for i in range(dents.size(), sent.size(), NUMBERS):
		var at := Vector3(sent[i], sent[i + 1], sent[i + 2]).clamp(-car.model.size, car.model.size)
		var push := Vector3(sent[i + 3], sent[i + 4], sent[i + 5]).limit_length(DEEPEST)
		var reach := clampf(sent[i + 6], 0.1, 1.5)
		_dent(at, push, reach)
		if push.length() > 0.1:
			_mark(at + push * 0.8, -push.normalized(), reach * 0.9, 1)
	is_broken = is_broken or not dents.is_empty()
	if bits >> 8 & 4:
		_crack_windscreen()
	for side in 2:
		if not bits >> 6 + side & 1:
			break_window(side)
	for side in 3:
		var how := bits >> side * 2 & 3
		if how == hold[side] or hold[side] == Hold.GONE:
			continue
		match how:
			Hold.SHUT:
				shut(side)
			Hold.OPEN:
				open(side)
			Hold.LOOSE:
				loosen(side)
			Hold.GONE:
				if parts:
					tear_off(side)
	burning = BURN_TIME if bits & 256 else 0.0
	if bits & 512:
		car.burn_out()
	if is_broken:
		_come_apart()
		_renew()
	set_process(true)
