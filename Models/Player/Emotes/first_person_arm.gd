extends RefCounted

const Anatomy := preload("res://Models/Player/Emotes/left_hand.glb")
const DIGITS := ["Little", "Ring", "Middle", "Index", "Thumb"]
const VIEWMODEL_LAYER := 4
const MIRROR := Vector3(-1, 1, 1)

# Each ring runs from the wrist toward the elbow. The offset and radius changes
# give the jacket a turned cuff and irregular folds around the arm.
const SLEEVE_RINGS := [
	Vector4(0.00, 0.027, 0.016, 0.0),
	Vector4(0.025, 0.031, 0.020, 0.3),
	Vector4(0.060, 0.039, 0.026, 0.5),
	Vector4(0.106, 0.040, 0.028, 0.6),
	Vector4(0.130, 0.043, 0.031, 0.9),
	Vector4(0.200, 0.049, 0.034, 1.0),
	Vector4(0.295, 0.053, 0.038, 1.0),
	Vector4(0.405, 0.050, 0.041, 1.0),
	Vector4(0.540, 0.057, 0.042, 1.0),
	Vector4(0.715, 0.059, 0.045, 1.0),
	Vector4(0.870, 0.065, 0.049, 1.0),
	Vector4(1.000, 0.068, 0.052, 1.0),
]

static var sleeve_mesh: ArrayMesh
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
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in vertices.size():
			vertices[index] *= MIRROR
			normals[index] *= MIRROR
		for index in range(0, indices.size(), 3):
			var second := indices[index + 1]
			indices[index + 1] = indices[index + 2]
			indices[index + 2] = second
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		mirrored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mirrored.surface_set_material(surface, source.surface_get_material(surface))
	return mirrored


static func configure_anatomy(root: Node3D) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = VIEWMODEL_LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := (mesh.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		if mesh.name == &"Left hand":
			material.vertex_color_use_as_albedo = true
			material.roughness = 0.74
		else:
			material.albedo_color = Color("#ab8172")
			material.roughness = 0.58
		mesh.set_surface_override_material(0, material)


static func bend_fingers(rig: Skeleton3D, curls: Array, thumb_swing: float) -> void:
	for digit in DIGITS.size():
		for joint in 3:
			var bone := rig.find_bone(DIGITS[digit] + str(joint))
			var parent := rig.get_bone_parent(bone)
			var axes := rig.get_bone_global_rest(parent).basis.get_rotation_quaternion()
			var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			var turn := Quaternion(Vector3.RIGHT, curls[digit][joint])
			if digit == 4 and joint == 0:
				var palm_side := signf(rig.get_bone_global_rest(bone).origin.x)
				turn *= Quaternion(Vector3.BACK, -palm_side * thumb_swing)
			rig.set_bone_pose_rotation(bone, axes.inverse() * turn * axes * rest)


static func add_sleeve(parent: Node3D) -> MeshInstance3D:
	if sleeve_mesh == null:
		sleeve_mesh = _build_sleeve()
	var sleeve := MeshInstance3D.new()
	sleeve.name = "JacketSleeve"
	sleeve.mesh = sleeve_mesh
	sleeve.layers = VIEWMODEL_LAYER
	sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sleeve)
	return sleeve


static func aim_sleeve(sleeve: MeshInstance3D, wrist: Vector3, elbow: Vector3, wrist_across: Vector3) -> void:
	var toward_elbow := elbow - wrist
	var length := maxf(toward_elbow.length(), 0.1)
	var along := toward_elbow.normalized()
	var across := wrist_across.slide(along).normalized()
	if across.is_zero_approx():
		across = along.cross(Vector3.UP).normalized()
	sleeve.transform = Transform3D(Basis(across, along * length, across.cross(along)), wrist)


static func _build_sleeve() -> ArrayMesh:
	const SIDES := 24
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.94
	builder.set_material(material)
	for ring: Vector4 in SLEEVE_RINGS:
		for section in SIDES:
			var angle := TAU * float(section) / SIDES
			var folds := sin(angle * 5.0 + ring.x * 32.0) * 0.0028 * ring.w
			var seam := pow(absf(sin(angle)), 42.0) * 0.0018 * ring.w
			var shade := 0.92 + sin(angle * 3.0 + ring.x * 23.0) * 0.08
			var fabric := Color("#4b4937").lerp(Color("#292b23"), 1.0 - ring.w)
			if ring.x < 0.060:
				fabric = fabric.lerp(Color("#8e6250"), 1.0 - ring.x / 0.060)
			builder.set_color(fabric * Color(shade, shade, shade, 1.0))
			builder.add_vertex(Vector3(cos(angle) * (ring.y + folds + seam), ring.x - 0.014, sin(angle) * (ring.z + folds)))
	for ring in SLEEVE_RINGS.size() - 1:
		for section in SIDES:
			var current := ring * SIDES + section
			var next := ring * SIDES + (section + 1) % SIDES
			for index in [current, next, current + SIDES, next, next + SIDES, current + SIDES]:
				builder.add_index(index)
	builder.generate_normals()
	return builder.commit()
