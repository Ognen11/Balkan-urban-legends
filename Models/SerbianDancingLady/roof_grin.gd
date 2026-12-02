extends Node3D

var _rig: Skeleton3D
var _head: int
var _jaw: int
var _upper := Node3D.new()
var _lower := Node3D.new()
var _eyes := Node3D.new()


func configure(rig: Skeleton3D) -> void:
	_rig = rig
	_head = rig.find_bone("Head")
	_jaw = rig.find_bone("Jaw")
	rig.add_child(self)
	for piece in [_upper, _lower, _eyes]:
		add_child(piece)

	var stain := StandardMaterial3D.new()
	stain.albedo_color = Color(0.69, 0.46, 0.16)
	stain.roughness = 0.71
	var dark_stain := StandardMaterial3D.new()
	dark_stain.albedo_color = Color(0.52, 0.31, 0.09)
	dark_stain.roughness = 0.76
	for column in range(-4, 5):
		var arch := float(abs(column)) / 4.0
		var x := column * 0.0124
		var depth := 0.096 - 0.027 * arch * arch
		var length := lerpf(0.035, 0.024, arch)
		if abs(column) == 3:
			length = 0.045
		var enamel := stain if column % 3 != 0 else dark_stain
		_fang(_upper, _head, Vector3(x, 1.500 + 0.016 * arch - length * 0.19, depth),
			Vector3(0.014, length, 0.015), enamel, false, column)
		_fang(_lower, _jaw, Vector3(x, 1.504 + 0.010 * arch + length * 0.17, depth - 0.003),
			Vector3(0.012, length * 0.77, 0.013), enamel, true, column)
	var ruby := StandardMaterial3D.new()
	ruby.albedo_color = Color(0.94, 0.015, 0.009)
	ruby.emission_enabled = true
	ruby.emission = Color(1.0, 0.008, 0.002)
	ruby.emission_energy_multiplier = 3.1
	for x in [-0.036, 0.036]:
		_ellipsoid(_eyes, _head, Vector3(x, 1.574, 0.069), Vector3(0.011, 0.0082, 0.004), ruby)
	hide()


func present(strength: float) -> void:
	visible = strength > 0.015
	if visible:
		_upper.transform = _rig.get_bone_global_pose(_head)
		_lower.transform = _rig.get_bone_global_pose(_jaw)
		_eyes.transform = _upper.transform
		var reveal := Vector3.ONE * lerpf(0.58, 1.0, strength)
		for row in [_upper, _lower, _eyes]:
			for piece: Node3D in row.get_children():
				piece.scale = reveal


func _fang(row: Node3D, bone: int, point: Vector3, dimensions: Vector3, enamel: Material,
		inverted: bool, column: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.50
	mesh.bottom_radius = 0.018
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 0
	var fang := _attach_part(row, bone, point, dimensions, mesh, enamel)
	fang.rotation_degrees.z = (180.0 if inverted else 0.0) + column * 2.4


func _ellipsoid(parent: Node3D, bone: int, point: Vector3, dimensions: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	_attach_part(parent, bone, point, dimensions, mesh, material)


func _attach_part(parent: Node3D, bone: int, point: Vector3, dimensions: Vector3,
		mesh: PrimitiveMesh, material: Material) -> MeshInstance3D:
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = _rig.get_bone_global_rest(bone).affine_inverse() * point
	pivot.basis = _rig.get_bone_global_rest(bone).basis.inverse()
	pivot.add_child(part)
	part.scale = dimensions
	return part
