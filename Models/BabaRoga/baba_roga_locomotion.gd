extends SkeletonModifier3D

## Clips keyed in Blender by tools/blender/walk_cycles.py.
const WALKS := preload("res://Models/BabaRoga/baba_roga_walks.glb")
## Ground speed of each clip on the unscaled rig, printed by walk_cycles.py. Playback is
## matched to how fast she really moves, so a planted foot stays where it was put down.
const CLIP_SPEED := {&"Walk": 1.5, &"Run": 3.6, &"DragWalk": 1.3}
const RUN_ABOVE := 3.2
const WALK_BELOW := 2.8
const JOINT_NAMES := ["Thigh_L", "Shin_L", "Foot_L", "Thigh_R", "Shin_R", "Foot_R", "Spine"]
## Laid over the pose while she walks. The game poses these bones itself when she grabs,
## stirs or bites, so they stay out of the animation tree.
const FREE_ARM := ["Neck", "Clavicle_L", "UpperArm_L", "Forearm_L", "Hand_L"]
const STAFF_ARM := ["UpperArm_R", "Forearm_R", "Hand_R"]

var actor: CharacterBody3D
var rig: Skeleton3D
var graph: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var joints: Array[int] = []
var floor_offset := [0.0, 0.0]
var floor_target := [0.0, 0.0]
var cast_left := 0.0
var running := false
var gait: StringName = &"Walk"
var gait_rate := 1.0
## Ground she really covers per second. On stairs that is about half of her velocity.
var pace := 0.0
var gait_phase := 0.0
var free_arm_weight := 0.0
var staff_arm_weight := 0.0
var clips := AnimationLibrary.new()
var arm_clips := {}


func _ready() -> void:
	rig = get_skeleton()
	for joint in JOINT_NAMES:
		joints.append(rig.find_bone(joint))
	var model: Node3D = actor.model
	clips.add_animation(&"Idle", _clip(2.5, 0.0, 0.016))
	_add_walks()
	clips.add_animation(&"Search", _clip(2.1, 0.0, 0.058, -0.08))
	clips.add_animation(&"Attack", _clip(0.74, 0.0, 0.085, -0.16))
	clips.add_animation(&"Door", _clip(0.85, 0.18, 0.055, -0.04))
	clips.add_animation(&"Bite", _bite_clip())
	var player := AnimationPlayer.new()
	player.name = "LocomotionClips"
	player.add_animation_library(&"", clips)
	model.add_child(player)
	var machine := AnimationNodeStateMachine.new()
	for name_: StringName in clips.get_animation_list():
		machine.add_node(name_, _clip_node(name_))
	var states := clips.get_animation_list()
	for start in states:
		for end in states:
			if start == end:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.xfade_time = 0.045 if end == &"Bite" else 0.19
			machine.add_transition(start, end, transition)
	graph = AnimationTree.new()
	graph.name = "AnimationTree"
	graph.tree_root = machine
	model.add_child(graph)
	graph.anim_player = graph.get_path_to(player)
	graph.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	graph.active = true
	playback = graph.get("parameters/playback") as AnimationNodeStateMachinePlayback
	playback.start(&"Idle")


## Walk, Run and DragWalk from Blender, with their tracks pointed at this skeleton.
func _add_walks() -> void:
	var source := WALKS.instantiate()
	var player := source.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip_name: StringName in CLIP_SPEED:
		var clip := player.get_animation(clip_name).duplicate(true) as Animation
		clip.loop_mode = Animation.LOOP_LINEAR
		for track in range(clip.get_track_count() - 1, -1, -1):
			var path := clip.track_get_path(track)
			var bone := String(path.get_concatenated_subnames())
			if bone.is_empty():
				bone = path.get_name(path.get_name_count() - 1)
			if bone in FREE_ARM or bone in STAFF_ARM or bone in JOINT_NAMES or bone == "Pelvis":
				clip.track_set_path(track, NodePath("BabaRogaRig/Skeleton3D:" + bone))
			else:
				clip.remove_track(track)
		var arms := clip.duplicate(true) as Animation
		for track in range(clip.get_track_count() - 1, -1, -1):
			var bone := String(clip.track_get_path(track).get_concatenated_subnames())
			if bone in FREE_ARM or bone in STAFF_ARM:
				clip.remove_track(track)
			else:
				arms.remove_track(arms.find_track(clip.track_get_path(track), clip.track_get_type(track)))
		clips.add_animation(clip_name, clip)
		arm_clips[clip_name] = arms
	source.free()


