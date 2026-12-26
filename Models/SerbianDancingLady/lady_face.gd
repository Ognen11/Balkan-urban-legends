extends MeshInstance3D
## Paints her face to match its shape: the clips open her mouth, and this fades the scream in with it.
## lady_import.gd puts it on her body mesh, so every copy of her has it.

const SNARL_JAW := 6.5
const SCREAM_JAW := 33.0

## The roof throw cutscene only moves her bones, so there the jaw decides the shape of the face.
var follow_jaw := false

@onready var _skeleton := get_parent() as Skeleton3D
@onready var _jaw := _skeleton.find_bone(&"Jaw")
@onready var _parts: Array[MeshInstance3D] = [self, get_node(^"../Mouth inside")]
@onready var _snarl := find_blend_shape_by_name(&"Snarl")
@onready var _scream := find_blend_shape_by_name(&"Scream")


func _process(_delta: float) -> void:
	if follow_jaw:
		var turned := _skeleton.get_bone_rest(_jaw).basis.get_rotation_quaternion().angle_to(_skeleton.get_bone_pose_rotation(_jaw))
		var shape := shape_for(rad_to_deg(turned))
		for part in _parts:
			part.set_blend_shape_value(part.find_blend_shape_by_name(&"Snarl"), shape.x)
			part.set_blend_shape_value(part.find_blend_shape_by_name(&"Scream"), shape.y)
	set_instance_shader_parameter(&"scream",
		clampf(get_blend_shape_value(_scream) + 0.6 * get_blend_shape_value(_snarl), 0.0, 1.0))


## How much of the snarl (x) and of the scream (y) goes with a jaw this many degrees open.
## tools/blender/roof_throw_cutscene.py has the same sum.
static func shape_for(degrees: float) -> Vector2:
	var snarl := clampf(degrees / SNARL_JAW, 0.0, 1.0) * (1.0 - smoothstep(10.0, 28.0, degrees))
	return Vector2(snarl, clampf((degrees - SNARL_JAW * snarl) / SCREAM_JAW, 0.0, 1.1))
