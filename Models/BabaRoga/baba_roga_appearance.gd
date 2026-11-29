extends Node3D

@export_group("Creature Surface")
## Adds one skinned attachment surface, within the same cutoff as the imported rig.
@export var horn_color := Color(0.67, 0.55, 0.42)
@export var horn_height := 0.43
@export var scarf_color := Color(0.24, 0.19, 0.145)
@export var detail_normal_strength := 0.62
@export var skin_scattering := 0.20
@export var milk_eye_emission := 0.17
@export var scattering_distance := 9.0

var skin: StandardMaterial3D
var rig: Skeleton3D


func configure(skeleton: Skeleton3D, model: Node3D, cutoff: float, margin: float) -> void:
	rig = skeleton
	_configure_materials(model)
	var anchor := BoneAttachment3D.new()
	anchor.name = "HornsOnHead"
	anchor.bone_name = "Head"
	rig.add_child(anchor)
	var horns := MeshInstance3D.new()
	horns.name = "HornSilhouette"
	horns.mesh = _horn_mesh()
	horns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horns.visibility_range_end = cutoff
	horns.visibility_range_end_margin = margin
	horns.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	anchor.add_child(horns)


func _configure_materials(model: Node3D) -> void:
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
							material.albedo_color *= Color(0.77, 0.81, 0.68)
					mesh.set_surface_override_material(index, material)


func update_lighting(distance: float, high_quality: bool) -> void:
	if skin:
		var desired := high_quality and distance < scattering_distance
		if skin.subsurf_scatter_enabled != desired:
			skin.subsurf_scatter_enabled = desired


func _horn_mesh() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bind := rig.get_bone_global_rest(rig.find_bone("Head")).affine_inverse()
	for side: float in [-1.0, 1.0]:
		var rings: Array[PackedVector3Array] = []
		for index in 6:
			var phase := float(index) / 5.0
			var center := Vector3(side * (0.113 + 0.168 * phase + 0.039 * sin(phase * PI)), 1.60 + horn_height * phase, 0.118 - 0.28 * phase * phase)
			var radius := lerpf(0.075, 0.002, phase)
			var ring := PackedVector3Array()
			for spoke in 8:
				var angle := TAU * spoke / 8.0
				ring.append(bind * (center + Vector3(cos(angle), 0.055 * sin(angle), sin(angle)) * radius))
			rings.append(ring)
		for index in rings.size() - 1:
			for spoke in 8:
				var next := (spoke + 1) % 8
				var color := horn_color.darkened(0.34 if spoke % 3 == 0 else 0.13).lerp(horn_color, index / 6.0)
				for point: Vector3 in [rings[index][spoke], rings[index + 1][spoke], rings[index][next],
					rings[index][next], rings[index + 1][spoke], rings[index + 1][next]]:
					builder.set_color(color)
					builder.add_vertex(point)
	_add_scarf(builder, bind)
	builder.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.78
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(material)
	return builder.commit()


func _add_scarf(builder: SurfaceTool, bind: Transform3D) -> void:
	# The uneven lower hem covers the horn roots while leaving the eyes and jaw exposed.
	for panel in 12:
		var a := _scarf_point(float(panel) / 12.0, false)
		var b := _scarf_point(float(panel + 1) / 12.0, false)
		var c := _scarf_point(float(panel) / 12.0, true)
		var d := _scarf_point(float(panel + 1) / 12.0, true)
		var cloth := scarf_color.lerp(Color(0.16, 0.21, 0.12), 0.29 if panel % 3 == 0 else 0.07)
		for point: Vector3 in [a, c, b, b, c, d]:
			builder.set_color(cloth)
			builder.add_vertex(bind * point)


func _scarf_point(fraction: float, hem: bool) -> Vector3:
	var angle := lerpf(-0.51, PI + 0.51, fraction)
	var wear := (0.018 * sin(fraction * 57.0) + 0.046 * sin(fraction * PI)) if hem else 0.0
	var radius := 0.179 if hem else 0.125
	return Vector3(cos(angle) * radius, (1.645 if hem else 1.775) - wear, 0.127 - sin(angle) * radius)
