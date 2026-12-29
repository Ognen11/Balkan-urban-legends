extends Node
## Before/after pictures and measured GPU cost of every part of the visual upgrade, on this PC.
##   Godot.exe --path . res://optimization/benchmark/visual_compare.tscn -- --out=<folder> [--config=<json>] [--level=<scene>]
## The optional JSON: {"presets": [3, 4], "frames": 90, "shots": [{"name","eye","look","fov","lamp"}], "cost": ["name", ...],
##                     "tunes": {"label": {"moon_light_energy": 0.5, "env_ambient_light_energy": 1.6, ...}}}
## Writes <name>_before.png, <name>_after.png, <name>_<tune>.png and cost.json. Saves nothing in the project.

var args := {}
var config := {}
var level: Node
var camera: Camera3D
var lamp: SpotLight3D
var settings: Node
var visuals: Node
var viewport_rid: RID
var out_dir := "user://visual_compare"
var report := {}
var player_hud: CanvasLayer
var title := "High"
var start_view := Transform3D()  # where the player starts, for shots with "eye": "player"


func _ready() -> void:
	Engine.set_meta(&"no_autodetect", true)
	for argument in OS.get_cmdline_user_args():
		var parts := String(argument).trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	out_dir = args.get("out", out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.has("config"):
		config = JSON.parse_string(FileAccess.get_file_as_string(args.config))
	# Never run away: a hard time limit.
	get_tree().create_timer(float(args.get("timeout", "360")), true, false, true).timeout.connect(func() -> void:
		push_warning("visual_compare: time limit reached")
		_write()
		get_tree().quit())
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _vector(value) -> Vector3:
	return Vector3(float(value[0]), float(value[1]) if value[1] != null else NAN, float(value[2]))


func _ground(x: float, z: float) -> float:
	var terrain := level.get_node_or_null("Terrain3D")
	var height := NAN
	if terrain and terrain.data:
		height = terrain.data.get_height(Vector3(x, 0.0, z))
	return 0.0 if is_nan(height) else height


func _run() -> void:
	level = load(args.get("level", "res://Drekavac.tscn")).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _frames(6)
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	for path in ["DrekavacCreature", "BabaRoga"]:
		var actor := level.get_node_or_null(path)
		if actor:
			actor.process_mode = Node.PROCESS_MODE_DISABLED
			actor.visible = false
	settings = player.get_node("SettingsMenu")
	visuals = settings.visuals
	if visuals == null:
		push_error("visual_compare: the visual upgrade exists only in the Drekavac level")
		get_tree().quit()
		return
	visuals.process_mode = Node.PROCESS_MODE_ALWAYS
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer.name != "Vignette":
			layer.visible = false
	camera = Camera3D.new()
	camera.cull_mask = player.camera.cull_mask
	camera.attributes = player.camera.attributes
	camera.near = player.camera.near
	camera.far = 4000.0
	level.add_child(camera)
	camera.make_current()
	player.get_node("Caretaker").visible = false
	var terrain := level.get_node_or_null("Terrain3D")
	if terrain:
		terrain.set_camera(camera)
	# The player's flashlight in its far mode, held by the test camera.
	var beam := player.get("flashlight") as SpotLight3D
	lamp = SpotLight3D.new()
	lamp.light_color = beam.light_color
	lamp.light_energy = 4.5
	lamp.light_intensity_lumens = 1000.0 * player.flashlight_intensity_scale
	lamp.spot_range = 28.0
	lamp.spot_angle = 32.0
	lamp.shadow_enabled = true
	lamp.add_to_group(&"player_flashlight")
	camera.add_child(lamp)
	lamp.position = Vector3(0.22, -0.24, -0.1)
	start_view = player.camera.global_transform
	player_hud = player.get_node("HealthHUD")
	report.adapter = RenderingServer.get_video_adapter_name()
	report.saved_values = settings.values.duplicate()
	report.window = str(get_window().size)
	viewport_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	report.presets = {}
	for preset: int in config.get("presets", [3]):
		var values: Dictionary = settings.values.duplicate()
		values.merge(settings.QUALITY_PRESETS[preset], true)
		values.quality_preset = preset
		values.vsync = false
		values.fps_limit = 0
		values.show_fps = false
		values.hud = false
		settings._apply(values, false)
		title = settings.PRESET_NAMES[preset]
		report.shots = {}
		var only: Array = config.get("only", {}).get(title, [])
		for shot in config.get("shots", []):
			if only.is_empty() or only.has(shot.name):
				await _shot(shot, values)
		report.presets[title] = report.shots
	report.erase("shots")
	_write()
	get_tree().quit()


func _shot(shot: Dictionary, values: Dictionary) -> void:
	get_window().title = "Visual test: %s %s (closes by itself)" % [title, shot.name]
	var eye := start_view.origin if shot.eye is String else _vector(shot.eye)
	if is_nan(eye.y):
		eye.y = _ground(eye.x, eye.z) + 1.65
	var look := eye - start_view.basis.z * 8.0 if shot.eye is String else _vector(shot.look)
	if is_nan(look.y):
		look.y = _ground(look.x, look.z) + 0.8
	camera.fov = float(shot.get("fov", 75.0))
	camera.global_position = eye
	camera.look_at(look, Vector3.UP)
	camera.reset_physics_interpolation()
	lamp.visible = bool(shot.get("lamp", true))
	visuals.bypass(values)
	await _frames(int(shot.get("warm", 150)))
	if player_hud:
		player_hud.visible = false
	var result := {"eye": str(eye), "before": await _measure()}
	await _save(shot.name + "_before")
	if config.get("cost", []).has(title + "/" + shot.name):
		result.cost = await _costs(values)
	_leave_bypass(values)
	await _frames(60)
	result.after = await _measure()
	await _save(shot.name + "_after")
	var tunes: Dictionary = config.get("tunes", {})
	for label: String in tunes:
		_tune(tunes[label])
		await _frames(40)
		await _save("%s_%s" % [shot.name, label])
	report.shots[shot.name] = result


## bypass() also stops things that belong to game_settings.gd or to the node itself: undo those too.
func _leave_bypass(values: Dictionary) -> void:
	settings._apply(values, false)
	if visuals.needles:
		visuals.needles.process_mode = Node.PROCESS_MODE_INHERIT


## Cost of each effect: everything is on, then one part is switched off and on again in short turns.
## The turns are close together, so changes in GPU clock speed hit both sides equally.
func _costs(values: Dictionary) -> Dictionary:
	var result := {}
	_leave_bypass(values)
	await _frames(60)
	for part: String in config.get("parts", ["nothing", "moon", "moon_shadow", "volumetric", "glow", "grade", "vignette", "reflection",
			"particles", "lamp_pattern", "lamp_shadow", "ssao", "ssao_tuning", "ssao_medium", "skin", "foliage"]):
		var on: Array[float] = []
		var off: Array[float] = []
		for turn in int(config.get("turns", 5)):
			_switch(part, true, values)
			await _collect(on)
			_switch(part, false, values)
			await _collect(off)
		_switch(part, true, values)
		on.sort()
		off.sort()
		result[part] = snappedf(on[on.size() / 2] - off[off.size() / 2], 0.01)
	return result


func _collect(into: Array[float]) -> void:
	await _frames(int(config.get("settle", 6)))
	for i in int(config.get("samples", 16)):
		await get_tree().process_frame
		into.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid) + _mirror_time(true))


