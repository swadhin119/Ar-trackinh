class_name Hud
extends CanvasLayer
## Health, money, weapon with ammunition, the cross in the middle of the screen, the telescope and where shots
## come from. Everything is drawn by three controls that are drawn again only when something changed.

const WIDTH := 190.0
const GOOD := Color(0.35, 0.85, 0.42)
const BAD := Color(0.95, 0.25, 0.2)
const DARK := Color(0.0, 0.0, 0.0, 0.45)

@export var life: Life
@export var garage: Garage
@export var wanted: Wanted

var _state := Control.new()
var _cross := Control.new()
var _pain := Control.new()
var _arms: HeroArms
var _last := []
var _pain_left := 0.0
var _blink := true
var _robbery := ""
var _pain_from := Vector3.INF
var _shown_health := Life.MOST


func _ready() -> void:
	layer = 3
	for view: Control in [_pain, _cross, _state]:
		view.set_anchors_preset(Control.PRESET_FULL_RECT)
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(view)
	_state.draw.connect(_draw_state)
	_cross.draw.connect(_draw_cross)
	_pain.draw.connect(_draw_pain)
	life.changed.connect(_state.queue_redraw)
	if wanted:
		wanted.changed.connect(_state.queue_redraw)
	life.hit.connect(func(amount: float, from: Vector3) -> void:
		_pain_left = clampf(_pain_left + 0.35 + amount * 0.02, 0.0, 1.4)
		_pain_from = from)


func _process(delta: float) -> void:
	if _arms == null:
		_arms = life.hero.arms
	if absf(_shown_health - life.health) > 0.3:
		_shown_health = lerpf(_shown_health, life.health, 1.0 - exp(-10.0 * delta))
		_state.queue_redraw()
	var ride := garage.ride()
	var now := [ride and ride.has_method(&"fire"), ride.ammo_text() if ride and ride.has_method(&"ammo_text") else "", _arms.is_raised(), _arms.scoped, _arms.hit_mark > 0.0, life.is_down, _arms.reload_left > 0.0]
	if now != _last:
		_last = now
		_cross.queue_redraw()
		_state.queue_redraw()
		_pain.queue_redraw()  # also when he is up again: otherwise the words stay
	if wanted and wanted.is_searching():
		var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.45
		if blink != _blink:
			_blink = blink
			_state.queue_redraw()
	if Engine.get_process_frames() % 15 == 0:
		var banks: Banks = get_tree().get_first_node_in_group(&"banks")
		var robbery := banks.state_text() if banks else ""
		if robbery != _robbery or wanted and wanted.is_searching():
			_robbery = robbery
			_state.queue_redraw()
	if _pain_left > 0.0 or life.is_down:
		_pain_left = maxf(_pain_left - delta, 0.0)
		_pain.queue_redraw()


func _text(on: Control, at: Vector2, text: String, size: int, color := Color.WHITE, right := false) -> void:
	var font := on.get_theme_default_font()
	if right:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.55))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Six stars beside the map, those he has in colour. They blink while the police look for him.
func _draw_stars() -> void:
	if wanted == null or wanted.stars == 0:
		return
	var searching := wanted.is_searching()
	for i in Wanted.MOST:
		var middle := Vector2(246.0 + i * 36.0, 64.0)
		var star := PackedVector2Array()
		for k in 10:
			star.append(middle + Vector2.UP.rotated(k * PI / 5.0) * (17.0 if k % 2 == 0 else 7.5))
		var has := i < wanted.stars
		_state.draw_colored_polygon(star, Color(1.0, 0.78, 0.12) if has and (_blink or not searching) else Color(0, 0, 0, 0.45))
		star.append(star[0])
		_state.draw_polyline(star, Color(0, 0, 0, 0.75) if has else Color(1, 1, 1, 0.35), 2.0, true)
	if searching:
		_text(_state, Vector2(230.0, 106.0), "HIDE! %d s" % ceili(maxf(wanted.patience() - wanted.unseen, 0.0)), 18, Color(0.7, 0.9, 1.0))
	if _robbery:
		_text(_state, Vector2(230.0, 106.0), _robbery, 20, Color(1.0, 0.5, 0.35))
	if wanted.loot:
		_text(_state, Vector2(230.0, 130.0 if searching or _robbery else 106.0), "Loot Rs %d - get away!" % wanted.loot, 18, Color(1.0, 0.85, 0.4))