func _clip_node(clip: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	return node


func _bite_clip() -> Animation:
	var duration := maxf(0.22, float(actor.bite_duration))
	var clip := _clip(duration, 0.0, 0.0)
	clip.loop_mode = Animation.LOOP_NONE
	var track := 6
	for key in range(clip.track_get_key_count(track) - 1, -1, -1):
		clip.track_remove_key(track, key)
	var rest := rig.get_bone_pose_rotation(joints[6])
	var impact: float = actor.bite_impact_fraction
	for frame: Vector2 in [Vector2(0, 0), Vector2(0.18, -0.18), Vector2(impact, 0.33), Vector2(0.95, 0.20)]:
		clip.rotation_track_insert_key(track, frame.x * duration, rest * Quaternion(Vector3.RIGHT, frame.y))
	return clip


func _clip(duration: float, stride: float, torso_motion: float, torso_angle: float = 0.0, stumble: float = 0.0) -> Animation:
	var clip := Animation.new()
	clip.length = duration
	clip.loop_mode = Animation.LOOP_LINEAR
	for index in joints.size():
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("BabaRogaRig/Skeleton3D:" + JOINT_NAMES[index]))
		var base := rig.get_bone_pose_rotation(joints[index])
		var hinge := rig.get_bone_global_rest(joints[index]).basis.get_rotation_quaternion().inverse() * Vector3.RIGHT
		for key in 13:
			var phase := float(key) / 12.0 * TAU
			var offbeat := phase + stumble * sin(phase * 2.0) + (PI if index >= 3 else 0.0)
			var swing := sin(offbeat) * (1.0 - absf(stumble) * 0.52 if index >= 3 else 1.0)
			var angle := 0.0
			match index % 3:
				0:
					angle = stride * swing
				1:
					angle = -maxf(0.0, -swing) * stride * 1.25
				2:
					angle = stride * swing * -0.24
			if index == 6:
				angle = torso_angle + sin(phase) * torso_motion
			clip.rotation_track_insert_key(track, duration * key / 12.0, base * Quaternion(hinge, angle))
	# The walks move the hips. Hold them at rest here so she settles back when she stops.
	var pelvis := rig.find_bone("Pelvis")
	var path := NodePath("BabaRogaRig/Skeleton3D:Pelvis")
	var turn := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(turn, path)
	clip.rotation_track_insert_key(turn, 0.0, rig.get_bone_rest(pelvis).basis.get_rotation_quaternion())
	var shift := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(shift, path)
	clip.position_track_insert_key(shift, 0.0, rig.get_bone_rest(pelvis).origin)
	return clip


func _process(delta: float) -> void:
	if not graph:
		return
	var walking := CLIP_SPEED.has(playback.get_current_node())
	graph.advance(delta * (gait_rate if walking else 1.0))
	if walking:
		gait_phase = playback.get_current_play_position()
	# Her hands belong to the game while she grabs, drags or bites.
	var hands_busy: bool = actor.state in [actor.State.ATTACK, actor.State.DRAG, actor.State.EAT,
			actor.State.STIR, actor.State.BLINDED, actor.State.DEFEATED]
	free_arm_weight = move_toward(free_arm_weight, 1.0 if walking else 0.0, delta * 5.0)
	staff_arm_weight = move_toward(staff_arm_weight, 1.0 if walking and not hands_busy else 0.0, delta * 5.0)
	for leg in 2:
		floor_offset[leg] = lerpf(floor_offset[leg], floor_target[leg], 1.0 - exp(-14.0 * delta))


