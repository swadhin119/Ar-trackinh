class_name Clock
extends CanvasLayer
## Shows the time of day. A tap lets three hours pass.

const SKIP_HOURS := 3.0

var button := Button.new()


func _ready() -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 20)
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -304
	button.offset_right = -174
	button.offset_top = 16
	button.offset_bottom = 68
	button.modulate.a = 0.75
	button.pressed.connect(func() -> void: _skip())
	add_child(button)


func _skip() -> void:
	var party: Party = get_tree().get_first_node_in_group(&"party")
	if party:
		party.skip(SKIP_HOURS)
	else:
		_day_night().skip(SKIP_HOURS)


func _process(_delta: float) -> void:
	button.text = _day_night().clock_text()


func _day_night() -> DayNight:
	return get_tree().get_first_node_in_group(&"day_night")
