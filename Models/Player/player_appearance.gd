extends Node3D

signal action_played(action: StringName)

const PLAYER_HIDDEN_LAYER := 2
const WORLD_LAYER := 1
const CROUCH_HIPS := Vector3(0, -0.30, -0.11)
const Stride := preload("res://Models/Player/sprint_stride.gd")
const Hammer := preload("res://CityAssets/Props/sledgehammer.tscn")
const HeadlampCap := preload("res://Models/Player/HeadlampCap.glb")
const HeldItems := preload("res://Models/Player/held_items.gd")
const Fit := preload("res://Models/Player/Emotes/hand_fit.gd")
const InFront := preload("res://Models/Player/in_front.gd")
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

const MOST_HELD_GAP := 0.032
var _first_person := false
## The skin of each of the player's own arms, see in_front.gd.
var _front_arms := {}
## How far each joint of the right hand closes around the held item, and how far off the palm the item lies.
var _held_bends: Array[float] = []
var _held_gap := 0.0
var _held_thumb := 1.0
var _front_light: Array[BaseMaterial3D] = []
var _hide_body := true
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


func _ready() -> void:
	crouch_root = skeleton.find_bone("root")
	crouch_spine = skeleton.find_bone("spine05")
	for side in [".L", ".R"]:
		crouch_legs.append(Vector3i(
			skeleton.find_bone("upperleg01" + side),
			skeleton.find_bone("lowerleg01" + side),
			skeleton.find_bone("foot" + side)
		))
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


## hide_body false keeps the Caretaker's own arms and legs in view (hand-held flashlight and cross);
## only the face is hidden from the player's camera then.
func set_first_person(enabled: bool, hide_body := true) -> void:
	_first_person = enabled
	_hide_body = hide_body
	for part: MeshInstance3D in $Model.find_children("*", "MeshInstance3D", true, false):
		var hidden := enabled and (hide_body or part.name == &"Face")
		part.layers = PLAYER_HIDDEN_LAYER if hidden else WORLD_LAYER
	for part: MeshInstance3D in flashlight_mount.find_children("*", "MeshInstance3D", true, false):
		part.layers = 4 if enabled and hide_body else WORLD_LAYER
	for part: MeshInstance3D in _hammer.find_children("*", "MeshInstance3D", true, false):
		part.layers = PLAYER_HIDDEN_LAYER if enabled else WORLD_LAYER
	if _headlamp:
		_set_headlamp_layers()
		_update_headlamp()
	if enabled and _front_arms.is_empty():
		var user := str(get_instance_id())
		_front_light = InFront.apply(flashlight_mount, user)
		for side in [".L", ".R"]:
			_front_arms[side] = InFront.apply(skeleton.get_node("LeftArm" if side == ".L" else "RightArm"), user + side, 1.0)
	InFront.set_scale(_front_light, InFront.NEAR if enabled else 1.0)


func _shows_own_body() -> bool:
	return _first_person and not _hide_body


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
		_update_front_arms()
		_update_pose(delta)


## An arm that holds something up is drawn in front of the room with it, a hanging one is not.
func _update_front_arms() -> void:
	for side: String in _front_arms:
		var holds := _first_person and (side == cross_side or side == ".R" and (held_item != &"" or raise_weight > 0.5))
		InFront.set_scale(_front_arms[side], InFront.NEAR if holds else 1.0)


func _update_pose(delta: float) -> void:
	if is_instance_valid(_barrow):
		return  # posed by pose_wheelbarrow once the barrow has moved
	if _barrow_weight > 0.0:
		_leave_wheelbarrow_pose()
	if _shows_own_body():
		_hammer.hide()  # the camera's own sledgehammer is shown instead
		return  # pose_crouch, aim_flashlight and hold_cross pose the visible body
	var crouch_target := float(observed_crouch)
	if (observed_speed < 0.12 and _gait_weight == 0.0 and _crouch_weight == crouch_target
			and _action.is_empty() and not hammer_equipped and not _hammer.visible):
		return
	_gait_weight = move_toward(_gait_weight, smoothstep(0.12, 1.6, observed_speed), delta * 7.0)
	_crouch_weight = move_toward(_crouch_weight, crouch_target, delta * 7.0)
	_gait_phase = fposmod(_gait_phase + delta * observed_speed / (3.5 if observed_sprint else 2.42), 1.0)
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
		if side == 1 and held_item != &"":
			continue
		if side == 0 or raise_weight <= 0.0:
			var upper := bones[3]
			var swing := Quaternion(Vector3.RIGHT, deg_to_rad(arm.x * factor))
			var rest := skeleton.get_bone_global_rest(upper).basis.get_rotation_quaternion()
			_set_bone_turn(upper, swing * rest)
			_pose_pitch(bones[4], arm.y * factor)
			_pose_pitch(bones[5], 0.0)
	_update_action(delta)


