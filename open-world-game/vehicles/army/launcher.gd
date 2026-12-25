class_name Launcher
extends Car
## The rocket truck: six rockets rise one after the other and come down where the player looks.

const SALVO := 6
const RELOAD := 9.0
const REACH := 330.0

var rockets := SALVO
var reload_left := 0.0

var _cool := 0.0


func _build() -> void:
	super()
	camera_lift = 1.8
	rest_pitch = -0.1


func _process(delta: float) -> void:
	super(delta)
	_cool = maxf(_cool - delta, 0.0)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			rockets = SALVO


func ammo_text() -> String:
	return "ROCKETS  loading" if rockets == 0 else "ROCKETS  %d" % rockets


func fire() -> void:
	if rockets == 0 or _cool > 0.0 or is_wrecked:
		return
	rockets -= 1
	_cool = 0.4
	if rockets == 0:
		reload_left = RELOAD
	var combat: Combat = get_tree().get_first_node_in_group(&"combat")
	var from := global_transform * Vector3(0.5 if rockets % 2 else -0.5, model.size.y + 0.6, -1.0)
	var target := sight(self, _camera, REACH) + Vector3(randfn(0.0, 1.2), 0.0, randfn(0.0, 1.2))
	combat.launch("rocket", from, Combat.aim_at(from, target, 62.0, 1.0, from.distance_to(target) > 25.0), self, 260.0, 8.0)
	combat.play("explosion", from, -4.0, 1.9)
	_shake = 0.3
