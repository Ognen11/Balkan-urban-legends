extends Node3D

signal action_played(action: StringName)

const PLAYER_HIDDEN_LAYER := 2
const WORLD_LAYER := 1
const Stride := preload("res://Models/Player/sprint_stride.gd")
const Hammer := preload("res://CityAssets/Props/sledgehammer.tscn")
const HeadlampCap := preload("res://Models/Player/HeadlampCap.glb")
const HeldItems := preload("res://Models/Player/held_items.gd")
const ACTION_DURATION := 1.46
enum HeadlampMode { UNEQUIPPED = -1, OFF, LOW, HIGH }

@onready var skeleton: Skeleton3D = $Model.find_child("Skeleton3D", true, false)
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
var _first_person := false
var _received_transform := false
var _action: StringName
var _action_time := 0.0
var _gait_phase := 0.0
var _gait_weight := 0.0
var _crouch_weight := 0.0
var _gait_bones: Array[PackedInt32Array] = []
var _spine: int
var _left_fingers: Array[int] = []
var _left_finger_axes: Array[Vector3] = []
var _left_hand_frame: Basis
var _left_hand_rest: Basis
var _left_elbow_direction: Vector3
var _left_wrist_direction: Vector3
var _hammer: Node3D
var _headlamp: Node3D
var _headlamp_beam: SpotLight3D
@export var observed_speed := 0.0
@export var observed_sprint := false
@export var observed_crouch := false
@export var hammer_equipped := false
@export var observed_transform := Transform3D(Basis.IDENTITY, Vector3.INF)
@export var headlamp_mode := int(HeadlampMode.UNEQUIPPED):
	set(value):
		headlamp_mode = value
		if is_node_ready():
			_update_headlamp()
@export var headlamp_pitch := 0.0:
	set(value):
		headlamp_pitch = value
		if _headlamp_beam:
			_headlamp_beam.rotation.x = value

# The metal cross is held by the Caretaker's own skinned right hand (the flashlight moves to the
# left hand while it is up), posed the same way as the flashlight arm.
const CROSS_STEM_GRIP := Vector3(0.0, -0.095, 0.0)
const CROSS_FINGER_BENDS := Vector3(0.98, 1.12, 0.82)
const CROSS_THUMB_BENDS := Vector3(0.30, -0.22, -0.42)
var cross_rigs := {}
var cross_mount: Node3D
var cross_side := ""
## The hand the flashlight is in: ".R", or ".L" while the right hand holds the cross.
var flashlight_side := ".R"
var cross_weight := 0.0

## Quest item in the right hand (an id from held_items.gd), or &"". Set it with hold_item().
var held_item: StringName
## How far the arm that holds it has come up, 0 to 1.
var held_weight := 0.0
var _held_pitch := 0.0
var _held_target_pitch := 0.0
var _held_node: Node3D
var _sip_weight := 0.0
const HELD_RAISE_TIME := 0.28
## Faint light on the holding hand alone (layer 4), so an item can be made out in the dark levels.
var _held_light: OmniLight3D
const HELD_LIGHT := 0.15


func _ready() -> void:
	_spine = skeleton.find_bone("spine02")
	for side in ["L", "R"]:
		var bones := PackedInt32Array()
		for part in ["upperleg01", "lowerleg01", "foot", "upperarm01", "lowerarm01", "wrist"]:
			bones.append(skeleton.find_bone("%s.%s" % [part, side]))
		_gait_bones.append(bones)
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
	_prepare_left_arm()
	_hammer = Hammer.instantiate()
	_hammer.scale = Vector3.ONE * 0.86
	add_child(_hammer)
	_hammer.hide()
	_update_headlamp()


func set_first_person(enabled: bool) -> void:
	_first_person = enabled
	for part: MeshInstance3D in $Model.find_children("*", "MeshInstance3D", true, false):
		part.layers = PLAYER_HIDDEN_LAYER if enabled else WORLD_LAYER
	for part: MeshInstance3D in flashlight_mount.find_children("*", "MeshInstance3D", true, false):
		part.layers = 4 if enabled else WORLD_LAYER
	for part: MeshInstance3D in _hammer.find_children("*", "MeshInstance3D", true, false):
		part.layers = PLAYER_HIDDEN_LAYER if enabled else WORLD_LAYER
	if _headlamp:
		_set_headlamp_layers()
		_update_headlamp()


