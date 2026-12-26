class_name MiniMap
extends CanvasLayer
## Round map in the corner that turns with the view. A tap opens the map of the whole world,
## where one can put a marker.

const SIZE := 190.0
const BIG_SIZE := 620.0
const REACH := 95.0  # metres from the middle to the edge
const REACH_IN_CAR := 150.0
const REACH_FLYING := 240.0
## What the large map can show: title, area (x, z) and size on the screen.
const AREAS: Array[Array] = [
	["Valley", Rect2(-512.0, -512.0, 1024.0, 1024.0), Vector2(620.0, 620.0)],
	["North", Rect2(-512.0, -1024.0, 4096.0, 2048.0), Vector2(1080.0, 540.0)],
	["South", Rect2(512.0, 1024.0, 3072.0, 2048.0), Vector2(930.0, 620.0)],
	["Whole world", Rect2(-512.0, -1024.0, 4096.0, 4096.0), Vector2(620.0, 620.0)],
]
enum {VALLEY, NORTH, SOUTH, WORLD}
const MARKER_REACHED := 8.0
const HOME := Vector2(0.0, -15.0)
const ME := Color(1.0, 1.0, 1.0)
const HOUSE_COLOR := Color(0.95, 0.72, 0.45)
const SHOP_COLOR := Color(1.0, 0.4, 0.35)
const OWN_COLOR := Color(1.0, 0.62, 0.95)
const HOME_COLOR := Color(0.35, 0.9, 0.45)
const CAR_COLOR := Color(0.35, 0.7, 1.0)
const TRAFFIC_COLOR := Color(1.0, 0.88, 0.3)
const CITY_COLOR := Color(1.0, 0.45, 0.85)
const BASE_COLOR := Color(0.72, 0.85, 0.42)
const MARKER_COLOR := Color(1.0, 0.25, 0.75)

@export var hero: Hero
@export var garage: Garage
@export var traffic: Traffic
@export var village: Village
@export var crowd: Crowd
@export var wanted: Wanted

const BAZAAR_COLOR := Color(0.85, 0.5, 1.0)
const JOB_COLOR := Color(1.0, 0.95, 0.25)
const BANK_COLOR := Color(1.0, 0.85, 0.2)
const BANDIT_COLOR := Color(0.9, 0.2, 0.15)

## Names on the map of the whole world.
const NAMES: Dictionary[String, Array] = {
	"YOUR VALLEY": [Vector2(-60.0, 120.0), HOME_COLOR], "MILITARY BASE": [Vector2(330.0, 215.0), BASE_COLOR], "TUNNEL": [Vector2(620.0, 330.0), Color.WHITE],
	"AIRPORT": [Vector2(1320.0, 560.0), Color(0.55, 0.85, 1.0)], "MADRID": [Vector2(1190.0, -440.0), Color(1.0, 0.75, 0.4)],
	"TOWN": [Vector2(1960.0, 190.0), HOUSE_COLOR], "DESERT": [Vector2(2420.0, -440.0), Color(1.0, 0.85, 0.6)], "BIG BRIDGE": [Vector2(2745.0, -680.0), Color.WHITE],
	"DAM": [Vector2(2770.0, -300.0), Color.WHITE], "JUNGLE": [Vector2(2720.0, 480.0), Color(0.6, 1.0, 0.5)], "JUNGLE VILLAGE": [Vector2(2420.0, 700.0), HOUSE_COLOR],
	"BANDIT CAMP": [Vector2(3190.0, 770.0), Color(1.0, 0.4, 0.35)], "HIGHWAY": [Vector2(2050.0, -95.0), Color.WHITE],
	"PASS": [Vector2(2130.0, 1060.0), Color.WHITE], "SAGAR CITY": [Vector2(1820.0, 2125.0), Color(0.45, 0.9, 1.0)], "SNOW MOUNTAIN": [Vector2(2800.0, 1640.0), Color(0.85, 0.95, 1.0)],
	"RACEWAY": [Vector2(1110.0, 1680.0), Color(1.0, 0.45, 0.4)], "FLOWER FIELDS": [Vector2(2225.0, 1700.0), Color(1.0, 0.7, 0.95)], "CASTLE": [Vector2(1430.0, 2480.0), Color(0.75, 0.85, 1.0)], "ISLAND": [Vector2(1960.0, 2940.0), Color(0.7, 1.0, 0.6)],
	"PIER": [Vector2(1600.0, 2440.0), Color.WHITE], "FISHING VILLAGE": [Vector2(2650.0, 2270.0), HOUSE_COLOR], "FARMS": [Vector2(1220.0, 1400.0), HOUSE_COLOR],
}

