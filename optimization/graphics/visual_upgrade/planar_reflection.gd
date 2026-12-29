extends Node
## Cheap planar reflection for the river.
##
## A second camera mirrored below the water draws ONLY what matters in the reflection: the firs,
## the log crossings and the sky, at a fraction of the resolution, with coarse mesh LODs, no lights,
## no shadows and no post effects. It is switched off completely unless water near the camera is
## on screen. The water shader projects the picture with the exact matrix it was drawn with, so
## it stays in place even when it is only refreshed every second frame.

const REFLECT_LAYER := 1 << 18          # render layer 19: "appears in water reflections"
const MAX_DISTANCE := 70.0              # metres from the bank at which the reflection fades out
const QUALITY := {1: [0.28, 2, 14.0, 260.0], 2: [0.42, 2, 8.0, 300.0]}  # scale, frames between updates, LOD px, far

var river: MeshInstance3D
var material: ShaderMaterial
var forest: Node3D
var quality := 0
var _viewport: SubViewport
var _camera: Camera3D
var _environment: Environment
var _frame := 0
var _strength := 0.0


func setup(scene: Node, river_node: MeshInstance3D) -> void:
	river = river_node
	forest = scene.get_node_or_null("FirForest")
	if forest:
		_mark(forest)
		# Distant firs are merged into HLOD cells during the first seconds of play.
		forest.child_entered_tree.connect(func(node: Node) -> void: _mark.call_deferred(node))
	for path in ["DeadTreeTrunkExample", "NorthLogCrossing"]:
		var log_node := scene.get_node_or_null(path)
		if log_node:
			_mark(log_node)


func _mark(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).layers |= REFLECT_LAYER
	for child in node.get_children(true):
		_mark(child)


func set_quality(level: int) -> void:
	quality = clampi(level, 0, 2)
	if quality == 0:
		_stop()
		if _viewport:
			_viewport.queue_free()
			_viewport = null
		set_process(false)
		return
	set_process(true)
	if _viewport == null:
		_create()
	_viewport.mesh_lod_threshold = QUALITY[quality][2]
	_camera.far = QUALITY[quality][3]


func _create() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "RiverReflection"
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.use_hdr_2d = true               # keep linear light, like the main picture before tone mapping
	_viewport.positional_shadow_atlas_size = 0
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.gui_disable_input = true
	_viewport.audio_listener_enable_3d = false
	_viewport.size = Vector2i(480, 270)
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.cull_mask = REFLECT_LAYER
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_camera)
	_camera.make_current()


## The mirrored camera uses the level's sky and fog without any of the screen-space effects.
func _refresh_environment(source: Environment) -> void:
	if source == null:
		return
	if _environment == null or _environment.sky != source.sky:
		_environment = source.duplicate()
		for effect in ["ssao_enabled", "ssil_enabled", "ssr_enabled", "sdfgi_enabled", "glow_enabled",
				"volumetric_fog_enabled", "adjustment_enabled"]:
			_environment.set(effect, false)
		_environment.adjustment_color_correction = null
		_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_environment.tonemap_exposure = 1.0
		_environment.tonemap_white = 1.0
		_camera.environment = _environment
	# These change at run time (dawn after the final ritual, fog setting).
	for property in ["ambient_light_color", "ambient_light_energy", "ambient_light_source", "fog_enabled",
			"fog_light_color", "fog_light_energy", "fog_density", "background_energy_multiplier"]:
		if _environment.get(property) != source.get(property):
			_environment.set(property, source.get(property))


func _stop() -> void:
	if _viewport and _viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _strength != 0.0:
		_strength = 0.0
		if material:
			material.set_shader_parameter(&"planar_strength", 0.0)


func _process(_delta: float) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null or material == null or not is_instance_valid(river) or not river.is_visible_in_tree():
		_stop()
		return
	var eye := view.get_global_transform_interpolated()
	var row: Vector3 = river._row_at(river.to_local(eye.origin).z)
	if not row.is_finite():
		_stop()
		return
	var surface := river.to_global(Vector3((row.x + row.y) * 0.5, row.z, river.to_local(eye.origin).z))
	var local_x := river.to_local(eye.origin).x
	var from_bank := maxf(maxf(row.x - local_x, local_x - row.y), 0.0)
	var strength := 1.0 - smoothstep(MAX_DISTANCE * 0.6, MAX_DISTANCE, from_bank)
	if strength <= 0.0 or eye.origin.y < surface.y + 0.05 or not _water_on_screen(view, eye.origin):
		_stop()
		return
	if not is_equal_approx(strength, _strength):
		_strength = strength
		material.set_shader_parameter(&"planar_strength", strength)
	_frame += 1
	var settings: Array = QUALITY[quality]
	if _frame % int(settings[1]) != 0:
		return
	var screen := Vector2(get_viewport().get_visible_rect().size)
	if get_viewport() is Window:
		screen = Vector2((get_viewport() as Window).size)
	var wanted := Vector2i((screen * float(settings[0])).max(Vector2(64, 36)))
	if _viewport.size != wanted:
		_viewport.size = wanted
	var world_environment := view.environment if view.environment else view.get_world_3d().environment
	_refresh_environment(world_environment)
	if _camera.attributes != view.attributes:
		_camera.attributes = view.attributes
	# Mirror position and view direction in the water plane. The basis stays right-handed, so faces
	# keep their winding; the projective lookup in the water shader takes care of the flip.
	var position := eye.origin
	position.y = 2.0 * surface.y - position.y
	var forward := -eye.basis.z
	var up := eye.basis.y
	forward.y = -forward.y
	up.y = -up.y
	_camera.fov = view.fov
	_camera.keep_aspect = view.keep_aspect
	_camera.near = maxf(view.near, 0.1)
	_camera.global_transform = Transform3D(Basis.looking_at(forward, -up), position)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var to_clip := _camera.get_camera_projection() * Projection(_camera.global_transform.affine_inverse())
	material.set_shader_parameter(&"planar_matrix", to_clip)
	material.set_shader_parameter(&"planar_texture", _viewport.get_texture())


## A few points along the channel around the camera are enough to know whether water can be seen.
func _water_on_screen(view: Camera3D, eye: Vector3) -> bool:
	var local := river.to_local(eye)
	for offset: float in [0.0, 12.0, -12.0, 30.0, -30.0, 60.0, -60.0, 100.0, -100.0]:
		var row: Vector3 = river._row_at(local.z + offset)
		if not row.is_finite():
			continue
		for x: float in [row.x + 1.0, (row.x + row.y) * 0.5, row.y - 1.0]:
			if view.is_position_in_frustum(river.to_global(Vector3(x, row.z, local.z + offset))):
				return true
	return absf(clampf(local.x, river._row_at(local.z).x, river._row_at(local.z).y) - local.x) < 4.0
