extends Node3D

const PLAYER_HIDDEN_LAYER := 2
const WORLD_LAYER := 1
const CROUCH_HIPS := Vector3(0, -0.30, -0.11)

@onready var skeleton: Skeleton3D = $Model.find_child("Skeleton3D", true, false)
@onready var left_arm: MeshInstance3D = skeleton.get_node("LeftArm")
@onready var right_arm: MeshInstance3D = skeleton.get_node("RightArm")
@onready var flashlight_mount: Node3D = $FlashlightMount

var upper_arm: int
var forearm: int
var forearm_tip: int
var wrist: int
var middle_knuckle: int
var rest_upper_direction: Vector3
var rest_forearm_direction: Vector3
var rest_hand_frame: Basis
var rest_upper_rotation: Quaternion
var rest_forearm_rotation: Quaternion
var rest_forearm_tip_rotation: Quaternion
var rest_wrist_rotation: Quaternion
var finger_joints: Array[int] = []
var finger_axes: Array[Vector3] = []
var finger_bends: Array[float] = []
var raise_weight := -1.0
var aim_pitch := 0.0
var crouch_root: int
var crouch_spine: int
var crouch_legs: Array[Vector3i] = []
var last_crouch_weight := 0.0

# The metal cross is held by the Caretaker's own skinned hands (left while the flashlight
# is raised, right otherwise), posed the same way as the flashlight arm.
const CROSS_STEM_GRIP := Vector3(0.0, -0.095, 0.0)
const CROSS_FINGER_BENDS := Vector3(0.98, 1.12, 0.82)
const CROSS_THUMB_BENDS := Vector3(0.30, -0.22, -0.42)
var cross_rigs := {}
var cross_mount: Node3D
var cross_side := ""
var cross_weight := 0.0


func _ready() -> void:
	var face: MeshInstance3D = skeleton.get_node("Face")
	face.layers = PLAYER_HIDDEN_LAYER
	crouch_root = skeleton.find_bone("root")
	crouch_spine = skeleton.find_bone("spine05")
	for side in [".L", ".R"]:
		crouch_legs.append(Vector3i(
			skeleton.find_bone("upperleg01" + side),
			skeleton.find_bone("lowerleg01" + side),
			skeleton.find_bone("foot" + side)
		))
	upper_arm = skeleton.find_bone("upperarm01.R")
	forearm = skeleton.find_bone("lowerarm01.R")
	forearm_tip = skeleton.find_bone("lowerarm02.R")
	wrist = skeleton.find_bone("wrist.R")
	middle_knuckle = skeleton.find_bone("finger3-1.R")
	var shoulder := skeleton.get_bone_global_rest(upper_arm)
	var elbow := skeleton.get_bone_global_rest(forearm)
	var hand := skeleton.get_bone_global_rest(wrist)
	rest_upper_direction = shoulder.origin.direction_to(elbow.origin)
	rest_forearm_direction = elbow.origin.direction_to(hand.origin)
	rest_upper_rotation = shoulder.basis.get_rotation_quaternion()
	rest_forearm_rotation = elbow.basis.get_rotation_quaternion()
	rest_forearm_tip_rotation = skeleton.get_bone_global_rest(forearm_tip).basis.get_rotation_quaternion()
	rest_wrist_rotation = hand.basis.get_rotation_quaternion()
	var middle := _rest_point("finger3-1.R")
	var index_side := _rest_point("finger2-1.R") - _rest_point("finger5-1.R")
	rest_hand_frame = _hand_frame(middle - hand.origin, index_side)

	var palm_normal := -rest_hand_frame.z
	for digit in range(1, 6):
		var bends := Vector3(0.08, -0.28, -0.40) if digit == 1 else Vector3(0.78, 0.95, 0.68)
		for joint in range(1, 4):
			var bone := skeleton.find_bone("finger%d-%d.R" % [digit, joint])
			var rest := skeleton.get_bone_global_rest(bone)
			var axis := rest.basis.y.cross(palm_normal).normalized()
			finger_joints.append(bone)
			finger_axes.append((rest.basis.inverse() * axis).normalized())
			finger_bends.append(bends[joint - 1])
	for side in [".R", ".L"]:
		cross_rigs[side] = _build_arm_rig(side)
	cross_mount = Node3D.new()
	cross_mount.name = "CrossMount"
	add_child(cross_mount)


func set_emote_arm_hidden(is_right: bool, hidden: bool) -> void:
	var arm := right_arm if is_right else left_arm
	arm.layers = PLAYER_HIDDEN_LAYER if hidden else WORLD_LAYER
	if is_right:
		flashlight_mount.visible = not hidden


