class_name Bazaar
extends Node3D
## The rows of shops beside the road: dances, clothes, phones and pizza, four under one roof. Built from boxes, so
## that a row costs a handful of draw calls; what stands inside and who sells is there only when the player is near.

const SHOPS: Array[Dictionary] = [
	{id = "dance", title = "DANCE STUDIO", offer = "DANCES", color = Color(0.75, 0.2, 0.95), seller = "sofia"},
	{id = "clothes", title = "FASHION", offer = "CLOTHES", color = Color(1.0, 0.35, 0.45), seller = "meera"},
	{id = "phone", title = "MOBILE STORE", offer = "PHONES", color = Color(0.15, 0.7, 1.0), seller = "arjun"},
	{id = "pizza", title = "PIZZA", offer = "PIZZA", color = Color(1.0, 0.6, 0.1), seller = "carlos"},
]
const CELL := BazaarSites.CELL
const WIDTH := BazaarSites.WIDTH
const BACK := BazaarSites.BACK
const FRONT := BazaarSites.FRONT
const HIGH := 3.5
const NEAR := 70.0

## Where each row stands; the front looks along +Z.
var rows: Array[Transform3D] = []

var _hero: Hero
var _garage: Garage
var _life: Life
var _terrain: Terrain
var _inside: Array[Node3D] = []
var _next := 0.0
var _here := -1  # the shop he stands in
var _row := -1


func _ready() -> void:
	add_to_group(&"bazaar")
	add_to_group(&"usable")
	_hero = get_tree().get_first_node_in_group(&"player")
	_garage = get_tree().get_first_node_in_group(&"garage")
	_life = get_tree().get_first_node_in_group(&"life")
	_terrain = get_tree().get_first_node_in_group(&"terrain")
	for there in BazaarSites.find():
		var high := -INF
		for x in range(-13, 14, 2):
			for z in range(-6, 7, 2):
				var at := there * Vector3(x, 0.0, z)
				high = maxf(high, _terrain.height_at(at.x, at.z))
		there.origin.y = high + 0.1
		rows.append(there)
		_inside.append(null)
		var walls := _build_walls()
		walls.transform = there
		add_child(walls)


## The closest one to a place.
func nearest(where: Vector3) -> Transform3D:
	var best := rows[0]
	for row in rows:
		if row.origin.distance_squared_to(where) < best.origin.distance_squared_to(where):
			best = row
	return best


## In front of the counter of a shop.
static func customer(row: Transform3D, shop: int) -> Vector3:
	return row * Vector3((shop - 1.5) * CELL, 0.05, 2.3)


func _process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.4
	var here := _hero.global_position
	for i in rows.size():
		var is_near := rows[i].origin.distance_squared_to(here) < NEAR * NEAR
		if is_near and _inside[i] == null:
			_inside[i] = _furnish()
			_inside[i].transform = rows[i]
			add_child(_inside[i])
			_add_sellers(_inside[i])
		elif not is_near and _inside[i] and rows[i].origin.distance_squared_to(here) > NEAR * NEAR * 1.4:
			_inside[i].queue_free()
			_inside[i] = null
	_here = _shop_at(here)


func _shop_at(where: Vector3) -> int:
	for i in rows.size():
		var local := rows[i].affine_inverse() * where
		if absf(local.x) < WIDTH / 2.0 and local.z > 0.4 and local.z < 5.6 and absf(local.y) < 2.0:
			_row = i
			return clampi(int((local.x + WIDTH / 2.0) / CELL), 0, 3)
	return -1


func offer() -> String:
	return SHOPS[_here].offer if _here >= 0 and not _garage.ride() and not _life.is_down else ""


func use() -> void:
	if _here < 0:
		return
	_hero.model.rotation.y = rows[_row].basis.get_euler().y
	if SHOPS[_here].id == "clothes":
		(get_tree().get_first_node_in_group(&"studio") as Studio).open_hero(true)
	else:
		(get_tree().get_first_node_in_group(&"counter") as Counter).open(SHOPS[_here].id)


# ---------------------------------------------------------------- the building

