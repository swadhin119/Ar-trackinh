extends SceneTree
## Makes the game's own cars ready beforehand, so that phones need not: cars/*.glb become cars/*.res.
## Run after tools/import_vehicles.py and an import:  godot --headless --path . -s tools/bake_cars.gd [-- name ...]


var _colored: Image


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	for file in DirAccess.get_files_at("res://cars"):
		if file.get_extension() != "glb" or not only.is_empty() and file.get_basename() not in only:
			continue
		var root: Node = load("res://cars/" + file).instantiate()
		var builder := CarBuilder.new()
		builder.max_body = 1 << 24  # they were made small by hand
		builder.max_wheel = 1 << 24
		var model := builder.build(root, false, 1.488 if file.begins_with("scania") else 1.0)  # as Garage.LARGER, which cannot be named here
		root.free()
		if model == null:
			printerr(file, ": ", builder.error)
			continue
		model.far = _from_afar(model)
		ResourceSaver.save(model, "res://cars/%s.res" % file.get_basename(), ResourceSaver.FLAG_COMPRESS)
		print(file, "  size ", model.size.snappedf(0.01), "  wheels ", model.wheel_positions, "  surfaces ", model.body.get_surface_count(), "  triangles ", model.triangles, "  front ", snappedf(model.front_certainty, 0.1))
	quit()



## The whole car, wheels included, for the distance: two surfaces without pictures, their colours in
## the corners. The pictures' many seams would keep it from becoming simple.
func _from_afar(model: CarModel) -> ArrayMesh:
	var result := ArrayMesh.new()
	for name: String in ["paint", "trim"]:
		var known := {}  # place -> number
		var places := PackedVector3Array()
		var colors: Array[Color] = []
		var normals := PackedVector3Array()
		var counts := PackedInt32Array()
		var indices := PackedInt32Array()
		var shine := Vector2.ZERO
		var look: StandardMaterial3D
		var meshes: Array = [[model.body, Vector3.ZERO]]
		for i in model.wheel_meshes.size():
			meshes.append([model.wheel_meshes[i], model.wheel_positions[i]])
		for entry: Array in meshes:
			var mesh: ArrayMesh = entry[0]
			for surface in mesh.get_surface_count() if mesh else 0:
				var material: StandardMaterial3D = mesh.surface_get_material(surface)
				if material.resource_name == "badge" or (material.resource_name == "paint" and mesh == model.body) != (name == "paint"):
					continue
				look = material
				var picture := material.albedo_texture.get_image()
				picture.decompress()
				_colored = picture
				var rough := material.roughness_texture.get_image()
				rough.decompress()
				var arrays := mesh.surface_get_arrays(surface)
				var corner := PackedInt32Array()
				for i in arrays[Mesh.ARRAY_VERTEX].size():
					var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i] + entry[1]
					var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
					var color := _pixel(picture, uv) * (arrays[Mesh.ARRAY_COLOR][i] as Color if arrays[Mesh.ARRAY_COLOR] else Color.WHITE)
					var orm := _pixel(rough, uv)
					shine += Vector2(orm.g, orm.b)
					var key := at.snappedf(0.015 if name == "paint" else 0.075)  # loose bits of the trim melt together
					if not known.has(key):
						known[key] = places.size()
						places.append(at)
						colors.append(Color(0, 0, 0))
						normals.append(Vector3.ZERO)
						counts.append(0)
					var n: int = known[key]
					colors[n] += color
					normals[n] += arrays[Mesh.ARRAY_NORMAL][i]
					counts[n] += 1
					corner.append(n)
				for i in range(0, arrays[Mesh.ARRAY_INDEX].size(), 3):
					var three := PackedInt32Array([corner[arrays[Mesh.ARRAY_INDEX][i]], corner[arrays[Mesh.ARRAY_INDEX][i + 1]], corner[arrays[Mesh.ARRAY_INDEX][i + 2]]])
					if three[0] != three[1] and three[1] != three[2] and three[0] != three[2]:
						indices.append_array(three)
		var total := 0
		var tints := PackedColorArray()
		for i in places.size():
			total += counts[i]
			tints.append(Color(colors[i] / counts[i], 1.0))
			normals[i] = normals[i].normalized() if normals[i].length() > 0.01 else Vector3.UP
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_INDEX] = indices
		var versions: Array[PackedInt32Array] = []
		for step: Array in [[1500, 0.012], [600, 0.04], [220, 0.12]]:
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			versions.append(tool.generate_lod(step[1], step[0] * 3))
		arrays[Mesh.ARRAY_INDEX] = versions[0]
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.1: versions[1], 0.3: versions[2]})
		var paint := StandardMaterial3D.new()
		paint.resource_name = name
		paint.vertex_color_use_as_albedo = true
		paint.albedo_color = look.albedo_color
		paint.roughness = shine.x / total
		paint.metallic = minf(shine.y / total, 0.25)  # the glitter of small parts would be noise
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		result.surface_set_material(result.get_surface_count() - 1, paint)
		result.surface_set_name(result.get_surface_count() - 1, name)
		print("   far ", name, " ", indices.size() / 3, " -> ", versions.map(func(v: PackedInt32Array) -> int: return v.size() / 3), " rough ", snappedf(paint.roughness, 0.01), " metal ", snappedf(paint.metallic, 0.01))
	return result


## Linear, as the corners' colours are.
func _pixel(image: Image, uv: Vector2) -> Color:
	return image.get_pixel(clampi(int(uv.x * image.get_width()), 0, image.get_width() - 1), clampi(int(uv.y * image.get_height()), 0, image.get_height() - 1)).srgb_to_linear() \
			if image == _colored else image.get_pixel(clampi(int(uv.x * image.get_width()), 0, image.get_width() - 1), clampi(int(uv.y * image.get_height()), 0, image.get_height() - 1))