func _update_action(delta: float) -> void:
	_hammer.visible = hammer_equipped and not _shows_own_body()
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
	_emote_arms[int(is_right)] = hidden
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
	if is_instance_valid(_barrow):
		# pose_wheelbarrow keeps the arm on the handle or rim. It is lifted from there.
		raise_weight = weight
		aim_pitch = pitch
		_lift_flashlight()
		return
	if hammer_equipped and not _shows_own_body():
		raise_weight = -1.0
		return
	if weight <= 0.0 and held_item != &"":
		raise_weight = -1.0  # this hand holds a quest item; re-pose when it is free again
		return
	if weight <= 0.0 and cross_side == ".R" and cross_weight > 0.0:
		raise_weight = -1.0  # the right hand is busy with the cross; re-pose when it is free again
		return
	if is_equal_approx(weight, raise_weight) and (is_zero_approx(weight) or is_equal_approx(pitch, aim_pitch)):
		return
	raise_weight = weight
	aim_pitch = pitch
	_pose_flashlight_arm(weight, pitch, 0.0)
	_place_flashlight(Basis(Vector3.RIGHT, pitch))


## `yaw` turns the arm after the eyes, for a player whose body cannot turn with them.
func _pose_flashlight_arm(weight: float, pitch: float, yaw: float) -> void:
	var character_to_skeleton := skeleton.global_basis.inverse() * global_basis
	var arm_tilt := Basis(Vector3.UP, yaw * 0.8) * Basis(Vector3.RIGHT, pitch * 0.75)
	var raised_upper := character_to_skeleton * (arm_tilt * Vector3(0.43, -0.32, -0.85)).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * Vector3(-0.50, 0.36, -0.80)).normalized()
	var upper_turn := Quaternion(rest_upper_direction, raised_upper)
	var forearm_turn := Quaternion(rest_forearm_direction, raised_forearm)
	var flashlight_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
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


## Puts the torch into the right hand, wherever the arm is.
func _place_flashlight(flashlight_basis: Basis) -> void:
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
	# Decide the side from the hand itself: the thumb and the relaxed fingertips both sit on the
	# palm side. Using -z for both hands bent the left fingers backwards (an open, inside-out grip).
	var palm_normal: Vector3 = -rig.hand_frame.z
	var thumb := _rest_point("finger1-2" + side) - hand.origin
	var tip_bend := (_rest_point("finger3-3" + side) - middle).slide((middle - hand.origin).normalized())
	if (thumb + tip_bend * 2.0).dot(palm_normal) < 0.0:
		palm_normal = -palm_normal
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
	var yaw := _look_yaw()
	var arm_tilt := Basis(Vector3.UP, yaw * 0.8) * Basis(Vector3.RIGHT, pitch * 0.7)
	var raised_upper := character_to_skeleton * (arm_tilt * upper).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * lower).normalized()
	var upper_turn := Quaternion(rig.upper_direction, raised_upper)
	var forearm_turn := Quaternion(rig.forearm_direction, raised_forearm)
	var view := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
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
	if _shows_own_body():
		skeleton.get_node("RightArm").layers = WORLD_LAYER | (4 if held_item != &"" else 0)  # 4: the held light reaches it
	if not _first_person or _shows_own_body():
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
		part.layers = 4 if _first_person and _hide_body else WORLD_LAYER | 4 if _first_person else WORLD_LAYER
	if _first_person:
		InFront.apply(_held_node)
	_fit_held_item()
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