func _mount_headlamp() -> void:
	var attachment := BoneAttachment3D.new()
	attachment.name = "HeadlampAttachment"
	attachment.bone_name = "head"
	skeleton.add_child(attachment)
	var rest_in_avatar := global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_rest(attachment.bone_idx)
	_headlamp = HeadlampCap.instantiate()
	_headlamp.transform = rest_in_avatar.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(0, 0.546, -0.071))
	attachment.add_child(_headlamp)
	_set_headlamp_layers()
	_headlamp_beam = SpotLight3D.new()
	_headlamp_beam.name = "HeadlampBeam"
	_headlamp_beam.hide()
	_headlamp_beam.position = Vector3(0, 0.08, -0.166)
	_headlamp_beam.rotation.x = headlamp_pitch
	_headlamp_beam.light_color = Color(1, 0.94, 0.82)
	_headlamp_beam.add_to_group(&"remote_headlamp_beam")
	_headlamp.add_child(_headlamp_beam)


func _set_headlamp_layers() -> void:
	for part: MeshInstance3D in _headlamp.find_children("*", "MeshInstance3D", true, false):
		part.layers = PLAYER_HIDDEN_LAYER if _first_person else WORLD_LAYER


func _update_headlamp() -> void:
	if headlamp_mode >= HeadlampMode.OFF and not _headlamp:
		_mount_headlamp()
	if _headlamp:
		_headlamp.visible = headlamp_mode >= HeadlampMode.OFF
		configure_headlamp_beam(_headlamp_beam, HeadlampMode.OFF if _first_person else headlamp_mode)


static func configure_headlamp_beam(beam: SpotLight3D, mode: int) -> void:
	beam.visible = mode > HeadlampMode.OFF
	beam.light_energy = 4.5 if mode == HeadlampMode.HIGH else 2.6
	beam.spot_range = 28.0 if mode == HeadlampMode.HIGH else 12.0
	beam.spot_angle = 32.0 if mode == HeadlampMode.HIGH else 48.0


func broadcast_action(action: StringName) -> void:
	_play_action(action)
	action_played.emit(action)
	if multiplayer.has_multiplayer_peer() and not multiplayer.get_peers().is_empty() and is_multiplayer_authority():
		_play_action.rpc(action)


@rpc("authority", "call_remote", "reliable")
func _play_action(action: StringName) -> void:
	if action not in [&"like", &"middle", &"hammer"]:
		return
	_action = action
	_action_time = 0.0


func update_locomotion(speed: float, sprinting: bool, crouching: bool) -> void:
	observed_speed = speed
	observed_sprint = sprinting
	observed_crouch = crouching


func _physics_process(delta: float) -> void:
	if _first_person:
		observed_transform = global_transform
	elif multiplayer.has_multiplayer_peer() and not is_multiplayer_authority() and observed_transform.origin.is_finite():
		if not _received_transform or global_position.distance_squared_to(observed_transform.origin) > 16.0:
			global_transform = observed_transform
			reset_physics_interpolation()
			_received_transform = true
		else:
			global_transform = global_transform.interpolate_with(observed_transform, 1.0 - exp(-14.0 * delta))
	if visible:
		_update_pose(delta)


