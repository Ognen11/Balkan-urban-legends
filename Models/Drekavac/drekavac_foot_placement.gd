extends SkeletonModifier3D

var creature: CharacterBody3D

# Claw contact offsets from the wrist and ankle in the imported rig's rest space.
const HAND_CONTACT := Vector3(0.0, -0.55, 0.26)
const FOOT_CONTACT := Vector3(0.0, -0.125, 0.36)


func _process_modification_with_delta(_delta: float) -> void:
	if not creature.grounded:
		return
	var skeleton := get_skeleton()
	var animation: AnimationPlayer = creature.animation_player
	var phase := 0.0
	if animation.current_animation == &"Walk":
		phase = animation.current_animation_position / animation.current_animation_length * TAU
	for side in ["L", "R"]:
		var stride := sin(phase) * (1.0 if side == "L" else -1.0)
		if not creature.is_screaming:
			_plant(skeleton, "UpperArm." + side, "Forearm." + side, "Hand." + side, HAND_CONTACT, maxf(0.0, stride) * 0.115)
		_plant(skeleton, "Thigh." + side, "Shin." + side, "Foot." + side, FOOT_CONTACT, maxf(0.0, -stride) * 0.115)


func _plant(skeleton: Skeleton3D, root_name: String, joint_name: String, paw_name: String,
		contact: Vector3, swing_height: float) -> void:
	var root := skeleton.find_bone(root_name)
	var joint := skeleton.find_bone(joint_name)
	var paw := skeleton.find_bone(paw_name)
	var root_pose := skeleton.get_bone_global_pose(root)
	var joint_pose := skeleton.get_bone_global_pose(joint)
	var paw_pose := skeleton.get_bone_global_pose(paw)
	var contact_local := skeleton.get_bone_global_rest(paw).basis.inverse() * contact
	var claw := skeleton.to_global(paw_pose * contact_local)
	var ground: float = creature.walking_surface_height(claw)
	if not is_finite(ground):
		return
	var correction := clampf(ground + 0.018 + swing_height - claw.y, -0.48, 0.52)
	var target := skeleton.to_local(skeleton.to_global(paw_pose.origin) + Vector3.UP * correction)

	# Preserve the authored elbow or knee bend while reaching the adjusted claw height.
	var upper := joint_pose.origin - root_pose.origin
	var lower := paw_pose.origin - joint_pose.origin
	var target_offset := target - root_pose.origin
	if target_offset.is_zero_approx():
		return
	var axis := target_offset.normalized()
	var upper_length := upper.length()
	var lower_length := lower.length()
	var reach := clampf(target_offset.length(), absf(upper_length - lower_length) + 0.001, upper_length + lower_length - 0.001)
	var along := (upper_length * upper_length - lower_length * lower_length + reach * reach) / (2.0 * reach)
	var bend := upper.slide(axis).normalized()
	if bend.is_zero_approx():
		return
	var new_upper := axis * along + bend * sqrt(maxf(0.0, upper_length * upper_length - along * along))
	root_pose.basis = Basis(Quaternion(upper.normalized(), new_upper.normalized())) * root_pose.basis
	skeleton.set_bone_global_pose(root, root_pose)

	var adjusted_joint := skeleton.get_bone_global_pose(joint)
	var adjusted_paw := skeleton.get_bone_global_pose(paw)
	var adjusted_lower := adjusted_paw.origin - adjusted_joint.origin
	var desired_lower := root_pose.origin + axis * reach - adjusted_joint.origin
	adjusted_joint.basis = Basis(Quaternion(adjusted_lower.normalized(), desired_lower.normalized())) * adjusted_joint.basis
	skeleton.set_bone_global_pose(joint, adjusted_joint)
	paw_pose.origin = skeleton.get_bone_global_pose(paw).origin
	skeleton.set_bone_global_pose(paw, paw_pose)