## Finds how far the fingers can close around the item before they would go into it, and how far off the palm
## it has to lie for that. Held papers are thin enough as they are.
func _fit_held_item() -> void:
	var item: Dictionary = HeldItems.ITEMS[held_item]
	var hold: Dictionary = item.merged(HeldItems.HOLDS[item.hold])
	_held_gap = 0.0
	_held_thumb = 1.0
	_held_bends.resize(15)
	for i in 15:
		_held_bends[i] = (hold.thumb if i < 3 else hold.bend)[i % 3]
	if item.hold == &"pinch":
		return
	var closed := _held_bends.duplicate()
	var solids := Fit.solids_of(_held_node.find_children("*", "MeshInstance3D", true, false))
	held_weight = 1.0
	_held_bends.fill(0.0)
	while _held_gap < MOST_HELD_GAP:
		_pose_held_item()
		if range(1, 5).all(func(digit: int) -> bool: return _finger_clears(solids, digit, 0)):
			break
		_held_gap += 0.004
	# A thumb that starts out inside swings aside first, to whichever side is nearer.
	for step in 24:
		_pose_held_item()
		if _finger_clears(solids, 0, 0):
			break
		_held_thumb = 1.0 + (step / 2 + 1) * 0.2 * (1.0 if step % 2 == 0 else -1.0)
	for joint in 3:
		var stopped := [false, false, false, false, false]
		for step in range(1, Fit.STEPS + 1):
			var before := _held_bends.duplicate()
			for digit in 5:
				if not stopped[digit]:
					_held_bends[digit * 3 + joint] = closed[digit * 3 + joint] * step / Fit.STEPS
			_pose_held_item()
			for digit in 5:
				if not stopped[digit] and not _finger_clears(solids, digit, joint):
					stopped[digit] = true
					_held_bends[digit * 3 + joint] = before[digit * 3 + joint]
	held_weight = 0.0


## True when the palm side of a finger of the right hand, from `joint` to the tip, stays out of `solids`.
func _finger_clears(solids: Array, digit: int, joint: int) -> bool:
	var rig: Dictionary = cross_rigs[".R"]
	var ends: Array[Vector3] = []
	var inward: Array[Vector3] = []
	for i in 3:
		var bone: int = rig.joints[digit * 3 + i]
		var pose := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
		inward.append((pose.basis * (skeleton.get_bone_global_rest(bone).basis.inverse() * Vector3(rig.palm_normal))).normalized() * Fit.FLESH)
		ends.append(pose.origin)
	ends.append(ends[2] + (ends[2] - ends[1]).normalized() * Fit.FINGERTIP)
	for i in range(joint, 3):
		for skin: Vector3 in [Vector3.ZERO, inward[i]]:
			if Fit.crosses(solids, Transform3D.IDENTITY, ends[i] + skin, ends[i + 1] + skin):
				return false
	return true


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
		var turn := Quaternion(rig.axes[i], _held_bends[i])
		if i == 0:
			turn = Quaternion(rig.thumb_across, hold.tuck.y * _held_thumb) * Quaternion(rig.axes[0], hold.tuck.x) * turn
		skeleton.set_bone_pose_rotation(rig.joints[i], skeleton.get_bone_rest(rig.joints[i]).basis.get_rotation_quaternion() * turn)
	# The item is fixed to the hand, so it follows the hand while the arm comes up.
	var wrist_pose := skeleton.get_bone_global_pose(rig.wrist)
	var hand := (skeleton.global_transform * wrist_pose).basis.orthonormalized() * Basis(Quaternion(rig.wrist_rotation).inverse()) * Basis(rig.hand_frame)
	var turn_in_hand := frame_in_hand.transposed() * Basis.from_euler(item.turn * (PI / 180.0))
	var size := _held_node.scale
	var basis_now := global_basis.inverse() * hand * turn_in_hand
	_held_node.basis = basis_now.orthonormalized().scaled_local(size)
	var grip: Vector3 = _held_node.grip() if _held_node.has_method(&"grip") else item.grip
	_held_node.position = to_local(skeleton.to_global(wrist_pose.origin) + hand * (Vector3(item.at) + Vector3.FORWARD * _held_gap)) - _held_node.basis * grip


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
	var character_to_skeleton := skeleton.global_basis.inverse() * global_basis
	var yaw := _look_yaw()
	var arm_tilt := Basis(Vector3.UP, yaw * 0.8) * Basis(Vector3.RIGHT, pitch * 0.7)
	var raised_upper := character_to_skeleton * (arm_tilt * (Vector3(0.30, -0.30, -0.91) * mirror)).normalized()
	var raised_forearm := character_to_skeleton * (arm_tilt * (Vector3(-0.28, 0.60, -0.75) * mirror)).normalized()
	var upper_turn := Quaternion(rig.upper_direction, raised_upper)
	var forearm_turn := Quaternion(rig.forearm_direction, raised_forearm)
	var view := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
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
	if is_instance_valid(_barrow):
		return  # it goes straight back to the wheelbarrow
	if side == ".R":
		raise_weight = -1.0  # let the flashlight arm re-pose (or rest) on its next update
	var rig: Dictionary = cross_rigs[side]
	for bone: int in [rig.upper, rig.forearm, rig.forearm_tip, rig.wrist]:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	for bone: int in rig.joints:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())


