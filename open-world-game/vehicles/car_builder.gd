class_name CarBuilder
extends RefCounted
## Turns any 3D model of a car into a CarModel. The file needs no preparation: wheels are recognised
## by their shape, the front by names and by the outline, the size by the wheels.
## Slow for large models; call it from a thread. After build() returns null, `error` says why.

const MAX_TRIANGLES := 1_200_000
const FRONT_NAMES := ["front", "head", "hood", "bonnet", "grill", "windshield", "capo", "avant", "vorne"]
const REAR_NAMES := ["rear", "back", "tail", "trunk", "boot", "exhaust", "brakelight", "brake_light", "spoiler", "arriere", "hinten"]
const WHEEL_NAMES := ["wheel", "tire", "tyre", "rueda", "roue", "reifen"]
const NOT_WHEEL_NAMES := ["steer", "caliper", "wheelhouse", "arch", "well"]

var error := ""
## Larger textures are scaled down to this.
var max_texture := 1024

## Pieces of the model: connected islands of triangles.
var _parts: Array[Part] = []
var _materials: Array[Material] = []
var _bounds: AABB


class Source:
	var vertices: PackedVector3Array
	var normals: PackedVector3Array
	var uvs: PackedVector2Array
	var colors: PackedColorArray
	var material := 0
	var name := ""
	var number := 0  # of the mesh node


class Part:
	var source: Source
	var indices := PackedInt32Array()
	var box: AABB


class Wheel:
	var center: Vector3
	var radius: float
	var half_width: float
	var side: int  # -1: x < middle, 1: x > middle
	var pair := false  # both wheels of the axle are one piece
	var fused := false  # part of the body, to be cut out
	var missing := false  # to be made


## `flip` turns the car around; `size` multiplies the size it would get by itself.
func build(root: Node3D, flip := false, size := 1.0) -> CarModel:
	_collect(root, Transform3D.IDENTITY, [0])
	if _parts.is_empty():
		error = "There is no 3D model in this file."
	if error:
		return null
	_drop_ground()
	_stand_up()
	var wheels := _find_wheels()
	var separate := not wheels.is_empty()
	if not separate:
		wheels = _find_fused_wheels()

	# Turn it so that it drives towards +z, in metres, standing on y = 0.
	var length := _bounds.size.z
	var scale := size * _guess_scale(length, wheels)
	var certainty := _front_score(wheels)
	var forward := certainty >= 0.0
	if flip:
		forward = not forward
	var middle := _bounds.get_center()
	var ground := _bounds.position.y
	if wheels:
		ground = INF
		middle.x = 0.0
		for wheel in wheels:
			ground = minf(ground, wheel.center.y - wheel.radius)
			middle.x += wheel.center.x / wheels.size()
	var turn := Basis(Vector3.UP, 0.0 if forward else PI).scaled(Vector3.ONE * scale)
	var place := Transform3D(turn, turn * -Vector3(middle.x, ground, middle.z))

	var car := CarModel.new()
	car.front_certainty = absf(certainty)
	car.found_wheels = separate
	for part in _parts:
		car.triangles += part.indices.size() / 3
	_fill(car, wheels, place)
	return car


# ---------------------------------------------------------------- reading the model

func _collect(node: Node, parent: Transform3D, counter: Array) -> void:
	var here := parent
	if node is Node3D:
		if not node.visible:
			return
		here = parent * node.transform
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is ImporterMeshInstance3D and node.mesh:
		mesh = node.mesh.get_mesh()
	if mesh:
		counter[0] += 1
		for surface in mesh.get_surface_count():
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var material: Material = mesh.surface_get_material(surface)
			if node is MeshInstance3D and node.get_active_material(surface):
				material = node.get_active_material(surface)
			_add_surface(mesh.surface_get_arrays(surface), material, here, "%s %s %s" % [
					node.get_parent().name if node.get_parent() else &"", node.name, material.resource_name if material else ""], counter[0])
	for child in node.get_children():
		_collect(child, here, counter)