func _build_walls() -> StaticBody3D:
	var b := Blocks.new()
	var wall := Color(0.96, 0.92, 0.84)
	var depth := FRONT - BACK
	var middle := (FRONT + BACK) / 2.0
	b.box(&"tiles", Vector3(WIDTH + 0.6, 1.6, depth + 3.2), Vector3(0.0, -0.8, middle + 1.6), Color(0.85, 0.82, 0.76))
	b.box(&"stone", Vector3(WIDTH + 0.6, 0.3, 3.6), Vector3(0.0, -0.44, FRONT + 4.5), Color(0.75, 0.73, 0.7), true, Basis(Vector3.RIGHT, 0.17))
	b.box(&"plaster", Vector3(WIDTH, HIGH, 0.25), Vector3(0.0, HIGH / 2.0, BACK), wall)
	for i in 5:
		b.box(&"plaster", Vector3(0.25, HIGH, depth), Vector3((i - 2.0) * CELL, HIGH / 2.0, middle), wall)
		b.pillar(&"plaster", 0.13, HIGH - 0.35, Vector3((i - 2.0) * CELL, 0.0, FRONT + 2.4), Color(0.8, 0.76, 0.68), true, 8)
	b.box(&"plaster", Vector3(WIDTH + 0.6, 0.25, depth + 0.5), Vector3(0.0, HIGH + 0.12, middle), wall)
	b.box(&"plaster", Vector3(WIDTH + 0.6, 0.55, 0.2), Vector3(0.0, HIGH + 0.5, BACK), wall, false)
	for i in 4:
		var x := (i - 1.5) * CELL
		var color: Color = SHOPS[i].color
		b.box(&"plain", Vector3(CELL - 0.15, 0.95, 0.22), Vector3(x, HIGH + 0.45, FRONT + 0.1), Color(0.08, 0.08, 0.11), false)
		b.box(&"glow", Vector3(CELL - 0.15, 0.06, 0.06), Vector3(x, HIGH + 0.95, FRONT + 0.2), color, false)
		b.box(&"glow", Vector3(CELL - 0.15, 0.06, 0.06), Vector3(x, HIGH - 0.03, FRONT + 0.2), color, false)
		# The striped awning.
		for k in 6:
			b.box(&"plain", Vector3(CELL / 6.0, 0.05, 2.75), Vector3(x + (k - 2.5) * CELL / 6.0, HIGH - 0.3, FRONT + 1.35), color.darkened(0.15) if k % 2 else Color(0.95, 0.95, 0.93), false, Basis(Vector3.RIGHT, 0.17))
	var body := b.finish(420.0)
	for i in 4:
		var sign := Label3D.new()
		sign.text = SHOPS[i].title
		sign.font_size = 96
		sign.pixel_size = 0.0066
		sign.outline_size = 0
		sign.modulate = (SHOPS[i].color as Color).lightened(0.55)
		sign.position = Vector3((i - 1.5) * CELL, HIGH + 0.46, FRONT + 0.23)
		sign.visibility_range_end = 130.0
		body.add_child(sign)
	return body