# ---------------------------------------------------------------- wheelbarrow
# Full-body poses, driven by where the barrow really is. They are the same for the player's own
# body and for everyone who watches: legs, back, arms and fists are all set, not just the hands in view.
const BARROW_FINGERS := Vector3(1.05, 1.25, 0.85)
const BARROW_THUMB := Vector3(0.35, 0.10, 0.25)
const MODEL_FEET := -0.9962
var _barrow: Node3D
var _barrow_role: StringName
var _barrow_weight := 0.0
var _barrow_phase := 0.0
var _barrow_speed := 0.0
var _model_basis := Basis.IDENTITY
## The camera draws its own hands for these (left, right).
var _emote_arms: Array[bool] = [false, false]
var _held_right: Array[Quaternion] = []


func set_wheelbarrow(barrow: Node3D, role: StringName) -> void:
	if barrow and not is_instance_valid(_barrow):
		_barrow_weight = 0.0
		_barrow_speed = 0.0
		_model_basis = $Model.basis
		_held_right.clear()
	_barrow = barrow
	_barrow_role = role


## Called by the wheelbarrow every physics frame, after it and its crew are in place.
func pose_wheelbarrow(delta: float) -> void:
	if not is_instance_valid(_barrow):
		return
	_barrow_weight = move_toward(_barrow_weight, 1.0, delta * 3.2)
	var blend := smoothstep(0.0, 1.0, _barrow_weight)
	if _barrow_role == &"push":
		_pose_pushing(blend, delta)
	else:
		_pose_riding(blend, delta)
	_held_right.clear()
	for bone in _right_arm_bones():
		_held_right.append(skeleton.get_bone_pose_rotation(bone))
	if raise_weight > 0.0:
		_lift_flashlight()
	_update_action(delta)


func _right_arm_bones() -> Array[int]:
	var rig: Dictionary = cross_rigs[".R"]
	var bones: Array[int] = [rig.upper, rig.forearm, rig.forearm_tip, rig.wrist]
	bones.append_array(rig.joints)
	return bones


## Lifts the flashlight out of the pose the right arm has on the wheelbarrow, by raise_weight.
func _lift_flashlight() -> void:
	if raise_weight <= 0.0 or _held_right.is_empty():
		return
	var yaw := _look_yaw()
	_pose_flashlight_arm(1.0, aim_pitch, yaw)
	if raise_weight < 1.0:
		var bones := _right_arm_bones()
		for i in bones.size():
			skeleton.set_bone_pose_rotation(bones[i], _held_right[i].slerp(skeleton.get_bone_pose_rotation(bones[i]), raise_weight))
	_place_flashlight(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, aim_pitch))


## On the wheelbarrow the body faces along it and only the head turns. Elsewhere this is 0.
func _look_yaw() -> float:
	if not is_instance_valid(_barrow):
		return 0.0
	return clampf(get_parent().get_node("Head").rotation.y, -1.7, 1.7)