func pose_crouch(weight: float, motion: Vector3, phase: float) -> void:
	if weight == 0.0 and last_crouch_weight == 0.0:
		return
	if weight != last_crouch_weight:
		raise_weight = -1.0  # Refresh the flashlight mount after the torso moves.
	last_crouch_weight = weight
	var root_rest := skeleton.get_bone_rest(crouch_root)
	skeleton.set_bone_pose_position(crouch_root, root_rest.origin + CROUCH_HIPS * weight)
	var spine_rest := skeleton.get_bone_global_rest(crouch_spine).basis.get_rotation_quaternion()
	_set_bone_turn(crouch_spine, Quaternion(Vector3.RIGHT, 0.36 * weight) * spine_rest)
	var stride := skeleton.global_basis.inverse() * motion.limit_length(1.0) * weight
	for index in crouch_legs.size():
		var swing := phase + PI * index
		var foot_offset := stride * (cos(swing) * 0.085)
		foot_offset.y = stride.length() * maxf(sin(swing), 0.0) * 0.045
		_pose_crouch_leg(crouch_legs[index], weight, foot_offset)


func _pose_crouch_leg(leg: Vector3i, weight: float, foot_offset: Vector3) -> void:
	var hip_rest := skeleton.get_bone_global_rest(leg.x)
	var knee_rest := skeleton.get_bone_global_rest(leg.y)
	var foot_rest := skeleton.get_bone_global_rest(leg.z)
	if weight == 0.0:
		for bone in [leg.x, leg.y, leg.z]:
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
		return
	var hip := skeleton.get_bone_global_pose(leg.x).origin
	var side := signf(hip_rest.origin.x)
	var stance := Vector3(side * 0.035, 0.0, -0.045)
	var ankle := foot_rest.origin + stance * weight + foot_offset
	var thigh := knee_rest.origin - hip_rest.origin
	var shin := foot_rest.origin - knee_rest.origin
	var axis := hip.direction_to(ankle)
	var reach := minf(hip.distance_to(ankle), thigh.length() + shin.length() - 0.0001)
	var along := (thigh.length_squared() - shin.length_squared() + reach * reach) / (2.0 * reach)
	var rest_axis := hip_rest.origin.direction_to(foot_rest.origin)
	# The imported rig faces +Z. Guide each knee outside the shirt as the hips sit back.
	var knee_pole := Vector3(side * 0.30, 0.0, 1.0).normalized()
	var knee_forward := thigh.slide(rest_axis).normalized().lerp(knee_pole, weight).slide(axis).normalized()
	var knee := hip + axis * along + knee_forward * sqrt(maxf(0.0, thigh.length_squared() - along * along))
	_set_bone_turn(leg.x, Quaternion(thigh.normalized(), hip.direction_to(knee)) * hip_rest.basis.get_rotation_quaternion())
	_set_bone_turn(leg.y, Quaternion(shin.normalized(), knee.direction_to(ankle)) * knee_rest.basis.get_rotation_quaternion())
	_set_bone_turn(leg.z, foot_rest.basis.get_rotation_quaternion())


func aim_flashlight(weight: float, pitch: float) -> void:
	if weight <= 0.0 and cross_side == ".R" and cross_weight > 0.0:
		raise_weight = -1.0  # the right hand is busy with the cross; re-pose when it is free again
		return
	if is_equal_approx(weight, raise_weight) and (is_zero_approx(weight) or is_equal_approx(pitch, aim_pitch)):
		return
	raise_weight = weight
	aim_pitch = pitch

	var character_to_skeleton := skeleton.global_basis.inverse() * global_basis
	var arm_tilt := Basis(Vector3.RIGHT, pitch * 0.75)
	var raised_upper := character_to_skeleton * (arm_tilt * Vector3(0.43, -0.32, -0.85)).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * Vector3(-0.50, 0.36, -0.80)).normalized()
	var upper_turn := Quaternion(rest_upper_direction, raised_upper)
	var forearm_turn := Quaternion(rest_forearm_direction, raised_forearm)
	var flashlight_basis := Basis(Vector3.RIGHT, pitch)
	var hand_frame := _hand_frame(
		character_to_skeleton * (flashlight_basis * Vector3(-0.90, -0.42, 0.0)),
		character_to_skeleton * (flashlight_basis * Vector3.FORWARD)
	)
	var wrist_turn := (hand_frame * rest_hand_frame.transposed()).get_rotation_quaternion()

	# Distribute wrist roll along the two forearm bones.
	var wrist_difference := wrist_turn * forearm_turn.inverse()
	var roll := Vector3(wrist_difference.x, wrist_difference.y, wrist_difference.z).dot(raised_forearm)
	var hand_roll := Quaternion(raised_forearm, wrapf(2.0 * atan2(roll, wrist_difference.w), -PI, PI))
	var forearm_base_turn := Quaternion.IDENTITY.slerp(hand_roll, 0.25) * forearm_turn
	var forearm_tip_turn := Quaternion.IDENTITY.slerp(hand_roll, 0.55) * forearm_turn
	_set_bone_turn(upper_arm, Quaternion.IDENTITY.slerp(upper_turn, weight) * rest_upper_rotation)
	_set_bone_turn(forearm, Quaternion.IDENTITY.slerp(forearm_base_turn, weight) * rest_forearm_rotation)
	_set_bone_turn(forearm_tip, Quaternion.IDENTITY.slerp(forearm_tip_turn, weight) * rest_forearm_tip_rotation)
	_set_bone_turn(wrist, Quaternion.IDENTITY.slerp(wrist_turn, weight) * rest_wrist_rotation)

	for i in finger_joints.size():
		var bone := finger_joints[i]
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, rest * Quaternion(finger_axes[i], finger_bends[i] * weight))

	var hand := skeleton.get_bone_global_pose(wrist)
	var knuckle := skeleton.get_bone_global_pose(middle_knuckle)
	var palm := (hand.basis * Basis(rest_wrist_rotation.inverse()) * -rest_hand_frame.z).normalized()
	var grip := hand.origin.lerp(knuckle.origin, 0.73) + palm * 0.022
	flashlight_mount.basis = flashlight_basis
	# Center the existing torch handle on the grip point.
	var torch_handle_center := Vector3(-0.019, 0.051, 0.009)
	var finger_contact := Vector3(-0.011, -0.004, 0.0)
	flashlight_mount.position = to_local(skeleton.to_global(grip)) + flashlight_basis * (finger_contact - torch_handle_center)