func _draw_state() -> void:
	_draw_stars()
	var share := clampf(_shown_health / Life.MOST, 0.0, 1.0)
	var at := Vector2(20.0, 218.0)
	_state.draw_rect(Rect2(at, Vector2(WIDTH, 20.0)), DARK)
	_state.draw_rect(Rect2(at + Vector2(3, 3), Vector2((WIDTH - 6.0) * share, 14.0)), BAD.lerp(GOOD, smoothstep(0.2, 0.6, share)))
	_state.draw_rect(Rect2(at, Vector2(WIDTH, 20.0)), Color(1, 1, 1, 0.45), false, 1.5)
	_text(_state, at + Vector2(6, 15), "+ %d" % ceili(life.health), 14)
	_text(_state, at + Vector2(0, 48), "Rs %d" % life.money, 24, Color(0.6, 1.0, 0.55))
	var ride := garage.ride()
	var corner := Vector2(_state.size.x - 26.0, 112.0)
	if ride:
		if ride.has_method(&"ammo_text"):
			_text(_state, corner, ride.ammo_text(), 24, Color.WHITE, true)
		return
	var data := _arms.weapon() if _arms and not DisplayServer.is_touchscreen_available() else {}  # there it stands on a button
	if data:
		_text(_state, corner, data.title, 20, Color(1, 1, 1, 0.85), true)
		_text(_state, corner + Vector2(0, 32), "%d / %d" % [life.loaded[data.id], life.ammo[data.id]] if _arms.reload_left <= 0.0 else "reloading", 28, Color.WHITE if life.loaded[data.id] > data.magazine / 4 else Color(1.0, 0.55, 0.4), true)
		_text(_state, corner + Vector2(0, 58), "Grenades %d" % life.grenades, 18, Color(0.8, 0.9, 0.6), true)


func _draw_cross() -> void:
	var middle := _cross.size / 2.0
	var ride := garage.ride()
	if ride:
		if ride.has_method(&"fire"):
			_cross.draw_arc(middle, 16.0, 0, TAU, 32, Color(1, 1, 1, 0.7), 2.0, true)
			_cross.draw_circle(middle, 2.5, Color(1, 0.3, 0.2, 0.9))
		return
	if _arms == null or not _arms.is_raised():
		return
	if _arms.scoped:
		var radius := _cross.size.y * 0.46
		_cross.draw_arc(middle, radius + _cross.size.x * 0.4, 0, TAU, 96, Color(0, 0, 0), _cross.size.x * 0.8)
		_cross.draw_arc(middle, radius, 0, TAU, 96, Color(0.02, 0.02, 0.02), 6.0, true)
		_cross.draw_line(middle - Vector2(radius, 0), middle + Vector2(radius, 0), Color(0, 0, 0, 0.8), 1.5)
		_cross.draw_line(middle - Vector2(0, radius), middle + Vector2(0, radius), Color(0, 0, 0, 0.8), 1.5)
		_cross.draw_circle(middle, 2.0, Color(1, 0.15, 0.1))
	else:
		var gap := 5.0 if _arms.aiming else 10.0
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			_cross.draw_line(middle + way * (gap - 1.0), middle + way * (gap + 10.0), Color(0, 0, 0, 0.5), 4.0)
			_cross.draw_line(middle + way * gap, middle + way * (gap + 9.0), Color(1, 1, 1, 0.9), 2.0)
	if _arms.hit_mark > 0.0:
		for way: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_cross.draw_line(middle + way * 8.0, middle + way * 17.0, Color(1.0, 0.25, 0.2), 3.0, true)


func _draw_pain() -> void:
	var size := _pain.size
	if life.is_down:
		_pain.draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.0, 0.0, 0.55))
		var font := _pain.get_theme_default_font()
		var width := font.get_string_size(life.down_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		_pain.draw_string(font, size / 2.0 + Vector2(-width / 2.0, 20.0), life.down_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(1.0, 0.85, 0.8))
		return
	if _pain_left <= 0.0:
		return
	var strong := minf(_pain_left, 1.0) * 0.5
	for i in 5:
		var edge := 26.0 * (i + 1)
		_pain.draw_rect(Rect2(Vector2.ZERO, size).grow(-edge / 2.0), Color(0.8, 0.05, 0.02, strong * (1.0 - i / 5.0) * 0.6), false, 27.0)
	var camera := get_viewport().get_camera_3d()
	if _pain_from.is_finite() and camera and camera.global_position.distance_to(_pain_from) > 1.0:
		var local := camera.global_basis.inverse() * (_pain_from - camera.global_position)
		var angle := atan2(local.x, -local.z) - PI / 2.0
		_pain.draw_arc(size / 2.0, 120.0, angle - 0.35, angle + 0.35, 16, Color(1.0, 0.2, 0.1, strong * 1.6), 10.0, true)
