extends Node3D
## A person with no strength left: the player's own body falling into a grave. Thirteen points hang together like
## joints, fall, hit the walls and drag on the earth, and the skeleton follows them. Nothing is animated beforehand, so
## no part of it is stiff. Works in the grave's own space, see karakundzula_burial.gd.

const Avatar := preload("res://Models/Player/caretaker.tscn")
const STEP := 1.0 / 240.0
const GRAVITY := 9.8
## Where each joint sits, and how thick the body is there.
const JOINTS := {
	hip_l = [&"upperleg01.L", 0.11], hip_r = [&"upperleg01.R", 0.11], arm_l = [&"upperarm01.L", 0.10], arm_r = [&"upperarm01.R", 0.10],
	head = [&"head", 0.11], elbow_l = [&"lowerarm01.L", 0.05], elbow_r = [&"lowerarm01.R", 0.05],
	hand_l = [&"wrist.L", 0.05], hand_r = [&"wrist.R", 0.05], knee_l = [&"lowerleg01.L", 0.07], knee_r = [&"lowerleg01.R", 0.07],
	foot_l = [&"foot.L", 0.06], foot_r = [&"foot.R", 0.06],
}
## Pairs that keep their distance, and how firmly. A back bends a little, a bone does not.
const BONES := [
	[&"hip_l", &"hip_r", 1.0], [&"arm_l", &"arm_r", 0.9], [&"hip_l", &"arm_l", 0.6], [&"hip_r", &"arm_r", 0.6],
	[&"hip_l", &"arm_r", 0.25], [&"hip_r", &"arm_l", 0.25], [&"head", &"arm_l", 0.5], [&"head", &"arm_r", 0.5],
	[&"arm_l", &"elbow_l", 1.0], [&"elbow_l", &"hand_l", 1.0], [&"arm_r", &"elbow_r", 1.0], [&"elbow_r", &"hand_r", 1.0],
	[&"hip_l", &"knee_l", 1.0], [&"knee_l", &"foot_l", 1.0], [&"hip_r", &"knee_r", 1.0], [&"knee_r", &"foot_r", 1.0],
]
## Pairs that never come closer than this share of their distance at rest: how far a joint folds.
const FOLDS := [
	[&"arm_l", &"hand_l", 0.35], [&"arm_r", &"hand_r", 0.35], [&"hip_l", &"foot_l", 0.40], [&"hip_r", &"foot_r", 0.40],
	[&"head", &"hip_l", 0.80], [&"head", &"hip_r", 0.80], [&"knee_l", &"knee_r", 0.60], [&"foot_l", &"foot_r", 0.60],
	[&"hip_l", &"knee_r", 0.80], [&"hip_r", &"knee_l", 0.80], [&"head", &"knee_l", 0.72], [&"head", &"knee_r", 0.72],
]

## The opening's width and length, and its depth, in metres.
var opening := Vector2(1.1, 2.3)
var depth := 1.6
## Returns how high the thrown earth lies over the floor at a point.
var earth := Callable()
## 1 while they still fight, 0 when nothing in them moves any more.
var strength := 1.0
var avatar: Node3D
var skeleton: Skeleton3D

var _at := {}
var _was := {}
var _rest := {}
var _buried := {}
var _time := 0.0
var _left := 0.0


## Stands them at `feet`, looking along `facing` (radians round the grave's upright).
func stand(feet: Vector3, facing: float) -> void:
	avatar = Avatar.instantiate()
	add_child(avatar)
	avatar.set_process(false)
	skeleton = avatar.find_child("Skeleton3D", true, false)
	avatar.transform = Transform3D(Basis(Vector3.UP, facing), feet + Vector3.UP * 0.9962)
	var to_grave := global_transform.affine_inverse() * skeleton.global_transform
	for joint: StringName in JOINTS:
		_rest[joint] = skeleton.get_bone_global_rest(skeleton.find_bone(JOINTS[joint][0])).origin
		if joint == &"head":
			_rest[joint] += Vector3(0.0, 0.09, 0.02)
		_at[joint] = to_grave * _rest[joint]
		_was[joint] = _at[joint]
		_buried[joint] = 0.0


## How the push flings each limb, in metres a second. Uneven, so that no two sides of them fall alike.
const FLUNG := {
	hand_l = Vector3(1.9, 1.6, 2.6), elbow_l = Vector3(1.2, 1.0, 1.2), hand_r = Vector3(-2.6, 2.4, 1.0), elbow_r = Vector3(-1.4, 1.4, 0.4),
	knee_l = Vector3(0.3, 0.7, 0.5), foot_l = Vector3(0.5, 1.0, 0.8), knee_r = Vector3(-0.2, 0.2, 0.1), foot_r = Vector3(-0.5, 0.2, 0.3),
	head = Vector3(-0.5, 0.0, 0.9),
}