func _rest_point(bone_name: String) -> Vector3:
	return skeleton.get_bone_global_rest(skeleton.find_bone(bone_name)).origin


func _hand_frame(fingers: Vector3, across: Vector3) -> Basis:
	var direction := fingers.normalized()
	var width := (across - direction * direction.dot(across)).normalized()
	return Basis(direction, width, direction.cross(width))


func _set_bone_turn(bone: int, target: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, parent_rotation.inverse() * target)


func _build_arm_rig(side: String) -> Dictionary:
	var rig := {}
	rig.upper = skeleton.find_bone("upperarm01" + side)
	rig.forearm = skeleton.find_bone("lowerarm01" + side)
	rig.forearm_tip = skeleton.find_bone("lowerarm02" + side)
	rig.wrist = skeleton.find_bone("wrist" + side)
	rig.knuckle = skeleton.find_bone("finger3-1" + side)
	var shoulder := skeleton.get_bone_global_rest(rig.upper)
	var elbow := skeleton.get_bone_global_rest(rig.forearm)
	var hand := skeleton.get_bone_global_rest(rig.wrist)
	rig.upper_direction = shoulder.origin.direction_to(elbow.origin)
	rig.forearm_direction = elbow.origin.direction_to(hand.origin)
	rig.upper_rotation = shoulder.basis.get_rotation_quaternion()
	rig.forearm_rotation = elbow.basis.get_rotation_quaternion()
	rig.forearm_tip_rotation = skeleton.get_bone_global_rest(rig.forearm_tip).basis.get_rotation_quaternion()
	rig.wrist_rotation = hand.basis.get_rotation_quaternion()
	var middle := _rest_point("finger3-1" + side)
	var index_side := _rest_point("finger2-1" + side) - _rest_point("finger5-1" + side)
	rig.hand_frame = _hand_frame(middle - hand.origin, index_side)
	# Mirrored hands have the opposite frame handedness, so the palm is +z on the left.
	var palm_normal: Vector3 = -rig.hand_frame.z
	rig.palm_normal = palm_normal
	rig.fist = PackedInt32Array([
		skeleton.find_bone("finger2-1" + side), skeleton.find_bone("finger2-3" + side),
		skeleton.find_bone("finger3-1" + side), skeleton.find_bone("finger3-3" + side),
		skeleton.find_bone("finger4-1" + side), skeleton.find_bone("finger4-3" + side),
		skeleton.find_bone("finger5-1" + side), skeleton.find_bone("finger5-3" + side),
	])
	var joints: Array[int] = []
	var axes: Array[Vector3] = []
	var bends: Array[float] = []
	for digit in range(1, 6):
		var curl := CROSS_THUMB_BENDS if digit == 1 else CROSS_FINGER_BENDS
		for joint in range(1, 4):
			var bone := skeleton.find_bone("finger%d-%d%s" % [digit, joint, side])
			var rest := skeleton.get_bone_global_rest(bone)
			var axis := rest.basis.y.cross(palm_normal).normalized()
			joints.append(bone)
			axes.append((rest.basis.inverse() * axis).normalized())
			bends.append(curl[joint - 1])
	rig.joints = joints
	rig.axes = axes
	rig.bends = bends
	return rig


