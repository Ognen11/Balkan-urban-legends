extends RefCounted
## She turns round to whoever films her, in the second video: first only her head, slowly, over the shoulder.
## Then her shoulders follow, and her feet step round one after the other. Last, her head tips to the side.
##
## It poses her bones directly. She stands with her back to the camera and her node never turns.

const HEAD_FROM := 5.0
const HEAD_OVER_SHOULDER := 6.15
const BODY_FROM := 6.75
const TILT_AT := 9.0
## As far as her head goes while her body still faces away.
const OVER_SHOULDER := deg_to_rad(74.0)
const NECK_LIMIT := deg_to_rad(76.0)
const WAIST_LIMIT := deg_to_rad(38.0)
const TILT := deg_to_rad(21.0)
## When a foot is up, whether it is the foot on the side she turns to, and how much of the turn it then stands at.
const STEPS: Array[Array] = [[6.9, 7.26, true, 0.3], [7.26, 7.62, false, 0.55], [7.62, 7.98, true, 0.8], [7.98, 8.34, false, 1.0], [8.34, 8.7, true, 1.0]]
const LIFT := 0.03
## Her legs are only made up to the shin, so her feet stay close together under the hem.
const STANCE := 0.68
## Her knees give a little, or her legs would be too short to step.
const CROUCH := 0.022

var _skeleton: Skeleton3D
var _angle := 0.0
var _stood := {}
var _rest := {}


## `angle` is how far she has to turn to face the camera, to her left when it is above zero.
func setup(skeleton: Skeleton3D, angle: float) -> void:
	_skeleton = skeleton
	_angle = angle
	for bone in skeleton.get_bone_count():
		var called := skeleton.get_bone_name(bone)
		_stood[called] = skeleton.get_bone_global_pose(bone)
		_rest[called] = skeleton.get_bone_global_rest(bone)


func pose(time: float) -> void:
	var left := _foot_turn(time, _angle > 0.0)
	var right := _foot_turn(time, _angle < 0.0)
	var hips := (left + right) * 0.5
	var standing: Transform3D = _stood["Pelvis"]
	var place := _yaw(hips) * standing.origin + Vector3.DOWN * CROUCH
	# Her weight goes to the foot that stays down.
	var weight := _lifted(time, _angle < 0.0) - _lifted(time, _angle > 0.0)
	place += _yaw(hips) * Vector3.RIGHT * weight * 0.035
	_put("Pelvis", Transform3D(_yaw(hips) * standing.basis, place))
	var chest := _chest_turn(time)
	_turn("Spine", lerpf(hips, chest, 0.5))
	_turn("Chest", chest, 0.0, sin(time * 1.7) * 0.012)
	var head := _head_turn(time)
	var tilt := TILT * smoothstep(TILT_AT, TILT_AT + 0.28, time)
	_turn("Neck", lerpf(chest, head, 0.42), tilt * 0.35)
	_turn("Head", head, tilt, 0.10 * smoothstep(BODY_FROM, TILT_AT, time))
	# Her arms and hair come after.
	var dragged := _chest_turn(time - 0.14)
	for side: String in [".L", ".R"]:
		_turn("UpperArm" + side, dragged)
		_turn("Forearm" + side, _chest_turn(time - 0.20))
	_turn("HairBack", lerpf(head, _head_turn(time - 0.16), 0.6), tilt * 0.4)
	_leg(".L", left, hips, _lifted(time, _angle > 0.0))
	_leg(".R", right, hips, _lifted(time, _angle < 0.0))


# ---------------------------------------------------------------- how far each part has turned

func _head_turn(time: float) -> float:
	var over := minf(OVER_SHOULDER, absf(_angle))
	var turned := over * smoothstep(HEAD_FROM, HEAD_OVER_SHOULDER, time)
	turned = lerpf(turned, absf(_angle), smoothstep(BODY_FROM + 0.1, 8.2, time))
	var chest := _chest_turn(time)
	return clampf(signf(_angle) * turned, chest - NECK_LIMIT, chest + NECK_LIMIT)