func _add_surface(arrays: Array, material: Material, place: Transform3D, name: String, number: int) -> void:
	var source := Source.new()
	var found = arrays[Mesh.ARRAY_VERTEX]
	if found == null or found.is_empty() or not place.is_finite():
		return
	source.vertices = place * (found as PackedVector3Array)
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX]:
		indices = arrays[Mesh.ARRAY_INDEX]
	else:
		indices.resize(source.vertices.size())
		for i in indices.size():
			indices[i] = i
	var mirrored := place.basis.determinant() < 0.0
	if arrays[Mesh.ARRAY_NORMAL]:
		if absf(place.basis.determinant()) > 1e-20:
			source.normals = Transform3D(place.basis.inverse().transposed(), Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		else:
			return  # squashed to nothing
	if arrays[Mesh.ARRAY_TEX_UV]:
		source.uvs = arrays[Mesh.ARRAY_TEX_UV]
	if arrays[Mesh.ARRAY_COLOR] and material is BaseMaterial3D and material.vertex_color_use_as_albedo:
		source.colors = arrays[Mesh.ARRAY_COLOR]
	source.material = _materials.find(material)
	if source.material < 0:
		source.material = _materials.size()
		_materials.append(material)
	source.name = name.to_lower()
	source.number = number
	_split(source, indices, mirrored)


## Splits a surface into connected pieces. Corners at the same place count as connected.
func _split(source: Source, indices: PackedInt32Array, mirrored: bool) -> void:
	var count := 0
	for part in _parts:
		count += part.indices.size() / 3
	if count + indices.size() / 3 > MAX_TRIANGLES:
		error = "This model is too detailed: more than %d triangles." % MAX_TRIANGLES
		return
	var vertices := source.vertices
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var grid := maxf(box.get_longest_axis_size() / 50000.0, 1e-9)
	var first := {}
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	for i in vertices.size():
		var key := Vector3i((vertices[i] - box.position) / grid)
		if not first.has(key):
			first[key] = i
		parent[i] = first[key]
	for i in range(0, indices.size() - 2, 3):
		var a := indices[i]
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		for k in 2:
			var b := indices[i + 1 + k]
			while parent[b] != b:
				parent[b] = parent[parent[b]]
				b = parent[b]
			parent[b] = a
	var pieces := {}
	for i in range(0, indices.size() - 2, 3):
		var a := indices[i]
		while parent[a] != a:
			a = parent[a]
		var part: Part = pieces.get(a)
		if part == null:
			part = Part.new()
			part.source = source
			part.box = AABB(vertices[indices[i]], Vector3.ZERO)
			pieces[a] = part
			_parts.append(part)
		part.indices.append(indices[i])
		part.indices.append(indices[i + 2 if mirrored else i + 1])
		part.indices.append(indices[i + 1 if mirrored else i + 2])
		part.box = part.box.expand(vertices[indices[i]]).expand(vertices[indices[i + 1]]).expand(vertices[indices[i + 2]])


func _measure() -> void:
	_bounds = _parts[0].box
	for part in _parts:
		_bounds = _bounds.merge(part.box)


## Many models stand on a floor or on a painted shadow. It must not count as part of the car.
func _drop_ground() -> void:
	_measure()
	for part: Part in _parts.duplicate():
		var flat := part.box.size.y < _bounds.size.y * 0.02 and part.box.position.y < _bounds.position.y + _bounds.size.y * 0.06
		flat = flat and part.box.size.x * part.box.size.z > _bounds.size.x * _bounds.size.z * 0.5
		var slab := part.box.size.y < _bounds.size.y * 0.1 and part.box.position.y < _bounds.position.y + _bounds.size.y * 0.02 \
				and part.box.size.x > _bounds.size.x * 0.98 and part.box.size.z > _bounds.size.z * 0.98
		if (flat or slab) and _parts.size() > 1:
			_parts.erase(part)
	_measure()


## Makes y the height and z the length.
func _stand_up() -> void:
	var turn := Basis.IDENTITY
	if _bounds.size.y > maxf(_bounds.size.x, _bounds.size.z) * 1.15:
		turn = Basis(Vector3.RIGHT, -PI / 2.0)  # saved with z as the height
	var size := (turn * _bounds.size).abs()
	if size.x > size.z:
		turn = Basis(Vector3.UP, PI / 2.0) * turn
	if turn.is_equal_approx(Basis.IDENTITY):
		return
	var place := Transform3D(turn, Vector3.ZERO)
	var done := {}
	for part in _parts:
		if not done.has(part.source):
			done[part.source] = true
			part.source.vertices = place * part.source.vertices
			part.source.normals = place * part.source.normals
		part.box = place * part.box
	_measure()


# ---------------------------------------------------------------- wheels

func _find_wheels() -> Array[Wheel]:
	# A wheel can be one island, or one surface, or one node made of many islands.
	var groups: Array[Array] = []
	var together := {}
	for part in _parts:
		groups.append([part])
		for key: String in ["s%d" % part.source.get_instance_id(), "n%d" % part.source.number]:
			if not together.has(key):
				together[key] = []
			together[key].append(part)
	for key: String in together:
		if together[key].size() > 1:
			groups.append(together[key])

	var round_things: Array[Wheel] = []
	for group in groups:
		var wheel := _as_wheel(group)
		if wheel:
			round_things.append(wheel)
	round_things.sort_custom(func(a: Wheel, b: Wheel) -> bool: return a.radius > b.radius)
	if round_things.is_empty():
		return []

	# Keep the outermost ring of each: tyre, not rim or brake disc.
	var wheels: Array[Wheel] = []
	for wheel in round_things:
		for side: int in [-1, 1]:
			if not wheel.pair and side != wheel.side:
				continue
			var known := wheels.any(func(w: Wheel) -> bool:
				return w.side == side and Vector2(w.center.z - wheel.center.z, w.center.y - wheel.center.y).length() < w.radius * 0.7)
			if not known and wheel.radius > round_things[0].radius * 0.55:
				var one := Wheel.new()
				one.center = wheel.center
				one.radius = wheel.radius
				one.half_width = wheel.half_width
				one.side = side
				one.pair = wheel.pair
				if wheel.pair:
					var width := wheel.radius * 0.6
					one.center.x = wheel.center.x + side * (wheel.half_width - width / 2.0)
					one.half_width = width / 2.0
				wheels.append(one)

	# Axles: a wheel needs a partner on the other side; a missing one is added as its mirror image.
	var middle := _bounds.get_center().x
	var complete: Array[Wheel] = []
	for wheel in wheels:
		complete.append(wheel)
		if not wheels.any(func(w: Wheel) -> bool: return w.side != wheel.side and absf(w.center.z - wheel.center.z) < wheel.radius * 0.6):
			var other := Wheel.new()
			other.center = Vector3(2.0 * middle - wheel.center.x, wheel.center.y, wheel.center.z)
			other.radius = wheel.radius
			other.half_width = wheel.half_width
			other.side = -wheel.side
			complete.append(other)
	complete.sort_custom(func(a: Wheel, b: Wheel) -> bool: return a.center.z > b.center.z)
	if complete.size() < 4 or complete.size() > 16 or complete[0].center.z - complete[-1].center.z < _bounds.size.z * 0.3:
		return []
	return complete


## Checks whether these pieces together look like a wheel from the side: round, low, not too thick.
func _as_wheel(group: Array) -> Wheel:
	var box: AABB = group[0].box
	for part: Part in group:
		box = box.merge(part.box)
	var across := (box.size.y + box.size.z) / 2.0
	var length := _bounds.size.z
	var name: String = group[0].source.name
	var has_name := func(n: String) -> bool: return name.contains(n)
	if NOT_WHEEL_NAMES.any(has_name):
		return null
	var named := WHEEL_NAMES.any(has_name)  # then it may be at an angle or a little squashed
	if across < length * 0.055 or across > length * 0.52 or absf(box.size.y - box.size.z) > across * (0.25 if named else 0.14):
		return null
	if box.position.y - _bounds.position.y > across * (0.5 if named else 0.25):
		return null
	var center := box.get_center()
	var offset := center.x - _bounds.get_center().x
	var pair := absf(offset) < _bounds.size.x * 0.12 and box.size.x > _bounds.size.x * 0.55
	if not pair and (absf(offset) < _bounds.size.x * 0.15 or box.size.x > across * 1.1):
		return null
	# Round: nothing sticks out of the circle, and the rim is there on all sides.
	var sectors := 0
	for part: Part in group:
		for i in part.indices:
			var v := part.source.vertices[i]
			var out := Vector2(v.z - center.z, v.y - center.y)
			var far := out.length() / (across / 2.0)
			if far > (1.25 if named else 1.1):
				return null
			if far > (0.7 if named else 0.82):
				sectors |= 1 << (int((out.angle() + PI) / TAU * 8.0) % 8)
	if sectors != 255:
		return null
	var wheel := Wheel.new()
	wheel.center = center
	wheel.radius = across / 2.0
	wheel.half_width = box.size.x / 2.0
	wheel.side = 1 if offset > 0.0 else -1
	wheel.pair = pair
	return wheel


## For models whose wheels are one piece with the body: looks at the lower outline from the side.
## Where it is round and stands on the ground there is a wheel.
func _find_fused_wheels() -> Array[Wheel]:
	const BINS := 160
	var length := _bounds.size.z
	var middle := _bounds.get_center().x
	var outline := PackedFloat32Array()
	outline.resize(BINS)
	outline.fill(INF)
	var low := _bounds.position.y + _bounds.size.y * 0.45
	for part in _parts:
		if part.box.position.y > low:
			continue
		var vertices := part.source.vertices
		for i in range(0, part.indices.size(), 3):
			for k in 3:
				var a := vertices[part.indices[i + k]]
				var b := vertices[part.indices[i + (k + 1) % 3]]
				if minf(a.y, b.y) > low:
					continue
				var steps := clampi(ceili(absf(a.z - b.z) / length * BINS), 1, BINS)
				for step in steps:
					var p := a.lerp(b, float(step) / steps)
					var bin := clampi(int((p.z - _bounds.position.z) / length * BINS), 0, BINS - 1)
					outline[bin] = minf(outline[bin], p.y)
	var found: Array[Vector4] = []  # score, z, y, radius
	for c in range(8, BINS - 8):
		for size in range(8, 20):  # radius in bins: 5 to 12 % of the length
			var radius := size * length / BINS
			if radius > _bounds.size.y * 0.34:
				break
			var ground := INF
			for d in range(-2, 3):
				ground = minf(ground, outline[c + d])
			if ground > _bounds.position.y + radius * 0.35:
				continue
			var error := 0.0
			var reach := int(size * 0.85)
			var samples := 0
			for d in range(-reach, reach + 1):
				if c + d >= 0 and c + d < BINS:
					var ideal := radius - sqrt(maxf(radius * radius - pow(d * length / BINS, 2.0), 0.0))
					error += minf(absf(outline[c + d] - ground - ideal) / radius, 1.0)
					samples += 1
			error /= samples
			# Next to the wheel the car does not reach the ground.
			var gap := 0.0
			for side: int in [-1, 1]:
				for d in range(int(size * 1.1), int(size * 1.4) + 1):
					var at := c + side * d
					gap += clampf((outline[at] - ground) / radius, 0.0, 0.8) if at >= 0 and at < BINS else 0.8
			gap /= 2 * (int(size * 1.4) + 1 - int(size * 1.1))
			var score := gap - error * 3.0
			if score > -0.25:
				found.append(Vector4(score, _bounds.position.z + (c + 0.5) * length / BINS, ground, radius))
	found.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x > b.x)
	found.resize(mini(found.size(), 260))
	_add_rim_evidence(found, middle)
	found.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x > b.x)
	found = found.filter(func(a: Vector4) -> bool: return a.x > 0.55)
	var best := []
	for first in found:
		for second in found:
			var apart := absf(first.y - second.y)
			if apart > length * 0.38 and apart < length * 0.85 and maxf(first.w, second.w) < minf(first.w, second.w) * 1.4 and absf(first.z - second.z) < length * 0.02:
				best = [first, second]
				break
		if best:
			break
	var wheels: Array[Wheel] = []
	if best.is_empty():
		return wheels
	for axle: Vector4 in best:
		var center_y := axle.z + axle.w
		for side: int in [-1, 1]:
			var outside := 0.0
			for part in _parts:
				for i in part.indices:
					var v := part.source.vertices[i]
					if Vector2(v.z - axle.y, v.y - center_y).length() < axle.w * 0.98:
						outside = maxf(outside, (v.x - middle) * side)
			var wheel := Wheel.new()
			wheel.radius = axle.w
			wheel.half_width = axle.w * 0.36
			wheel.center = Vector3(middle + side * (outside - wheel.half_width), center_y, axle.y)
			wheel.side = side
			wheel.fused = true
			wheels.append(wheel)
	return wheels