## Poses one of the Caretaker's own arms around the cross and places the cross in that hand.
## weight 0 releases the arm. Returns the mount the cross should be parented to.
func hold_cross(weight: float, pitch: float, left: bool) -> Node3D:
	var side := ".L" if left else ".R"
	if cross_side != "" and cross_side != side:
		_release_arm(cross_side)
	cross_side = side if weight > 0.0 else ""
	if weight <= 0.0:
		if cross_weight > 0.0:
			_release_arm(side)
		cross_weight = 0.0
		return cross_mount
	cross_weight = weight
	var rig: Dictionary = cross_rigs[side]
	var mirror := Vector3(-1, 1, 1) if left else Vector3.ONE
	var character_to_skeleton := skeleton.global_basis.inverse() * global_basis
	var arm_tilt := Basis(Vector3.RIGHT, pitch * 0.7)
	var raised_upper := character_to_skeleton * (arm_tilt * (Vector3(0.30, -0.30, -0.91) * mirror)).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * (Vector3(-0.28, 0.60, -0.75) * mirror)).normalized()
	var upper_turn := Quaternion(rig.upper_direction, raised_upper)
	var forearm_turn := Quaternion(rig.forearm_direction, raised_forearm)
	var view := Basis(Vector3.RIGHT, pitch)
	# Fingers wrap across the upright stem; the index finger sits above the little finger.
	var hand_frame := _hand_frame(
		character_to_skeleton * (view * (Vector3(-0.86, -0.08, -0.50) * mirror)),
		character_to_skeleton * (view * Vector3.UP)
	)
	var wrist_turn := (hand_frame * Basis(rig.hand_frame).transposed()).get_rotation_quaternion()
	var wrist_difference := wrist_turn * forearm_turn.inverse()
	var roll := Vector3(wrist_difference.x, wrist_difference.y, wrist_difference.z).dot(raised_forearm)
	var hand_roll := Quaternion(raised_forearm, wrapf(2.0 * atan2(roll, wrist_difference.w), -PI, PI))
	var forearm_base_turn := Quaternion.IDENTITY.slerp(hand_roll, 0.25) * forearm_turn
	var forearm_tip_turn := Quaternion.IDENTITY.slerp(hand_roll, 0.55) * forearm_turn
	_set_bone_turn(rig.upper, Quaternion.IDENTITY.slerp(upper_turn, weight) * rig.upper_rotation)
	_set_bone_turn(rig.forearm, Quaternion.IDENTITY.slerp(forearm_base_turn, weight) * rig.forearm_rotation)
	_set_bone_turn(rig.forearm_tip, Quaternion.IDENTITY.slerp(forearm_tip_turn, weight) * rig.forearm_tip_rotation)
	_set_bone_turn(rig.wrist, Quaternion.IDENTITY.slerp(wrist_turn, weight) * rig.wrist_rotation)
	for i in rig.joints.size():
		var bone: int = rig.joints[i]
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, rest * Quaternion(rig.axes[i], rig.bends[i] * weight))
	# Put the stem through the closed fist: halfway between each knuckle and its curled
	# fingertip joint, running from the little finger up to the index finger.
	var fist: PackedInt32Array = rig.fist
	var hole := Vector3.ZERO
	for i in range(0, fist.size(), 2):
		hole += skeleton.get_bone_global_pose(fist[i]).origin.lerp(skeleton.get_bone_global_pose(fist[i + 1]).origin, 0.55)
	hole /= fist.size() / 2.0
	var stem_up := (skeleton.get_bone_global_pose(fist[0]).origin - skeleton.get_bone_global_pose(fist[6]).origin).normalized()
	var grip := to_local(skeleton.to_global(hole))
	var up := (global_basis.inverse() * skeleton.global_basis * stem_up).normalized()
	# Turn the face of the cross toward the eyes as far as the grip allows.
	var view_camera: Camera3D = get_parent().get("camera") as Camera3D if get_parent() else null
	var eye := to_local(view_camera.global_position) if view_camera else Vector3(0.0, 0.62, 0.0)
	var toward_eye := (eye - grip).slide(up).normalized()
	if toward_eye.is_zero_approx():
		toward_eye = Vector3.BACK
	var across := up.cross(toward_eye).normalized()
	cross_mount.basis = Basis(across, up, across.cross(up)).orthonormalized()
	cross_mount.position = grip - cross_mount.basis * CROSS_STEM_GRIP
	return cross_mount


func _release_arm(side: String) -> void:
	if side == ".R":
		raise_weight = -1.0  # let the flashlight arm re-pose (or rest) on its next update
	var rig: Dictionary = cross_rigs[side]
	for bone: int in [rig.upper, rig.forearm, rig.forearm_tip, rig.wrist]:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	for bone: int in rig.joints:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
