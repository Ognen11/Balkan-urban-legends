@tool
extends EditorScenePostImport
## Runs when Godot imports serbian_dancing_lady_animated.glb. A glb cannot hold a face with two
## pictures, or say how her dress and hair are drawn.

const Face := preload("res://Models/SerbianDancingLady/lady_face.gd")
const FACE_SHADER := preload("res://Models/SerbianDancingLady/lady_face.gdshader")
const CLOTH_SHADER := preload("res://Models/SerbianDancingLady/lady_cloth.gdshader")
const SCREAMING := preload("res://Models/SerbianDancingLady/Lady_Face_Scream.png")


func _post_import(scene: Node) -> Object:
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			match material.resource_name:
				"Lady face":
					var face := ShaderMaterial.new()
					face.resource_name = material.resource_name
					face.shader = FACE_SHADER
					face.set_shader_parameter(&"calm", material.albedo_texture)
					face.set_shader_parameter(&"screaming", SCREAMING)
					face.set_shader_parameter(&"bumps", material.normal_texture)
					mesh.mesh.surface_set_material(surface, face)
					mesh.set_script(Face)
				"Lady dress":
					var cloth := ShaderMaterial.new()
					cloth.resource_name = material.resource_name
					cloth.shader = CLOTH_SHADER
					cloth.set_shader_parameter(&"cloth", material.albedo_texture)
					cloth.set_shader_parameter(&"weave", material.normal_texture)
					mesh.mesh.surface_set_material(surface, cloth)
				"Lady hair":
					material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					material.alpha_scissor_threshold = 0.38
					material.cull_mode = BaseMaterial3D.CULL_DISABLED
					# Thousands of thin cards cost a lot in every light's shadow, and streak her face.
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene
