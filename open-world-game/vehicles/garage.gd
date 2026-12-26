class_name Garage
extends Node3D
## All cars of the player. Every GLB file becomes a car: those in res://cars (part of the game) and
## those the player adds on the device, which are kept in user://cars.
## Cars are built in a thread, so the game keeps running meanwhile.

## The list or the state of a car changed.
signal changed
## Something to tell the player.
signal message(text: String)
## The player got into something.
signal entered(vehicle: Node3D)
## The player had a car brought to him.
signal brought(car: Car)

const GAME_DIR := "res://cars"
const USER_DIR := "user://cars"
const SAVE_PATH := "user://cars.cfg"
const MAX_FILE := 200 * 1024 * 1024
const MAX_OUT := 3  # cars standing in the world at once
const ROAD_DISTANCE := 45.0  # so close to the road, cars are delivered there and not between fences
const SHOULDER := 5.0  # from the middle of the road to a parked car, clear of the traffic
const ENTER_DISTANCE := 1.9
const SLOW := 6.0  # m/s; faster than this nobody gets in or out
## Finished models of files that the player added or friends sent. Raise the version when CarBuilder changes.
const BUILT_DIR := "user://built"
const BUILDER_VERSION := 1
const MOST_BUILT := 12
## CarBuilder guesses the size by the wheels, which is wrong for large vehicles.
const LARGER := {"scania_touring": 1.488}
const SIZES := [0.6, 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.35, 1.5, 1.75, 2.0]
## Compression that Godot cannot read.
const UNREADABLE := ["KHR_draco_mesh_compression", "EXT_meshopt_compression", "KHR_meshopt_compression", "KHR_texture_basisu"]

@export var hero: Hero

## Path of the file -> the car standing in the world
var cars := {}
## The car being driven, or null.
var driven: Car
## The helicopter or aeroplane while the player flies it, or null.
var flown: Aircraft
## The friend in whose car the player sits without driving, or null, and on which seat.
var host: Friend
var seat := 0
## The car that was brought last, or null.
var latest: Car
## The model built last and what it was built from, so that the lobby and the world need not both build it.
static var _kept := {}
## Paths that are waiting or being built.
var busy: Array[String] = []

## He walks to a door and opens it, or breaks it open.
var boarding := Boarding.new(self)

var _save := ConfigFile.new()
var _thread: Thread
var _result: CarModel
var _error := ""
var _nearest: Car
var _aircraft: Aircraft  # in reach
var _friend: Friend  # whose car is in reach, and he drives it
var _carried_by: Car
var _asked_to_jump := -10.0
## Path -> where to put the car when it is ready; missing: in front of the hero.
var _spots := {}


func _ready() -> void:
	add_to_group(&"garage")
	add_child(boarding)
	process_mode = PROCESS_MODE_ALWAYS  # goes on building while the menu is open
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	_save.load(SAVE_PATH)
	# A file that ended the game twice in a row is not tried again by itself. Once can be chance:
	# the player may have closed the game just then.
	note_crash(_save)
	get_window().files_dropped.connect(func(files: PackedStringArray) -> void:
		for file in files:
			add_file(file))
	_park.call_deferred()


static func note_crash(save: ConfigFile) -> void:
	var guilty: String = save.get_value("state", "building", "")
	if guilty.is_empty():
		return
	var crashes: int = save.get_value(guilty, "crashes", 0) + 1
	save.set_value(guilty, "crashes", crashes)
	if crashes >= 2 and is_own(guilty):
		save.set_value(guilty, "broken", true)
	save.set_value("state", "building", "")
	save.save(SAVE_PATH)


## Puts the last used cars at the roadside in front of the house.
func _park() -> void:
	var files := list()
	files.sort_custom(func(a: String, b: String) -> bool: return get_value(a, "used", 0) > get_value(b, "used", 0))
	files = files.filter(func(file: String) -> bool: return not get_value(file, "broken", false))
	for i in mini(files.size(), MAX_OUT):
		_spots[files[i]] = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3([4.0, 10.0, -9.0][i], 0.0, 26.0 - SHOULDER))
		_order(files[i])