func _update_pose(delta: float) -> void:
	var crouch_target := float(observed_crouch)
	if (observed_speed < 0.12 and _gait_weight == 0.0 and _crouch_weight == crouch_target
			and _action.is_empty() and not hammer_equipped and not _hammer.visible):
		return
	_gait_weight = move_toward(_gait_weight, smoothstep(0.12, 1.6, observed_speed), delta * 7.0)
	_crouch_weight = move_toward(_crouch_weight, crouch_target, delta * 7.0)
	_gait_phase = fposmod(_gait_phase + delta * observed_speed / (3.55 if observed_sprint else 2.42), 1.0)
	var flight := absf(sin(_gait_phase * TAU)) * 0.045 * _gait_weight if observed_sprint else 0.0
	$Model.position.y = -0.9962 - 0.23 * _crouch_weight + flight
	_pose_pitch(_spine, _gait_weight * (11.0 if observed_sprint else 2.0) + _crouch_weight * 21.0)
	var factor := (1.0 if observed_sprint else 0.43) * _gait_weight
	for side in 2:
		var bones := _gait_bones[side]
		var phase := _gait_phase + side * 0.5
		var leg := Stride.leg(phase)
		var arm := Stride.arm(phase + 0.5)
		_pose_pitch(bones[0], leg.x * factor - 47.0 * _crouch_weight)
		_pose_pitch(bones[1], leg.y * factor + 76.0 * _crouch_weight)
		_pose_pitch(bones[2], leg.z * factor - 29.0 * _crouch_weight)
		# side 0 is the left arm. Leave alone whichever arm holds a raised flashlight.
		if side == 1 and held_item != &"":
			continue
		if raise_weight <= 0.0 or (side == 0) != (flashlight_side == ".L"):
			var upper := bones[3]
			var swing := Quaternion(Vector3.RIGHT, deg_to_rad(arm.x * factor))
			var rest := skeleton.get_bone_global_rest(upper).basis.get_rotation_quaternion()
			_set_bone_turn(upper, swing * rest)
			_pose_pitch(bones[4], arm.y * factor)
			_pose_pitch(bones[5], 0.0)
	_hammer.visible = hammer_equipped
	if not _action.is_empty():
		_action_time += delta
		if _action == &"hammer":
			_pose_hammer()
			if _action_time >= 0.66:
				_action = &""
		else:
			_pose_gesture()
			if _action_time >= ACTION_DURATION:
				_action = &""
	elif _hammer.visible:
		_pose_hammer()


func _pose_pitch(bone: int, degrees: float) -> void:
	skeleton.set_bone_pose_rotation(bone, Stride.pitch(skeleton, bone, degrees))


func _prepare_left_arm() -> void:
	var bones := _gait_bones[0]
	var shoulder := skeleton.get_bone_global_rest(bones[3]).origin
	var elbow := skeleton.get_bone_global_rest(bones[4]).origin
	var hand := skeleton.get_bone_global_rest(bones[5])
	_left_elbow_direction = shoulder.direction_to(elbow)
	_left_wrist_direction = elbow.direction_to(hand.origin)
	_left_hand_rest = hand.basis
	_left_hand_frame = _hand_frame(_rest_point("finger3-1.L") - hand.origin,
		_rest_point("finger2-1.L") - _rest_point("finger5-1.L"))
	for digit in range(1, 6):
		for joint in range(1, 4):
			var bone := skeleton.find_bone("finger%d-%d.L" % [digit, joint])
			var rest := skeleton.get_bone_global_rest(bone).basis
			_left_fingers.append(bone)
			_left_finger_axes.append((rest.inverse() * rest.y.cross(_left_hand_frame.z)).normalized())


func _pose_gesture() -> void:
	var bones := _gait_bones[0]
	var weight := smoothstep(0.0, 0.32, _action_time) * (1.0 - smoothstep(1.06, ACTION_DURATION, _action_time))
	var like := _action == &"like"
	var to_rig := skeleton.global_basis.inverse() * global_basis
	var upper := (to_rig * Vector3(-0.38, -0.77, -0.51)).normalized()
	var forearm := (to_rig * Vector3(-0.02, 0.85, -0.53)).normalized()
	var target := _hand_frame(to_rig * (Vector3(-0.06, 0.13, -1.0) if like else Vector3(-0.06, 0.96, -0.23)),
		to_rig * (Vector3(0.03, 1.0, 0.04) if like else Vector3(1.0, 0.05, 0.06)))
	_blend_bone_turn(bones[3], Quaternion(_left_elbow_direction, upper) * skeleton.get_bone_global_rest(bones[3]).basis.get_rotation_quaternion(), weight)
	_blend_bone_turn(bones[4], Quaternion(_left_wrist_direction, forearm) * skeleton.get_bone_global_rest(bones[4]).basis.get_rotation_quaternion(), weight)
	_blend_bone_turn(bones[5], (target * _left_hand_frame.transposed() * _left_hand_rest).get_rotation_quaternion(), weight)
	for i in _left_fingers.size():
		var digit := i / 3
		var curl: float = 0.02 if digit == (0 if like else 2) else [0.83, 1.33, 0.83][i % 3]
		if not like and digit == 0:
			curl = [0.42, 0.73, 0.66][i % 3]
		var finger := _left_fingers[i]
		var rest := skeleton.get_bone_rest(finger).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(finger, rest * Quaternion(_left_finger_axes[i], curl * weight))