func _switch(part: String, on: bool, values: Dictionary) -> void:
	var environment: Environment = level.get_world_3d().environment
	match part:
		"firs_new_system":  # off = the way it was: one MultiMesh per grove with the old meshes
			_old_firs(not on)
		"firs_near":
			for batch in level.get_node("FirForest").batches:
				if "trees" in batch:
					for tree in batch.trees:
						if tree.is_valid():
							RenderingServer.instance_set_visible(tree, on)
				elif batch.detail_count > 0:
					RenderingServer.instance_set_visible(batch.detailed.get_instance(), on)
		"firs_far":
			for grove in level.get_node("FirForest").get_children(true):
				for node in [grove] + grove.get_children():
					if node is MultiMeshInstance3D and (node.name.begins_with("Distant") or node.name.begins_with("Hlod")) and node.is_visible_in_tree():
						RenderingServer.instance_set_visible(node.get_instance(), on)
		"grass":
			level.get_node("ShortGrass").visible = on
		"plants":
			level.get_node("ForestVegetation").visible = on
		"rocks":
			level.get_node("RockScatter").visible = on
		"village":
			level.get_node("Campside").visible = on
		"palace":
			level.get_node("PalaceRuins").visible = on
		"mountain":
			level.get_node("DrekavacMountainRitual").visible = on
		"terrain":
			level.get_node("Terrain3D").visible = on
		"terrain_tessellation":
			level.get_node("Terrain3D").tessellation_level = 2 if on else 0
		"river":
			level.get_node("River").visible = on
		"sky":
			environment.background_mode = Environment.BG_SKY if on else Environment.BG_COLOR
		"msaa":
			get_viewport().msaa_3d = int(values.msaa) if on else 0
		"msaa_2x":
			get_viewport().msaa_3d = int(values.msaa) if on else 1
		"dof":
			camera.attributes.dof_blur_far_enabled = on
		"aniso":
			get_viewport().anisotropic_filtering_level = Viewport.ANISOTROPY_16X if on else Viewport.ANISOTROPY_4X
		"moon":
			if visuals.moon:
				visuals.moon.visible = on
		"moon_shadow":
			if visuals.moon:
				visuals.moon.shadow_enabled = on
		"volumetric":
			environment.volumetric_fog_enabled = on
		"glow":
			environment.glow_enabled = on
		"grade":
			environment.adjustment_color_correction = visuals._lut if on else null
		"vignette":
			visuals.vignette.visible = on
		"reflection":
			if visuals.reflection:
				visuals.reflection.set_quality(int(values.planar_reflections) if on else 0)
		"particles":
			visuals.motes.visible = on
			if visuals.needles:
				visuals.needles.visible = on
		"lamp_pattern":
			lamp.light_projector = visuals._cookie if on else null
		"lamp_shadow":
			lamp.shadow_enabled = on
		"ssao":
			environment.ssao_enabled = on
		"sdfgi":
			environment.sdfgi_enabled = on
		"ssr":
			environment.ssr_enabled = on
		"ssil":
			environment.ssil_enabled = on
		"ssao_tuning":
			environment.ssao_radius = 1.3 if on else 1.0
			environment.ssao_intensity = 2.4 if on else 2.0
		"ssao_medium":
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if on else RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 30.0, 80.0)
		"skin":
			visuals._set_skin(on)
		"foliage":
			for material: BaseMaterial3D in visuals._foliage:
				material.backlight_enabled = on


