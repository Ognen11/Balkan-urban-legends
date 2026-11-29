extends Node3D

const GATE_CREAK := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")

@export_group("Atmosphere")
## The standard outdoor preset renders 3D below native resolution. HUD stays native.
@export_range(0.6, 1.0, 0.01) var outdoor_render_scale_cap := 0.86
@export var close_parallax_distance := 11.0
@export var scene_update_interval := 0.10
@export var first_flight_after := 58.0

@export_group("Scene Nodes")
@export var door_mesh: MeshInstance3D
@export var entrance_stone_mesh: MeshInstance3D
@export var lantern_holder: Node3D
@export var porch_light: OmniLight3D
@export var moonlight: DirectionalLight3D
@export var ground_fog: FogVolume
@export var drifting_leaves: CPUParticles3D
@export var gate: Node3D
@export var flier: Node3D
@export var left_wing: Node3D
@export var right_wing: Node3D

@onready var level: Node3D = get_parent().get_parent() as Node3D
@onready var terrain := level.get_node("Terrain3D") as Terrain3D
@onready var player := level.get_node("CharacterBody3D") as CharacterBody3D
var rng := RandomNumberGenerator.new()
var close_parallax_materials: Dictionary[MeshInstance3D, BaseMaterial3D] = {}
var depth_attributes := CameraAttributesPractical.new()
var elapsed := 0.0
var next_update := 0.0
var motion_noise := FastNoiseLite.new()
var gate_creaked := false
var flight_left := 0.0
var next_flight := 0.0
var requested_render_scale := 1.0
var lantern_rest := 0.0
var porch_energy := 0.0
var moon_energy := 0.0
var moon_shadows := false
var fog_enabled := false
var flight_origin := Vector3.ZERO
var wing_rest := Vector2.ZERO


func _ready() -> void:
	rng.seed = 1901
	next_flight = first_flight_after
	motion_noise.frequency = 0.70
	depth_attributes.dof_blur_far_distance = 42.0
	depth_attributes.dof_blur_far_transition = 55.0
	depth_attributes.dof_blur_amount = 0.08
	if lantern_holder:
		lantern_rest = lantern_holder.rotation.z
	if porch_light:
		porch_energy = porch_light.light_energy
	if moonlight:
		moon_energy = moonlight.light_energy
		moon_shadows = moonlight.shadow_enabled
		moonlight.shadow_enabled = false
	if ground_fog:
		fog_enabled = ground_fog.visible
	if flier:
		flight_origin = flier.position
		flier.hide()
	if left_wing:
		wing_rest.x = left_wing.rotation.z
	if right_wing:
		wing_rest.y = right_wing.rotation.z
	for surface: MeshInstance3D in [door_mesh, entrance_stone_mesh]:
		if not surface:
			continue
		var authored := surface.material_override as BaseMaterial3D
		if authored and authored.heightmap_enabled and authored.heightmap_texture and not authored.uv1_triplanar:
			# The stone render batch shares this copy, so toggling it affects the rendered surface.
			var material := authored.duplicate() as BaseMaterial3D
			material.heightmap_enabled = false
			surface.material_override = material
			close_parallax_materials[surface] = material
	_batch_static_props()
	for collection: Node in get_tree().get_nodes_in_group("yard_scatter_source"):
		if collection is Node3D and is_ancestor_of(collection):
			_batch_scatter(collection)


func _batch_static_props() -> void:
	var batches := {}
	for source in get_tree().get_nodes_in_group("yard_static_source"):
		if source is not MeshInstance3D or not is_ancestor_of(source) or not _can_batch(source):
			continue
		if source.mesh.get_surface_count() != 1 or source.get_active_material(0) == null:
			continue
		var settings := _render_settings(source)
		if not batches.has(settings):
			batches[settings] = {}
		var surfaces: Dictionary = batches[settings]
		var material: Material = source.get_active_material(0)
		if not surfaces.has(material):
			var builder := SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			surfaces[material] = builder
		surfaces[material].append_from(source.mesh, 0, global_transform.affine_inverse() * source.global_transform)
		source.hide()
	for settings: Array in batches:
		var combined := ArrayMesh.new()
		for material: Material in batches[settings]:
			var builder: SurfaceTool = batches[settings][material]
			builder.set_material(material)
			builder.commit(combined)
		var batch := MeshInstance3D.new()
		batch.name = "YardStaticDressing"
		batch.mesh = combined
		_apply_render_settings(batch, settings)
		add_child(batch, true)


func _batch_scatter(collection: Node3D) -> void:
	var batches := {}
	# The scene stores each placement. The renderer groups only compatible, visible source meshes.
	for source: MeshInstance3D in collection.find_children("*", "MeshInstance3D", true, false):
		if not _can_batch(source):
			continue
		var settings := _render_settings(source)
		var key := [source.mesh, source.material_override, settings]
		if not batches.has(key):
			batches[key] = []
		batches[key].append(collection.global_transform.affine_inverse() * source.global_transform)
		source.hide()
	for key: Array in batches:
		var transforms: Array = batches[key]
		var data := MultiMesh.new()
		data.transform_format = MultiMesh.TRANSFORM_3D
		data.mesh = key[0]
		data.instance_count = transforms.size()
		for index in transforms.size():
			data.set_instance_transform(index, transforms[index])
		var batch := MultiMeshInstance3D.new()
		batch.name = "RenderBatch"
		batch.multimesh = data
		batch.material_override = key[1]
		_apply_render_settings(batch, key[2])
		collection.add_child(batch, true)


