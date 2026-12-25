extends SceneTree
## Makes the vehicles of tools/import_army.py ready to drive: vehicles/army/*.res beside their GLB files.
## Run after an import:  godot --headless --path . -s tools/bake_army.gd

const DIR := "res://vehicles/army/"


func _initialize() -> void:
	for name: String in ["jeep", "launcher", "tank"]:
		var root: Node = load(DIR + name + ".glb").instantiate()
		var parts := {}
		for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			parts[String(part.name)] = part
		var body: MeshInstance3D = parts.body
		var look := StandardMaterial3D.new()
		look.resource_name = "paint"
		look.vertex_color_use_as_albedo = true
		look.albedo_texture = load(DIR + name + "_color.png")
		look.roughness = 0.75
		look.metallic_specular = 0.35
		var model := CarModel.new()
		model.body = _mesh([[body.mesh, Vector3.ZERO]], look)
		var box := body.mesh.get_aabb()
		var all: Array[Array] = [[body.mesh, Vector3.ZERO]]
		for i in 20:
			if not parts.has("wheel_%d" % i):
				break
			var wheel: MeshInstance3D = parts["wheel_%d" % i]
			var size := wheel.mesh.get_aabb()
			model.wheel_meshes.append(_mesh([[wheel.mesh, Vector3.ZERO]], look))
			model.wheel_positions.append(wheel.position)
			model.wheel_radii.append(size.size.y / 2.0)
			model.wheel_steers.append(1 if wheel.position.z > (0.3 if name == "jeep" else 1.5) else 0)
			all.append([wheel.mesh, wheel.position])
			box = box.merge(AABB(size.position + wheel.position, size.size))
		if name == "tank":  # its tracks do not turn; springs under them carry it
			for z: float in [3.1, 0.0, -3.4]:
				for x: float in [-1.9, 1.9]:
					model.wheel_meshes.append(null)
					model.wheel_positions.append(Vector3(x, 0.55, z))
					model.wheel_radii.append(0.55)
					model.wheel_steers.append(0)
			ResourceSaver.save(_mesh([[parts.turret.mesh, Vector3.ZERO]], look), DIR + "turret.res", ResourceSaver.FLAG_COMPRESS)
			print("turret at ", parts.turret.position, " ", parts.turret.mesh.get_aabb())
		model.far = _mesh(all, look)
		model.size = Vector3(box.size.x, box.end.y, box.size.z)
		model.found_wheels = true
		model.front_certainty = 1.0
		var clear := 0.45 if name == "tank" else model.wheel_radii[0] * 0.9
		var points := PackedVector3Array()
		var mesh: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for point in mesh:
			points.append(Vector3(point.x, maxf(point.y, clear), point.z))
		var hull := ConvexPolygonShape3D.new()
		var few := PackedVector3Array()
		for direction in 60:  # the farthest corner in every direction
			var y := 1.0 - 2.0 * (direction + 0.5) / 60.0
			var angle := direction * 2.39996
			var way := Vector3(cos(angle) * sqrt(1.0 - y * y), y, sin(angle) * sqrt(1.0 - y * y))
			var best := points[0]
			for point in points:
				if point.dot(way) > best.dot(way):
					best = point
			if best not in few:
				few.append(best)
		model.hull = few
		var front := box.end.z
		model.headlight = Vector3(box.size.x * 0.36, model.size.y * 0.42, front)
		model.taillight = Vector3(box.size.x * 0.38, model.size.y * 0.42, box.position.z)
		for shape: ArrayMesh in [model.body, model.far]:
			model.triangles = maxi(model.triangles, shape.surface_get_array_index_len(0) / 3)
		ResourceSaver.save(model, DIR + name + ".res", ResourceSaver.FLAG_COMPRESS)
		print(name, "  size ", model.size.snappedf(0.01), "  wheels ", model.wheel_positions, " ", model.wheel_radii, "  hull ", few.size(), "  triangles ", model.triangles, "  z ", box.position.z, " ", box.end.z)
		root.free()
	quit()


## Everything as one mesh with simpler versions for the distance.
func _mesh(parts: Array[Array], look: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	for part in parts:
		tool.append_from(part[0], 0, Transform3D(Basis.IDENTITY, part[1]))
	tool.index()
	var arrays := tool.commit_to_arrays()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, -1.0, [])
	var mesh := importer.get_mesh()
	mesh.surface_set_material(0, look)
	return mesh
