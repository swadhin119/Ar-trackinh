class_name Jobs
extends Node3D
## Work that brings money: ten kinds, all made of stops one after the other. A pillar of light and the map show the
## next one. Costs nothing while he does not work, and hardly anything while he does.

signal changed

## `ride`: car, foot, air or any. `late`: what happens when the time is up: "half" pay or "over".
const KINDS: Array[Dictionary] = [
	{id = "pizza", title = "Pizza delivery", note = "Fetch 3 pizzas, bring them while they are hot", color = Color(1.0, 0.55, 0.15), late = "half"},
	{id = "taxi", title = "Taxi", note = "Pick somebody up and take him where he wants", color = Color(1.0, 0.85, 0.2), late = "half"},
	{id = "parcel", title = "Courier", note = "4 parcels to houses far apart", color = Color(0.75, 0.55, 0.35), late = "half"},
	{id = "bus", title = "School bus", note = "Stop at 5 bus stops along the road", color = Color(1.0, 0.75, 0.1), late = "half"},
	{id = "ambulance", title = "Ambulance", note = "Take somebody hurt to the doctor in time", color = Color(1.0, 0.3, 0.3), late = "over"},
	{id = "rubbish", title = "Clean the road", note = "Pick up 8 bags of rubbish on foot", color = Color(0.4, 0.8, 0.35), late = "half"},
	{id = "fragile", title = "Fragile goods", note = "Glass on board: three hard knocks and it is gone", color = Color(0.5, 0.85, 1.0), late = "half"},
	{id = "race", title = "Street race", note = "12 gates against the clock", color = Color(0.95, 0.3, 0.85), late = "over"},
	{id = "bounty", title = "Bounty hunter", note = "Clear a hideout of the bandits", color = Color(0.85, 0.25, 0.2), late = ""},
	{id = "air", title = "Air cargo", note = "Drop 4 crates from a helicopter or aeroplane", color = Color(0.6, 0.75, 1.0), late = "half"},
]
const VERGE := 5.2  # from the middle of the road to where people wait
const KNOCK := 3.2  # m/s lost at once
const KNOCKS := 3

@export var hero: Hero
@export var garage: Garage
@export var life: Life
@export var crowd: Crowd

## One of KINDS, or empty.
var running := {}
## {at, say, how, reach, stay, seconds, pay, person, bag}
var stops: Array[Dictionary] = []
var index := 0
var left := 0.0
var earned := 0
var done_count := 0

var _whole := 1.0  # seconds for this stop
var _stayed := 0.0
var _late := false
var _knocks := 0
var _last := Vector3.ZERO
var _was_in: Node3D
var _post := {}
var _houses: Array[Vector3] = []
var _terrain: Terrain
var _beacon: MeshInstance3D
var _bag: MeshInstance3D
var _person: Person
var _line := Label.new()
var _shown := ""


func _ready() -> void:
	add_to_group(&"jobs")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	var layer := CanvasLayer.new()
	layer.layer = 4
	_line.position = Vector2(226, 14)
	_line.size = Vector2(540, 60)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override(&"font_size", 21)
	_line.add_theme_constant_override(&"outline_size", 7)
	_line.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_line)
	add_child(layer)
	_line.visible = false
	set_physics_process(false)


static func find(id: String) -> Dictionary:
	for kind in KINDS:
		if kind.id == id:
			return kind
	return {}


## Where he has to go now, or INF.
func goal() -> Vector3:
	return stops[index].at if running and index < stops.size() else Vector3.INF


func text() -> String:
	if running.is_empty():
		return ""
	var stop := stops[index]
	var words := "%s %d/%d: %s" % [running.title, index + 1, stops.size(), stop.say]
	if _stayed > 0.0:
		words = "%s...  %d" % [stop.get("wait", "Wait"), ceili(stop.stay - _stayed)]
	elif not _is_right_ride(stop) and _flat(hero.global_position).distance_to(_flat(stop.at)) < 25.0 or stop.how == "air" and not garage.flown:
		words = {foot = "Get out and walk to the light", car = "You need a car for this", air = "Get into a helicopter or an aeroplane"}[stop.how]
	elif stop.how == "car" and garage.driven == null:
		words += "  (take a car)"
	if stop.seconds > 0.0:
		words += "\n%d:%02d" % [int(left) / 60, int(left) % 60] if left > 0.0 else "\nToo late: half the money"
		words += "    Rs %d" % earned
	if running.id == "fragile" and index > 0:
		words += "    Glass %d %%" % (100 - _knocks * 100 / KNOCKS)
	return words


# ---------------------------------------------------------------- beginning and end