func _furnish() -> StaticBody3D:
	var b := Blocks.new()
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in 4:
		var x := (i - 1.5) * CELL
		var color: Color = SHOPS[i].color
		b.box(&"wood", Vector3(CELL - 1.9, 1.0, 0.6), Vector3(x - 0.6, 0.5, -0.4), Color(0.75, 0.68, 0.6))
		b.box(&"shiny", Vector3(CELL - 1.8, 0.05, 0.7), Vector3(x - 0.6, 1.02, -0.4), color.lerp(Color.WHITE, 0.4), false)
		b.box(&"glow", Vector3(2.2, 0.04, 0.16), Vector3(x, HIGH - 0.02, -1.6), Color(1.0, 0.97, 0.9), false)
		match SHOPS[i].id:
			"dance":  # a floor of lights, loudspeakers, a ball of mirrors
				for a in 5:
					for c in 3:
						b.box(&"glow", Vector3(1.1, 0.02, 1.1), Vector3(x + (a - 2) * 1.16, 0.012, 1.0 + c * 1.16), Color.from_hsv((a * 0.23 + c * 0.37) - floorf(a * 0.23 + c * 0.37), 0.75, 0.85), false)
				for side: float in [-1.0, 1.0]:
					b.box(&"plain", Vector3(0.7, 1.7, 0.6), Vector3(x + side * 2.5, 0.85, -4.3), Color(0.06, 0.06, 0.07))
					for y: float in [0.5, 1.2]:
						b.box(&"shiny", Vector3(0.42, 0.42, 0.05), Vector3(x + side * 2.5, y, -3.98), Color(0.4, 0.4, 0.45), false, Basis(Vector3.BACK, PI / 4.0))
				b.box(&"glow", Vector3(3.6, 1.5, 0.05), Vector3(x, 2.0, -4.83), Color(0.32, 0.08, 0.5), false)
				for k in 9:
					var tall := 0.3 + random.randf() * 1.0
					b.box(&"glow", Vector3(0.28, tall, 0.05), Vector3(x + (k - 4) * 0.38, 1.3 + tall / 2.0, -4.79), Color.from_hsv(0.75 + k * 0.03, 0.6, 1.0), false)
			"clothes":  # shirts on the wall and folded on the counter
				for y: float in [2.55, 1.5]:
					b.box(&"shiny", Vector3(5.6, 0.04, 0.04), Vector3(x, y + 0.32, -4.6), Color(0.6, 0.6, 0.62), false)
					for k in 8:
						var dye := Color.from_hsv(random.randf(), 0.65, 0.8)
						var at := Vector3(x + (k - 3.5) * 0.68, y, -4.6)
						b.box(&"plain", Vector3(0.36, 0.56, 0.12), at, dye, false)
						for side: float in [-1.0, 1.0]:
							b.box(&"plain", Vector3(0.13, 0.3, 0.1), at + Vector3(side * 0.24, 0.13, 0.0), dye.darkened(0.1), false, Basis(Vector3.BACK, side * 0.45))
				for k in 4:
					for level in 3:
						b.box(&"plain", Vector3(0.42, 0.06, 0.36), Vector3(x - 2.2 + k * 0.75, 1.08 + level * 0.062, -0.4), Color.from_hsv(random.randf(), 0.5, 0.85), false)
			"phone":
				b.box(&"plain", Vector3(5.6, 2.3, 0.08), Vector3(x, 1.75, -4.82), Color(0.9, 0.93, 0.97), false)
				for a in 7:
					for c in 3:
						var at := Vector3(x + (a - 3) * 0.74, 1.05 + c * 0.7, -4.74)
						b.box(&"shiny", Vector3(0.26, 0.5, 0.04), at, Color(0.08, 0.08, 0.09), false)
						b.box(&"glow", Vector3(0.22, 0.44, 0.02), at + Vector3(0, 0, 0.025), Color.from_hsv(random.randf(), 0.6, 0.9), false)
				for k in 5:
					b.box(&"shiny", Vector3(0.1, 0.02, 0.2), Vector3(x - 2.2 + k * 0.7, 1.06, -0.35), Color(0.05, 0.05, 0.06), false)
			"pizza":  # an oven with fire, boxes, a pizza
				b.box(&"stone", Vector3(2.6, 1.9, 1.3), Vector3(x + 1.3, 0.95, -4.2), Color(0.75, 0.42, 0.32))
				b.box(&"plain", Vector3(1.3, 0.55, 0.05), Vector3(x + 1.3, 1.2, -3.54), Color(0.03, 0.02, 0.02), false)
				b.box(&"glow", Vector3(1.0, 0.16, 0.04), Vector3(x + 1.3, 1.03, -3.51), Color(1.0, 0.45, 0.08), false)
				b.box(&"stone", Vector3(0.7, 1.6, 0.6), Vector3(x + 1.3, 2.7, -4.3), Color(0.75, 0.42, 0.32), false)
				b.box(&"wood", Vector3(2.4, 0.06, 0.4), Vector3(x - 1.7, 1.9, -4.65), Color.WHITE, false)
				for k in 5:
					for level in 1 + k % 3:
						b.box(&"plain", Vector3(0.44, 0.06, 0.4), Vector3(x - 2.6 + k * 0.48, 1.97 + level * 0.065, -4.62), Color(0.9, 0.82, 0.68) if level % 2 else Color(0.85, 0.25, 0.18), false)
				for k in 2:
					b.pillar(&"plain", 0.24, 0.04, Vector3(x - 2.0 + k * 1.1, 1.05, -0.4), Color(0.82, 0.55, 0.25), false, 14)
					b.pillar(&"plain", 0.2, 0.05, Vector3(x - 2.0 + k * 1.1, 1.05, -0.4), Color(0.95, 0.75, 0.3) if k else Color(0.8, 0.2, 0.1), false, 14)
	var body := b.finish(NEAR + 25.0, false)
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	(ball.mesh as SphereMesh).radius = 0.28
	(ball.mesh as SphereMesh).height = 0.56
	(ball.mesh as SphereMesh).radial_segments = 16
	(ball.mesh as SphereMesh).rings = 8
	ball.mesh.surface_set_material(0, Blocks.material(&"shiny"))
	ball.position = Vector3(-1.5 * CELL, HIGH - 0.4, 1.6)
	ball.visibility_range_end = 40.0
	body.add_child(ball)
	return body


func _add_sellers(inside: Node3D) -> void:
	for i in 4:
		if not Person.scenes.has(SHOPS[i].seller):
			Person.scenes[SHOPS[i].seller] = load(Person.DIR + SHOPS[i].seller + ".glb")
		var seller := Seller.new()
		seller._build(SHOPS[i].seller)
		inside.add_child(seller)
		seller.position = Vector3((i - 1.5) * CELL - 0.6, 0.0, -1.25)