func _exit_tree() -> void:
	while _thread and _thread.is_alive():
		RenderingServer.force_sync()  # the thread may be waiting for the renderer
		OS.delay_msec(5)
	if _thread:
		_thread.wait_to_finish()


# ---------------------------------------------------------------- files

static func list() -> Array[String]:
	var files: Array[String] = []
	for file in ResourceLoader.list_directory(GAME_DIR):
		if file.get_extension().to_lower() == "glb":
			files.append(GAME_DIR.path_join(file))
	for file in DirAccess.get_files_at(USER_DIR):
		if file.get_extension().to_lower() == "glb":
			files.append(USER_DIR.path_join(file))
	return files


static func title(path: String) -> String:
	var name := path.get_file().get_basename().replace("_", " ")
	return name.left(1).to_upper() + name.substr(1)


static func is_own(path: String) -> bool:
	return path.begins_with(USER_DIR)


func get_value(path: String, key: String, default: Variant) -> Variant:
	return _save.get_value(path, key, default)


func tuning_of(path: String) -> Dictionary:
	return CarTuning.read(get_value(path, "tuning", {}))


func set_tuning(path: String, tuning: Dictionary) -> void:
	_set_value(path, "tuning", tuning)
	if cars.has(path):
		CarTuning.apply(cars[path], tuning)
	changed.emit()


func _set_value(path: String, key: String, value: Variant) -> void:
	_save.set_value(path, key, value)
	_save.save(SAVE_PATH)


## Lets the player pick GLB files with the system's own file window.
func pick_file() -> void:
	if not ask_for_files(add_file):
		message.emit("Drag a GLB file onto the game window.")


## Calls `take` with every file he picks. False if the system has no such window.
static func ask_for_files(take: Callable) -> bool:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		return false
	# No filter on Android: many phones do not know the type of GLB files and would grey them out.
	var filters := PackedStringArray() if OS.has_feature("android") else PackedStringArray(["*.glb;3D models"])
	DisplayServer.file_dialog_show("Add a car", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, filters,
			func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
				if ok:
					for path in paths:
						take.call(path))
	return true


## Copies a GLB file into the garage and builds the car. Returns the new path, or "" if it is no good.
func add_file(from: String) -> String:
	var got := import_file(from)
	if got.path:
		message.emit("Building the car...")
		bring(got.path)
	else:
		message.emit(got.error)
	return got.path


## Copies a GLB file to the player's cars: {path: "" if it is no good, error}.
static func import_file(from: String) -> Dictionary:
	var file := FileAccess.open(from, FileAccess.READ)
	if file == null:
		return {path = "", error = "This file could not be opened."}
	if file.get_length() > MAX_FILE:
		return {path = "", error = "This file is too large (over %d MB)." % (MAX_FILE >> 20)}
	var data := file.get_buffer(file.get_length())
	var problem := check(data)
	if problem:
		return {path = "", error = problem}
	var path := _new_path(from)
	var copy := FileAccess.open(path, FileAccess.WRITE)
	if copy == null or not copy.store_buffer(data):
		copy = null
		DirAccess.remove_absolute(path)
		return {path = "", error = "The file could not be saved. Is the phone full?"}
	copy.close()
	return {path = path, error = ""}


## Says what is wrong with the contents of a GLB file, or "".
static func check(data: PackedByteArray) -> String:
	if data.size() < 20 or data.slice(0, 4).get_string_from_ascii() != "glTF":
		return "This is not a GLB file."
	var length := data.decode_u32(12)
	if data.decode_u32(4) != 2 or data.decode_u32(8) > data.size() or length > data.size() - 20:
		return "This GLB file is damaged or too old."
	var json: Variant = JSON.parse_string(data.slice(20, 20 + length).get_string_from_utf8())
	if not json is Dictionary:
		return "This GLB file is damaged."
	var required: Variant = json.get("extensionsRequired", [])
	for extension: String in UNREADABLE:
		if required is Array and extension in required:
			return "This GLB is compressed (%s). Export it without compression." % extension.get_slice("_", 1)
	return ""


