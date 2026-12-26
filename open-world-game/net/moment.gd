class_name Moment
extends RefCounted
## What a player sends about himself many times per second, as few bytes as possible, and the
## packing that other messages use too. Everything read here comes from another device: check it.

const STATES: Array[StringName] = [&"ground", &"jump", &"fall", &"land"]
const SIZE := 27
const CAR_SIZE := 24
const HELICOPTER_SIZE := 24
const GUEST_SIZE := 5
const SEATS := 3  # beside the driver
const CRAFTS := 3  # kinds of aeroplanes

var time := 0.0  # seconds on his clock
var driving := false
var has_car := false
var place := Vector3.ZERO  # of the character
var yaw := 0.0
var speed := 0.0
var lean := 0.0
var state := 0
var flying := false
var fallen := false
## Index of the weapon in his hands or -1, whether he aims it, and how high.
var weapon := -1
var aiming := false
var pitch := 0.0
var car := Transform3D.IDENTITY
var car_speed := 0.0
var steer := 0.0
var helicopter := Transform3D.IDENTITY
var rotor := 0.0
## 0: the helicopter, else 1 + index in Airplane.KINDS.
var craft := 0
## Index in Emotes.ALL of the dance, or -1.
var emote := -1
## Whose car he sits in without driving it (0: nobody's), and on which seat.
var host := 0
var seat := 0


func pack() -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u32(int(time * 1000.0) & 0xFFFFFFFF)
	out.put_u8(int(driving) | int(has_car) << 1 | state << 2 | int(flying) << 4 | int(fallen) << 5 | int(host != 0) << 6)
	_put_vector(out, place)
	for value: float in [yaw, speed, lean]:
		out.put_half(value)
	out.put_u8(weapon + 1 | int(aiming) << 4)
	out.put_half(pitch)
	out.put_u8(emote + 1)
	if has_car:
		put_transform(out, car)
		out.put_half(car_speed)
		out.put_half(steer)
	if flying:
		put_transform(out, helicopter)
		out.put_half(rotor)
		out.put_16(craft)
	if host:
		out.put_u32(host)
		out.put_u8(seat)
	return out.data_array


## Returns null if the data makes no sense.
static func unpack(data: PackedByteArray) -> Moment:
	if data.size() < SIZE:
		return null
	var from := StreamPeerBuffer.new()
	from.data_array = data
	var moment := Moment.new()
	moment.time = from.get_u32() / 1000.0
	var flags := from.get_u8()
	moment.driving = flags & 1 != 0
	moment.has_car = flags & 2 != 0
	moment.state = flags >> 2 & 3
	moment.flying = flags & 16 != 0
	moment.fallen = flags & 32 != 0
	var is_guest := flags & 64 != 0
	if data.size() != SIZE + int(is_guest) * GUEST_SIZE + int(moment.has_car) * CAR_SIZE + int(moment.flying) * HELICOPTER_SIZE:
		return null
	moment.place = _get_vector(from)
	moment.yaw = from.get_half()
	moment.speed = from.get_half()
	moment.lean = from.get_half()
	var hands := from.get_u8()
	moment.weapon = mini((hands & 15) - 1, Weapon.ALL.size() - 1)
	moment.aiming = hands & 16 != 0
	moment.pitch = from.get_half()
	moment.emote = mini(from.get_u8() - 1, Emotes.ALL.size() - 1)
	if moment.has_car:
		moment.car = take_transform(from)
		moment.car_speed = from.get_half()
		moment.steer = from.get_half()
	if moment.flying:
		moment.helicopter = take_transform(from)
		moment.rotor = from.get_half()
		moment.craft = clampi(from.get_16(), 0, CRAFTS)
	if is_guest:
		moment.host = from.get_u32()
		moment.seat = clampi(from.get_u8(), 1, SEATS)
	var sane := is_sane(moment.place) and is_sane(moment.helicopter.origin) and is_finite(moment.rotor) and is_sane(moment.car.origin) \
			and is_finite(moment.pitch + moment.yaw + moment.speed + moment.lean + moment.car_speed + moment.steer)
	return moment if sane else null


static func _put_vector(out: StreamPeerBuffer, value: Vector3) -> void:
	for axis in 3:
		out.put_float(value[axis])


static func _get_vector(from: StreamPeerBuffer) -> Vector3:
	var x := from.get_float()
	var y := from.get_float()
	return Vector3(x, y, from.get_float())


static func put_transform(out: StreamPeerBuffer, value: Transform3D) -> void:
	_put_vector(out, value.origin)
	var turn := value.basis.get_rotation_quaternion()
	for part: float in [turn.x, turn.y, turn.z, turn.w]:
		out.put_half(part)


static func take_transform(from: StreamPeerBuffer) -> Transform3D:
	var origin := _get_vector(from)
	var parts := Vector4.ZERO
	for axis in 4:
		parts[axis] = from.get_half()
	var turn := Quaternion(parts.x, parts.y, parts.z, parts.w)
	if not turn.is_finite() or turn.length_squared() < 0.5:
		turn = Quaternion.IDENTITY
	return Transform3D(Basis(turn.normalized()), origin)


static func is_sane(where: Vector3) -> bool:
	return where.is_finite() and where.length() < 4500.0