## A real wheel has corners all around its edge, and hardly any just inside of the edge. Adds up
## to 1 to the score (x) of each circle (y: z of the middle, z: ground, w: radius).
func _add_rim_evidence(circles: Array[Vector4], middle: float) -> void:
	var points := PackedVector2Array()
	var low := _bounds.position.y + _bounds.size.y * 0.6
	for part in _parts:
		for i in part.indices:
			var v := part.source.vertices[i]
			if v.y < low and absf(v.x - middle) > _bounds.size.x * 0.27:
				points.append(Vector2(v.z, v.y))
	if points.size() > 30000:
		var fewer := PackedVector2Array()
		for i in range(0, points.size(), ceili(points.size() / 30000.0)):
			fewer.append(points[i])
		points = fewer
	# In fields, so that each circle looks only at what is close.
	var step := _bounds.size.z / 40.0
	var fields := {}
	for p in points:
		var key := Vector2i((p / step).floor())
		if not fields.has(key):
			fields[key] = PackedVector2Array()
		fields[key].append(p)
	for n in circles.size():
		var circle := circles[n]
		var center := Vector2(circle.y, circle.z + circle.w)
		var reach := Vector2.ONE * circle.w * 1.06
		var from := Vector2i(((center - reach) / step).floor())
		var to := Vector2i(((center + reach) / step).floor())
		var on_edge := 0
		for z in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				for p: Vector2 in fields.get(Vector2i(z, y), PackedVector2Array()):
					var out := p - center
					if absf(out.length() / circle.w - 1.0) < 0.045:
						on_edge |= 1 << (int((out.angle() + PI) / TAU * 16.0) % 16)
		var count := 0
		for bit in 16:
			count += on_edge >> bit & 1
		circles[n].x += count / 16.0