static func _new_path(from: String) -> String:
	# Android hands out addresses like content://.../primary%3ADownload%2Fmy_car.glb
	var name := from.uri_decode().replace(":", "/").get_file()
	name = name.get_basename() if name.get_extension().to_lower() == "glb" else "My car"
	name = name.validate_filename().left(40).strip_edges().trim_prefix(".")
	if name.is_empty():
		name = "My car"
	var path := USER_DIR.path_join(name + ".glb")
	var number := 2
	while FileAccess.file_exists(path):
		path = USER_DIR.path_join("%s %d.glb" % [name, number])
		number += 1
	return path


## Deletes a car that the player added.
func remove(path: String) -> void:
	if not is_own(path):
		return
	_put_away(path)
	busy.erase(path)
	DirAccess.remove_absolute(path)
	if _save.has_section(path):
		_save.erase_section(path)
		_save.save(SAVE_PATH)
	changed.emit()


# ---------------------------------------------------------------- cars in the world

## Puts the car in front of the hero, building it first if necessary.
func bring(path: String) -> void:
	_set_value(path, "used", int(Time.get_unix_time_from_system()))
	_set_value(path, "broken", false)
	_spots.erase(path)
	if cars.has(path) and cars[path].is_wrecked:
		_put_away(path)
	if cars.has(path):
		if driven == cars[path]:
			return
		_place_near_hero(cars[path])
		latest = cars[path]
		brought.emit(latest)
	else:
		_order(path)


## Swaps front and rear, for models where the guess was wrong.
func turn_around(path: String) -> void:
	_set_value(path, "flip", not get_value(path, "flip", false))
	_rebuild(path)


func resize(path: String, step: int) -> void:
	var at := SIZES.find(get_value(path, "size", 1.0))
	_set_value(path, "size", SIZES[clampi((at if at >= 0 else 4) + step, 0, SIZES.size() - 1)])
	_rebuild(path)


func _rebuild(path: String) -> void:
	if cars.has(path):
		var car: Car = cars[path]
		_spots[path] = Transform3D(Basis(Vector3.UP, car.global_rotation.y), car.global_position)
		_order(path)


func _order(path: String) -> void:
	if path not in busy:
		busy.append(path)
	changed.emit()


func _put_away(path: String) -> void:
	if cars.has(path):
		if driven == cars[path]:
			leave()
		cars[path].queue_free()
		cars.erase(path)


func _process(_delta: float) -> void:
	if _thread and not _thread.is_alive():
		var path: String = _thread.wait_to_finish()
		_thread = null
		_save.set_value("state", "building", "")
		_save.save(SAVE_PATH)
		_finish(path)
	if _thread == null and busy:
		var path := busy[0]
		_save.set_value("state", "building", path)
		_save.save(SAVE_PATH)
		_thread = Thread.new()
		_thread.start(_build.bind(path, get_value(path, "flip", false), get_value(path, "size", 1.0),
				1024 if Graphics.values.detail >= 1 else 512), Thread.PRIORITY_LOW)


## Runs in the thread.
func _build(path: String, flip: bool, size: float, texture_size: int) -> String:
	var read := read_model(path, flip, size, texture_size)
	_result = read.model
	_error = read.error
	return path


