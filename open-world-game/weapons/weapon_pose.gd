class_name WeaponPose
extends SkeletonModifier3D
## Lets a person hold a weapon: turns the upper body, puts the weapon to the shoulder or carries it across the
## chest, and bends both arms so that the hands are on it. Runs after the animation, on top of any walk.
## Works for the hero and for tools/people.py, who share the names and the rest pose of their bones.

## Hand of the rest pose: where the fingers point and where the thumb is; the left one mirrors it.
const FINGERS := Vector3(-0.43, -0.47, 0.77)
const THUMB := Vector3(0.51, 0.58, 0.64)
const BLADED := 0.62  # radians the chest turns sideways behind a long weapon
const PALM := 0.085  # metres from the wrist to the middle of the closed hand

var weapon := MeshInstance3D.new()
var data: Dictionary
## 0: carried, 1: aimed.
var aim := 0.0
## Where to aim, in radians from straight ahead of the model: to its left and up.
var turn := 0.0
var pitch := 0.0
## Metres the weapon is thrown back by the last shot.
var recoil := 0.0
## 0 to 1 while reloading: the left hand goes to the belt and back.
var busy := 0.0

var _bones := {}
var _fingers: Array[Array] = []  # bone, bent rotation


func _init() -> void:
	name = "WeaponPose"
	active = false
	influence = 0.0
	weapon.visible = false
	weapon.visibility_range_end = 70.0