## Takes the triangles of fused wheels out of the pieces of the body.
func _cut_out(part: Part, wheels: Array[Wheel], of_wheel: Array[Array]) -> Part:
	var rest := Part.new()
	rest.source = part.source
	rest.box = part.box
	var cut := {}
	for i in range(0, part.indices.size(), 3):
		var home := -1
		for w in wheels.size():
			var wheel := wheels[w]
			var inside := true
			for k in 3:
				var v := part.source.vertices[part.indices[i + k]] - wheel.center
				inside = inside and absf(v.x) < wheel.half_width * 1.35 and v.y * v.y + v.z * v.z < pow(wheel.radius * 1.015, 2.0)
			if inside:
				home = w
				break
		var target := rest
		if home >= 0:
			if not cut.has(home):
				cut[home] = Part.new()
				cut[home].source = part.source
				of_wheel[home].append(cut[home])
			target = cut[home]
		for k in 3:
			target.indices.append(part.indices[i + k])
	return rest


## Does what was cut out look like a whole wheel from outside?
func _is_whole(parts: Array, wheel: Wheel) -> bool:
	var sectors := 0
	for part: Part in parts:
		for i in part.indices:
			var v := part.source.vertices[i] - wheel.center
			var out := Vector2(v.z, v.y)
			if out.length() > wheel.radius * 0.72 and v.x * wheel.side > 0.0:
				sectors |= 1 << (int((out.angle() + PI) / TAU * 8.0) % 8)
	var count := 0
	for bit in 8:
		count += sectors >> bit & 1
	return count >= 7


