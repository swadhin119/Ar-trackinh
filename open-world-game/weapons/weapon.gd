class_name Weapon
## What the weapons can do. Models come from tools/build_weapons.py: muzzle towards -Z, the grip at the origin.

const DIR := "res://weapons/models/"
## rate: shots per second; reach: metres; spread: radians; fore: where the left hand holds it; muzzle: where the shot leaves;
## stock: metres from the grip back to the shoulder, 0 for a pistol; kick: radians the view jumps up; zoom: field of view when aiming.
const ALL: Array[Dictionary] = [
	{id = "pistol", title = "Pistol", damage = 24.0, rate = 4.5, auto = false, magazine = 8, reach = 90.0, spread = 0.012, fore = Vector3(0.0, -0.05, 0.0), muzzle = Vector3(0.0, 0.047, -0.19), stock = 0.0, kick = 0.012, zoom = 48.0, reload = 1.2, sound = "shot_pistol", price = 0, pack = 24, pack_price = 60},
	{id = "smg", title = "SMG", damage = 15.0, rate = 10.0, auto = true, magazine = 32, reach = 100.0, spread = 0.02, fore = Vector3(0.0, 0.0, -0.2), muzzle = Vector3(0.0, 0.045, -0.42), stock = 0.26, kick = 0.006, zoom = 48.0, reload = 1.6, sound = "shot_smg", price = 1200, pack = 64, pack_price = 120},
	{id = "rifle", title = "Assault rifle", damage = 24.0, rate = 8.0, auto = true, magazine = 30, reach = 180.0, spread = 0.011, fore = Vector3(0.0, 0.02, -0.31), muzzle = Vector3(0.0, 0.046, -0.62), stock = 0.32, kick = 0.008, zoom = 42.0, reload = 1.9, sound = "shot_rifle", price = 3000, pack = 60, pack_price = 180},
	{id = "lmg", title = "Machine gun", damage = 28.0, rate = 9.0, auto = true, magazine = 60, reach = 180.0, spread = 0.02, fore = Vector3(0.0, 0.012, -0.34), muzzle = Vector3(0.0, 0.062, -0.87), stock = 0.35, kick = 0.009, zoom = 46.0, reload = 3.0, sound = "shot_rifle", price = 6500, pack = 120, pack_price = 320},
	{id = "sniper", title = "Sniper rifle", damage = 130.0, rate = 0.85, auto = false, magazine = 5, reach = 420.0, spread = 0.001, fore = Vector3(0.0, 0.015, -0.32), muzzle = Vector3(0.0, 0.062, -0.75), stock = 0.36, kick = 0.035, zoom = 13.0, reload = 2.4, sound = "shot_sniper", price = 5000, pack = 15, pack_price = 220},
]
const GRENADE := {title = "Grenade", price = 150, most = 10, damage = 170.0, radius = 7.5, fuse = 2.6}


## Its number in ALL, or -1.
static func find(id: String) -> int:
	for i in ALL.size():
		if ALL[i].id == id:
			return i
	return -1


static func mesh(file: String) -> Mesh:
	var root: Node = (load(DIR + file + ".glb") as PackedScene).instantiate()
	var found := (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	root.free()
	return found
