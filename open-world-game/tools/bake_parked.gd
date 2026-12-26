extends SceneTree
## Much simpler versions of the cars, for those parked along the streets of the cities: cars/NAME_parked.res (close by)
## and NAME_parked_far.res. One surface each; the colours are in the corners, with alpha 0 where the paint is.
## Run after tools/bake_cars.gd:  godot --headless --path . -s tools/bake_parked.gd


func _initialize() -> void:
	for path in DirAccess.get_files_at("res://cars"):
		if path.get_extension() != "glb" or path.begins_with("scania"):
			continue
		var file := path.get_basename()
		var far: ArrayMesh = load("res://cars/%s.res" % file).far
		var line := file
		for each: Array in [["_parked", 0.012, 0.02], ["_parked_far", 0.13, 0.17]]:
			var all := SurfaceTool.new()
			all.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in far.get_surface_count():
				var arrays := _welded(far.surface_get_arrays(i), 0.0 if i == 0 else 1.0, Color.WHITE if i == 0 else far.surface_get_material(i).albedo_color, each[1 + mini(i, 1)])
				for n: int in arrays[Mesh.ARRAY_INDEX]:
					all.set_normal(arrays[Mesh.ARRAY_NORMAL][n])
					all.set_color(arrays[Mesh.ARRAY_COLOR][n])
					all.add_vertex(arrays[Mesh.ARRAY_VERTEX][n])
			all.index()
			var made := all.commit()
			line += "  %d" % (made.surface_get_array_index_len(0) / 3)
			ResourceSaver.save(made, "res://cars/%s%s.res" % [file, each[0]], ResourceSaver.FLAG_COMPRESS)
		print(line)
	quit()


## Corners that lie together become one, in the middle of them, and what is then double or flat goes.
func _welded(arrays: Array, alpha: float, tint: Color, grid: float) -> Array:
	var known := {}
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var counts := PackedFloat32Array()
	var to := PackedInt32Array()
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		var key := at.snappedf(grid)
		if not known.has(key):
			known[key] = places.size()
			places.append(Vector3.ZERO)
			counts.append(0.0)
			colors.append(Color(0, 0, 0, 0))
			normals.append(Vector3.ZERO)
		places[known[key]] += at
		counts[known[key]] += 1.0
		colors[known[key]] += (arrays[Mesh.ARRAY_COLOR][i] if arrays[Mesh.ARRAY_COLOR] else Color.WHITE) * tint.srgb_to_linear()
		normals[known[key]] += arrays[Mesh.ARRAY_NORMAL][i]
		to.append(known[key])
	for i in normals.size():
		places[i] /= counts[i]
		colors[i] = Color(colors[i] / counts[i], alpha)
		normals[i] = normals[i].normalized() if normals[i].length() > 0.01 else Vector3.UP
	var corners := PackedInt32Array()
	var seen := {}
	for i in range(0, arrays[Mesh.ARRAY_INDEX].size(), 3):
		var a := to[arrays[Mesh.ARRAY_INDEX][i]]
		var b := to[arrays[Mesh.ARRAY_INDEX][i + 1]]
		var c := to[arrays[Mesh.ARRAY_INDEX][i + 2]]
		var three := [a, b, c]
		three.sort()
		if a != b and b != c and a != c and not seen.has(three):
			seen[three] = true
			corners.append_array([a, b, c])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = places
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = corners
	return out