## A plain wheel with five spokes, for models that come without. x is the axle.
static func make_wheel(radius: float, width: float) -> ArrayMesh:
	var tyre := SurfaceTool.new()
	var rim := SurfaceTool.new()
	for tool: SurfaceTool in [tyre, rim]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var normal := (c - a).cross(b - a).normalized()
		for v: Vector3 in [a, b, c, a, c, d]:
			tool.set_normal(normal)
			tool.add_vertex(v)
	var h := width / 2.0
	var ring := [Vector2(-h * 0.9, 0.66), Vector2(-h, 0.72), Vector2(-h, 0.92), Vector2(-h * 0.7, 1.0), Vector2(h * 0.7, 1.0), Vector2(h, 0.92), Vector2(h, 0.72), Vector2(h * 0.9, 0.66), Vector2(h * 0.55, 0.62), Vector2(-h * 0.55, 0.62), Vector2(-h * 0.9, 0.66)]
	var at := func(x: float, share: float, angle: float) -> Vector3: return Vector3(x, cos(angle) * share * radius, sin(angle) * share * radius)
	for i in 24:
		var a := i * TAU / 24.0
		var b := (i + 1) * TAU / 24.0
		for k in ring.size() - 1:
			quad.call(tyre if k < 7 else rim, at.call(ring[k].x, ring[k].y, a), at.call(ring[k + 1].x, ring[k + 1].y, a), at.call(ring[k + 1].x, ring[k + 1].y, b), at.call(ring[k].x, ring[k].y, b))
		quad.call(tyre, at.call(0.0, 0.0, a), at.call(0.0, 0.63, a), at.call(0.0, 0.63, b), at.call(0.0, 0.0, a))
		quad.call(tyre, at.call(0.0, 0.0, a), at.call(0.0, 0.63, b), at.call(0.0, 0.63, a), at.call(0.0, 0.0, a))
	for side: float in [-1.0, 1.0]:
		for i in 5:
			var a := i * TAU / 5.0
			var corners: Array = [at.call(h * 0.6 * side, 0.02, a - 1.4), at.call(h * 0.62 * side, 0.64, a - 0.17), at.call(h * 0.62 * side, 0.64, a + 0.17), at.call(h * 0.6 * side, 0.02, a + 1.4)]
			if side < 0.0:
				corners.reverse()
			quad.call(rim, corners[0], corners[1], corners[2], corners[3])
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.035, 0.035, 0.038)
	rubber.roughness = 0.9
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.62, 0.63, 0.66)
	metal.metallic = 0.7
	metal.roughness = 0.35
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	tyre.set_material(rubber)
	rim.set_material(metal)
	return rim.commit(tyre.commit())


## Index of the wheel that a piece belongs to, or -1 for the body.
func _wheel_of(box: AABB, wheels: Array[Wheel]) -> int:
	var center := box.get_center()
	for w in wheels.size():
		var wheel := wheels[w]
		var room := wheel.radius * 1.05
		if absf(center.y - wheel.center.y) + box.size.y / 2.0 > room or absf(center.z - wheel.center.z) + box.size.z / 2.0 > room:
			continue
		var side_room := maxf(wheel.half_width * 1.25, wheel.radius * 0.45)
		if absf(center.x - wheel.center.x) + box.size.x / 2.0 <= side_room:
			return w
	return -1


# ---------------------------------------------------------------- size and direction

## Files come in metres, centimetres, inches or anything. Wheels have much the same size on all cars.
func _guess_scale(length: float, wheels: Array[Wheel]) -> float:
	if length >= 3.0 and length <= 6.5:
		return 1.0
	if wheels.is_empty():
		return 4.4 / length
	var radius := 0.0
	for wheel in wheels:
		radius += wheel.radius / wheels.size()
	return clampf(length * 0.35 / radius, 3.4, 11.0) / length


