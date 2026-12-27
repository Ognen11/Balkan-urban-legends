extends RefCounted
## The faint glow on whatever this game's own player can use or pick up right now.
## A target glows with all its meshes, unless it names other parts in glow_parts().

const GLOW := preload("res://Items/focus_glow.gdshader")
const GLOW_IN_DARK := preload("res://Items/focus_glow_dark.gdshader")
## Too big: a whole door or car lighting up looks painted, not lit.
const NEVER: Array[StringName] = [&"interactable_door", &"hiding_spot", &"party_exit"]
const FADE_IN := 0.18
const FADE_OUT := 0.25

var _target_id := 0
var _meshes: Array[MeshInstance3D] = []
var _material: ShaderMaterial
var _fade_in: Tween


func show_on(target: Node) -> void:
	var id := target.get_instance_id() if target else 0
	if id == _target_id:
		return
	_target_id = id
	var tree := Engine.get_main_loop() as SceneTree
	if _material:
		_fade_in.kill()
		var fade_out := tree.create_tween()
		fade_out.tween_method(_set_level.bind(_material), _material.get_shader_parameter("level"), 0.0, FADE_OUT)
		fade_out.tween_callback(_clear.bind(_meshes, _material))
		_material = null
	if not target:
		return
	_material = ShaderMaterial.new()
	_material.shader = GLOW
	_material.next_pass = ShaderMaterial.new()
	_material.next_pass.shader = GLOW_IN_DARK
	_set_level(0.0, _material)
	_meshes = meshes_of(target)
	for mesh in _meshes:
		mesh.material_overlay = _material
	_fade_in = tree.create_tween()
	_fade_in.tween_method(_set_level.bind(_material), 0.0, 1.0, FADE_IN)


static func meshes_of(target: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if NEVER.any(target.is_in_group):
		return meshes
	for part: Node in target.glow_parts() if target.has_method(&"glow_parts") else [target]:
		if part is MeshInstance3D:
			meshes.append(part)
		meshes.append_array(part.find_children("*", "MeshInstance3D", true, false))
	return meshes


static func _set_level(level: float, material: ShaderMaterial) -> void:
	material.set_shader_parameter("level", level)
	material.next_pass.set_shader_parameter("level", level)


# Untyped, because some of them may have left the game since.
static func _clear(meshes: Array, material: ShaderMaterial) -> void:
	for mesh in meshes:
		if is_instance_valid(mesh) and mesh.material_overlay == material:
			mesh.material_overlay = null
