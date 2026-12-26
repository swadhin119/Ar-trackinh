extends SceneTree
## Takes the pictures that the windows and wet streets of the cities mirror: world/lands/ and world/city/skyline_*.webp, 512 x 256, the whole
## sky as a disc, on the left by day, on the right at night, alpha 0 where the sky is seen. Needs a display and the OpenGL renderer:
##   godot --path . --rendering-method gl_compatibility -s tools/bake_skylines.gd -- [sagar] [madrid] [kata]

const PLACES := {"sagar": Vector3(1820.0, 17.0, 2160.0), "madrid": Vector3(1150.0, 29.0, -447.0), "kata": Vector3(56.0, 14.0, -250.0)}
const SIDE := 384
const SIDES: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.UP]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var home: Node3D = load("res://world/home.tscn").instantiate()
	root.add_child(home)
	root.get_node("Graphics").set_preset(2)
	RenderingServer.global_shader_parameter_set(&"mirror_power", 0.0)
	var environment: Environment = root.find_world_3d().environment
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.world_3d = root.find_world_3d()
	var eye := Camera3D.new()
	eye.fov = 90.0
	eye.far = 1200.0
	view.add_child(eye)
	var near := Camera3D.new()
	home.add_child(near)
	for city in OS.get_cmdline_user_args():
		var at: Vector3 = PLACES[city]
		var hero: Node3D = home.get_node("Hero")
		hero.set_physics_process(false)
		hero.visible = false
		hero.global_position = at + Vector3(0.0, 3.0, 0.0)
		near.global_position = at
		near.make_current()
		for i in 400:
			await process_frame
			OS.delay_msec(4)
			if i > 200 and get_nodes_in_group(&"regions").all(func(region: Node) -> bool: return not region.get("_is_asked")):
				break
		for group: StringName in [&"cars", &"people", &"party_cars"]:
			for each in get_nodes_in_group(group):
				if each is Node3D:
					each.visible = false
		var picture := Image.create(512, 256, false, Image.FORMAT_RGBA8)
		for part in 2:
			home.get_node("DayNight").hour = 10.5 if part == 0 else 22.0
			home.get_node("DayNight").update()
			home.get_node("DayNight").set_process(false)
			environment.background_mode = Environment.BG_COLOR
			environment.background_color = Color(1.0, 0.0, 1.0)
			environment.fog_enabled = false
			environment.glow_enabled = false
			var shots: Array[Image] = []
			RenderingServer.render_loop_enabled = true
			for side in SIDES:
				eye.look_at_from_position(at, at + side, Vector3.UP if side.y == 0.0 else Vector3.BACK)
				for i in 3:
					await RenderingServer.frame_post_draw
				shots.append(view.get_texture().get_image())
			RenderingServer.render_loop_enabled = false
			for y in 256:
				for x in 256:
					var sum := Vector4.ZERO
					for k in 4:
						# See mirrored() in mirror.gdshaderinc.
						var at_ := (Vector2(x + 0.25 + 0.5 * (k % 2), y + 0.25 + 0.5 * (k / 2)) / 256.0 - Vector2(0.5, 0.5)) / 0.485
						at_ = at_.limit_length(1.0)
						var up := (1.0 - at_.length_squared()) / (1.0 + at_.length_squared())
						var way := Vector3(at_.x * (1.0 + up), up, at_.y * (1.0 + up)).normalized()
						var c := _look(shots, way)
						var sky := 1.0 if minf(c.r, c.b) - c.g > 0.35 else 0.0
						sum += Vector4(c.r, c.g, c.b, 1.0) * (1.0 - sky)
					if sum.w > 0.0:
						picture.set_pixel(x + part * 256, y, Color(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, sum.w / 4.0))
		picture.fix_alpha_edges()
		picture.save_webp("res://world/%s/skyline_%s.webp" % ["city" if city == "kata" else "lands", city], true, 0.92)
		print(city, " done")
	quit()


func _look(shots: Array[Image], way: Vector3) -> Color:
	var best := 0
	for i in SIDES.size():
		if way.dot(SIDES[i]) > way.dot(SIDES[best]):
			best = i
	var side := SIDES[best]
	var above := Vector3.UP if side.y == 0.0 else Vector3.BACK
	var right := side.cross(above)
	var p := way / way.dot(side)
	return shots[best].get_pixel(clampi(int((p.dot(right) * 0.5 + 0.5) * SIDE), 0, SIDE - 1), clampi(int((0.5 - p.dot(above) * 0.5) * SIDE), 0, SIDE - 1))
