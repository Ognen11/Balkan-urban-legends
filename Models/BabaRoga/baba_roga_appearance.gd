extends Node3D

@export_group("Creature Surface")
@export var detail_normal_strength := 0.62
@export var skin_scattering := 0.20
@export var milk_eye_emission := 0.17
@export var scattering_distance := 9.0

var skin: StandardMaterial3D


func configure(model: Node3D) -> void:
	var skin_noise := FastNoiseLite.new()
	skin_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	skin_noise.frequency = 0.11
	skin_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var normal_map := NoiseTexture2D.new()
	normal_map.width = 128
	normal_map.height = 128
	normal_map.seamless = true
	normal_map.as_normal_map = true
	normal_map.bump_strength = 3.4
	normal_map.noise = skin_noise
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
					if not skin.normal_texture:
						skin.normal_enabled = true
						skin.normal_texture = normal_map
						skin.normal_scale = detail_normal_strength
					skin.subsurf_scatter_strength = skin_scattering
					skin.rim_enabled = true
					skin.rim = 0.32
					skin.rim_tint = 0.24
					mesh.set_surface_override_material(index, skin)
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