## What an arm does while its owner is on the wheelbarrow: &"hold", &"item" (posed elsewhere) or &"away".
func _arm_task(left: bool) -> StringName:
	if cross_side == (".L" if left else ".R") and cross_weight > 0.0:
		return &"item"
	if not left and held_item != &"":
		return &"item"
	if _shows_own_body():
		# The camera shows separate hands for these, so the body's own arm hangs out of sight.
		var player := get_parent()
		if _emote_arms[int(not left)] or (left and player.held_phone.visible) or player.hammer_pivot.visible:
			return &"away"
		if not left and player.potion_in_hand.visible:
			return &"away"
	return &"hold"


func _hang_arm(side: String, blend: float) -> void:
	var rig: Dictionary = cross_rigs[side]
	var bones: Array[int] = [rig.upper, rig.forearm, rig.forearm_tip, rig.wrist]
	bones.append_array(rig.joints)
	for bone in bones:
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(rest, 0.25 * blend))


func _pose_pushing(blend: float, delta: float) -> void:
	_barrow_speed = lerpf(_barrow_speed, _barrow.speed, 1.0 - exp(-10.0 * delta))
	var pace := absf(_barrow_speed)
	var running := smoothstep(3.2, 6.2, pace)
	var gait := smoothstep(0.08, 1.5, pace)
	var stride := lerpf(1.30, 3.05, running)
	_barrow_phase = fposmod(_barrow_phase + signf(_barrow_speed) * pace * delta / stride, 1.0)
	# The whole body leans into the load from the ankles; the back bends a little further.
	var lean := deg_to_rad(lerpf(4.0, 13.0, smoothstep(0.0, 8.0, pace)) * (1.0 if _barrow_speed >= -0.1 else -0.6)) * blend
	var model: Node3D = $Model
	var bounce := absf(sin(_barrow_phase * TAU)) * lerpf(0.012, 0.038, running) * gait
	model.basis = Basis(Vector3.RIGHT, -lean) * _model_basis
	# Leaning swings the shoulders forward; sliding the feet back keeps the eyes over the neck.
	model.position = Vector3(0.0, MODEL_FEET - 0.035 * blend + bounce, sin(lean) * 1.38)
	var sway := sin(_barrow_phase * TAU) * gait
	_pose_pitch(_spine, blend * lerpf(6.0, 11.0, running))
	for side in 2:
		var bones := _gait_bones[side]
		var leg := Stride.leg(_barrow_phase + side * 0.5)
		var amount := lerpf(0.50, 0.94, running) * gait
		_pose_pitch(bones[0], leg.x * amount + rad_to_deg(lean) * 0.75 - 5.0 * blend * (1.0 - gait))
		_pose_pitch(bones[1], leg.y * amount + 9.0 * blend * (1.0 - gait))
		_pose_pitch(bones[2], leg.z * amount - rad_to_deg(lean) * 0.35 - 4.0 * blend * (1.0 - gait))
	var along: Vector3 = _barrow.hold_axis()
	for left: bool in [true, false]:
		var task := _arm_task(left)
		if task == &"away":
			_hang_arm(".L" if left else ".R", blend)
		if task != &"hold":
			continue
		var side := -1.0 if left else 1.0
		var grip: Vector3 = _barrow.hold_point(&"push", side)
		# Knuckles outward and down, thumb over the top, wrists nearly straight behind the handle.
		var outward := global_basis.x.normalized() * side
		var fingers := (along * 0.62 + Vector3.DOWN * 0.74 + outward * 0.12).normalized()
		var index_side := (along * 0.74 + Vector3.UP * 0.62).normalized()
		_hold(".L" if left else ".R", grip, fingers, index_side, outward * 0.55 + global_basis.z * 0.55 + Vector3.DOWN * 0.25, blend, 1.0)
	_steady_head(-lean - deg_to_rad(lerpf(6.0, 11.0, running)) * blend * 0.8, sway * 0.02)