func start(id: String) -> bool:
	if running or life.is_down:
		return false
	var kind := find(id)
	if kind.is_empty():
		return false
	stops = _plan(id)
	if stops.is_empty():
		life.message.emit("There is no such work here now.")
		return false
	running = kind
	index = -1
	earned = 0
	_knocks = 0
	_late = false
	set_physics_process(true)
	life.message.emit("%s: %s." % [kind.title, kind.note])
	_next_stop()
	return true


func stop(why := "") -> void:
	if running.is_empty():
		return
	running = {}
	stops.clear()
	_post = {}
	_clear()
	_line.visible = false
	set_physics_process(false)
	if why:
		life.message.emit(why)
	changed.emit()


func _clear() -> void:
	if _beacon:
		_beacon.visible = false
	if _bag:
		_bag.visible = false
	if is_instance_valid(_person):
		_person.queue_free()
	_person = null


func _next_stop() -> void:
	index += 1
	_clear()
	if index >= stops.size():
		done_count += 1
		var title: String = running.title
		var sum := earned
		stop()
		life.message.emit("%s done! You earned Rs %d." % [title, sum])
		return
	var next := stops[index]
	_whole = maxf(next.seconds, 0.001)
	left = next.seconds + (left if running.id == "race" and index > 0 else 0.0)
	_late = false
	_stayed = 0.0
	_show_beacon(next)
	if next.get("bag", false):
		_show_bag(next.at)
	if next.has("person"):
		_show_person(next.at, next.person)
	changed.emit()


func _reach_stop() -> void:
	var stop := stops[index]
	if stop.pay > 0:
		var pay := int(stop.pay * (1.0 + Goods.my_phone().extra) * (0.5 if _late else 1.0))
		var tip := 0 if _late or stop.seconds <= 0.0 or running.id == "race" else int(pay * 0.5 * clampf(left / _whole, 0.0, 1.0))
		if running.id == "fragile":
			pay = pay * (KNOCKS - _knocks) / KNOCKS
		earned += pay + tip
		life.earn(pay + tip, "Rs %d" % pay + (" and Rs %d tip" % tip if tip else ""))
	_next_stop()


# ---------------------------------------------------------------- while he works

func _physics_process(delta: float) -> void:
	if running.is_empty():
		return
	if life.is_down:
		stop("You lost the job.")
		return
	var stop_ := stops[index]
	if running.id == "bounty":
		if _post.back > 0.0:
			_reach_stop()
			return
	else:
		if stop_.seconds > 0.0 and left > 0.0:
			left = maxf(left - delta, 0.0)
			if left <= 0.0:
				if running.late == "over":
					stop("Time is up." if running.id == "race" else "Too late. Somebody else has helped.")
					return
				_late = true
		if running.id == "fragile" and _feel_knock():
			return
		if _is_there(stop_):
			_stayed += delta
			if _stayed >= stop_.stay:
				_reach_stop()
				if running.is_empty():
					return
		else:
			_stayed = 0.0
	var now := text()
	if now != _shown or not _line.visible:
		_shown = now
		_line.text = now
		_line.modulate = (running.color as Color).lerp(Color.WHITE, 0.55)
		_line.visible = true


func _is_right_ride(stop_: Dictionary) -> bool:
	match stop_.how:
		"foot":
			return garage.ride() == null
		"car":
			return garage.driven != null
		"air":
			return garage.flown != null
	return true


func _is_there(stop_: Dictionary) -> bool:
	if not _is_right_ride(stop_):
		return false
	var here := garage.ride().global_position if garage.ride() else hero.global_position
	if _flat(here).distance_to(_flat(stop_.at)) > stop_.reach or stop_.how != "air" and absf(here.y - stop_.at.y) > 8.0:
		return false
	return stop_.stay <= 0.0 or stop_.how == "foot" or garage.driven.linear_velocity.length() < 1.2


## The load breaks when the car is stopped by something hard.
func _feel_knock() -> bool:
	var car := garage.driven
	var now := car.linear_velocity if car else Vector3.ZERO
	var hard := car and car == _was_in and index > 0 and (now - _last).length() > KNOCK
	_last = now
	_was_in = car
	if hard:
		_knocks += 1
		if _knocks >= KNOCKS:
			stop("All the glass is broken. No money for that.")
			return true
		life.message.emit("Careful! Some of the glass is broken.")
	return false


# ---------------------------------------------------------------- where to

static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, maxf(_terrain.height_at(at.x, at.z), at.y - 1.5), at.z)


## Beside the road at a place of it.
func _beside(s: float, side := 1.0) -> Vector3:
	s = Road.around(s)
	return _on_ground(Road.at(s, VERGE * side))