## Call once with the model that has the skeleton.
func attach(model: Node3D) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.add_child(self)
	skeleton.add_child(weapon)
	for bone: String in ["Spine", "UpperChest", "Neck", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand"]:
		_bones[bone] = skeleton.find_bone(bone)
	for side: String in ["Right", "Left"]:
		for finger: String in ["Index", "Middle", "Ring", "Little"]:
			for part: String in ["Proximal", "Intermediate", "Distal"]:
				var bone := skeleton.find_bone(side + finger + part)
				if bone < 0:
					return
				var rest := skeleton.get_bone_global_rest(bone)
				var axis := FINGERS.cross(_palm()).normalized()
				if side == "Left":
					axis = Vector3(axis.x, -axis.y, -axis.z)
				_fingers.append([bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion((rest.basis.inverse() * axis).normalized(), 1.05 if part != "Distal" else 0.6)])


static func _palm() -> Vector3:
	return -FINGERS.cross(THUMB).normalized()


func hold(weapon_data: Dictionary) -> void:
	data = weapon_data
	weapon.visible = not data.is_empty()
	active = weapon.visible
	if data:
		weapon.mesh = Weapon.mesh(data.id)


## Where shots leave, in the world.
func muzzle() -> Vector3:
	return weapon.global_transform * data.muzzle


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or data.is_empty():
		return
	var long: bool = data.stock > 0.0
	# The upper body.
	var blade := (BLADED if long else 0.0) * aim
	_rotate(skeleton, "Spine", Basis(Vector3.UP, (turn - blade) * 0.45) if long else Basis(Vector3.UP, turn * 0.45))
	_rotate(skeleton, "UpperChest", Basis(Vector3.UP, (turn - blade) * 0.55) * Basis(Vector3.RIGHT, -pitch * 0.35 * aim))
	var chest := skeleton.get_bone_global_pose(_bones.UpperChest)
	var ahead := Basis(Vector3.UP, turn)
	var direction := ahead * Vector3(0.0, sin(pitch), cos(pitch))
	var right := skeleton.get_bone_global_pose(_bones.RightUpperArm).origin
	var left := skeleton.get_bone_global_pose(_bones.LeftUpperArm).origin
	# Aimed.
	var at: Vector3 = right + ahead * Vector3(0.075, 0.03, 0.0) + direction * (data.stock + 0.02) if long else (right + left) / 2.0 + ahead * Vector3(-0.03, 0.09, 0.0) + direction * 0.44
	# Carried: across the chest, or low in front.
	var level := Basis(Vector3.UP, turn * 0.6)
	var low := chest.origin + level * (Vector3(-0.17, 0.0, 0.2) if long else Vector3(-0.12, -0.03, 0.3))
	var low_direction := level * (Vector3(0.75, -0.32, 0.55) if long else Vector3(0.25, -0.75, 0.6)).normalized()
	var t := smoothstep(0.0, 1.0, aim)
	at = low.lerp(at, t) - direction * recoil
	direction = low_direction.slerp(direction, t).rotated(ahead.x, -recoil * 1.2)
	var frame := Transform3D(Basis.looking_at(direction, Vector3.UP), at)
	weapon.transform = frame
	# The right hand is on the grip, the left one under the barrel.
	_reach(skeleton, "Right", frame.origin - frame.basis.y * 0.03, -frame.basis.z * 0.93 - frame.basis.y * 0.35, frame.basis.y, Vector3(-0.35, -1.0, -0.15))
	var fore: Vector3 = frame * data.fore
	var fingers := (-frame.basis.z * 0.8 + frame.basis.x * 0.6).normalized()
	if not long:
		fingers = (-frame.basis.z * 0.8 + frame.basis.x * 0.5 - frame.basis.y * 0.3).normalized()
	if busy > 0.0:
		fore = fore.lerp(chest.origin + ahead * Vector3(0.16, -0.24, 0.16), sin(busy * PI))
	_reach(skeleton, "Left", fore, fingers, -frame.basis.x if long else frame.basis.y, Vector3(0.45, -1.0, 0.0))
	# The face looks where he aims.
	var head: Transform3D = skeleton.get_bone_global_pose(_bones.Head)
	var look := Basis.looking_at(-direction.lerp(ahead.z, 0.35).normalized(), Vector3.UP)
	head.basis = head.basis.slerp(look * Basis(Vector3.BACK, -0.12 if long else 0.0), aim * 0.85)
	skeleton.set_bone_global_pose(_bones.Head, head)
	for finger in _fingers:
		skeleton.set_bone_pose_rotation(finger[0], finger[1])


func _rotate(skeleton: Skeleton3D, bone: String, by: Basis) -> void:
	var pose := skeleton.get_bone_global_pose(_bones[bone])
	pose.basis = by * pose.basis
	skeleton.set_bone_global_pose(_bones[bone], pose)


## Two bones and a hand to a place. `pole`: where the elbow points to.
func _reach(skeleton: Skeleton3D, side: String, where: Vector3, fingers: Vector3, thumb: Vector3, pole: Vector3) -> void:
	fingers = fingers.normalized()
	thumb = (thumb - thumb.project(fingers)).normalized()
	var mirror := 1.0 if side == "Right" else -1.0
	var rest_fingers := Vector3(FINGERS.x * mirror, FINGERS.y, FINGERS.z).normalized()
	var rest_thumb := Vector3(THUMB.x * mirror, THUMB.y, THUMB.z)
	rest_thumb = (rest_thumb - rest_thumb.project(rest_fingers)).normalized()
	var palm := -fingers.cross(thumb) * mirror
	var wrist := where - fingers * PALM - palm * 0.025
	var upper: int = _bones[side + "UpperArm"]
	var lower: int = _bones[side + "LowerArm"]
	var hand: int = _bones[side + "Hand"]
	var shoulder := skeleton.get_bone_global_pose(upper)
	var elbow := skeleton.get_bone_global_pose(lower)
	var a := shoulder.origin.distance_to(elbow.origin)
	var b := elbow.origin.distance_to(skeleton.get_bone_global_pose(hand).origin)
	var way := wrist - shoulder.origin
	var length := clampf(way.length(), absf(a - b) + 0.01, (a + b) * 0.998)
	way = way.normalized()
	pole = (pole - pole.project(way)).normalized()
	var along := (a * a + length * length - b * b) / (2.0 * length)
	var bend := shoulder.origin + way * along + pole * sqrt(maxf(a * a - along * along, 0.0))
	shoulder.basis = Basis(Quaternion((elbow.origin - shoulder.origin).normalized(), (bend - shoulder.origin).normalized())) * shoulder.basis
	skeleton.set_bone_global_pose(upper, shoulder)
	elbow = skeleton.get_bone_global_pose(lower)
	var end := skeleton.get_bone_global_pose(hand).origin
	elbow.basis = Basis(Quaternion((end - elbow.origin).normalized(), (shoulder.origin + way * length - elbow.origin).normalized())) * elbow.basis
	skeleton.set_bone_global_pose(lower, elbow)
	var grip := skeleton.get_bone_global_pose(hand)
	var rest_frame := Basis(rest_fingers, rest_thumb, rest_fingers.cross(rest_thumb))
	grip.basis = Basis(fingers, thumb, fingers.cross(thumb)) * rest_frame.inverse() * skeleton.get_bone_global_rest(hand).basis
	skeleton.set_bone_global_pose(hand, grip)