func _pose_riding(blend: float, delta: float) -> void:
	_barrow_speed = lerpf(_barrow_speed, _barrow.speed, 1.0 - exp(-6.0 * delta))
	var model: Node3D = $Model
	var hip_height: float = skeleton.get_bone_global_rest(crouch_legs[0].x).origin.y
	# Sit on the sack: hips just above the boards, back against the tilt of the tub.
	var pitch: float = _barrow.body_pitch() * 0.8
	var roll: float = _barrow.body_roll()
	var recline := deg_to_rad(9.0) + clampf(_barrow_speed, -2.0, 8.0) * 0.012
	model.basis = Basis(Vector3.BACK, roll * blend) * Basis(Vector3.RIGHT, (pitch + recline) * blend) * _model_basis
	var hips := Vector3(0.0, -1.0 + 0.125, 0.12)
	var from_feet := model.basis * Vector3(0.0, hip_height, 0.0)
	model.position = Vector3(0.0, MODEL_FEET, 0.0).lerp(hips - from_feet, blend)
	_pose_pitch(_spine, 15.0 * blend)
	var to_rig := skeleton.global_basis.inverse()
	var sitting := Basis(Vector3.UP, _barrow.global_rotation.y) * Basis(Vector3.RIGHT, _barrow.body_pitch())
	for index in crouch_legs.size():
		var leg := crouch_legs[index]
		var hip_rest := skeleton.get_bone_global_rest(leg.x)
		var knee_rest := skeleton.get_bone_global_rest(leg.y)
		var foot_rest := skeleton.get_bone_global_rest(leg.z)
		var side := -1.0 if index == 0 else 1.0
		var sway := sin(Time.get_ticks_msec() * 0.0021 + index * 1.7) * 0.03 * clampf(absf(_barrow_speed) * 0.3, 0.0, 1.0)
		var thigh := (to_rig * (sitting * Vector3(side * (0.13 + sway), 0.66, -0.74))).normalized()
		var shin := (to_rig * (sitting * Vector3(side * -0.02, -0.80, -0.60))).normalized()
		var foot := (to_rig * (sitting * Vector3(side * 0.10, 0.30, -0.95))).normalized()
		_blend_from_rest(leg.x, Quaternion(hip_rest.origin.direction_to(knee_rest.origin), thigh) * hip_rest.basis.get_rotation_quaternion(), blend)
		_blend_from_rest(leg.y, Quaternion(knee_rest.origin.direction_to(foot_rest.origin), shin) * knee_rest.basis.get_rotation_quaternion(), blend)
		_blend_from_rest(leg.z, Quaternion(Vector3.BACK, foot) * foot_rest.basis.get_rotation_quaternion(), blend)
	var along: Vector3 = _barrow.hold_axis()
	for left: bool in [true, false]:
		var task := _arm_task(left)
		if task == &"away":
			_hang_arm(".L" if left else ".R", blend)
		if task != &"hold":
			continue
		var side := -1.0 if left else 1.0
		var outward: Vector3 = _barrow.global_basis.x.normalized() * side
		var rim: Vector3 = _barrow.hold_point(&"ride", side)
		# Palms over the top board, fingers hooked down the outside.
		_hold(".L" if left else ".R", rim + Vector3.UP * 0.012, (outward * 0.80 + Vector3.DOWN * 0.45 + along * 0.35).normalized(),
			(along * 0.90 - outward * 0.35).normalized(), outward * 0.75 + global_basis.z * 0.45 + Vector3.DOWN * 0.35, blend, 0.72)
	_steady_head(-(pitch + recline) * 0.6 * blend - deg_to_rad(10.0) * blend, 0.0)