## The gates of all houses: where the road passes them.
func _gates() -> Array[Vector3]:
	if _houses.is_empty():
		for village: Village in get_tree().get_nodes_in_group(&"village"):
			for i in range(0, village.places.size(), Village.FLOATS):
				var house := Vector3(village.places[i], village.places[i + 1], village.places[i + 2])
				var s := Road.nearest_s(house)
				if _flat(Road.point(s)).distance_to(_flat(house)) < 45.0:
					var right := Road.heading(s).cross(Vector3.UP)
					_houses.append(_beside(s, signf(right.dot(house - Road.point(s)))))
	return _houses


## A gate between two distances from a place, on the same side of the tunnel. If there is none, one at the road.
func _gate(from: Vector3, least: float, most: float, not_these: Array) -> Vector3:
	var good := _gates().filter(func(at: Vector3) -> bool:
		var away := _flat(at).distance_to(_flat(from))
		return away > least and away < most and (at.x > Terrain.HALF) == (from.x > Terrain.HALF) and not at in not_these)
	if good:
		return good.pick_random()
	var s := float(Road.nearest_s(from))
	var way := 1.0 if randf() < 0.5 else -1.0
	return _beside(s + way * randf_range(least, lerpf(least, most, 0.5)) / Road.step(s), 1.0 if randf() < 0.5 else -1.0)


func _stop(at: Vector3, from: Vector3, say: String, how: String, reach: float, stay: float, more := {}) -> Dictionary:
	var away := _flat(at).distance_to(_flat(from))
	var made := {at = at, say = say, how = how, reach = reach, stay = stay, seconds = 35.0 + away * 0.17, pay = int(50.0 + away * 0.45)}
	made.merge(more, true)
	return made


func _plan(id: String) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	var here := garage.ride().global_position if garage.ride() else hero.global_position
	var free := {seconds = 0.0, pay = 0}
	match id:
		"pizza":
			var bazaar: Bazaar = get_tree().get_first_node_in_group(&"bazaar")
			var shop := Bazaar.customer(bazaar.nearest(here), 3)
			if shop.distance_to(here) > 5.0:
				plan.append(_stop(shop, here, "fetch the pizzas", "foot", 2.2, 0.0, free))
			_chain(plan, shop, 3, 70.0, 420.0, "ring at the light, the pizza is hot", "foot", 2.4, 0.0)
		"parcel":
			_chain(plan, here, 4, 220.0, 900.0, "bring the parcel to the light", "foot", 2.4, 0.0)
		"taxi":
			var guest := _gate(here, 35.0, 220.0, [])
			plan.append(_stop(guest, here, "pick up your passenger", "car", 6.5, 1.5, {pay = 0, person = "stands", wait = "He gets in"}))
			var goal_ := _gate(guest, 260.0, 1100.0, [guest])
			plan.append(_stop(goal_, guest, "take the passenger to the light", "car", 6.5, 1.5, {pay = int(120.0 + _flat(goal_).distance_to(_flat(guest)) * 0.9), wait = "He pays"}))
		"ambulance":
			var hurt := _gate(here, 90.0, 420.0, [])
			plan.append(_stop(hurt, here, "somebody is hurt, hurry", "car", 6.5, 2.5, {pay = 0, person = "lies", wait = "Lifting him in"}))
			var doctor := _gate(hurt, 250.0, 800.0, [hurt])
			plan.append(_stop(doctor, hurt, "to the doctor, quickly", "car", 7.0, 1.5, {pay = int(350.0 + _flat(doctor).distance_to(_flat(hurt)) * 1.0), wait = "The doctor takes over"}))
		"fragile":
			var load_at := _gate(here, 30.0, 220.0, [])
			plan.append(_stop(load_at, here, "load the glass", "car", 6.5, 2.0, {pay = 0, wait = "Loading"}))
			var shop_ := _gate(load_at, 350.0, 1300.0, [load_at])
			plan.append(_stop(shop_, load_at, "drive gently to the light", "car", 6.5, 2.0, {pay = int(300.0 + _flat(shop_).distance_to(_flat(load_at)) * 1.1), wait = "Unloading"}))
			plan[1].seconds *= 1.4
		"bus":
			for i in 5:
				plan.append(_on_road(here, 110.0 * (i + 1), "drive to the bus stop", "car", 6.5, 2.5, {seconds = 40.0, pay = 110, wait = "Children get in" if i < 4 else "Everybody gets out"}))
		"race":
			for i in 12:
				var gate := _on_road(here, 95.0 * (i + 1), "through the gate", "car", 9.0, 0.0, {seconds = 6.2 + (12.0 if i == 0 else 0.0), pay = 0 if i < 11 else 1500})
				gate.at = _on_ground(Road.at(gate.s, 0.0))
				plan.append(gate)
		"rubbish":
			for i in 8:
				plan.append(_on_road(here, 24.0 * (i + 1), "pick up the bag", "foot", 1.7, 0.0, {seconds = 30.0, pay = 45, bag = true}))
		"bounty":
			var best := INF
			for post in crowd.posts:
				var away: float = _flat(post.at).distance_to(_flat(here))
				if post.bandits and post.back <= 0.0 and away < best:
					best = away
					_post = post
			if _post:
				plan.append({at = _on_ground(_post.at), say = "clear the hideout of " + _post.title.trim_prefix("the "), how = "any", reach = 0.0, stay = 0.0, seconds = 0.0, pay = 2000})
		"air":
			var from := here
			var way := randf() * TAU
			var bounds := Rect2(-440.0, -440.0, 880.0, 880.0) if here.x < Terrain.HALF else Rect2(620.0, -850.0, 2750.0, 3500.0)
			for i in 4:
				var at := from + Vector3(480.0, 0.0, 0.0).rotated(Vector3.UP, way)
				for k in 12:
					if bounds.has_point(_flat(at)):
						break
					way += TAU / 12.0
					at = from + Vector3(480.0, 0.0, 0.0).rotated(Vector3.UP, way)
				at.y = _terrain.height_at(at.x, at.z)
				plan.append({at = at, say = "fly over the light", how = "air", reach = 38.0, stay = 0.0, seconds = 75.0 if i else 240.0, pay = 420})
				from = at
				way += randf_range(-0.9, 0.9)
	return plan


