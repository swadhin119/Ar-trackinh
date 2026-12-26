class_name Goods
extends RefCounted
## What the player has bought in the shops of the bazaar: dances, clothes and phones. Kept in a file.

const SAVE_PATH := "user://goods.cfg"
## `extra`: what jobs pay more with it, because it finds better customers. `camera`: takes pictures. `cheap`: calls for help cost only this share.
const PHONES: Array[Dictionary] = [
	{title = "Bolo 1", price = 0, body = Color(0.12, 0.13, 0.15), wall = [Color(0.1, 0.16, 0.26), Color(0.05, 0.08, 0.14)], extra = 0.0, camera = false, cheap = 1.0, note = "Calls, jobs and messages"},
	{title = "Nova 5", price = 1500, body = Color(0.1, 0.3, 0.62), wall = [Color(0.08, 0.32, 0.62), Color(0.03, 0.08, 0.25)], extra = 0.05, camera = true, cheap = 1.0, note = "Camera, jobs pay 5 % more"},
	{title = "Nova 5 Max", price = 4500, body = Color(0.55, 0.12, 0.35), wall = [Color(0.62, 0.16, 0.42), Color(0.16, 0.05, 0.25)], extra = 0.1, camera = true, cheap = 0.9, note = "Camera, jobs pay 10 % more, help costs less"},
	{title = "Zeno X", price = 12000, body = Color(0.06, 0.4, 0.3), wall = [Color(0.05, 0.5, 0.36), Color(0.02, 0.12, 0.16)], extra = 0.2, camera = true, cheap = 0.75, note = "Camera, jobs pay 20 % more, help costs 3/4"},
	{title = "Zeno Fold", price = 30000, body = Color(0.75, 0.75, 0.8), wall = [Color(0.5, 0.42, 0.75), Color(0.12, 0.14, 0.32)], extra = 0.3, camera = true, cheap = 0.6, note = "Camera, jobs pay 30 % more, help costs less"},
	{title = "Maharaja Gold", price = 90000, body = Color(0.95, 0.72, 0.25), wall = [Color(0.72, 0.45, 0.08), Color(0.2, 0.08, 0.04)], extra = 0.5, camera = true, cheap = 0.5, note = "Camera, jobs pay 50 % more, help at half price"},
]

static var phone := 0
## The day (since 1970) of the last present and how many days in a row there was one.
static var gift_day := 0
static var gift_row := 0

static var _owned := {}
static var _is_read := false


static func _read() -> void:
	if _is_read:
		return
	_is_read = true
	_owned.clear()
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	for id in file.get_value("goods", "owned", PackedStringArray()):
		_owned[str(id)] = true
	gift_day = int(file.get_value("goods", "gift_day", 0))
	gift_row = clampi(int(file.get_value("goods", "gift_row", 0)), 0, 7)
	phone = clampi(int(file.get_value("goods", "phone", 0)), 0, PHONES.size() - 1)


static func owns(id: String) -> bool:
	_read()
	return _owned.has(id)


static func add(id: String) -> void:
	_read()
	_owned[id] = true
	save()


static func has_phone(index: int) -> bool:
	return index == 0 or owns("phone:%d" % index)


static func take_phone(index: int) -> void:
	_read()
	phone = index
	save()


static func my_phone() -> Dictionary:
	_read()
	return PHONES[phone]


## What the bank gives today, or 0 if he has had it.
static func gift() -> int:
	_read()
	return 0 if gift_day >= _today() else 300 + 200 * _gift_number()


static func take_gift() -> int:
	var amount := gift()
	if amount:
		gift_row = _gift_number()
		gift_day = _today()
		save()
	return amount


static func _gift_number() -> int:
	return mini(gift_row + 1, 7) if gift_day == _today() - 1 else 1


static func _today() -> int:
	return int((Time.get_unix_time_from_system() + Time.get_time_zone_from_system().bias * 60.0) / 86400.0)


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("goods", "owned", PackedStringArray(_owned.keys()))
	file.set_value("goods", "phone", phone)
	file.set_value("goods", "gift_day", gift_day)
	file.set_value("goods", "gift_row", gift_row)
	file.save(SAVE_PATH)
