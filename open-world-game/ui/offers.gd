class_name Offers
extends CanvasLayer
## What the player can do where he stands: buy, rob, enter his house. Whoever is in the group "usable" tells it
## with offer() (a short word, or nothing) and does it with use(). Key B, or a button on the touchscreen.

var text := ""

var _who: Node
var _hint := Label.new()
var _next := 0.0


func _ready() -> void:
	add_to_group(&"offers")
	layer = 11
	_hint.add_theme_font_size_override(&"font_size", 22)
	_hint.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override(&"outline_size", 6)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -120
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_hint)


func _process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.2
	look()


func look() -> void:
	text = ""
	_who = null
	for node in get_tree().get_nodes_in_group(&"usable"):
		var offer: String = node.offer()
		if offer:
			text = offer
			_who = node
			break
	_hint.text = "B: " + text.to_lower()
	_hint.visible = text != "" and not DisplayServer.is_touchscreen_available()


func use() -> void:
	look()
	if _who:
		_who.use()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"shop") and not Session.is_held(get_tree()):
		look()
		if _who:
			use()
			get_viewport().set_input_as_handled()