## Where the player wants to go (x, z), or INF.
var marker := Vector2.INF

var _reach := REACH
var _skip := false
var _small := Button.new()
var _big := Control.new()
var _views: Array[Control] = []  # small, big
var _frame: Control
var _tunnel := PackedVector2Array()
var _legend := VBoxContainer.new()
var _switches: Array[Button] = []
var _area := VALLEY  # which of AREAS the big map shows
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


var _estate: Estate
var _bazaar: Bazaar
var _jobs: Jobs


func _ready() -> void:
	_estate = get_tree().get_first_node_in_group(&"estate")
	_bazaar = get_tree().get_first_node_in_group(&"bazaar")
	_jobs = get_tree().get_first_node_in_group(&"jobs")
	layer = 10
	process_mode = PROCESS_MODE_ALWAYS
	var terrain: Terrain = get_tree().get_first_node_in_group(&"terrain")
	_small.flat = true
	_small.focus_mode = Control.FOCUS_NONE
	_small.position = Vector2(20, 16)
	_small.size = Vector2.ONE * SIZE
	for state: StringName in [&"normal", &"hover", &"pressed"]:
		_small.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_small.pressed.connect(open)
	add_child(_small)
	_views.append(_add_view(_small, terrain, SIZE))

	_big.set_anchors_preset(Control.PRESET_FULL_RECT)
	_big.visible = false
	add_child(_big)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_big.add_child(shade)
	var frame := Control.new()
	_frame = frame
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left = -BIG_SIZE / 2.0
	frame.offset_right = BIG_SIZE / 2.0
	frame.offset_top = -BIG_SIZE / 2.0
	frame.offset_bottom = BIG_SIZE / 2.0
	frame.gui_input.connect(_tap)
	_big.add_child(frame)
	_views.append(_add_view(frame, terrain, BIG_SIZE))
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override(&"font_size", 22)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -164
	close_button.offset_right = -24
	close_button.offset_top = 16
	close_button.offset_bottom = 72
	close_button.pressed.connect(close)
	_big.add_child(close_button)
	var row := HBoxContainer.new()
	row.position = Vector2(24, 14)
	row.add_theme_constant_override(&"separation", 8)
	_big.add_child(row)
	for i in AREAS.size():
		var button := Button.new()
		button.text = AREAS[i][0]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(112, 50)
		button.add_theme_font_size_override(&"font_size", 20)
		button.pressed.connect(show_area.bind(i))
		row.add_child(button)
		_switches.append(button)
	var legend := _legend
	legend.position = Vector2(24, 84)
	legend.add_theme_constant_override(&"separation", 1)
	_big.add_child(legend)
	for entry: Array in [["You", ME], ["Your house", HOME_COLOR], ["Houses", HOUSE_COLOR], ["Shops (weapons, first aid)", SHOP_COLOR], ["Bandits", BANDIT_COLOR], ["Bazaar", BAZAAR_COLOR], ["Your job", JOB_COLOR], ["Banks", BANK_COLOR], ["Kata Nagar", CITY_COLOR], ["Military base, helicopter", BASE_COLOR], ["Your cars", CAR_COLOR],
			["Traffic", TRAFFIC_COLOR], ["Marker", MARKER_COLOR], ["\nTap the map to\nset the marker.\nTap it again to\nremove it.", Color.WHITE]]:
		var label := Label.new()
		label.text = entry[0] if entry[1] == Color.WHITE and entry[0] != "You" else "●  " + entry[0]
		label.add_theme_font_size_override(&"font_size", 22)
		label.add_theme_color_override(&"font_color", entry[1])
		legend.add_child(label)


func _add_view(parent: Control, terrain: Terrain, size: float) -> Control:
	var picture := ColorRect.new()
	picture.size = Vector2.ONE * size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://ui/map.gdshader")
	for parameter: Array in [[&"ground", &"ground_map"], [&"road_distance", &"road_distance"]]:
		material.set_shader_parameter(parameter[0], terrain.light_material.get_shader_parameter(parameter[1]))
	material.set_shader_parameter(&"heights", terrain.height_texture)
	var lands: Lands = terrain.lands
	if lands:
		for parameter: Array in [[&"ground2", &"ground_map"], [&"road_distance2", &"road_distance"], [&"heights2", &"heights"]]:
			material.set_shader_parameter(parameter[0], lands.material.get_shader_parameter(parameter[1]))
		material.set_shader_parameter(&"lake2", Vector4(Lands.place(0), Lands.place(1), Lands.place(2), Lands.place(3)))
		material.set_shader_parameter(&"river2", Vector2(Lands.place(4), Lands.place(5)))
	River.banks(0.0)
	material.set_shader_parameter(&"river", River.level)
	material.set_shader_parameter(&"lake", Vector4(Lake.place[0], Lake.place[1], Lake.place[2], Lake.place[3]) if Lake.place else Vector4.ZERO)
	picture.material = material
	parent.add_child(picture)
	var marks := Control.new()
	marks.size = picture.size
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks.bind(marks, picture))
	parent.add_child(marks)
	return marks


