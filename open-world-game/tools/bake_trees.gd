extends SceneTree
## Photographs the tree models from four sides for world/plants/tree_picture.gdshader.
## Run (needs a display): godot --path . --rendering-method forward_plus -s tools/bake_trees.gd

const PIXELS := 256
const SIZE := 12.4
const OUT := "res://world/plants/textures/"
const CODE := "shader_type spatial; render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap; uniform bool cutout; uniform bool show_normal;
varying vec3 n; varying float s;
void vertex() { n = normalize(mat3(MODEL_MATRIX) * NORMAL); s = COLOR.r; }
void fragment() { vec4 c = texture(tex, UV); if (cutout && c.a < 0.4) discard;
	vec3 v = normalize(n) * 0.5 + 0.5; ALBEDO = show_normal ? pow(v, vec3(2.2)) : c.rgb * s; }"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(PIXELS * 4, PIXELS * 4)  # shrunk afterwards, for smooth edges
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SIZE
	camera.position = Vector3(0, SIZE / 2.0 - 0.3, 30)
	view.add_child(camera)
	var tree := MeshInstance3D.new()
	view.add_child(tree)
	for show_normal: bool in [false, true]:
		var sheet := Image.create_empty(PIXELS * 4, PIXELS * 2, false, Image.FORMAT_RGBA8)
		for kind in 2:
			tree.mesh = load("res://world/plants/%s.obj" % ["broadleaf", "pine"][kind])
			for surface in tree.mesh.get_surface_count():
				var is_bark: bool = tree.mesh.surface_get_name(surface) == "bark"
				var material := ShaderMaterial.new()
				material.shader = Shader.new()
				material.shader.code = CODE
				material.set_shader_parameter(&"tex", load(OUT + ("bark.jpg" if is_bark else ["leaves.png", "needles.png"][kind])))
				material.set_shader_parameter(&"cutout", not is_bark)
				material.set_shader_parameter(&"show_normal", show_normal)
				tree.set_surface_override_material(surface, material)
			for side in 4:
				tree.rotation.y = -side * PI / 2.0
				for i in 3:
					await RenderingServer.frame_post_draw
				var photo := view.get_texture().get_image()
				photo.convert(Image.FORMAT_RGBA8)
				photo.fix_alpha_edges()
				photo.resize(PIXELS, PIXELS, Image.INTERPOLATE_LANCZOS)
				photo.fix_alpha_edges()
				sheet.blit_rect(photo, Rect2i(0, 0, PIXELS, PIXELS), Vector2i(side, kind) * PIXELS)
		sheet.save_png(OUT + ("tree_pictures_normal.png" if show_normal else "tree_pictures.png"))
	quit()
