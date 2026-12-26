extends Node3D

var _rig: Skeleton3D
var _head: int
var _inverse_head_rest: Transform3D
var _eyes := Node3D.new()
const EYE_DIMENSIONS := Vector3(0.011, 0.0082, 0.004)


func configure(rig: Skeleton3D) -> void:
	_rig = rig
	_head = rig.find_bone("Head")
	_inverse_head_rest = rig.get_bone_global_rest(_head).affine_inverse()
	rig.add_child(self)
	add_child(_eyes)

	var ruby := StandardMaterial3D.new()
	ruby.albedo_color = Color(0.94, 0.015, 0.009)
	ruby.emission_enabled = true
	ruby.emission = Color(1.0, 0.008, 0.002)
	ruby.emission_energy_multiplier = 3.1
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = ruby
	for x in [-0.0344, 0.0344]:
		var eye := MeshInstance3D.new()
		eye.mesh = mesh
		eye.position = Vector3(x, 1.5774, 0.0615)
		eye.scale = EYE_DIMENSIONS
		_eyes.add_child(eye)
	hide()


func present(strength: float) -> void:
	visible = strength > 0.015
	if visible:
		_eyes.transform = _rig.get_bone_global_pose(_head) * _inverse_head_rest
		var reveal := lerpf(0.58, 1.0, strength)
		for eye: MeshInstance3D in _eyes.get_children():
			eye.scale = EYE_DIMENSIONS * reveal