## Several gates, each from the last one.
func _chain(plan: Array[Dictionary], from: Vector3, count: int, least: float, most: float, say: String, how: String, reach: float, stay: float) -> void:
	var been: Array[Vector3] = []
	for i in count:
		var next := _gate(from, least, most, been)
		been.append(next)
		plan.append(_stop(next, from, say, how, reach, stay))
		from = next


## A place some way along the road, in the direction he looks.
func _on_road(here: Vector3, metres: float, say: String, how: String, reach: float, stay: float, more: Dictionary) -> Dictionary:
	var s := float(Road.nearest_s(here))
	var ahead := garage.ride().global_basis.z if garage.ride() else -Vector3(sin(hero.view_yaw()), 0.0, cos(hero.view_yaw()))
	var way := 1.0 if Road.heading(s).dot(ahead) >= 0.0 else -1.0
	var there := Road.around(s + way * metres / Road.step(s))
	# People drive on the left.
	var made := {at = _beside(there, -way), s = there, say = say, how = how, reach = reach, stay = stay}
	made.merge(more)
	return made


# ---------------------------------------------------------------- what one sees

func _show_beacon(stop_: Dictionary) -> void:
	if _beacon == null:
		_beacon = MeshInstance3D.new()
		_beacon.mesh = _pillar()
		_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beacon.material_override = StandardMaterial3D.new()
		var look: StandardMaterial3D = _beacon.material_override
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		look.vertex_color_use_as_albedo = true
		look.disable_fog = true
		add_child(_beacon)
	_beacon.material_override.albedo_color = running.color
	var wide: float = clampf(stop_.reach, 1.4, 9.0)
	_beacon.transform = Transform3D(Basis.from_scale(Vector3(wide, 90.0 if stop_.how == "air" else (5.0 if running.id == "race" else 26.0), wide)), stop_.at)
	_beacon.visible = true


## An open tube of light, bright at the foot, one metre in radius and height.
static func _pillar() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		var a := Vector3.BACK.rotated(Vector3.UP, i * TAU / 20.0)
		var b := Vector3.BACK.rotated(Vector3.UP, (i + 1) * TAU / 20.0)
		for corner: Array in [[a, 0.0], [b, 0.0], [b, 1.0], [a, 0.0], [b, 1.0], [a, 1.0]]:
			tool.set_color(Color(1, 1, 1, 0.55 * (1.0 - corner[1])))
			tool.add_vertex(corner[0] + Vector3.UP * corner[1])
	return tool.commit()


func _show_bag(at: Vector3) -> void:
	if _bag == null:
		_bag = MeshInstance3D.new()
		var shape := SphereMesh.new()
		shape.radius = 0.3
		shape.height = 0.55
		shape.radial_segments = 10
		shape.rings = 6
		shape.material = StandardMaterial3D.new()
		shape.material.albedo_color = Color(0.04, 0.05, 0.06)
		shape.material.roughness = 0.35
		_bag.mesh = shape
		add_child(_bag)
	_bag.position = at + Vector3.UP * 0.22
	_bag.visible = true


func _show_person(at: Vector3, how: String) -> void:
	var name: String = Crowd.CIVILIANS.pick_random()
	if not Person.scenes.has(name):
		Person.scenes[name] = load(Person.DIR + name + ".glb")
	_person = Seller.new()
	_person._build(name)
	add_child(_person)
	var road := Road.point(Road.nearest_s(at))
	_person.place(at, atan2(road.x - at.x, road.z - at.z))
	if how == "lies":
		_person.down_for = 0.0
		_person._play(&"die")