## Positive when the front is towards +z. The larger, the surer.
func _front_score(wheels: Array[Wheel]) -> float:
	var middle := _bounds.get_center().z
	var half := _bounds.size.z / 2.0
	var score := 0.0
	# Names like "front_bumper" or "taillight".
	var seen := {}
	for part in _parts:
		if part.source.get_instance_id() in seen:
			continue
		seen[part.source.get_instance_id()] = true
		var where := 0.0
		for v in part.source.vertices:
			where += v.z
		where = (where / part.source.vertices.size() - middle) / half
		var front := FRONT_NAMES.any(func(n: String) -> bool: return part.source.name.contains(n))
		var rear := REAR_NAMES.any(func(n: String) -> bool: return part.source.name.contains(n))
		if front != rear and absf(where) > 0.2:
			score += signf(where) * (1.0 if front else -1.0)
	score = clampf(score, -3.0, 3.0)

	# The outline: highest point of the car in slices along its length. Seen from above, an open
	# load bed or back seat is deep in the middle between higher sides; a bonnet is not.
	var map := _height_map()
	var tops := PackedFloat32Array()
	var hollow := PackedFloat32Array()
	for slice in 24:
		var row := map.slice(slice * 10, slice * 10 + 10)
		var center := maxf(row[4], row[5])
		tops.append(maxf(center, maxf(row[3], row[6])))
		hollow.append(clampf(minf(maxf(row[0], row[1]), maxf(row[8], row[9])) - center, 0.0, 0.3))
	# The bonnet is lower than the boot, and the roof lies behind the middle.
	var low := func(from: int, to: int) -> float:
		var total := 0.0
		for i in range(from, to):
			total += tops[i]
		return total / (to - from)
	var high_hollow := func(from: int, to: int) -> float:
		var total := 0.0
		for i in range(from, to):
			total += hollow[i]
		return total / (to - from)
	score += clampf((low.call(1, 6) - low.call(18, 23)) * 5.0, -1.2, 1.2)
	score += clampf((high_hollow.call(0, 10) - high_hollow.call(14, 24)) * 25.0, -3.0, 3.0)
	var roof := 0.0
	var weight := 0.0
	for i in 24:
		var high := maxf(tops[i] - 0.75, 0.0)
		roof += high * (i - 11.5) / 12.0
		weight += high
	if weight > 0.0:
		score -= clampf(roof / weight * 2.5, -0.8, 0.8)
	# With three axles the odd one out is in front.
	if wheels.size() >= 6:
		var mean := 0.0
		for wheel in wheels:
			mean += wheel.center.z / wheels.size()
		score += clampf((middle - mean) / half * 6.0, -1.5, 1.5)
	return score + 0.1  # +z is the front in glTF


## Heights from 0 to 1 seen from above: 24 slices along z with 10 fields across.
func _height_map() -> PackedFloat32Array:
	var map := PackedFloat32Array()
	map.resize(240)
	var fields := Vector3(10.0, 1.0, 24.0)
	for part in _parts:
		var vertices := part.source.vertices
		for i in range(0, part.indices.size(), 3):
			var a := (vertices[part.indices[i]] - _bounds.position) / _bounds.size * fields
			var b := (vertices[part.indices[i + 1]] - _bounds.position) / _bounds.size * fields
			var c := (vertices[part.indices[i + 2]] - _bounds.position) / _bounds.size * fields
			for v: Vector3 in [a, b, c]:
				var field := clampi(int(v.z), 0, 23) * 10 + clampi(int(v.x), 0, 9)
				map[field] = maxf(map[field], v.y)
			var turn := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
			if absf(turn) < 0.2:
				continue
			for z in range(maxi(int(minf(a.z, minf(b.z, c.z))), 0), mini(int(maxf(a.z, maxf(b.z, c.z))), 23) + 1):
				for x in range(maxi(int(minf(a.x, minf(b.x, c.x))), 0), mini(int(maxf(a.x, maxf(b.x, c.x))), 9) + 1):
					var u := ((b.z - c.z) * (x + 0.5 - c.x) + (c.x - b.x) * (z + 0.5 - c.z)) / turn
					var w := ((c.z - a.z) * (x + 0.5 - c.x) + (a.x - c.x) * (z + 0.5 - c.z)) / turn
					if u >= 0.0 and w >= 0.0 and u + w <= 1.0:
						map[z * 10 + x] = maxf(map[z * 10 + x], u * a.y + w * b.y + (1.0 - u - w) * c.y)
	return map


# ---------------------------------------------------------------- putting it together

