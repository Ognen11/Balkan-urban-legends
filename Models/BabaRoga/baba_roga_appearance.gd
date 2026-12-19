extends Node3D

@export_group("Creature Surface")
@export var detail_normal_strength := 0.85
@export var skin_scattering := 0.20
@export var milk_eye_emission := 0.17
@export var scattering_distance := 9.0
## Brightness of the strand hair (its shade comes from the mesh vertex colours).
@export var hair_tint := 1.0

var skin: StandardMaterial3D


const SkinNormals := preload("res://Models/BabaRoga/weathered_skin_normal.res")
const SkinRoughness := preload("res://Models/BabaRoga/weathered_skin_roughness.res")


func configure(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for index in mesh.mesh.get_surface_count():
			var base := mesh.get_active_material(index) as StandardMaterial3D
			if not base:
				continue
			var part := String(base.resource_name)
			match part:
				"WeatheredSkin":
					skin = base.duplicate() as StandardMaterial3D
					skin.albedo_color *= Color(0.94, 0.98, 0.90)
					skin.normal_enabled = true
					skin.normal_texture = SkinNormals
					skin.normal_scale = detail_normal_strength
					skin.roughness = 0.90
					skin.roughness_texture = SkinRoughness
					skin.subsurf_scatter_strength = skin_scattering
					skin.rim_enabled = true
					skin.rim = 0.32
					skin.rim_tint = 0.24
					mesh.set_surface_override_material(index, skin)
				"BabaRoga_Hair":
					# the strand shade is stored in the vertex colours of the hair mesh
					var hair := base.duplicate() as StandardMaterial3D
					hair.vertex_color_use_as_albedo = true
					hair.albedo_color = Color(hair_tint, hair_tint, hair_tint)
					hair.roughness = 0.62
					hair.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh.set_surface_override_material(index, hair)
				"CloudedEye", "Mouth Interior", "CreasesAndLips", "DriedLinen", "PeatWool":
					var material := base.duplicate() as StandardMaterial3D
					match part:
						"CloudedEye":
							material.emission_enabled = true
							material.emission = Color(0.51, 0.62, 0.63)
							material.emission_energy_multiplier = milk_eye_emission
						"Mouth Interior", "CreasesAndLips":
							material.roughness = 0.30
							material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
						"DriedLinen", "PeatWool":
							material.albedo_color *= Color(0.68, 0.71, 0.59)
					mesh.set_surface_override_material(index, material)


func update_lighting(distance: float, high_quality: bool) -> void:
	if skin:
		var desired := high_quality and distance < scattering_distance
		if skin.subsurf_scatter_enabled != desired:
			skin.subsurf_scatter_enabled = desired