func _tune(values: Dictionary) -> void:
	var environment: Environment = level.get_world_3d().environment
	for key: String in values:
		var value = values[key]
		var target: Object = null
		if key.begins_with("env_"):
			target = environment
		elif key.begins_with("moon_"):
			target = visuals.moon
		elif key.begins_with("lamp_"):
			target = lamp
		elif key == "grade":
			visuals._lut = visuals._build_lut((visuals.GRADE as Dictionary).merged(value, true))
			environment.adjustment_color_correction = visuals._lut
		if target:
			target.set(key.substr(key.find("_") + 1), Color(value[0], value[1], value[2]) if value is Array else value)


func _measure() -> Dictionary:
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var frame: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in int(config.get("frames", 90)):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid) + _mirror_time(true))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid) + RenderingServer.get_frame_setup_time_cpu() + _mirror_time(false))
	for list: Array[float] in [gpu, cpu, frame]:
		list.sort()
	return {"gpu": snappedf(gpu[gpu.size() / 2], 0.001), "cpu": snappedf(cpu[cpu.size() / 2], 0.001),
		"frame": snappedf(frame[frame.size() / 2], 0.001), "frame_p95": snappedf(frame[int(frame.size() * 0.95)], 0.001),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"mtris": snappedf(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0, 0.01)}


func _mirror_time(gpu: bool) -> float:
	var mirror: SubViewport = visuals.reflection._viewport if visuals.reflection else null
	if mirror == null or not is_instance_valid(mirror):
		return 0.0
	var rid := mirror.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	return RenderingServer.viewport_get_measured_render_time_gpu(rid) if gpu else RenderingServer.viewport_get_measured_render_time_cpu(rid)


func _save(picture: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, title, picture])
	print("SAVED ", title, " ", picture)


func _write() -> void:
	var file := FileAccess.open(out_dir + "/cost.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()


var _old_nodes: Array[Node] = []
var _old_meshes := {}

## The forest as it was before 2026-12-28, for a direct on/off comparison in the same picture.
## Needs `old_firs` in the config: the folder that holds the original fir_*_wide.res files.
func _old_firs(enable: bool) -> void:
	for node in _old_nodes:
		node.free()
	_old_nodes.clear()
	var forest := level.get_node("FirForest")
	for batch in forest.batches:
		if batch.detail_count == 0:
			continue
		for tree in batch.trees:
			if tree.is_valid():
				RenderingServer.instance_set_visible(tree, not enable)
		if not enable:
			continue
		var mesh: Mesh = batch.original_detailed.mesh
		if not _old_meshes.has(mesh):
			var old := ResourceLoader.load(String(config.old_firs).path_join(mesh.resource_path.get_file()), "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
			for s in old.get_surface_count():
				old.surface_set_material(s, mesh.surface_get_material(s))
			_old_meshes[mesh] = old
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _old_meshes[mesh]
		multimesh.instance_count = batch.detail_count
		var slot := 0
		for index in batch.transforms.size():
			if batch.uses_detail[index]:
				multimesh.set_instance_transform(slot, batch.transforms[index])
				slot += 1
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.layers = batch.detailed.layers
		node.cast_shadow = batch.detailed.cast_shadow
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		batch.detailed.get_parent().add_child(node)
		node.global_transform = batch.detailed.global_transform
		_old_nodes.append(node)