func _fill(car: CarModel, wheels: Array[Wheel], place: Transform3D) -> void:
	var scale := place.basis.get_scale().x
	var order: Array[int] = []
	for i in wheels.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return (place * wheels[a].center).z > (place * wheels[b].center).z)

	var body: Array[Part] = []
	var of_wheel: Array[Array] = []
	for wheel in wheels:
		of_wheel.append([])
	for part in _parts:
		var w := _wheel_of(part.box, wheels)
		if w >= 0:
			of_wheel[w].append(part)
			continue
		var halves := _split_pair(part, wheels)
		if halves:
			for w2: int in halves:
				of_wheel[w2].append(halves[w2])
		else:
			body.append(part)

	if wheels and wheels[0].fused:
		for i in body.size():
			body[i] = _cut_out(body[i], wheels, of_wheel)
		# If the pieces do not make a wheel (often half of it hides in the body), a made one takes the place.
		for w in wheels.size():
			wheels[w].missing = not _is_whole(of_wheel[w], wheels[w])
		var any_missing := wheels.any(func(w: Wheel) -> bool: return w.missing)
		for wheel in wheels:
			wheel.missing = any_missing

	car.body = _mesh(body, place)
	var box := AABB(Vector3(0, 0.3, 0), Vector3.ZERO)
	var points := PackedVector3Array()
	for part in body:
		for i in part.indices:
			points.append(place * part.source.vertices[i])
	for p in points:
		box = box.expand(p)
	car.size = Vector3(2.0 * maxf(box.end.x, -box.position.x), box.end.y, box.size.z)

	if wheels.is_empty():
		var radius := clampf(box.size.z * 0.075, 0.2, 0.5)
		for spot: Vector2 in [Vector2(-1, 0.3), Vector2(1, 0.3), Vector2(-1, -0.3), Vector2(1, -0.3)]:
			car.wheel_meshes.append(make_wheel(radius, radius * 0.65))
			car.wheel_positions.append(Vector3(spot.x * box.size.x * 0.42, radius, box.get_center().z + spot.y * box.size.z))
			car.wheel_radii.append(radius)
			car.wheel_steers.append(1 if spot.y > 0.0 else 0)
	else:
		var foremost := (place * wheels[order[0]].center).z
		for w in order:
			var center := place * wheels[w].center
			var local := place
			local.origin -= center
			if wheels[w].missing:
				car.wheel_meshes.append(make_wheel(wheels[w].radius * scale * 1.02, wheels[w].half_width * scale * 2.1))
			else:
				car.wheel_meshes.append(_mesh(of_wheel[w], local) if of_wheel[w] else null)
			car.wheel_positions.append(center)
			car.wheel_radii.append(wheels[w].radius * scale)
			car.wheel_steers.append(1 if foremost - center.z < wheels[w].radius * scale else 0)
	car.hull = _hull(points, box, car.wheel_radii[0])
	car.headlight = _lamp(points, box, 1.0)
	car.taillight = _lamp(points, box, -1.0)


## Both wheels of an axle in one piece: cut it in the middle.
func _split_pair(part: Part, wheels: Array[Wheel]) -> Dictionary:
	for w in wheels.size():
		var wheel := wheels[w]
		if not wheel.pair or wheel.side > 0:
			continue
		var center := part.box.get_center()
		if absf(center.y - wheel.center.y) + part.box.size.y / 2.0 > wheel.radius * 1.05 or absf(center.z - wheel.center.z) + part.box.size.z / 2.0 > wheel.radius * 1.05:
			continue
		for other in wheels.size():
			if wheels[other].pair and wheels[other].side > 0 and absf(wheels[other].center.z - wheel.center.z) < wheel.radius * 0.5:
				var middle := (wheel.center.x + wheels[other].center.x) / 2.0
				var halves := {w: Part.new(), other: Part.new()}
				for half: Part in halves.values():
					half.source = part.source
				for i in range(0, part.indices.size(), 3):
					var x := 0.0
					for k in 3:
						x += part.source.vertices[part.indices[i + k]].x / 3.0
					for k in 3:
						halves[w if x < middle else other].indices.append(part.indices[i + k])
				return halves
	return {}


## One mesh with one surface per material: few draw calls, whatever the file looked like.
func _mesh(parts: Array, place: Transform3D) -> ArrayMesh:
	var by_material := {}
	for part: Part in parts:
		if part.indices.is_empty():
			continue
		if not by_material.has(part.source.material):
			by_material[part.source.material] = []
		by_material[part.source.material].append(part)
	var normal_basis := place.basis.orthonormalized()
	var mesh := ImporterMesh.new()
	for material: int in by_material:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		var group: Array = by_material[material]
		var has_normals := group.all(func(p: Part) -> bool: return not p.source.normals.is_empty())
		var has_colors := group.any(func(p: Part) -> bool: return not p.source.colors.is_empty())
		var known := {}  # source -> {old index: new index}
		for part: Part in group:
			var source := part.source
			if not known.has(source):
				known[source] = {}
			var renumber: Dictionary = known[source]
			for i in part.indices:
				var at: int = renumber.get(i, -1)
				if at < 0:
					at = vertices.size()
					renumber[i] = at
					vertices.append(place * source.vertices[i])
					if has_normals:
						normals.append((normal_basis * source.normals[i]).normalized())
					uvs.append(source.uvs[i] if source.uvs else Vector2.ZERO)
					if has_colors:
						colors.append(source.colors[i] if source.colors else Color.WHITE)
				indices.append(at)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		if has_normals:
			arrays[Mesh.ARRAY_NORMAL] = normals
		if has_colors:
			arrays[Mesh.ARRAY_COLOR] = colors
		var ready := _tidy(_materials[material])
		var wants_tangents: bool = ready is BaseMaterial3D and ready.normal_enabled
		if not has_normals or wants_tangents:
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			if not has_normals:
				tool.generate_normals()
			if wants_tangents:
				tool.generate_tangents()
			arrays = tool.commit_to_arrays()
		mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, ready, ready.resource_name)
	mesh.generate_lods(25.0, 60.0, [])
	return mesh.get_mesh()


