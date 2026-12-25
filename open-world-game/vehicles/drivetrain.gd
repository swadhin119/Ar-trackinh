class_name Drivetrain
extends RefCounted
## Engine and automatic gearbox: from the pedal and the speed to the push at the wheels, per
## kilogram. One hears and feels the gears: strong in first, weak in fifth, a short pause between.

const GEARS := [3.6, 2.1, 1.42, 1.04, 0.8]
const REVERSE := 3.4
const IDLE := 850.0
const BEST := 5800.0  # turns per minute at top speed in the last gear
const LIMIT := 6300.0
const SHIFT_TIME := 0.24
const PUSH := 8.0  # m/s2 in first gear at full torque, before the tyres have their say

var top_speed := 34.0  # metres per second
var strength := 1.0
var gear := 1  # -1: reverse
var rpm := IDLE
var shifting := 0.0  # seconds until the clutch grips again
## True in the moment a gear goes in, for its sound.
var clicked := false

var _since := 1.0  # last shift


## m/s2 at the wheels, forwards positive. `pedal` is 0 to 1; `slipping` keeps the gear.
func update(speed: float, pedal: float, back: bool, slipping: bool, delta: float) -> float:
	clicked = false
	_since += delta
	shifting = maxf(shifting - delta, 0.0)
	if back != (gear < 0) and absf(speed) < 1.5:
		gear = -1 if back else 1
	if gear > 0 and shifting == 0.0 and _since > 0.55 and not slipping:
		var up := lerpf(2700.0, 5700.0, pedal * pedal)
		if gear < GEARS.size() and turns(speed, gear) > up:
			_shift(1)
		elif gear > 1 and turns(speed, gear - 1) < up * 0.8 - 250.0:
			_shift(-1)
	var ratio: float = REVERSE if gear < 0 else GEARS[gear - 1]
	var driven := turns(speed, gear)
	# While starting the clutch slips and the engine turns faster than the wheels.
	var wanted := maxf(driven, IDLE + pedal * 1500.0) if shifting == 0.0 else maxf(driven, IDLE)
	rpm = lerpf(rpm, clampf(wanted, IDLE, LIMIT), 1.0 - exp(-14.0 * delta))
	if shifting > 0.0 or driven > LIMIT:
		return 0.0
	var push := PUSH * strength * ratio / GEARS[0]
	var force := push * torque(rpm) * pedal
	if pedal < 0.05 and absf(speed) > 1.0:  # the engine brakes
		force = -signf(speed) * push * 0.11 * rpm / BEST * signf(gear)
	return force * signf(gear)


func _shift(by: int) -> void:
	gear += by
	shifting = SHIFT_TIME
	_since = 0.0
	clicked = true


func turns(speed: float, in_gear: int) -> float:
	return absf(speed) / top_speed * BEST * (REVERSE if in_gear < 0 else GEARS[in_gear - 1]) / GEARS[-1]


## Share of the best torque: weaker at idle and near the limit.
static func torque(at_rpm: float) -> float:
	var x := at_rpm / 3900.0
	return clampf(1.0 - 0.42 * (x - 1.0) * (x - 1.0), 0.3, 1.0)


## How fast an engine sounds in a car that others drive.
func follow(speed: float) -> void:
	gear = 1
	while gear < GEARS.size() and turns(speed, gear) > 3000.0:
		gear += 1
	rpm = maxf(turns(speed, gear), IDLE)