## Two-bone reach: puts the closed fist of one arm around `grip` with the elbow toward `elbow_pole`.
func _hold(side: String, grip: Vector3, fingers: Vector3, index_side: Vector3, elbow_pole: Vector3, blend: float, curl: float) -> void:
	var rig: Dictionary = cross_rigs[side]
	var to_rig := skeleton.global_basis.inverse()
	var finger_dir := (to_rig * fingers).normalized()
	var frame := _hand_frame(finger_dir, to_rig * index_side)
	var wrist_turn := (frame * Basis(rig.hand_frame).transposed()).get_rotation_quaternion()
	var palm: Vector3 = (wrist_turn * (rig.palm_normal as Vector3)).normalized()
	var knuckle_reach := skeleton.get_bone_global_rest(rig.wrist).origin.distance_to(skeleton.get_bone_global_rest(rig.knuckle).origin)
	var target := skeleton.to_local(grip) - finger_dir * knuckle_reach * 0.86 - palm * 0.030
	var shoulder := skeleton.get_bone_global_pose(rig.upper).origin
	var upper_length := skeleton.get_bone_global_rest(rig.upper).origin.distance_to(skeleton.get_bone_global_rest(rig.forearm).origin)
	var lower_length := skeleton.get_bone_global_rest(rig.forearm).origin.distance_to(skeleton.get_bone_global_rest(rig.wrist).origin)
	var offset := target - shoulder
	var reach := clampf(offset.length(), absf(upper_length - lower_length) + 0.01, upper_length + lower_length - 0.004)
	var axis := offset.normalized()
	var pole := (to_rig * elbow_pole).slide(axis).normalized()
	var along := (upper_length * upper_length - lower_length * lower_length + reach * reach) / (2.0 * reach)
	var elbow := shoulder + axis * along + pole * sqrt(maxf(0.0, upper_length * upper_length - along * along))
	var hand := shoulder + axis * reach
	var forearm_turn := Quaternion(rig.forearm_direction, elbow.direction_to(hand))
	var difference := wrist_turn * forearm_turn.inverse()
	var forearm_axis := elbow.direction_to(hand)
	var twist := Vector3(difference.x, difference.y, difference.z).dot(forearm_axis)
	var roll := Quaternion(forearm_axis, wrapf(2.0 * atan2(twist, difference.w), -PI, PI))
	_blend_from_rest(rig.upper, Quaternion(rig.upper_direction, shoulder.direction_to(elbow)) * rig.upper_rotation, blend)
	_blend_from_rest(rig.forearm, Quaternion.IDENTITY.slerp(roll, 0.25) * forearm_turn * rig.forearm_rotation, blend)
	_blend_from_rest(rig.forearm_tip, Quaternion.IDENTITY.slerp(roll, 0.6) * forearm_turn * rig.forearm_tip_rotation, blend)
	_blend_from_rest(rig.wrist, wrist_turn * rig.wrist_rotation, blend)
	for i in rig.joints.size():
		var bone: int = rig.joints[i]
		var bends := BARROW_THUMB if i < 3 else BARROW_FINGERS
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, rest * Quaternion(rig.axes[i], bends[i % 3] * curl * blend))


## `target` is the bone's turn in skeleton space. Blends from the parent-relative rest pose.
func _blend_from_rest(bone: int, target: Quaternion, blend: float) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, rest.slerp((parent.inverse() * target).normalized(), blend))


## Keeps the face level while the back leans.
func _steady_head(angle: float, tilt: float) -> void:
	var neck := skeleton.find_bone("neck02")
	if neck < 0:
		neck = skeleton.find_bone("head")
	if neck < 0:
		return
	_pose_pitch(neck, rad_to_deg(angle))
	skeleton.set_bone_pose_rotation(neck, skeleton.get_bone_pose_rotation(neck) * Quaternion(Vector3.BACK, tilt))


func _leave_wheelbarrow_pose() -> void:
	_barrow_weight = 0.0
	_barrow_role = &""
	$Model.basis = _model_basis
	$Model.position = Vector3(0.0, MODEL_FEET, 0.0)
	var bones: Array[int] = [_spine, skeleton.find_bone("neck02"), skeleton.find_bone("head")]
	for side in 2:
		for bone in _gait_bones[side]:
			bones.append(bone)
	for side: String in cross_rigs:
		var rig: Dictionary = cross_rigs[side]
		bones.append_array([rig.upper, rig.forearm, rig.forearm_tip, rig.wrist])
		bones.append_array(rig.joints)
	for bone in bones:
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
	raise_weight = -1.0  # the flashlight arm takes its pose again on its next update
	_gait_weight = 0.0