## Throws them. `tip` is how much faster each metre higher up goes, so that they turn over in the air.
func push(velocity: Vector3, tip: Vector3) -> void:
	for joint: StringName in _at:
		_was[joint] = _at[joint] - (velocity + tip * _rest[joint].y + FLUNG.get(joint, Vector3.ZERO)) * STEP


func joint(which: StringName) -> Vector3:
	return _at[which]


## How fast the fastest part of them moves.
func speed() -> float:
	var fastest := 0.0
	for each: StringName in _at:
		fastest = maxf(fastest, _at[each].distance_to(_was[each]) / STEP)
	return fastest


func advance(delta: float) -> void:
	for each: StringName in _at:
		_buried[each] = clampf((earth.call(_at[each]) - depth - _at[each].y + 0.04) / 0.16, 0.0, 1.0) if earth.is_valid() else 0.0
	_left += delta
	while _left >= STEP:
		_left -= STEP
		_time += STEP
		_step()
	_pose()


func _step() -> void:
	for each: StringName in _at:
		var here: Vector3 = _at[each]
		# The earth over a limb holds it down.
		var moved: Vector3 = (here - _was[each]) * (0.9995 - 0.12 * _buried[each])
		_was[each] = here
		_at[each] = here + moved + (Vector3.DOWN * GRAVITY + _struggle(each)) * STEP * STEP
	_roll_over()
	for pass_ in 6:
		for bone: Array in BONES:
			_hold(bone[0], bone[1], _rest[bone[0]].distance_to(_rest[bone[1]]), bone[2], false)
		for fold: Array in FOLDS:
			_hold(fold[0], fold[1], _rest[fold[0]].distance_to(_rest[fold[1]]) * fold[2], 0.5, true)
		_bend()
		for each: StringName in _at:
			_collide(each)


## However they landed, they turn onto their back to see what is up there.
func _roll_over() -> void:
	var body := _torso(&"arm_l", &"arm_r")
	if strength <= 0.0 or _at[&"arm_l"].y > -depth * 0.55 or body.z.y > 0.92:
		return
	var way := body.z.cross(Vector3.UP).dot(body.y)
	if absf(way) < 0.3:
		way = 0.3 if way >= 0.0 else -0.3
	var middle: Vector3 = (_at[&"arm_l"] + _at[&"arm_r"] + _at[&"hip_l"] + _at[&"hip_r"]) * 0.25
	for each: StringName in [&"arm_l", &"arm_r", &"hip_l", &"hip_r"]:
		_at[each] += body.y.cross(_at[each] - middle) * way * 300.0 * strength * (1.0 - _buried[each]) * STEP * STEP


## Weak, uneven pushes of the arms and knees: they grope for the rim and shield their face.
func _struggle(each: StringName) -> Vector3:
	var free: float = strength * (1.0 - _buried[each])
	if free <= 0.0 or _at[each].y > -depth * 0.55:
		return Vector3.ZERO
	var beat := _time * 2.3 + float(hash(each) % 100)
	var effort := maxf(0.0, sin(beat) + 0.35 * sin(beat * 2.7))
	if each in [&"hand_l", &"hand_r"]:
		var to_face: Vector3 = (_at[&"head"] + Vector3.UP * 0.35 - _at[each]) * 16.0
		return (Vector3.UP * 26.0 * effort + to_face + Vector3(sin(beat * 1.9), 0.0, cos(beat * 1.4)) * 14.0) * free
	if each in [&"knee_l", &"knee_r"]:
		return Vector3(4.0 * sin(beat * 0.8), 22.0 * effort, 0.0) * free
	if each == &"head":
		return Vector3(sin(beat * 1.3) * 7.0, 5.0 * effort, 0.0) * free
	return Vector3.ZERO


func _hold(a: StringName, b: StringName, length: float, firmness: float, only_apart: bool) -> void:
	var apart: Vector3 = _at[b] - _at[a]
	var now := maxf(apart.length(), 0.001)
	if only_apart and now >= length:
		return
	var fix := apart * ((now - length) / now * 0.5 * firmness)
	_at[a] += fix
	_at[b] -= fix


## Knees fold backwards and elbows forwards, never the other way.
func _bend() -> void:
	var ahead := _torso(&"hip_l", &"hip_r").z
	for side: String in ["_l", "_r"]:
		for limb: Array in [["hip", "knee", "foot", 1.0], ["arm", "elbow", "hand", -1.0]]:
			var middle := StringName(limb[1] + side)
			var top := StringName(limb[0] + side)
			var end := StringName(limb[2] + side)
			var wrong: float = -(_at[middle] - (_at[top] + _at[end]) * 0.5).dot(ahead) * limb[3]
			if wrong > 0.0:
				var fix: Vector3 = ahead * limb[3] * wrong * 0.3
				_at[middle] += fix
				_at[top] -= fix * 0.5
				_at[end] -= fix * 0.5