func _unhandled_input(event: InputEvent) -> void:
	if _big.visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"map")):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"map") and not Session.is_held(get_tree()):
		open()


func open() -> void:
	if Session.is_held(get_tree()):
		return
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var here := _here()
	show_area(VALLEY if here.x < Terrain.HALF - 170.0 else (NORTH if here.y < Lands.MIDDLE else SOUTH))
	_show_big(true)


func show_area(area: int) -> void:
	_area = area
	for i in _switches.size():
		_switches[i].set_pressed_no_signal(i == area)
	var size: Vector2 = AREAS[area][2]
	var is_wide := size.x > size.y
	_legend.visible = not is_wide
	_frame.offset_left = -size.x / 2.0
	_frame.offset_right = size.x / 2.0
	_frame.offset_top = -size.y / 2.0 + (20.0 if is_wide else 0.0)
	_frame.offset_bottom = size.y / 2.0 + (20.0 if is_wide else 0.0)
	for child: Control in _frame.get_children():
		child.size = size


func close() -> void:
	Input.mouse_mode = _mouse_mode
	_show_big(false)


func _show_big(on: bool) -> void:
	_big.visible = on
	_small.visible = not on
	Session.hold(get_tree(), on)


func _tap(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var area: Rect2 = AREAS[_area][1]
		var place: Vector2 = area.position + event.position / _frame.size * area.size
		marker = Vector2.INF if marker.is_finite() and place.distance_to(marker) < area.size.y * 0.03 else place


func _process(delta: float) -> void:
	var here := _here()
	if marker.is_finite() and here.distance_to(marker) < MARKER_REACHED:
		marker = Vector2.INF
	_reach = lerpf(_reach, REACH_FLYING if garage.flown else (REACH_IN_CAR if garage.driven or garage.host else REACH), 1.0 - exp(-3.0 * delta))
	_skip = not _skip and Graphics.values.detail == 0  # weak phones draw it in every other frame
	if _skip:
		return
	for view in _views:
		if view.is_visible_in_tree():
			view.queue_redraw()


func _here() -> Vector2:
	var place := (garage.ride() if garage.ride() else hero as Node3D).get_global_transform_interpolated().origin
	return Vector2(place.x, place.z)


func _draw_marks(view: Control, picture: ColorRect) -> void:
	var small := view == _views[0]
	var here := _here()
	var center := here if small else (AREAS[_area][1] as Rect2).get_center()
	var turn: float = (garage.ride() if garage.ride() else hero as Node3D).view_yaw() if small else 0.0
	var reach := _reach if small else (AREAS[_area][1] as Rect2).size.y / 2.0
	for parameter: Array in [[&"center", center], [&"turn", turn], [&"reach", reach], [&"is_round", small], [&"aspect", view.size.x / view.size.y]]:
		(picture.material as ShaderMaterial).set_shader_parameter(parameter[0], parameter[1])
	var middle := view.size / 2.0
	var scale := middle.y / reach
	var world := _area != VALLEY and not small
	var shown := (AREAS[_area][1] as Rect2).grow(-8.0)
	var rim := middle.x * 0.86
	# Things that must stay findable stick to the rim when they are farther away.
	var spot := func(place: Vector2) -> Vector2: return middle + ((place - center) * scale).rotated(turn)
	var pinned := func(place: Vector2) -> Vector2:
		var offset: Vector2 = spot.call(place) - middle
		return middle + (offset.limit_length(rim) if small else offset.clamp(-middle + Vector2(12, 12), middle - Vector2(12, 12)))
	var inside := func(place: Vector2) -> bool: return shown.has_point(place) if not small else (spot.call(place) as Vector2).distance_to(middle) < rim

	for each: Village in [village, get_node_or_null(^"../LandVillage")]:
		if each == null or small and not each.visible:
			continue
		for i in range(0, each.places.size(), Village.FLOATS):
			var place := Vector2(each.places[i], each.places[i + 2])
			if inside.call(place):
				var angle: float = turn - each.places[i + 3]
				_house(view, spot.call(place), angle, 4.0 if world else maxf(9.0 * scale, 8.0), SHOP_COLOR if int(each.places[i + 4]) == 3 else HOUSE_COLOR)
	for ride in traffic.rides:
		var place := Road.flat(ride.car.global_position)
		if ride.car != garage.driven and inside.call(place):
			_dot(view, spot.call(place), 3.5, TRAFFIC_COLOR)
	for friend: Friend in get_tree().get_nodes_in_group(&"friends"):
		if friend.is_here():
			var at: Vector2 = pinned.call(Road.flat(friend.place()))
			_dot(view, at, 6.0, friend.color)
			_text(view, at + Vector2(0, -16), friend.title, 15, friend.color)
	if wanted and wanted.stars > 0:
		var red := fmod(Time.get_ticks_msec() / 1000.0, 0.7) < 0.35
		for unit in wanted.units:
			if unit.is_alive() and not unit.is_done and inside.call(Road.flat(unit.where())):
				_dot(view, spot.call(Road.flat(unit.where())), 5.5, Color(1.0, 0.15, 0.1) if red else Color(0.25, 0.45, 1.0))
			for officer in unit.officers:
				if is_instance_valid(officer) and not officer.is_down() and inside.call(Road.flat(officer.global_position)):
					_dot(view, spot.call(Road.flat(officer.global_position)), 3.0, Color(0.35, 0.55, 1.0))
		if wanted.chopper:
			_dot(view, pinned.call(Road.flat(wanted.chopper.global_position)), 7.0, Color(1.0, 0.15, 0.1) if red else Color(0.25, 0.45, 1.0))
	for bank in BankSites.PLACES:
		if inside.call(bank.at):
			_dot(view, spot.call(bank.at), 6.0, BANK_COLOR)
	if _bazaar:
		for row in _bazaar.rows:
			var place := Road.flat(row.origin)
			if inside.call(place):
				_house(view, spot.call(place), turn - row.basis.get_euler().y, 9.0 if world else 12.0, BAZAAR_COLOR)
	for car: Car in garage.cars.values():
		if car != garage.driven:
			_dot(view, pinned.call(Road.flat(car.global_position)), 5.0, CAR_COLOR)
	for house in _estate.houses if _estate else ([] as Array[OwnHouse]):
		_house(view, pinned.call(Road.flat(house.position)), turn if inside.call(Road.flat(house.position)) else 0.0, 10.0, OWN_COLOR)
	for guest: Array in _estate.guests if _estate else []:
		if inside.call(Road.flat(guest[1].position)):
			_house(view, spot.call(Road.flat(guest[1].position)), turn, 10.0, guest[2].color)
	_house(view, pinned.call(HOME), turn if inside.call(HOME) else 0.0, 13.0, HOME_COLOR)
	var city := City.AREA.get_center()
	if not small and shown.has_point(city) or small and here.x < Terrain.HALF and not inside.call(city) and City.distance(Vector3(here.x, 0.0, here.y)) > 0.0:
		var at: Vector2 = pinned.call(city)
		if small:
			_dot(view, at, 6.0, CITY_COLOR)
		else:
			_text(view, at, "KATA NAGAR", 15 if world else 22, CITY_COLOR)
	for aircraft: Aircraft in get_tree().get_nodes_in_group(&"aircraft"):
		var place := Road.flat(aircraft.global_position)
		if aircraft == garage.flown:
			continue
		if aircraft is Airplane:
			if inside.call(place):
				var nose := Vector2(aircraft.global_basis.z.x, aircraft.global_basis.z.z).normalized().rotated(turn)
				_plane(view, spot.call(place), nose, 12.0 if aircraft.kind == 0 else 8.0)
		elif not small or here.x < Terrain.HALF or inside.call(place):
			_helicopter(view, pinned.call(place), small)
	if world or small and here.x > 250.0:
		var line := Terrain.load_floats("res://world/terrain/tunnel.bin") if _tunnel.is_empty() else PackedFloat32Array()
		for i in range(2, line.size(), 2):
			_tunnel.append(Vector2(line[i], line[i + 1]))
		for i in range(0, _tunnel.size() - 1, 2):
			if inside.call(_tunnel[i]) and inside.call(_tunnel[i + 1]):
				view.draw_line(spot.call(_tunnel[i]), spot.call(_tunnel[i + 1]), Color(0.86, 0.85, 0.8), maxf(7.2 * scale, 2.5), true)
	if world:
		for name: String in NAMES:
			if shown.has_point(NAMES[name][0]):
				_text(view, spot.call(NAMES[name][0]), name, 17 if _area != WORLD else 11, NAMES[name][1])
	elif not small:
		_text(view, spot.call(Road.flat(MilitaryBase.middle()) + Vector2(4, -62)), "MILITARY BASE", 18, BASE_COLOR)
		_text(view, spot.call(Vector2(-405, 175)), "GHAT ROAD", 18, Color.WHITE)
		_text(view, spot.call(Vector2(-60, -92)), "RIVER", 16, Color(0.8, 0.92, 1.0))
	# Hideouts that are not cleared: always on the large map, on the small one when they are near.
	if crowd:
		for post in crowd.posts:
			var place := Road.flat(post.at)
			if post.bandits and post.back <= 0.0 and (inside.call(place) if small else true):
				var at: Vector2 = spot.call(place)
				_dot(view, at, 6.0, BANDIT_COLOR)
				for way: Vector2 in [Vector2(3, 3), Vector2(3, -3)]:
					view.draw_line(at - way, at + way, Color.WHITE, 2.0, true)
	var goal := _jobs.goal() if _jobs else Vector3.INF
	if goal.is_finite():
		var at: Vector2 = pinned.call(Road.flat(goal))
		_dot(view, at, 8.0, JOB_COLOR)
		if small:
			_text(view, at + Vector2(0, -17), "%d m" % roundi(here.distance_to(Road.flat(goal))), 16, JOB_COLOR)
	if marker.is_finite():
		var at: Vector2 = pinned.call(marker)
		_dot(view, at, 7.0, MARKER_COLOR)
		view.draw_circle(at, 2.5, Color.WHITE)
		if small:
			_text(view, middle + Vector2(0, middle.y - 26.0), "%d m" % roundi(here.distance_to(marker)), 20, MARKER_COLOR)

	var ahead := garage.ride().global_basis.z if garage.ride() else hero.model.global_basis.z
	var nose := Vector2(ahead.x, ahead.z).normalized().rotated(turn)
	var me: Vector2 = spot.call(here)
	var side := nose.orthogonal()
	var size := 11.0
	var arrow := PackedVector2Array([me + nose * size, me - nose * size * 0.75 + side * size * 0.7, me - nose * size * 0.35, me - nose * size * 0.75 - side * size * 0.7])
	view.draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color(0, 0, 0, 0.8), 4.0, true)
	view.draw_colored_polygon(arrow, ME)
	_text(view, middle + Vector2(0, -rim).rotated(turn) if small else Vector2(middle.x, 24.0), "N", 18, Color.WHITE)


