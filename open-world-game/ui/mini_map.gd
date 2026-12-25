class_name MiniMap
extends CanvasLayer
## Round map in the corner that turns with the view. A tap opens the map of the whole world,
## where one can put a marker.

const SIZE := 190.0
const BIG_SIZE := 620.0
const REACH := 95.0  # metres from the middle to the edge
const REACH_IN_CAR := 150.0
const REACH_FLYING := 240.0
const MARKER_REACHED := 8.0
const HOME := Vector2(0.0, -15.0)
const ME := Color(1.0, 1.0, 1.0)
const HOUSE_COLOR := Color(0.95, 0.72, 0.45)
const SHOP_COLOR := Color(1.0, 0.4, 0.35)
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

## Where the player wants to go (x, z), or INF.
var marker := Vector2.INF

var _reach := REACH
var _skip := false
var _small := Button.new()
var _big := Control.new()
var _views: Array[Control] = []  # small, big
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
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
	var legend := VBoxContainer.new()
	legend.position = Vector2(24, 60)
	legend.add_theme_constant_override(&"separation", 10)
	_big.add_child(legend)
	for entry: Array in [["You", ME], ["Your house", HOME_COLOR], ["Houses", HOUSE_COLOR], ["Shops", SHOP_COLOR], ["Kata Nagar", CITY_COLOR], ["Military base, helicopter", BASE_COLOR], ["Your cars", CAR_COLOR],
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
	_show_big(true)


func close() -> void:
	Input.mouse_mode = _mouse_mode
	_show_big(false)


func _show_big(on: bool) -> void:
	_big.visible = on
	_small.visible = not on
	Session.hold(get_tree(), on)


func _tap(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var place: Vector2 = (event.position / BIG_SIZE * 2.0 - Vector2.ONE) * Terrain.HALF
		marker = Vector2.INF if marker.is_finite() and place.distance_to(marker) < 30.0 else place


func _process(delta: float) -> void:
	var here := _here()
	if marker.is_finite() and here.distance_to(marker) < MARKER_REACHED:
		marker = Vector2.INF
	_reach = lerpf(_reach, REACH_FLYING if garage.flown else (REACH_IN_CAR if garage.driven else REACH), 1.0 - exp(-3.0 * delta))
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
	var center := here if small else Vector2.ZERO
	var turn: float = (garage.ride() if garage.ride() else hero as Node3D).view_yaw() if small else 0.0
	var reach := _reach if small else Terrain.HALF
	for parameter: Array in [[&"center", center], [&"turn", turn], [&"reach", reach], [&"is_round", small]]:
		(picture.material as ShaderMaterial).set_shader_parameter(parameter[0], parameter[1])
	var middle := view.size / 2.0
	var scale := middle.x / reach
	var rim := middle.x * 0.86
	# Things that must stay findable stick to the rim when they are farther away.
	var spot := func(place: Vector2) -> Vector2: return middle + ((place - center) * scale).rotated(turn)
	var pinned := func(place: Vector2) -> Vector2:
		var offset: Vector2 = spot.call(place) - middle
		return middle + (offset.limit_length(rim) if small else offset)
	var inside := func(place: Vector2) -> bool: return not small or (spot.call(place) as Vector2).distance_to(middle) < rim

	for i in range(0, village.places.size(), Village.FLOATS):
		var place := Vector2(village.places[i], village.places[i + 2])
		if inside.call(place):
			var angle: float = turn - village.places[i + 3]
			_house(view, spot.call(place), angle, maxf(9.0 * scale, 8.0), SHOP_COLOR if int(village.places[i + 4]) == 3 else HOUSE_COLOR)
	for ride in traffic.rides:
		var place := Road.flat(ride.car.global_position)
		if ride.car != garage.driven and inside.call(place):
			_dot(view, spot.call(place), 3.5, TRAFFIC_COLOR)
	for friend: Friend in get_tree().get_nodes_in_group(&"friends"):
		if friend.is_here():
			var at: Vector2 = pinned.call(Road.flat(friend.place()))
			_dot(view, at, 6.0, friend.color)
			_text(view, at + Vector2(0, -16), friend.title, 15, friend.color)
	for car: Car in garage.cars.values():
		if car != garage.driven:
			_dot(view, pinned.call(Road.flat(car.global_position)), 5.0, CAR_COLOR)
	_house(view, pinned.call(HOME), turn if inside.call(HOME) else 0.0, 13.0, HOME_COLOR)
	var city := City.AREA.get_center()
	if not small or not inside.call(city) and City.distance(Vector3(here.x, 0.0, here.y)) > 0.0:
		var at: Vector2 = pinned.call(city)
		if small:
			_dot(view, at, 6.0, CITY_COLOR)
		else:
			_text(view, at, "KATA NAGAR", 22, CITY_COLOR)
	for helicopter: Helicopter in get_tree().get_nodes_in_group(&"helicopters"):
		if helicopter != garage.flown:
			_helicopter(view, pinned.call(Road.flat(helicopter.global_position)), small)
	if not small:
		_text(view, spot.call(Road.flat(MilitaryBase.middle()) + Vector2(4, -62)), "MILITARY BASE", 18, BASE_COLOR)
		_text(view, spot.call(Vector2(-405, 175)), "GHAT ROAD", 18, Color.WHITE)
		_text(view, spot.call(Vector2(-60, -92)), "RIVER", 16, Color(0.8, 0.92, 1.0))
	if marker.is_finite():
		var at: Vector2 = pinned.call(marker)
		_dot(view, at, 7.0, MARKER_COLOR)
		view.draw_circle(at, 2.5, Color.WHITE)
		if small:
			_text(view, middle + Vector2(0, middle.y + 20.0), "%d m" % roundi(here.distance_to(marker)), 20, MARKER_COLOR)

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
