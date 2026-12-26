class_name FighterJet
extends Airplane
## An aeroplane with missiles under its wings.

const MISSILES := 8
const RELOAD := 10.0

var missiles := MISSILES
var reload_left := 0.0

var _cool := 0.0


func _physics_process(delta: float) -> void:
	super(delta)
	_cool = maxf(_cool - delta, 0.0)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			missiles = MISSILES


func ammo_text() -> String:
	return "MISSILES  loading" if missiles == 0 else "MISSILES  %d" % missiles


## One missile, left and right in turn, to what is in the middle of the screen.
func fire() -> void:
	if missiles == 0 or _cool > 0.0 or broken:
		return
	missiles -= 1
	_cool = 0.35
	if missiles == 0:
		reload_left = RELOAD
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	var from := global_transform * Vector3(3.4 if missiles % 2 else -3.4, 1.6, 2.0)
	var target := Car.sight(self, _camera, 700.0)
	combat.launch("rocket", from, (target - from).normalized() * (maxf(speed, 0.0) + 140.0), self, 260.0, 9.0, 0.0)
	combat.play("explosion", from, -5.0, 2.0)
