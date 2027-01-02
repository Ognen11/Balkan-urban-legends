extends RefCounted

const Anatomy := preload("res://Models/Player/Emotes/left_hand.glb")
const DIGITS := ["Little", "Ring", "Middle", "Index", "Thumb"]
const VIEWMODEL_LAYER := 4
const MIRROR := Vector3(-1, 1, 1)

# The thumb bends across the palm, not toward it like the fingers. Left hand, skeleton axes.
const THUMB_AXIS := Vector3(0.708, 0.532, -0.464)
## A wrist bends about this far in comfort; past it the elbow swings out instead.
const WRIST_LIMIT := 0.30

static var right_meshes: Dictionary[Mesh, ArrayMesh] = {}
static var right_skins: Dictionary[Skin, Skin] = {}


static func add_anatomy(parent: Node3D, mirrored: bool) -> Skeleton3D:
	var anatomy := Anatomy.instantiate() as Node3D
	parent.add_child(anatomy)
	var rig := anatomy.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	if mirrored:
		_mirror_anatomy(anatomy, rig)
	configure_anatomy(anatomy)
	return rig


static func _mirror_anatomy(root: Node3D, rig: Skeleton3D) -> void:
	for index in rig.get_bone_count():
		rig.set_bone_rest(index, _mirror_transform(rig.get_bone_rest(index)))
	rig.reset_bone_poses()
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var source := part.mesh
		if not right_meshes.has(source):
			right_meshes[source] = _mirror_mesh(source)
		part.mesh = right_meshes[source]
		var skin := part.skin
		if not right_skins.has(skin):
			var mirrored_skin := skin.duplicate() as Skin
			for index in mirrored_skin.get_bind_count():
				mirrored_skin.set_bind_pose(index, _mirror_transform(skin.get_bind_pose(index)))
			right_skins[skin] = mirrored_skin
		part.skin = right_skins[skin]


static func _mirror_transform(pose: Transform3D) -> Transform3D:
	var reflection := Basis.from_scale(MIRROR)
	return Transform3D(reflection * pose.basis * reflection, pose.origin * MIRROR)


static func _mirror_mesh(source: Mesh) -> ArrayMesh:
	var mirrored := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in vertices.size():
			vertices[index] *= MIRROR
			normals[index] *= MIRROR
			tangents[index * 4] *= -1.0
			tangents[index * 4 + 3] *= -1.0
		for index in range(0, indices.size(), 3):
			var second := indices[index + 1]
			indices[index + 1] = indices[index + 2]
			indices[index + 2] = second
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_INDEX] = indices
		mirrored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mirrored.surface_set_material(surface, source.surface_get_material(surface))
	return mirrored


static func configure_anatomy(root: Node3D) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = VIEWMODEL_LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func bend_fingers(rig: Skeleton3D, curls: Array, thumb_swing: float) -> void:
	for digit in DIGITS.size():
		for joint in 3:
			var bone := rig.find_bone(DIGITS[digit] + str(joint))
			var parent := rig.get_bone_parent(bone)
			var axes := rig.get_bone_global_rest(parent).basis.get_rotation_quaternion()
			var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			var axis := Vector3.RIGHT
			var palm_side := signf(rig.get_bone_global_rest(bone).origin.x)
			if digit == 4:
				axis = THUMB_AXIS.normalized() * Vector3(1.0, -palm_side, -palm_side)
			var turn := Quaternion(axis, curls[digit][joint])
			if digit == 4 and joint == 0:
				turn *= Quaternion(Vector3.BACK, -palm_side * thumb_swing)
			rig.set_bone_pose_rotation(bone, axes.inverse() * turn * axes * rest)


## How far the modelled arm goes from the wrist, in metres. There is no upper arm.
const FOREARM_LENGTH := 0.36


## Turns the bare forearm from the wrist toward `elbow`, a point in global space. With `to_shoulder` it also
## goes all the way there, so an arm stretched far into the view does not end in mid-air.
static func aim_forearm(rig: Skeleton3D, elbow: Vector3, limit := WRIST_LIMIT, to_shoulder := false) -> void:
	var bone := rig.find_bone("Forearm")
	var axes := rig.get_bone_global_rest(rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion()
	var along := rig.get_bone_global_rest(bone).basis.y.normalized()
	var turn := Quaternion(along, rig.to_local(elbow).normalized())
	if turn.get_angle() > limit:
		turn = Quaternion(turn.get_axis(), limit)
	rig.set_bone_pose_rotation(bone, axes.inverse() * turn * axes * rest)
	var length := clampf(rig.to_local(elbow).length() / FOREARM_LENGTH, 1.0, 3.1) if to_shoulder else 1.0
	rig.set_bone_pose_scale(bone, Vector3(1.0, length, 1.0))