func _pose_hammer() -> void:
	var wound := smoothstep(0.0, 0.23, _action_time) if _action == &"hammer" else 0.0
	var strike := smoothstep(0.23, 0.37, _action_time) * (1.0 - smoothstep(0.37, 0.66, _action_time)) if _action == &"hammer" else 0.0
	_pose_pitch(upper_arm, -18.0 - strike * 42.0)
	_pose_pitch(forearm, -43.0 - wound * 36.0 + strike * 22.0)
	var hand := skeleton.get_bone_global_pose(wrist)
	_hammer.position = to_local(skeleton.to_global(hand.origin)) + Vector3.FORWARD * 0.035
	_hammer.rotation = Vector3(-0.4 + wound * 0.8 - strike * 1.3, 0.03, -0.13)


func _blend_bone_turn(bone: int, target: Quaternion, weight: float) -> void:
	var current := skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	_set_bone_turn(bone, current.slerp(target, weight))


func set_emote_arm_hidden(is_right: bool, hidden: bool) -> void:
	if is_right:
		flashlight_mount.visible = not hidden


## Raises the flashlight in the right hand, or in the left with `left` (on Drekavac, while the right
## hand holds the cross). weight 0 lowers it.
func aim_flashlight(weight: float, pitch: float, left := false) -> void:
	if hammer_equipped:
		raise_weight = -1.0
		return
	var side := ".L" if left else ".R"
	if side != flashlight_side:
		# Switching hands: free the hand that held it, unless the cross has taken it.
		if not (cross_side == flashlight_side and cross_weight > 0.0):
			_release_arm(flashlight_side)
		flashlight_side = side
		raise_weight = -1.0
	if weight <= 0.0 and side == ".R" and held_item != &"":
		raise_weight = -1.0  # this hand holds a quest item; re-pose when it is free again
		return
	if weight <= 0.0 and cross_side == side and cross_weight > 0.0:
		raise_weight = -1.0  # this hand is busy with the cross; re-pose when it is free again
		return
	if is_equal_approx(weight, raise_weight) and (is_zero_approx(weight) or is_equal_approx(pitch, aim_pitch)):
		return
	raise_weight = weight
	aim_pitch = pitch

	var rig: Dictionary = cross_rigs[side]
	var mirror := Vector3(-1, 1, 1) if left else Vector3.ONE
	var character_to_skeleton := skeleton.global_basis.inverse() * global_basis
	var arm_tilt := Basis(Vector3.RIGHT, pitch * 0.75)
	var raised_upper := character_to_skeleton * (arm_tilt * (Vector3(0.43, -0.32, -0.85) * mirror)).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * (Vector3(-0.50, 0.36, -0.80) * mirror)).normalized()
	var upper_turn := Quaternion(rig.upper_direction, raised_upper)
	var forearm_turn := Quaternion(rig.forearm_direction, raised_forearm)
	var flashlight_basis := Basis(Vector3.RIGHT, pitch)
	var hand_frame := _hand_frame(
		character_to_skeleton * (flashlight_basis * (Vector3(-0.90, -0.42, 0.0) * mirror)),
		character_to_skeleton * (flashlight_basis * Vector3.FORWARD)
	)
	var wrist_turn := (hand_frame * Basis(rig.hand_frame).transposed()).get_rotation_quaternion()

	# Distribute wrist roll along the two forearm bones.
	var wrist_difference := wrist_turn * forearm_turn.inverse()
	var roll := Vector3(wrist_difference.x, wrist_difference.y, wrist_difference.z).dot(raised_forearm)
	var hand_roll := Quaternion(raised_forearm, wrapf(2.0 * atan2(roll, wrist_difference.w), -PI, PI))
	var forearm_base_turn := Quaternion.IDENTITY.slerp(hand_roll, 0.25) * forearm_turn
	var forearm_tip_turn := Quaternion.IDENTITY.slerp(hand_roll, 0.55) * forearm_turn
	_set_bone_turn(rig.upper, Quaternion.IDENTITY.slerp(upper_turn, weight) * rig.upper_rotation)
	_set_bone_turn(rig.forearm, Quaternion.IDENTITY.slerp(forearm_base_turn, weight) * rig.forearm_rotation)
	_set_bone_turn(rig.forearm_tip, Quaternion.IDENTITY.slerp(forearm_tip_turn, weight) * rig.forearm_tip_rotation)
	_set_bone_turn(rig.wrist, Quaternion.IDENTITY.slerp(wrist_turn, weight) * rig.wrist_rotation)

	var joints: Array = rig.joints
	var axes: Array = rig.axes
	for i in joints.size():
		var bone: int = joints[i]
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, rest * Quaternion(axes[i], finger_bends[i] * weight))

	var hand := skeleton.get_bone_global_pose(rig.wrist)
	var knuckle := skeleton.get_bone_global_pose(rig.knuckle)
	var palm := (hand.basis * Basis(Quaternion(rig.wrist_rotation).inverse()) * Vector3(rig.palm_normal)).normalized()
	var grip := hand.origin.lerp(knuckle.origin, 0.73) + palm * 0.022
	flashlight_mount.basis = flashlight_basis
	# Center the existing torch handle on the grip point.
	var torch_handle_center := Vector3(-0.019, 0.051, 0.009)
	var finger_contact := Vector3(-0.011, -0.004, 0.0) * mirror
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
	# Turns the thumb across the palm, around the way the hand points out of its back.
	rig.thumb_across = (skeleton.get_bone_global_rest(joints[0]).basis.inverse() * palm_normal).normalized()
	rig.axes = axes
	rig.bends = bends
	return rig