func _physics_process(delta: float) -> void:
	if not graph:
		return
	var state: int = actor.state
	var speed := actor.velocity.slide(Vector3.UP).length()
	var covered := actor.get_real_velocity().slide(Vector3.UP).length()
	pace = minf(speed, lerpf(pace, covered, 1.0 - exp(-14.0 * delta)))
	running = pace > (WALK_BELOW if running else RUN_ABOVE)
	var stepping := speed > 0.16
	var animation: StringName = &"Idle"
	if state == actor.State.EAT:
		animation = &"Bite"
	elif state in [actor.State.STIR, actor.State.DEFEATED, actor.State.BLINDED]:
		animation = &"Idle"
	elif actor.door_pose_left > 0.0 and speed <= 0.3:
		animation = &"Door"
	elif state in [actor.State.INVESTIGATE, actor.State.HUNT, actor.State.SEARCH] and speed <= 0.3:
		animation = &"Search"
	elif state in [actor.State.INVESTIGATE, actor.State.HUNT] and not running:
		animation = &"DragWalk"
	elif stepping:
		animation = &"Run" if running else &"Walk"
	elif state in [actor.State.ATTACK, actor.State.DRAG]:
		animation = &"Attack"
	if CLIP_SPEED.has(animation):
		gait = animation
		gait_rate = clampf(pace / (CLIP_SPEED[gait] * rig.global_basis.get_scale().y), 0.35, 2.0)
	if playback.get_current_node() != animation:
		playback.travel(animation)
	cast_left -= delta
	if cast_left <= 0.0:
		cast_left = 0.11
		_sample_floor(actor.is_on_floor() and actor.distance_to_observer < 17.0 and (CLIP_SPEED.has(animation) or animation == &"Idle") and state != actor.State.DEFEATED)


func _sample_floor(enabled: bool) -> void:
	for leg in 2:
		floor_target[leg] = 0.0
		if not enabled:
			continue
		var foot := rig.to_global(rig.get_bone_global_pose(joints[leg * 3 + 2]).origin)
		var level := Vector3(foot.x, actor.global_position.y, foot.z)
		var ray := PhysicsRayQueryParameters3D.create(level + Vector3.UP * 0.35, level - Vector3.UP * 0.35, 1, [actor.get_rid()])
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.normal.y > 0.55:
			# How far the ground under this foot is from the ground she stands on. Measuring
			# from the foot itself would pull a raised foot back down in the middle of a step.
			var offset: float = hit.position.y - actor.global_position.y
			if absf(offset) < 0.25:
				floor_target[leg] = offset / rig.global_basis.get_scale().y


func _process_modification() -> void:
	if not rig or not graph:
		return
	_pose_arms()
	for leg in 2:
		var offset: float = floor_offset[leg]
		if absf(offset) < 0.012:
			continue
		var thigh := joints[leg * 3]
		var shin := joints[leg * 3 + 1]
		var hip := rig.get_bone_global_pose(thigh).origin
		var knee := rig.get_bone_global_pose(shin).origin
		var foot := rig.get_bone_global_pose(joints[leg * 3 + 2]).origin
		var upper := hip.distance_to(knee)
		var lower := knee.distance_to(foot)
		var target := foot + Vector3.UP * offset
		var axis := hip.direction_to(target)
		var reach := clampf(hip.distance_to(target), 0.1, upper + lower - 0.002)
		var distance := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
		var bend := (knee - hip).slide(axis).normalized()
		var new_knee := hip + axis * distance + bend * sqrt(maxf(0.0, upper * upper - distance * distance))
		_turn_joint(thigh, hip.direction_to(knee), hip.direction_to(new_knee))
		var current_knee := rig.get_bone_global_pose(shin).origin
		var current_foot := rig.get_bone_global_pose(joints[leg * 3 + 2]).origin
		_turn_joint(shin, current_knee.direction_to(current_foot), current_knee.direction_to(hip + axis * reach))


func _pose_arms() -> void:
	var clip := arm_clips[gait] as Animation
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(clip.track_get_path(track).get_concatenated_subnames())
		var weight := smoothstep(0.0, 1.0, staff_arm_weight if bone in STAFF_ARM else free_arm_weight)
		if weight <= 0.0:
			continue
		var index := rig.find_bone(bone)
		var pose := clip.rotation_track_interpolate(track, gait_phase)
		rig.set_bone_pose_rotation(index, rig.get_bone_pose_rotation(index).slerp(pose, weight))


func _turn_joint(index: int, from: Vector3, to: Vector3) -> void:
	if from.is_zero_approx() or to.is_zero_approx():
		return
	var parent := rig.get_bone_parent(index)
	var parent_pose := rig.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var current := rig.get_bone_global_pose(index).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(index, parent_pose.inverse() * Quaternion(from, to) * current)