func _chest_turn(time: float) -> float:
	var turned := deg_to_rad(14.0) * smoothstep(HEAD_FROM + 0.35, HEAD_OVER_SHOULDER + 0.1, time)
	turned = lerpf(turned, absf(_angle), smoothstep(BODY_FROM, 8.55, time))
	var hips := (_foot_turn(time, true) + _foot_turn(time, false)) * 0.5
	var swaying := sin(time * 0.9) * 0.02 * (1.0 - smoothstep(4.0, HEAD_FROM, time))
	return clampf(signf(_angle) * turned, hips - WAIST_LIMIT, hips + WAIST_LIMIT) + swaying


func _foot_turn(time: float, leading: bool) -> float:
	var turned := 0.0
	for step in STEPS:
		if step[2] == leading:
			turned = lerpf(turned, step[3], smoothstep(step[0], step[1], time))
	return turned * _angle


func _lifted(time: float, leading: bool) -> float:
	for step in STEPS:
		if step[2] == leading and time > step[0] and time < step[1]:
			return sin(PI * (time - step[0]) / (step[1] - step[0]))
	return 0.0


# ---------------------------------------------------------------- bones

func _yaw(angle: float) -> Basis:
	return Basis(Vector3.UP, angle)


## Turns a bone from how she stood, wherever its parent has gone. The tilt is to her side, the nod forward.
func _turn(called: String, angle: float, tilt := 0.0, nod := 0.0) -> void:
	var bone := _skeleton.find_bone(called)
	var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var stood: Transform3D = _stood[called]
	var wanted := _yaw(angle) * Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, nod) * stood.basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(bone, (parent.inverse() * wanted).get_rotation_quaternion())


func _put(called: String, wanted: Transform3D) -> void:
	var bone := _skeleton.find_bone(called)
	var local := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).affine_inverse() * wanted
	_skeleton.set_bone_pose_position(bone, local.origin)
	_skeleton.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())


## The foot stays where it was put down, and the knee bends to reach it.
func _leg(side: String, turned: float, hips: float, lifted: float) -> void:
	var hip: Vector3 = _rest["Thigh" + side].origin
	var knee: Vector3 = _rest["Shin" + side].origin
	var ankle: Vector3 = _rest["Foot" + side].origin
	var from := _skeleton.get_bone_global_pose(_skeleton.find_bone("Thigh" + side)).origin
	var to := _yaw(turned) * (ankle * Vector3(STANCE, 1.0, 1.0)) + Vector3.UP * LIFT * lifted
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(ankle)
	var reach := clampf(from.distance_to(to), absf(upper - lower) + 0.01, upper + lower - 0.001)
	var along := (to - from).normalized()
	var ahead := (_yaw(lerp_angle(hips, turned, 0.5)) * Vector3.BACK).slide(along).normalized()
	var share := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var bent := from + along * share + ahead * sqrt(maxf(upper * upper - share * share, 0.0))
	_point("Thigh" + side, knee - hip, bent - from, ahead)
	_point("Shin" + side, ankle - knee, to - bent, ahead)
	var foot := _skeleton.find_bone("Foot" + side)
	var shin := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(foot)).basis.orthonormalized()
	var sole: Basis = _yaw(turned) * Basis(Vector3.RIGHT, 0.35 * lifted) * _rest["Foot" + side].basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(foot, (shin.inverse() * sole).get_rotation_quaternion())
	# The hem goes where the foot goes.
	var top := _skeleton.get_bone_global_pose(_skeleton.find_bone("Skirt" + side)).origin
	var hem: Vector3 = ankle * Vector3(STANCE, 1.0, 1.0) - _rest["Skirt" + side].origin
	_point("Skirt" + side, hem, to - top, ahead)


## Swings a bone of the leg or the skirt from its rest direction to a new one, with the knee to the front.
func _point(called: String, rest_along: Vector3, along: Vector3, ahead: Vector3) -> void:
	var bone := _skeleton.find_bone(called)
	var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var swing := _frame(along, ahead) * _frame(rest_along, Vector3.BACK).inverse()
	var wanted: Basis = swing * _rest[called].basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(bone, (parent.inverse() * wanted).get_rotation_quaternion())


func _frame(along: Vector3, ahead: Vector3) -> Basis:
	var y := along.normalized()
	var z := ahead.slide(y).normalized()
	return Basis(y.cross(z), y, z)