## Turns the bones of one arm so that its halves and its hand point the given ways in view space.
## weight 0 leaves the arm at rest.
func _raise_arm(rig: Dictionary, weight: float, pitch: float, upper: Vector3, lower: Vector3, fingers: Vector3, across: Vector3) -> void:
	var character_to_skeleton := skeleton.global_basis.inverse() * global_basis
	var arm_tilt := Basis(Vector3.RIGHT, pitch * 0.7)
	var raised_upper := character_to_skeleton * (arm_tilt * upper).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * lower).normalized()
	var upper_turn := Quaternion(rig.upper_direction, raised_upper)
	var forearm_turn := Quaternion(rig.forearm_direction, raised_forearm)
	var view := Basis(Vector3.RIGHT, pitch)
	var hand_frame := _hand_frame(
		character_to_skeleton * (view * fingers),
		character_to_skeleton * (view * across)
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


## In first person the rest of the body stays hidden from its own camera; show only the arm that
## holds the cross or a quest item.
func _show_holding_arm() -> void:
	if not _first_person:
		return
	for side in [".L", ".R"]:
		var arm: MeshInstance3D = skeleton.get_node("LeftArm" if side == ".L" else "RightArm")
		arm.layers = PLAYER_HIDDEN_LAYER | (4 if side == cross_side or (side == ".R" and held_item != &"") else 0)


## Takes a quest item in the right hand, or puts it away with &"". Call it as often as you like;
## `pitch` is where the player looks, and the hand follows it.
func hold_item(item: StringName, pitch: float) -> void:
	_held_target_pitch = pitch
	if not HeldItems.can_hold(item):
		item = &""  # nothing, or something another player's newer game knows and this one doesn't
	if item == held_item:
		return
	if _held_node:
		_held_node.queue_free()
		_held_node = null
	held_item = item
	held_weight = 0.0
	_light_held_item(_first_person and item != &"")
	_held_pitch = pitch
	_show_holding_arm()
	if item == &"":
		if cross_side != ".R":
			_release_arm(".R")
		return
	_held_node = HeldItems.create(item, get_node("/root/AdventureInventory").photo_texture())
	add_child(_held_node)
	for part: VisualInstance3D in _held_node.find_children("*", "VisualInstance3D", true, false):
		part.layers = 4 if _first_person else WORLD_LAYER
	_pose_held_item()


func _light_held_item(lit: bool) -> void:
	if not _held_light:
		if not lit:
			return
		_held_light = OmniLight3D.new()
		_held_light.name = "HeldItemLight"
		_held_light.light_color = Color(0.79, 0.88, 1.0)
		_held_light.light_cull_mask = 4
		_held_light.light_specular = 0.25
		_held_light.omni_range = 1.6
		_held_light.position = Vector3(-0.12, 0.72, 0.0)
		add_child(_held_light)
	_held_light.visible = lit
	# The levels are exposed very differently, so the light has to make up for that.
	var air := get_world_3d().environment
	_held_light.light_energy = clampf(HELD_LIGHT / maxf(air.tonemap_exposure if air else 1.0, 0.01), HELD_LIGHT, 1.8)


func held_item_node() -> Node3D:
	return _held_node


func _process(delta: float) -> void:
	if held_item == &"":
		return
	held_weight = move_toward(held_weight, 1.0, delta / HELD_RAISE_TIME)
	_held_pitch = lerp_angle(_held_pitch, _held_target_pitch, 1.0 - exp(-delta * 17.0))
	_pose_held_item()


## Tips the bottle in the hand to the mouth and back. Returns once it has been lowered again.
func drink() -> void:
	var sip := create_tween()
	sip.tween_property(self, "_sip_weight", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	sip.tween_interval(1.0)
	sip.tween_property(self, "_sip_weight", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	await sip.finished


func _pose_held_item() -> void:
	var item: Dictionary = HeldItems.ITEMS[held_item]
	var hold: Dictionary = item.merged(HeldItems.HOLDS[item.hold])
	var frame_in_hand := _hand_frame(hold.fingers, hold.across)
	if held_item == &"rakija" and _sip_weight > 0.0:
		for part: String in HeldItems.SIP:
			hold[part] = (hold[part] as Vector3).slerp(HeldItems.SIP[part], _sip_weight)
	var rig: Dictionary = cross_rigs[".R"]
	var weight := smoothstep(0.0, 1.0, held_weight)
	_raise_arm(rig, weight, _held_pitch, hold.upper, hold.forearm, hold.fingers, hold.across)
	for i in rig.joints.size():
		var bend: Vector3 = hold.thumb if i < 3 else hold.bend
		var turn := Quaternion(rig.axes[i], bend[i % 3] * weight)
		if i == 0:
			turn = Quaternion(rig.thumb_across, hold.tuck.y * weight) * Quaternion(rig.axes[0], hold.tuck.x * weight) * turn
		skeleton.set_bone_pose_rotation(rig.joints[i], skeleton.get_bone_rest(rig.joints[i]).basis.get_rotation_quaternion() * turn)
	# The item is fixed to the hand, so it follows the hand while the arm comes up.
	var wrist_pose := skeleton.get_bone_global_pose(rig.wrist)
	var hand := (skeleton.global_transform * wrist_pose).basis.orthonormalized() * Basis(Quaternion(rig.wrist_rotation).inverse()) * Basis(rig.hand_frame)
	var turn_in_hand := frame_in_hand.transposed() * Basis.from_euler(item.turn * (PI / 180.0))
	var size := _held_node.scale
	var basis_now := global_basis.inverse() * hand * turn_in_hand
	_held_node.basis = basis_now.orthonormalized().scaled_local(size)
	_held_node.position = to_local(skeleton.to_global(wrist_pose.origin) + hand * Vector3(item.at)) - _held_node.basis * Vector3(item.grip)


## Poses one of the Caretaker's own arms around the cross and places the cross in that hand.
## weight 0 releases the arm. Returns the mount the cross should be parented to.
func hold_cross(weight: float, pitch: float, left: bool) -> Node3D:
	var side := ".L" if left else ".R"
	if cross_side != "" and cross_side != side:
		_release_arm(cross_side)
	cross_side = side if weight > 0.0 else ""
	_show_holding_arm()
	if weight <= 0.0:
		if cross_weight > 0.0:
			_release_arm(side)
		cross_weight = 0.0
		return cross_mount
	cross_weight = weight
	var rig: Dictionary = cross_rigs[side]
	var mirror := Vector3(-1, 1, 1) if left else Vector3.ONE
	# Fingers wrap across the upright stem; the index finger sits above the little finger.
	_raise_arm(rig, weight, pitch, Vector3(0.30, -0.30, -0.91) * mirror, Vector3(-0.28, 0.60, -0.75) * mirror,
		Vector3(-0.86, -0.08, -0.50) * mirror, Vector3.UP)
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
	if side == flashlight_side:
		raise_weight = -1.0  # let the flashlight arm re-pose (or rest) on its next update
	var rig: Dictionary = cross_rigs[side]
	for bone: int in [rig.upper, rig.forearm, rig.forearm_tip, rig.wrist]:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	for bone: int in rig.joints:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
