extends SkeletonModifier3D

const JOINT_NAMES := ["Thigh_L", "Shin_L", "Foot_L", "Thigh_R", "Shin_R", "Foot_R", "Spine"]

var actor: CharacterBody3D
var rig: Skeleton3D
var graph: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var joints: Array[int] = []
var floor_offset := [0.0, 0.0]
var cast_left := 0.0
var move_blend := 0.0


func _ready() -> void:
	rig = get_skeleton()
	for joint in JOINT_NAMES:
		joints.append(rig.find_bone(joint))
	var model: Node3D = actor.model
	var clips := AnimationLibrary.new()
	clips.add_animation(&"Idle", _clip(2.5, 0.0, 0.016))
	clips.add_animation(&"Walk", _clip(1.15, 0.36, 0.052))
	clips.add_animation(&"Run", _clip(0.72, 0.67, 0.13, 0.19, 0.25))
	clips.add_animation(&"DragWalk", _clip(1.57, 0.28, 0.036, 0.06, -0.34))
	clips.add_animation(&"Search", _clip(2.1, 0.0, 0.058, -0.08))
	clips.add_animation(&"Attack", _clip(0.74, 0.0, 0.085, -0.16))
	clips.add_animation(&"Door", _clip(0.85, 0.18, 0.055, -0.04))
	clips.add_animation(&"Bite", _bite_clip())
	var player := AnimationPlayer.new()
	player.name = "LocomotionClips"
	player.add_animation_library(&"", clips)
	model.add_child(player)
	var move := AnimationNodeBlendSpace1D.new()
	move.min_space = 0.0
	move.max_space = 1.0
	move.add_blend_point(_clip_node(&"Idle"), 0.0, -1, &"Idle")
	move.add_blend_point(_clip_node(&"Walk"), 0.4, -1, &"Walk")
	move.add_blend_point(_clip_node(&"Run"), 1.0, -1, &"Run")
	var machine := AnimationNodeStateMachine.new()
	machine.add_node(&"Move", move)
	for name_: StringName in [&"Idle", &"Search", &"Attack", &"Door", &"Bite", &"DragWalk"]:
		machine.add_node(name_, _clip_node(name_))
	var states: Array[StringName] = [&"Move", &"Idle", &"Search", &"Attack", &"Door", &"Bite", &"DragWalk"]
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
	graph.active = true
	playback = graph.get("parameters/playback") as AnimationNodeStateMachinePlayback
	playback.start(&"Idle")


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
	return clip


func _physics_process(delta: float) -> void:
	if not graph:
		return
	var state: int = actor.state
	var speed := actor.velocity.slide(Vector3.UP).length()
	var animation: StringName = &"Move" if speed > 0.16 else &"Idle"
	if state == actor.State.EAT:
		animation = &"Bite"
	elif actor.door_pose_left > 0.0:
		animation = &"Door"
	elif state in [actor.State.ATTACK, actor.State.DRAG, actor.State.EAT]:
		animation = &"Attack"
	elif state in [actor.State.INVESTIGATE, actor.State.HUNT, actor.State.SEARCH] and speed <= 0.3:
		animation = &"Search"
	elif state in [actor.State.INVESTIGATE, actor.State.HUNT] and speed > 0.3:
		animation = &"DragWalk"
	elif state == actor.State.STIR or state == actor.State.DEFEATED or state == actor.State.BLINDED:
		animation = &"Idle"
	if playback.get_current_node() != animation:
		playback.travel(animation)
	move_blend = move_toward(move_blend, clampf(speed / 5.0, 0.0, 1.0), delta * 3.0)
	graph.set("parameters/Move/blend_position", move_blend)
	cast_left -= delta
	if cast_left <= 0.0:
		cast_left = 0.11
		_sample_floor(actor.is_on_floor() and actor.distance_to_observer < 17.0 and animation in [&"Move", &"Idle", &"DragWalk"] and state != actor.State.DEFEATED)


func _sample_floor(enabled: bool) -> void:
	for leg in 2:
		floor_offset[leg] = 0.0
		if not enabled:
			continue
		var foot := rig.to_global(rig.get_bone_global_pose(joints[leg * 3 + 2]).origin)
		var ray := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.20, foot - Vector3.UP * 0.35, 1, [actor.get_rid()])
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.normal.y > 0.55:
			# Only plant the stance foot. Leave the raised foot to the authored stride.
			var offset: float = hit.position.y + 0.13 - foot.y
			if absf(offset) < 0.20:
				floor_offset[leg] = offset / rig.global_basis.get_scale().y


func _process_modification() -> void:
	if not rig:
		return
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
		var target := foot + Vector3.UP * offset * 0.68
		var axis := hip.direction_to(target)
		var reach := clampf(hip.distance_to(target), 0.1, upper + lower - 0.002)
		var distance := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
		var bend := (knee - hip).slide(axis).normalized()
		var new_knee := hip + axis * distance + bend * sqrt(maxf(0.0, upper * upper - distance * distance))
		_turn_joint(thigh, hip.direction_to(knee), hip.direction_to(new_knee))
		var current_knee := rig.get_bone_global_pose(shin).origin
		var current_foot := rig.get_bone_global_pose(joints[leg * 3 + 2]).origin
		_turn_joint(shin, current_knee.direction_to(current_foot), current_knee.direction_to(hip + axis * reach))


func _turn_joint(index: int, from: Vector3, to: Vector3) -> void:
	if from.is_zero_approx() or to.is_zero_approx():
		return
	var parent := rig.get_bone_parent(index)
	var parent_pose := rig.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var current := rig.get_bone_global_pose(index).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(index, parent_pose.inverse() * Quaternion(from, to) * current)