func _dot(view: Control, at: Vector2, radius: float, color: Color) -> void:
	view.draw_circle(at, radius + 1.5, Color(0, 0, 0, 0.7))
	view.draw_circle(at, radius, color)


## A cross of blades.
func _helicopter(view: Control, at: Vector2, small: bool) -> void:
	_dot(view, at, 7.5 if small else 9.0, BASE_COLOR)
	for angle: float in [PI / 4.0, -PI / 4.0]:
		var blade := Vector2(6.0 if small else 7.0, 0.0).rotated(angle)
		view.draw_line(at - blade, at + blade, Color(0.08, 0.12, 0.04), 2.0, true)


func _plane(view: Control, at: Vector2, nose: Vector2, size: float) -> void:
	var side := nose.orthogonal()
	for each: Array in [[Color(0, 0, 0, 0.7), 5.0], [Color(0.75, 0.92, 1.0), 2.5]]:
		view.draw_line(at - nose * size, at + nose * size, each[0], each[1], true)
		view.draw_line(at - side * size * 0.9, at + side * size * 0.9, each[0], each[1], true)
		view.draw_line(at - nose * size * 0.9 - side * size * 0.4, at - nose * size * 0.9 + side * size * 0.4, each[0], each[1], true)


func _house(view: Control, at: Vector2, angle: float, size: float, color: Color) -> void:
	view.draw_set_transform(at, angle)
	view.draw_rect(Rect2(-size / 2.0 - 1.5, -size / 2.0 - 1.5, size + 3.0, size + 3.0), Color(0, 0, 0, 0.7))
	view.draw_rect(Rect2(-size / 2.0, -size / 2.0, size, size), color)
	view.draw_set_transform(Vector2.ZERO)


func _text(view: Control, at: Vector2, text: String, size: int, color: Color) -> void:
	var font := view.get_theme_default_font()
	var from := at + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0, size * 0.35)
	view.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, 0.7))
	view.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
