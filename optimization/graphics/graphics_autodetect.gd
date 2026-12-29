extends RefCounted
## Picks a starting graphics preset from a short in-game measurement (about 3 seconds) plus the
## adapter information the engine reports. It never assumes a GPU is weak or strong from its
## name alone; adapter info is only shown in the result and used to cap Ultra when the system
## has little memory. The player can change everything afterwards.

const WARMUP_FRAMES := 90
const SAMPLE_FRAMES := 150

static func run(settings: Node, silent: bool) -> void:
	var tree := settings.get_tree()
	var viewport := settings.get_viewport()
	var rid := viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	if not silent and settings.status:
		settings.status.text = "Measuring this computer… keep the game running for a few seconds."
	# Measure with the High preset at full scale so the result is comparable between computers.
	var saved: Dictionary = settings.values.duplicate()
	var probe: Dictionary = saved.duplicate()
	probe.merge(settings.QUALITY_PRESETS[3], true)
	probe.dynamic_resolution = false
	probe.vsync = false
	probe.fps_limit = 0
	settings._apply(probe, false)
	for i in WARMUP_FRAMES:
		await tree.process_frame
		if not is_instance_valid(settings):
			return  # the level was left while measuring
	var gpu := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	var frame := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for i in SAMPLE_FRAMES:
		await tree.process_frame
		if not is_instance_valid(settings):
			return  # the level was left while measuring
		var now := Time.get_ticks_usec()
		if not tree.paused:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
			frame.append((now - last) / 1000.0)
		last = now
	settings._apply(saved, false)
	if gpu.size() < 30:
		return
	var g := _percentile(gpu, 0.75)
	var c := _percentile(cpu, 0.75)
	var cost := maxf(g, c)
	if g <= 0.01:
		# The driver reported no GPU timings: fall back to the measured frame time.
		cost = _percentile(frame, 0.75)
		if DisplayServer.get_name() == "headless":
			return
	var index := 0
	if cost <= 7.5:
		index = 4
	elif cost <= 13.0:
		index = 3
	elif cost <= 20.0:
		index = 2
	elif cost <= 30.0:
		index = 1
	var memory: Dictionary = OS.get_memory_info()
	var ram_gb := float(memory.get("physical", 0)) / 1073741824.0
	if index == 4 and ram_gb > 0.0 and ram_gb < 12.0:
		index = 3
	# If the CPU is the limit, a lower preset does not help much; stay one step higher.
	if c > g * 1.15 and index < 3:
		index += 1
	var adapter := RenderingServer.get_video_adapter_name()
	var message := "Auto-detect: %s preset selected (GPU %.1f ms, CPU %.1f ms at High on %s)." % [
		settings.PRESET_NAMES[index], g, c, adapter]
	print(message)
	settings.apply_preset_index(index, message)

static func _percentile(values: PackedFloat32Array, p: float) -> float:
	var a := Array(values)
	a.sort()
	return a[clampi(int(a.size() * p), 0, a.size() - 1)]
