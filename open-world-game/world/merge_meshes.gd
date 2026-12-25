extends Node3D
## Joins the meshes of all child nodes that share a material, so that they are drawn in one go.


func _ready() -> void:
	var tools := {}
	for child in get_children():
		var part := child as MeshInstance3D
		if not part:
			continue
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface)
			if not tools.has(material):
				tools[material] = SurfaceTool.new()
				tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[material].append_from(part.mesh, surface, part.transform)
		part.queue_free()
	var mesh := ArrayMesh.new()
	for material: Material in tools:
		tools[material].set_material(material)
		tools[material].commit(mesh)
	var joined := MeshInstance3D.new()
	joined.mesh = mesh
	add_child(joined)
