@tool
extends EditorScenePostImport
## Puts back what Godot drops from the glb: the vertex colours (tooth ivory, muscle shading) and the
## specular levels. Without them the teeth are white, the coat is one flat tone and the skin looks like rubber.

const FUR := preload("res://Models/Karakundzula/karakundzula_fur.gdshader")


func _post_import(scene: Node) -> Object:
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var material: StandardMaterial3D = mesh.mesh.surface_get_material(0)
		material.vertex_color_use_as_albedo = mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0
		if mesh.name == "KK_Body":
			material.metallic_specular = 0.4
		if mesh.name == "KK_FurCards":
			var fur := ShaderMaterial.new()
			fur.shader = FUR
			fur.set_shader_parameter(&"strands", material.albedo_texture)
			mesh.mesh.surface_set_material(0, fur)
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene
