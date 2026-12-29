extends CanvasLayer
## Development performance overlay, toggled with F3.
## Available in debug/editor runs, or in release builds started with --perf-overlay.
## Text is refreshed 4 times per second, so the overlay itself costs next to nothing.

var settings: Node
var label: Label
var _accum := 0.0
var _frames := 0
var _frame_times := PackedFloat32Array()
var _rid: RID

static func is_allowed() -> bool:
	return OS.is_debug_build() or OS.get_cmdline_user_args().has("--perf-overlay") or OS.get_cmdline_args().has("--perf-overlay")

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.62)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(12, 12)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_font_override("font", SystemFont.new())
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)

func _process(delta: float) -> void:
	_frame_times.append(delta * 1000.0)
	if _frame_times.size() > 240:
		_frame_times = _frame_times.slice(_frame_times.size() - 240)
	_accum += delta
	if _accum < 0.25:
		return
	_accum = 0.0
	var times := Array(_frame_times)
	var avg := 0.0
	for t in times:
		avg += t
	avg /= maxf(1.0, times.size())
	times.sort()
	var worst: Array = times.slice(int(times.size() * 0.99), times.size())
	var worst_ms := 0.0
	for t in worst:
		worst_ms += t
	worst_ms /= maxf(1.0, worst.size())
	var vp := get_viewport()
	var lines := PackedStringArray()
	lines.append("FPS %d   avg %.1f   1%% low %.1f" % [Engine.get_frames_per_second(), 1000.0 / maxf(avg, 0.01), 1000.0 / maxf(worst_ms, 0.01)])
	lines.append("Frame %.2f ms   CPU render %.2f ms   GPU %.2f ms" % [avg,
		RenderingServer.viewport_get_measured_render_time_cpu(_rid) + RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_gpu(_rid)])
	lines.append("Process %.2f ms   Physics %.2f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	lines.append("Draw calls %d   Objects %d   Primitives %.2fM" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0])
	lines.append("RAM %d MB   VRAM %d MB (textures %d MB)   Nodes %d" % [
		int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	var preset := "?"
	if settings and "values" in settings:
		var idx := int(settings.values.get("quality_preset", -1))
		if idx >= 0 and idx < settings.PRESET_NAMES.size():
			preset = settings.PRESET_NAMES[idx]
	lines.append("Preset %s   3D scale %d%%   %s   LOD threshold %.1f px" % [preset, roundi(vp.scaling_3d_scale * 100.0),
		["Bilinear", "FSR 1.0", "FSR 2.2", "MetalFX", "MetalFX", "?"][clampi(vp.scaling_3d_mode, 0, 5)], vp.mesh_lod_threshold])
	var scene := get_tree().current_scene
	if scene:
		var grass := scene.get_node_or_null("ShortGrass")
		if grass and "chunks" in grass:
			lines.append("Grass chunks %d (queued %d)" % [grass.chunks.size(), grass.pending.size()])
		var forest := scene.get_node_or_null("FirForest")
		if forest and "active_batches" in forest:
			lines.append("Fir groves detailed %d   HLOD cells merged %d/%d" % [forest.active_batches.size(),
				int(forest.get("hlod_active_count")) if forest.get("hlod_active_count") != null else 0,
				forest.hlod_cells.size() if "hlod_cells" in forest else 0])
	if settings and settings.get("adaptive") != null:
		var a = settings.adaptive
		lines.append("Dynamic resolution target %d FPS (GPU %.1f / CPU %.1f ms)" % [a.target_fps, a.gpu_ms, a.cpu_ms])
	label.text = "\n".join(lines)