func _can_batch(source: MeshInstance3D) -> bool:
	if not source.mesh or not source.is_visible_in_tree() or source.get_script() or source.get_child_count() > 0:
		return false
	# Leave individually customized renderers intact when a shared draw cannot carry their settings.
	if source.material_overlay or not source.visibility_parent.is_empty() or source.custom_aabb != AABB() or source.transparency > 0.0:
		return false
	for index in source.mesh.get_surface_count():
		if source.get_surface_override_material(index):
			return false
	return true


func _render_settings(source: GeometryInstance3D) -> Array:
	return [source.cast_shadow, source.layers, source.gi_mode, source.lod_bias, source.extra_cull_margin,
		source.visibility_range_begin, source.visibility_range_begin_margin,
		source.visibility_range_end, source.visibility_range_end_margin, source.visibility_range_fade_mode]


func _apply_render_settings(batch: GeometryInstance3D, settings: Array) -> void:
	batch.cast_shadow = settings[0]
	batch.layers = settings[1]
	batch.gi_mode = settings[2]
	batch.lod_bias = settings[3]
	batch.extra_cull_margin = settings[4]
	batch.visibility_range_begin = settings[5]
	batch.visibility_range_begin_margin = settings[6]
	batch.visibility_range_end = settings[7]
	batch.visibility_range_end_margin = settings[8]
	batch.visibility_range_fade_mode = settings[9]


func _on_ground(point: Vector3, upward := 0.0) -> Vector3:
	var y := terrain.get_data().get_height(to_global(point))
	if is_finite(y):
		point.y = y - global_position.y + upward
	return point


func _path_x(distance: float) -> float:
	# Keep the worn part of the track in the gate; bends start in the woods.
	return 6.12 + sin(distance * 0.19) * smoothstep(10.0, 20.0, distance) * 3.2 + distance * 0.035


func _process(delta: float) -> void:
	elapsed += delta
	if flight_left > 0.0 and flier:
		flight_left -= delta
		if flight_left <= 0.0:
			flier.hide()
		else:
			flier.position += Vector3(5.9, 0.37 + sin(elapsed * 4.0) * 0.36, -0.92) * delta
			var amplitude := sin(elapsed * 21.0) * 0.48
			if left_wing:
				left_wing.rotation.z = wing_rest.x + amplitude
			if right_wing:
				right_wing.rotation.z = wing_rest.y - amplitude
	next_update -= delta
	if next_update > 0.0:
		return
	next_update = scene_update_interval
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var position_ := to_local(camera.global_position)
	var near := position_.distance_squared_to(Vector3(8,2,11)) < 38.0 * 38.0
	var outside := position_.z >= 8.01 or position_.z < -4.03 or position_.x < 3.94 or position_.x > 16.06 or position_.y > 9.0
	var environment: Environment = level.environment
	var high := environment.volumetric_fog_enabled
	var viewport := get_viewport()
	requested_render_scale = clampf(float(level.settings.values.get("render_scale", 100)) * 0.01, 0.5, 1.0)
	var render_scale := minf(requested_render_scale, outdoor_render_scale_cap) if outside and not high else requested_render_scale
	if not is_equal_approx(viewport.scaling_3d_scale, render_scale):
		viewport.scaling_3d_scale = render_scale
	var ambient_occlusion: bool = level.settings.values.get("ssao", true)
	var use_ssao := ambient_occlusion and (high or not outside)
	if environment.ssao_enabled != use_ssao:
		environment.ssao_enabled = use_ssao
	if ground_fog:
		ground_fog.visible = fog_enabled and high and near
	if moonlight:
		moonlight.shadow_enabled = moon_shadows and high and outside and near and level.settings.values.get("shadows", true)
		moonlight.light_energy = moon_energy if outside else moon_energy * 0.35
	if drifting_leaves:
		drifting_leaves.emitting = near and outside and level.settings.values.get("particles", 1) > 0
	if camera == player.camera:
		if camera.attributes == null and high and outside:
			depth_attributes.dof_blur_far_enabled = true
			camera.attributes = depth_attributes
		elif camera.attributes == depth_attributes and (not high or not outside):
			camera.attributes = null
	var parallax_range_squared := close_parallax_distance * close_parallax_distance
	for surface: MeshInstance3D in close_parallax_materials:
		var material: BaseMaterial3D = close_parallax_materials[surface]
		var in_range := camera.global_position.distance_squared_to(surface.global_position) < parallax_range_squared
		if material.heightmap_enabled != in_range:
			material.heightmap_enabled = in_range
	if near:
		var sway := motion_noise.get_noise_1d(elapsed * 1.6)
		if lantern_holder:
			lantern_holder.rotation.z = lantern_rest + 0.045 * sway
		if porch_light:
			porch_light.light_energy = porch_energy * (0.92 + sway * 0.13)
		if gate and gate.is_visible_in_tree() and not gate_creaked and camera == player.camera:
			if camera.global_position.distance_squared_to(gate.global_position + Vector3.UP) < 4.6 * 4.6:
				gate_creaked = true
				level.audio.play_at(GATE_CREAK, gate.to_global(Vector3.UP * 0.66), &"Ambience", -24.0, 11.0, 0.63)
		if outside and flier and elapsed >= next_flight and flight_left <= 0.0:
			next_flight = elapsed + rng.randf_range(71.0, 113.0)
			flier.position = flight_origin
			flier.show()
			flight_left = 5.6


func _exit_tree() -> void:
	var viewport := get_viewport()
	if viewport:
		viewport.scaling_3d_scale = requested_render_scale
