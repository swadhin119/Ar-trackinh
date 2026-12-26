class_name HouseStyle
extends RefCounted
## What one can choose for a house of one's own, and what it costs. A style is a dictionary of small numbers
## and the name of the house.

const KEYS: Array[String] = ["size", "floors", "walls", "accent", "roof", "roof_color", "floor", "garden", "fence", "extra"]
const TITLES: Dictionary[String, String] = {size = "Size", floors = "Storeys", walls = "Walls", accent = "Doors, frames", roof = "Roof", roof_color = "Roof colour", floor = "Floor", garden = "Garden", fence = "Fence", extra = "Extra", name = "Name"}
const SIZES: Array[Vector2] = [Vector2(9.0, 7.5), Vector2(12.0, 8.5), Vector2(15.0, 10.0)]
const SIZE_COSTS: Array[int] = [2500, 5000, 9000]
const STOREY_COST := 3000
const NAMES: Dictionary[String, Array] = {
	size = ["Small", "Medium", "Large"], floors = ["One", "Two"], roof = ["Gable", "Flat", "Terrace"], floor = ["Wood", "Tiles", "Stone"],
	garden = ["None", "Lawn and path", "Flowers", "Hedges"], fence = ["None", "Wooden", "Wall", "Iron"], extra = ["None", "Carport", "Pool", "Both"]}
const COSTS: Dictionary[String, Array] = {roof = [0, 300, 800], floor = [0, 200, 200], garden = [0, 400, 700, 900], fence = [0, 500, 1200, 1500], extra = [0, 1200, 3000, 4200]}
const COLORS: Array[Color] = [Color(0.95, 0.93, 0.88), Color(0.95, 0.83, 0.6), Color(0.9, 0.62, 0.45), Color(0.78, 0.4, 0.33), Color(0.95, 0.72, 0.76), Color(0.72, 0.62, 0.85), Color(0.55, 0.75, 0.92), Color(0.25, 0.42, 0.66), Color(0.55, 0.82, 0.77), Color(0.6, 0.78, 0.5), Color(0.55, 0.56, 0.58), Color(0.2, 0.21, 0.23)]
const ACCENTS: Array[Color] = [Color(0.36, 0.22, 0.13), Color(0.95, 0.95, 0.93), Color(0.06, 0.06, 0.07), Color(0.6, 0.1, 0.08), Color(0.08, 0.26, 0.5), Color(0.08, 0.36, 0.2), Color(0.75, 0.55, 0.2), Color(0.1, 0.5, 0.52)]
const ROOFS: Array[Color] = [Color(0.85, 0.42, 0.3), Color(0.45, 0.25, 0.18), Color(0.35, 0.37, 0.4), Color(0.13, 0.14, 0.16), Color(0.2, 0.38, 0.55), Color(0.22, 0.42, 0.28)]
const NAME := 18


static func count(key: String) -> int:
	match key:
		"walls":
			return COLORS.size()
		"accent":
			return ACCENTS.size()
		"roof_color":
			return ROOFS.size()
	return NAMES[key].size()


static func swatch(key: String, value: int) -> Variant:
	match key:
		"walls":
			return COLORS[value]
		"accent":
			return ACCENTS[value]
		"roof_color":
			return ROOFS[value]
	return null


static func name_of(key: String, value: int) -> String:
	return NAMES[key][value]


static func worth(style: Dictionary) -> int:
	if style.is_empty():
		return 0
	var sum := SIZE_COSTS[style.size] + STOREY_COST * int(style.floors)
	for key: String in COSTS:
		sum += COSTS[key][style[key]]
	return sum


## Building on costs the difference; new colours cost little.
static func price(was: Dictionary, now: Dictionary) -> int:
	var sum := maxi(worth(now) - worth(was), 0)
	for key: String in ["walls", "accent", "roof_color"]:
		if was[key] != now[key]:
			sum += 150
	return sum


static func usual() -> Dictionary:
	var style := {name = ""}
	for key in KEYS:
		style[key] = 0
	return style


static func read(value: Variant) -> Dictionary:
	var style := usual()
	if value is Dictionary:
		for key in KEYS:
			var number: Variant = value.get(key, 0)
			style[key] = clampi(int(number), 0, count(key) - 1) if number is int or number is float else 0
		style.name = clean(str(value.get("name", "")))
	return style


static func clean(text: String) -> String:
	var out := ""
	for letter in text.left(80):
		if letter.unicode_at(0) >= 32:
			out += letter
	return out.left(NAME)