## Makes a car of a GLB file: {model: CarModel or null, error}. May run in a thread.
static func read_model(path: String, flip: bool, size: float, texture_size: int) -> Dictionary:
	var key := "%s|%s|%s|%s|%s" % [path, FileAccess.get_modified_time(path), flip, size, texture_size]
	var kept := _kept
	if kept.get("key", "") == key:
		return {model = kept.model, error = ""}
	# Building takes a phone long, so the result is kept for the next time.
	var file := BUILT_DIR.path_join((key + str(BUILDER_VERSION) + RenderingServer.get_current_rendering_method()).md5_text() + ".res")
	var result := {model = null, error = ""}
	if path.begins_with("user://") and FileAccess.file_exists(file):
		result.model = ResourceLoader.load(file, "", ResourceLoader.CACHE_MODE_IGNORE) as CarModel
	if result.model == null:
		result = _read_model(path, flip, size, texture_size)
		if result.model and path.begins_with("user://"):
			DirAccess.make_dir_recursive_absolute(BUILT_DIR)
			_clear_built()
			ResourceSaver.save(result.model, file, ResourceSaver.FLAG_COMPRESS)
	if result.model and is_own(path):
		_kept = {key = key, model = result.model}
	return result


## Only the newest ones stay.
static func _clear_built() -> void:
	var files := Array(DirAccess.get_files_at(BUILT_DIR)).map(func(name: String) -> String: return BUILT_DIR.path_join(name))
	files.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	for file: String in files.slice(MOST_BUILT - 1):
		DirAccess.remove_absolute(file)


static func _read_model(path: String, flip: bool, size: float, texture_size: int) -> Dictionary:
	var result := {model = null, error = "This file could not be read."}
	if not flip and size == 1.0:
		result.model = CarModel.ready_made(path)
		if result.model:
			return result
	var root: Node
	if path.begins_with("res://"):
		var scene := load(path) as PackedScene
		root = scene.instantiate() if scene else null
	else:
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) == OK:
			root = document.generate_scene(state)
	if root is Node3D:
		var builder := CarBuilder.new()
		builder.max_texture = texture_size
		if texture_size < 1024:
			builder.max_body = 16000
			builder.max_wheel = 1300
			builder.keeps_bumps = false
		result.model = builder.build(root, flip, size * LARGER.get(path.get_file().get_basename(), 1.0))
		result.error = builder.error
	if root:
		root.free()
	return result


func _finish(path: String) -> void:
	if path not in busy:
		return  # deleted meanwhile
	busy.erase(path)
	_set_value(path, "crashes", 0)
	if _result == null:
		_set_value(path, "broken", true)
		message.emit("%s: %s" % [title(path), _error])
		changed.emit()
		return
	var was_driven: bool = cars.has(path) and driven == cars[path]
	_put_away(path)
	_make_room()
	var car := Car.create(_result)
	_result = null
	car.source = path
	car.flipped = get_value(path, "flip", false)
	car.size_factor = get_value(path, "size", 1.0)
	cars[path] = car
	add_child(car)
	CarTuning.apply(car, tuning_of(path))
	if _spots.has(path):
		var spot: Transform3D = _spots[path]
		_spots.erase(path)
		var ground := _ground(spot.origin)
		car.place(Vector3(spot.origin.x, maxf(ground, spot.origin.y), spot.origin.z), spot.basis.get_euler().y)
		if was_driven:
			enter(car)
	else:
		_place_near_hero(car)
		latest = car
		brought.emit(car)
	for blob: Node3D in car.find_children("*", "BlobShadow", true, false):
		blob.visible = Graphics.values.shadows == 0
	changed.emit()


func _make_room() -> void:
	while cars.size() >= MAX_OUT:
		var farthest := ""
		for path: String in cars:
			if cars[path] != driven and (farthest.is_empty() or _distance(cars[path]) > _distance(cars[farthest])):
				farthest = path
		_put_away(farthest)


func _distance(car: Car) -> float:
	return car.global_position.distance_to(hero.global_position)


func _ground(at: Vector3) -> float:
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	return terrain.height_at(at.x, at.z) if terrain else 0.0