var _tidied := {}

## Makes a material cheap enough for phones: smaller textures, no needless transparency.
func _tidy(material: Material) -> Material:
	if _tidied.has(material):
		return _tidied[material]
	var result: Material
	if material is BaseMaterial3D:
		result = material.duplicate()
		for slot in BaseMaterial3D.TEXTURE_MAX:
			var texture: Texture2D = result.get_texture(slot)
			if texture:
				result.set_texture(slot, _shrink(texture))
		if result.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and result.albedo_color.a > 0.98:
			var image: Image = result.albedo_texture.get_image() if result.albedo_texture else null
			if image and image.is_compressed():
				image.decompress()
			match image.detect_alpha() if image else Image.ALPHA_NONE:
				Image.ALPHA_NONE:
					result.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				Image.ALPHA_BLEND when _mostly_solid(image):  # a whole car with some glass in one material
					result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
				Image.ALPHA_BIT:
					result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		elif result.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and result.albedo_color.a < 0.04:
			result.albedo_color.a = 0.2  # glass that nobody would see
		# Plain colours without any texture look like plastic: give them the shine of paint and glass.
		var solid: bool = result.albedo_texture == null and result.roughness_texture == null and result.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		if solid and result.metallic < 0.1 and result.roughness > 0.35:
			var label: String = result.resource_name.to_lower()
			if ["window", "glass", "windshield"].any(func(n: String) -> bool: return label.contains(n)):
				result.albedo_color = result.albedo_color.darkened(0.75)
				result.roughness = 0.06
				result.metallic = 0.35
			elif result.albedo_color.v > 0.25 and not WHEEL_NAMES.any(func(n: String) -> bool: return label.contains(n)):
				result.roughness = 0.24
				result.metallic = 0.3
				result.metallic_specular = 0.7
	else:
		result = StandardMaterial3D.new()
		result.albedo_color = Color(0.6, 0.6, 0.62)
		result.roughness = 0.5
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		result.disable_receive_shadows = true  # two-sided car bodies get striped by their own shadow there
	_tidied[material] = result
	return result


func _mostly_solid(image: Image) -> bool:
	var solid := 0
	for i in 256:
		if image.get_pixel((i % 16) * image.get_width() / 16, (i / 16) * image.get_height() / 16).a > 0.9:
			solid += 1
	return solid > 100


func _shrink(texture: Texture2D) -> Texture2D:
	if _tidied.has(texture):
		return _tidied[texture]
	var result := texture
	if not texture is CompressedTexture2D:  # those were prepared by the editor
		var image := texture.get_image()
		if image and not image.is_empty():
			if image.is_compressed():
				image.decompress()
			var largest := maxi(image.get_width(), image.get_height())
			if largest > max_texture:
				image.clear_mipmaps()
				image.resize(maxi(image.get_width() * max_texture / largest, 1), maxi(image.get_height() * max_texture / largest, 1), Image.INTERPOLATE_BILINEAR)
			if not image.has_mipmaps():
				image.generate_mipmaps()
			result = ImageTexture.create_from_image(image)
	_tidied[texture] = result
	return result


## A few outermost points of the body, lifted off the ground, for the collision shape.
func _hull(points: PackedVector3Array, box: AABB, wheel_radius: float) -> PackedVector3Array:
	var hull := PackedVector3Array()
	var floor_height := minf(maxf(wheel_radius * 0.8, box.position.y), box.end.y * 0.5)
	for i in 48:
		var y := 1.0 - 2.0 * (i + 0.5) / 48.0
		var ring := sqrt(1.0 - y * y)
		var direction := Vector3(cos(i * 2.39996) * ring, y, sin(i * 2.39996) * ring)
		var best := points[0] if points else Vector3.ZERO
		for p in points:
			if p.dot(direction) > best.dot(direction):
				best = p
		best.y = maxf(best.y, floor_height)
		if not hull.has(best):
			hull.append(best)
	return hull


## Where a lamp would sit: the outermost point of the body near the corner, at bonnet height.
func _lamp(points: PackedVector3Array, box: AABB, end: float) -> Vector3:
	var x := box.size.x * 0.36
	var y := lerpf(box.position.y, box.end.y, 0.42)
	var best := -INF
	for p in points:
		if absf(absf(p.x) - x) < box.size.x * 0.1 and absf(p.y - y) < box.size.y * 0.1:
			best = maxf(best, p.z * end)
	if best == -INF:
		best = box.size.z / 2.0
	return Vector3(x, y, best * end)
