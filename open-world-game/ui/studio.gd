class_name Studio
extends CanvasLayer
## Changing clothes or a car during the game: the game holds, a camera looks at the one or the other from the
## front, and beside it is the list of what one can choose.

@export var hero: Hero
@export var garage: Garage
@export var life: Life

var is_open := false

var _panel := ChoicePanel.new()
var _camera := Camera3D.new()
var _before: Camera3D
var _car: Car
var _house: OwnHouse
var _path := ""
var _was := {}
var _turn := 0.6
var _far := 6.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _hidden: Array[CanvasLayer] = []


func _ready() -> void:
	add_to_group(&"studio")
	layer = 14
	process_mode = PROCESS_MODE_ALWAYS
	_panel.visible = false
	add_child(_panel)
	_panel.dock()
	_panel.changed.connect(_show)
	_panel.done.connect(_done)
	_camera.fov = 42.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)


## The car must stand in the world.
func open_car(path: String) -> void:
	if is_open or not garage.cars.has(path):
		return
	_path = path
	_car = garage.cars[path]
	_was = garage.tuning_of(path)
	_far = _car.model.size.length() * 1.45
	_turn = 0.65
	_panel.word = "BUY"
	_panel.closed = ""
	_panel.price = CarTuning.price
	_panel.money = func() -> int: return life.money
	_panel.fill(garage.title(path), CarTuning.KEYS, CarTuning.TITLES, CarTuning, _was)
	_panel.add_text("plate", CarTuning.TITLES.plate, CarTuning.PLATE, CarTuning.clean)
	_open()


## `is_shop`: he can buy what is not his yet.
func open_hero(is_shop := false) -> void:
	if is_open or garage.ride() or life.is_down:
		return
	_car = null
	_house = null
	_was = HeroLook.load_saved()
	_far = 3.6
	_turn = 0.25
	_panel.word = "WEAR"
	_panel.closed = "" if is_shop else "ONLY IN THE CLOTHES SHOP"
	_panel.price = HeroLook.price
	_panel.money = func() -> int: return life.money
	_panel.fill("Your character", HeroLook.KEYS, HeroLook.TITLES, HeroLook, _was)
	_open()


## `is_new`: the land is not his yet.
func open_house(house: OwnHouse, is_new: bool) -> void:
	if is_open:
		return
	_car = null
	_house = house
	_was = house.style.duplicate()
	_far = 25.0
	_turn = 0.5
	_panel.closed = ""
	_panel.word = "BUY" if is_new else "BUILD"
	_panel.price = func(was: Dictionary, now: Dictionary) -> int: return Estate.price(was, now, is_new)
	_panel.money = func() -> int: return life.money
	_panel.fill("Land and house" if is_new else "Your house", HouseStyle.KEYS, HouseStyle.TITLES, HouseStyle, _was)
	_panel.add_text("name", HouseStyle.TITLES.name, HouseStyle.NAME, HouseStyle.clean)
	_open()


func _open() -> void:
	is_open = true
	_before = get_viewport().get_camera_3d()
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_panel.visible = true
	for other in get_parent().get_children():
		if other is CanvasLayer and other != self and other.visible:
			other.visible = false
			_hidden.append(other)
	Session.hold(get_tree(), true)
	_look()
	_camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turn -= event.relative.x * 0.008
		_look()
	elif event.is_action_pressed(&"ui_cancel"):
		_done({})
	get_viewport().set_input_as_handled()


## In front of him or the car, which stand in the left half of the picture.
func _look() -> void:
	if _house:
		return _look_at_house()
	var middle := _car.global_position + Vector3.UP * _car.model.size.y * 0.45 if _car else hero.global_position + Vector3.UP * 0.95
	var front := (_car.global_rotation.y if _car else hero.model.global_rotation.y) + _turn
	var from := middle + Vector3(sin(front), 0.24 if _car else 0.1, cos(front)) * _far
	var ground := (get_tree().get_first_node_in_group(&"terrain") as Terrain).height_at(from.x, from.z) + 0.5
	from.y = maxf(from.y, ground)
	var right := (middle - from).cross(Vector3.UP).normalized()
	_camera.look_at_from_position(from, middle + right * _far * 0.24)


func _look_at_house() -> void:
	var middle := _house.global_position + Vector3.UP * 2.6
	var way := _house.global_rotation.y + _turn
	var from := middle + Vector3(sin(way), 0.5, cos(way)) * _far
	from.y = maxf(from.y, (get_tree().get_first_node_in_group(&"terrain") as Terrain).height_at(from.x, from.z) + 2.0)
	var right := (middle - from).cross(Vector3.UP).normalized()
	_camera.look_at_from_position(from, middle + right * _far * 0.22)


func _show(now: Dictionary) -> void:
	if _house:
		_house.build(now.duplicate())
	elif _car:
		CarTuning.apply(_car, now)
	else:
		HeroLook.apply(hero.model, now)


func _done(now: Dictionary) -> void:
	if not is_open:
		return
	if _house:
		var house := _house
		_house = null
		(get_tree().get_first_node_in_group(&"estate") as Estate).settle(house, _was, now)
	elif _car:
		if now and life.pay(CarTuning.price(_was, now)):
			garage.set_tuning(_path, now)
		else:
			CarTuning.apply(_car, _was)
	else:
		if now and HeroLook.price(_was, now):
			if _panel.closed or not life.pay(HeroLook.price(_was, now)):
				now = {}
			else:
				HeroLook.buy(now)
		if now:
			HeroLook.save(now)
		HeroLook.apply(hero.model, now if now else _was)
		hero.look_changed.emit()
	is_open = false
	_panel.visible = false
	for other in _hidden:
		if is_instance_valid(other):
			other.visible = true
	_hidden.clear()
	Input.mouse_mode = _mouse_mode
	Session.hold(get_tree(), false)
	if is_instance_valid(_before):
		_before.make_current()