## The first free place on the road close by, else around the hero, starting where the camera looks.
func _place_near_hero(car: Car) -> void:
	if driven:
		leave()
	var box := BoxShape3D.new()
	box.size = Vector3(car.model.size.x + 0.4, car.model.size.y, car.model.size.z + 0.4)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 3
	query.exclude = [car.get_rid(), hero.get_rid()]
	var on_road := _free_road(query)
	if on_road != Transform3D.IDENTITY:
		car.place(on_road.origin, on_road.basis.get_euler().y)
		message.emit("%s is waiting on the road." % title(cars.find_key(car)))
		return
	message.emit("%s is ready to drive!" % title(cars.find_key(car)))
	var ahead := hero.view_yaw() + PI
	var best := hero.global_position + Vector3(sin(ahead), 0.0, cos(ahead)) * (car.model.size.x / 2.0 + 3.0)
	var best_turn := ahead + PI / 2.0
	for ring in 4:
		for step: int in [0, 1, -1, 2, -2, 3, -3, 4]:
			var angle := ahead + step * PI / 4.0
			var turn := angle + PI / 2.0
			var where := hero.global_position + Vector3(sin(angle), 0.0, cos(angle)) * (car.model.size.x / 2.0 + 3.0 + ring * 4.0)
			where.y = _ground(where)
			query.transform = Transform3D(Basis(Vector3.UP, turn), where + Vector3.UP * (box.size.y / 2.0 + 0.5))
			var steep := absf(_ground(where + Vector3(2, 0, 0)) - _ground(where - Vector3(2, 0, 0))) > 1.6 or absf(_ground(where + Vector3(0, 0, 2)) - _ground(where - Vector3(0, 0, 2))) > 1.6
			if not steep and get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				car.place(where, turn)
				return
	best.y = _ground(best)
	car.place(best, best_turn)


## A free place at the roadside near the hero, or IDENTITY.
func _free_road(query: PhysicsShapeQueryParameters3D) -> Transform3D:
	var near: Array[Vector2] = []  # distance, index
	var nearest := Road.nearest_s(hero.global_position)
	for k in range(-30, 31):
		var i := int(Road.around(nearest + k)) if nearest + k >= 0 else posmod(nearest + k, Road.count())
		var away := Road.flat(Road.point(i)).distance_to(Road.flat(hero.global_position))
		if away < ROAD_DISTANCE:
			near.append(Vector2(away, i))
	near.sort()
	for each in near:
		var along := Road.direction(int(each.y))
		var where := Road.point(int(each.y)) - along.cross(Vector3.UP) * SHOULDER
		where.y = _ground(where)
		var turn := atan2(along.x, along.z)
		query.transform = Transform3D(Basis(Vector3.UP, turn), where + Vector3.UP * (query.shape.size.y / 2.0 + 0.5))
		if where.distance_to(hero.global_position) > 3.0 and get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return Transform3D(Basis(Vector3.UP, turn), where)
	return Transform3D.IDENTITY


# ---------------------------------------------------------------- getting in and out

func _physics_process(_delta: float) -> void:
	_nearest = null
	_aircraft = null
	_friend = null
	if host:
		_ride_along()
	if ride() or boarding.is_busy():
		return
	var closest := ENTER_DISTANCE
	for car: Car in get_tree().get_nodes_in_group(&"cars"):  # those in the traffic too, once they stand
		if car.puppet or car.is_wrecked or car.ai and absf(car.speed) > 0.8 or car.autopilot and car.speed > 0.8:
			continue
		# Distance to the outline of the car, not to its middle.
		var local := car.global_transform.affine_inverse() * hero.global_position
		var half := car.model.size / 2.0
		var gap := Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.z) - half.z, 0.0)).length()
		if gap < closest and absf(local.y) < 2.5:
			closest = gap
			_nearest = car
	for friend: Friend in get_tree().get_nodes_in_group(&"friends"):
		if friend.driving and friend.car and absf(friend.car.speed) < SLOW:
			var away := friend.car.gap(hero.global_position)
			if away < closest + 0.6:
				closest = away
				_nearest = null
				_friend = friend
	for aircraft: Aircraft in get_tree().get_nodes_in_group(&"aircraft"):
		if not aircraft.puppet and not (aircraft is Airplane and aircraft.broken) and aircraft.gap(hero.global_position) < closest:
			_nearest = null
			_friend = null
			_aircraft = aircraft
	if _nearest:
		_nearest.harm().prepare()