func _collide(each: StringName) -> void:
	var thick: float = JOINTS[each][1]
	var here: Vector3 = _at[each]
	var half := opening * 0.5
	var inside := absf(here.x) < half.x and absf(here.z) < half.y
	var fixed := here
	if here.y < 0.0 and (inside or here.y < -0.12):
		fixed.x = clampf(here.x, -half.x + thick, half.x - thick)
		fixed.z = clampf(here.z, -half.y + thick, half.y - thick)
		fixed.y = maxf(here.y, thick - depth)
	elif not inside:
		fixed.y = maxf(here.y, thick)
	if fixed == here:
		return
	# Earth does not let anything slide far.
	_at[each] = fixed
	_was[each] = (_was[each] as Vector3).lerp(fixed, 0.10)


## Right, up and ahead of the body, measured at the hips or at the shoulders.
func _torso(left: StringName, right: StringName) -> Basis:
	var up: Vector3 = ((_at[&"arm_l"] + _at[&"arm_r"]) - (_at[&"hip_l"] + _at[&"hip_r"])).normalized()
	var across: Vector3 = (_at[left] - _at[right]).normalized()
	var ahead := across.cross(up).normalized()
	return Basis(up.cross(ahead), up, ahead)


func _pose() -> void:
	var into := skeleton.global_transform.affine_inverse() * global_transform
	var hips := (into.basis * _torso(&"hip_l", &"hip_r")).orthonormalized()
	var chest := (into.basis * _torso(&"arm_l", &"arm_r")).orthonormalized()
	var root := skeleton.find_bone("root")
	var middle: Vector3 = into * ((_at[&"hip_l"] + _at[&"hip_r"]) * 0.5)
	var rest_middle: Vector3 = (_rest[&"hip_l"] + _rest[&"hip_r"]) * 0.5
	var rest := skeleton.get_bone_global_rest(root)
	skeleton.set_bone_global_pose(root, Transform3D(hips * rest.basis, middle + hips * (rest.origin - rest_middle)))
	var twist := (hips.inverse() * chest).get_rotation_quaternion()
	for part in 4:
		var bone := skeleton.find_bone("spine0%d" % (4 - part))
		_turn(bone, hips * Basis(Quaternion.IDENTITY.slerp(twist, (part + 1) * 0.25)))
	var skull := skeleton.find_bone("neck01")
	_aim(skull, chest, into * (_at[&"head"] as Vector3), _rest[&"head"])
	for side: String in ["l", "r"]:
		var big := side.to_upper()
		_shrug(skeleton.find_bone("clavicle." + big), skeleton.find_bone("upperarm01." + big), chest, into * (_at[StringName("elbow_" + side)] as Vector3), _rest[StringName("elbow_" + side)])
		_aim(skeleton.find_bone("upperarm01." + big), chest, into * (_at[StringName("elbow_" + side)] as Vector3), _rest[StringName("elbow_" + side)])
		_aim(skeleton.find_bone("lowerarm01." + big), chest, into * (_at[StringName("hand_" + side)] as Vector3), _rest[StringName("hand_" + side)])
		_aim(skeleton.find_bone("upperleg01." + big), hips, into * (_at[StringName("knee_" + side)] as Vector3), _rest[StringName("knee_" + side)])
		_aim(skeleton.find_bone("lowerleg01." + big), hips, into * (_at[StringName("foot_" + side)] as Vector3), _rest[StringName("foot_" + side)])


## Gives a bone a rotation away from its rest, both in the skeleton's own space.
func _turn(bone: int, away: Basis) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = away * skeleton.get_bone_global_rest(bone).basis
	skeleton.set_bone_global_pose(bone, pose)


## The shoulder goes along with a raised arm, or the skin tears there.
func _shrug(collar: int, arm: int, chest: Basis, elbow: Vector3, rest_elbow: Vector3) -> void:
	var before := chest * (rest_elbow - skeleton.get_bone_global_rest(arm).origin).normalized()
	var swing := Quaternion(before, (elbow - skeleton.get_bone_global_pose(arm).origin).normalized())
	_turn(collar, Basis(Quaternion.IDENTITY.slerp(swing, 0.35)) * chest)


## Points a bone at `target`. `base` is how the part it hangs from has turned, so that it twists with it.
func _aim(bone: int, base: Basis, target: Vector3, rest_target: Vector3) -> void:
	var from := skeleton.get_bone_global_pose(bone).origin
	var before := base * (rest_target - skeleton.get_bone_global_rest(bone).origin).normalized()
	_turn(bone, Basis(Quaternion(before, (target - from).normalized())) * base)
