extends SceneTree
## Photographs the ground from above into world/terrain/textures/ground_map.png: its colour, with
## the scanned mountain (ground_photo.png), and the shade of trees, hollows and the house in the alpha channel (from ground_shade.png).
## Phones then read this one picture instead of mixing many textures.
## Run (needs a display) after tools/build_world.py:
##   godot --path . --rendering-method forward_plus -s tools/bake_world.gd

const PIXELS := 2048
const TILES := 4  # the picture is taken in parts, at twice the size
const DIR := "res://world/terrain/textures/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i.ONE * (PIXELS * 2 / TILES)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var material: ShaderMaterial = load("res://world/terrain/terrain.tres").duplicate()
	material.shader = material.shader.duplicate()
	material.shader.code = "#define BAKE\n" + material.shader.code
	var terrain := Terrain.new()
	terrain.material = material
	terrain.light_material = material
	view.add_child(terrain)
	terrain.set_detail(5000.0, 6000.0)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = Terrain.HALF * 2.0 / TILES
	camera.rotation.x = -PI / 2.0
	camera.far = 1500.0
	view.add_child(camera)
	var picture := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in TILES:
		for x in TILES:
			camera.position = Vector3((x + 0.5) * camera.size - Terrain.HALF, 1000.0, (y + 0.5) * camera.size - Terrain.HALF)
			for i in 3:
				await RenderingServer.frame_post_draw
			var part := view.get_texture().get_image()
			part.convert(Image.FORMAT_RGBA8)
			part.resize(PIXELS / TILES, PIXELS / TILES, Image.INTERPOLATE_BILINEAR)
			picture.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(x, y) * PIXELS / TILES)
	var photo := Image.load_from_file(ProjectSettings.globalize_path("res://tools/ground_photo.png"))
	var shade := Image.load_from_file(ProjectSettings.globalize_path("res://tools/ground_shade.png"))
	for y in PIXELS:
		for x in PIXELS:
			var color := picture.get_pixel(x, y)
			var seen := photo.get_pixel(x, y)
			if seen.a > 0.0:
				color = color.lerp(Color(seen, 1.0), seen.a)
			color.a = shade.get_pixel(x, y).r
			picture.set_pixel(x, y, color)
	picture.save_png(DIR + "ground_map.png")
	quit()