## Sitting beside a friend: goes where his car goes, and gets out when he does.
func _ride_along() -> void:
	if not is_instance_valid(host) or not host.driving or host.car == null:
		leave()
		return
	if host.car != _carried_by:  # he changed it, or its model has arrived
		_carried_by = host.car
		_carried_by.carry(hero)
	hero.global_position = _carried_by.global_position


## A friend has given him a seat.
func sit_with(friend: Friend, number: int) -> bool:
	if ride() or hero.fallen or friend.car == null or hero.global_position.distance_to(friend.car.global_position) > 14.0:
		return false
	host = friend
	seat = number
	_carried_by = friend.car
	_carried_by.carry(hero)
	message.emit("You sit in %s's car." % friend.title)
	changed.emit()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"use") and not Session.is_held(get_tree()):
		use()


## The car or helicopter the player sits in, or null.
func ride() -> Node3D:
	if host:
		return host.car if is_instance_valid(host) else null
	return driven if driven else flown


## A friend who drives and could take him along, or null.
func friend_in_reach() -> Friend:
	return _friend


func aircraft_in_reach() -> Aircraft:
	return _aircraft


## The car the hero could get into now, or null.
func car_in_reach() -> Car:
	return _nearest


## Gets in or out.
func use() -> void:
	if driven:
		if driven.linear_velocity.length() < SLOW:
			leave()
		else:
			message.emit("Slow down to get out.")
	elif flown:
		if flown.can_leave():
			leave()
		elif flown.height > 25.0:
			_jump_out()
		else:
			message.emit("Land first to get out.")
	elif host:
		if absf(host.car.speed) < SLOW:
			leave()
		else:
			message.emit("Wait until %s drives slower." % host.title)
	elif _friend:
		(get_tree().get_first_node_in_group(&"party") as Party).ask_for_seat(_friend)
	elif _aircraft:
		fly(_aircraft)
	elif boarding.is_busy():
		return
	elif _nearest and not boarding.begin(_nearest, hero):
		enter(_nearest)


func enter(car: Car) -> void:
	if boarding.is_busy():
		boarding.stop()
	driven = car
	car.enter(hero)
	if not car.message.is_connected(message.emit):
		car.message.connect(message.emit)
	if car.is_drowned:
		message.emit("Water got into the engine. Get another car.")
	if cars.find_key(car):
		_set_value(cars.find_key(car), "used", int(Time.get_unix_time_from_system()))
	changed.emit()
	entered.emit(car)


## With a parachute, after asking for it twice.
func _jump_out() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _asked_to_jump > 4.0:
		_asked_to_jump = now
		message.emit("Land first, or press again to jump with the parachute.")
		return
	_asked_to_jump = -10.0
	var from := flown
	var below := from.global_position - from.global_basis.y * 4.0 - from.global_basis.z * from.hull.size.z * 0.6
	leave()
	hero.stand_up(below, from.view_yaw())
	hero.open_parachute(from.linear_velocity * 0.4)


func fly(aircraft: Aircraft) -> void:
	flown = aircraft
	aircraft.enter(hero)
	changed.emit()
	entered.emit(aircraft)


func leave() -> void:
	if host:
		var friend := host
		host = null
		if is_instance_valid(_carried_by):
			_carried_by.drop(hero)
		else:
			hero.stand_up(hero.global_position + Vector3.UP * 0.3, hero.view_yaw())
		_carried_by = null
		if is_instance_valid(friend):
			(get_tree().get_first_node_in_group(&"party") as Party).give_seat_back(friend)
		changed.emit()
		return
	var vehicle := ride()
	driven = null
	flown = null
	if vehicle is Aircraft:
		(vehicle as Aircraft).leave()
	elif vehicle:
		(vehicle as Car).leave()
	changed.emit()
