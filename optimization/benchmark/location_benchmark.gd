extends Node
## Repeatable location benchmark for the Drekavac level.
## Run from a terminal (works in exported/release builds too):
##   Godot.exe --path . res://optimization/benchmark/location_benchmark.tscn -- --preset=High --frames=300
## Options: --preset=Potato|Low|Medium|High|Ultra|current  --frames=N  --warmup=N  --shots
##          --only=forest,village  --out=user://benchmarks  --quit
## Writes <out>/benchmark_<preset>_<timestamp>.json (+ .png screenshots with --shots).
## The player is frozen and the Drekavac creature is paused so every run sees the same frames.

const LEVEL := "res://Drekavac.tscn"
const PALACE_ORIGIN := Vector3(410, 7.342, -375)
const PALACE_YAW := deg_to_rad(-30.0)

# name, eye position (x/z world, y is found on the ground unless use_y), look target, use_y, palace-local
var locations := [
	{"name":"forest_dense", "pos":Vector3(-60, 0, -100), "look":Vector3(-40, 0, -120)},
	{"name":"forest_river_start", "pos":Vector3(72.4, 0, 6.4), "look":Vector3(100, 0, -10)},
	{"name":"grass_meadow", "pos":Vector3(150, 0, -60), "look":Vector3(190, 0, -45)},
	{"name":"village_overview", "pos":Vector3(170, 0, -20), "look":Vector3(210, 0, -39)},
	{"name":"drekavac_camp_firepit", "pos":Vector3(206, 0, -33), "look":Vector3(213, 0, -44)},
	{"name":"village_interior_west_house", "pos":Vector3(200.1, 0, -42.5), "look":Vector3(196, 0, -44), "inside":true},
	{"name":"church_interior", "pos":Vector3(217.6, 0, -44.1), "look":Vector3(222, 0, -50), "inside":true},
	{"name":"palace_approach", "local":Vector3(0, 0, 45), "look_local":Vector3(0, 6, 0)},
	{"name":"palace_courtyard", "local":Vector3(0, 0, 8), "look_local":Vector3(0, 6, -14)},
	{"name":"palace_throne_hall", "local":Vector3(0, 6.6, -10), "look_local":Vector3(-4.5, 5, -22.5), "inside":true},
	{"name":"palace_vault", "local":Vector3(-20.6, 2.65, -17.0), "look_local":Vector3(-25.5, 2.0, -22.5), "inside":true},
	{"name":"palace_from_forest", "local":Vector3(-60, 0, 70), "look_local":Vector3(0, 8, 0)},
	# Drekavac mountain (final chapter), Dec 2026
	{"name":"mountain_base", "pos":Vector3(-62, 0, -196), "look":Vector3(-80, 2, -212)},
	{"name":"mountain_path", "pos":Vector3(-190, 0, -330), "look":Vector3(-215, 10, -370)},
	{"name":"mountain_shelter", "pos":Vector3(-236, 0, -388), "look":Vector3(-240, 0, -398)},
	{"name":"mountain_passage", "pos":Vector3(-243, 0, -569), "look":Vector3(-270, 13, -602)},
	{"name":"mountain_sanctuary", "pos":Vector3(-300, 0, -638), "look":Vector3(-325, 0, -672)},
	{"name":"mountain_viewpoint", "pos":Vector3(-305, 0, -640), "look":Vector3(100, -130, -300)},
	{"name":"mountain_over_forest", "pos":Vector3(-385, 0, -745), "look":Vector3(150, -150, -100)},
]

var args := {}
var level: Node
var camera: Camera3D
var results := []
var out_dir := "user://benchmarks"

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var parts := s.split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"

func _ready() -> void:
	Engine.set_meta(&"no_autodetect", true)
	_parse_args()
	out_dir = args.get("out", out_dir)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ground(x: float, z: float, from_y: float = 400.0) -> float:
	var terrain := level.get_node_or_null("Terrain3D")
	var h := NAN
	if terrain and terrain.data:
		h = terrain.data.get_height(Vector3(x, 0, z))
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -200, z))
	var hit: Dictionary = space.intersect_ray(q)
	if hit and (is_nan(h) or hit.position.y > h - 0.05):
		return hit.position.y
	return 0.0 if is_nan(h) else h

func _terrain_h(x: float, z: float) -> float:
	var terrain := level.get_node_or_null("Terrain3D")
	if terrain and terrain.data:
		var h: float = terrain.data.get_height(Vector3(x, 0, z))
		if not is_nan(h):
			return h
	return 0.0

func _palace(p: Vector3) -> Vector3:
	return PALACE_ORIGIN + p.rotated(Vector3.UP, PALACE_YAW)

func _resolve(loc: Dictionary) -> Array:
	var eye: Vector3
	var look: Vector3
	if loc.has("local"):
		var l: Vector3 = loc.local
		var w := _palace(Vector3(l.x, 0, l.z))
		if l.y > 0.0:
			var probe := _palace(l)
			eye = Vector3(w.x, _ground(w.x, w.z, probe.y + 0.5) + 1.65, w.z)
		else:
			eye = Vector3(w.x, _ground(w.x, w.z) + 1.65, w.z)
		look = _palace(loc.look_local)
	else:
		var p: Vector3 = loc.pos
		var from_y := 400.0
		if loc.get("inside", false):
			from_y = _terrain_h(p.x, p.z) + 2.2
		eye = Vector3(p.x, _ground(p.x, p.z, from_y) + 1.65, p.z)
		var t: Vector3 = loc.look
		look = Vector3(t.x, eye.y - 0.3, t.z)
	return [eye, look]

func _settings_node() -> Node:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n.get_script() and String(n.get_script().resource_path).ends_with("game_settings.gd"):
			return n
	return null

func _apply_preset(name: String) -> void:
	var s := _settings_node()
	if s == null or name == "current":
		return
	var idx: int = s.PRESET_NAMES.find(name)
	if idx < 0:
		push_warning("Unknown preset " + name)
		return
	var v: Dictionary = s.values.duplicate()
	v.merge(s.QUALITY_PRESETS[idx], true)
	v.quality_preset = idx
	v.vsync = false
	v.fps_limit = 0
	v.show_fps = false
	s.values = v
	s._apply(v, false)

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	level = load(LEVEL).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var load_ms := Time.get_ticks_msec() - t0
	await _frames(5)
	# Freeze gameplay actors so frames are comparable.
	for path in ["CharacterBody3D", "DrekavacCreature"]:
		var n := level.get_node_or_null(path)
		if n:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if n is Node3D and path == "DrekavacCreature":
				n.visible = false
	camera = Camera3D.new()
	camera.fov = 75.0
	camera.far = 4000.0
	var player_cam: Camera3D = level.get_node("CharacterBody3D").get("camera")
	if player_cam:
		camera.fov = player_cam.fov
		camera.attributes = player_cam.attributes
		camera.far = player_cam.far
		camera.near = player_cam.near
	level.add_child(camera)
	camera.make_current()
	# Carry the player's flashlight (far-range mode) so its shadow cost is part of every sample.
	var beam := level.get_node_or_null("CharacterBody3D/Caretaker/FlashlightMount/Flashlight/Beam") as SpotLight3D
	if beam and not args.has("no_flashlight"):
		var lamp := SpotLight3D.new()
		lamp.light_color = beam.light_color
		lamp.spot_angle = beam.spot_angle
		lamp.shadow_enabled = true
		lamp.light_energy = 4.5
		lamp.spot_range = 28.0
		camera.add_child(lamp)
		lamp.transform = Transform3D(Basis(), Vector3(0.25, -0.25, 0.0))
	await _frames(3)
	_apply_preset(args.get("preset", "High"))
	await _frames(3)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var frames := int(args.get("frames", "240"))
	var warm := int(args.get("warmup", "120"))
	var only: PackedStringArray = String(args.get("only", "")).split(",", false)
	for loc in locations:
		if not only.is_empty() and not only.has(loc.name):
			continue
		var r := _resolve(loc)
		camera.global_position = r[0]
		camera.look_at(r[1], Vector3.UP)
		camera.reset_physics_interpolation()
		# Let streaming systems (grass chunks, forest detail swaps, rock scatter) settle.
		var settle_t := Time.get_ticks_msec()
		var spike := 0.0
		var spike_prev := Time.get_ticks_usec()
		for i in warm:
			await get_tree().process_frame
			var now_w := Time.get_ticks_usec()
			if i > 2:
				spike = maxf(spike, (now_w - spike_prev) / 1000.0)
			spike_prev = now_w
		var settle_ms := Time.get_ticks_msec() - settle_t
		var est := {}
		if args.has("estimate") or RenderingServer.get_video_adapter_name() == "":
			var estimator = load("res://optimization/tools/render_estimator.gd").new()
			estimator.viewport_height = get_viewport().get_visible_rect().size.y if get_viewport().get_visible_rect().size.y > 0 else 1080.0
			estimator.lod_threshold_px = get_viewport().mesh_lod_threshold
			var moon := level.get_node_or_null("Sky3D/MoonLight") as DirectionalLight3D
			if moon:
				estimator.shadow_max_distance = moon.directional_shadow_max_distance
			est = estimator.estimate(level, camera)
		var pt := PackedFloat64Array()
		var ph := PackedFloat64Array()
		var ft := PackedFloat64Array()
		var cpu := PackedFloat64Array()
		var gpu := PackedFloat64Array()
		var last := Time.get_ticks_usec()
		for i in frames:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			ft.append((now - last) / 1000.0)
			pt.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			ph.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
			last = now
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		var entry := {
			"name": loc.name, "eye": var_to_str(r[0]), "settle_ms": settle_ms, "arrival_spike_ms": spike,
			"frame_ms": _stats(ft), "render_cpu_ms": _stats(cpu), "gpu_ms": _stats(gpu),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"process_ms": _stats(pt), "physics_ms": _stats(ph), "estimate": est,
			"vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			"buffer_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
			"ram_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"physics_active_objects": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			"collision_pairs": Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		}
		results.append(entry)
		print("BENCH ", JSON.stringify(entry))
		if args.has("shots"):
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [out_dir, args.get("preset", "High"), loc.name])
	var report := {
		"godot": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(),
		"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(),
		"resolution": var_to_str(get_viewport().get_visible_rect().size),
		"render_scale": get_viewport().scaling_3d_scale,
		"preset": args.get("preset", "High"), "level_load_ms": load_ms,
		"debug_build": OS.is_debug_build(), "time": Time.get_datetime_string_from_system(),
		"locations": results,
	}
	var path := "%s/benchmark_%s_%s.json" % [out_dir, args.get("preset", "High"), Time.get_datetime_string_from_system().replace(":", "-")]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("BENCHMARK_WRITTEN ", ProjectSettings.globalize_path(path))
	if args.get("quit", "true") == "true":
		get_tree().quit()

func _stats(a: PackedFloat64Array) -> Dictionary:
	if a.is_empty():
		return {}
	var s := Array(a)
	s.sort()
	var total := 0.0
	for v in s:
		total += v
	var n := s.size()
	var avg := total / n
	# 1% low FPS = average FPS of the slowest 1% of frames.
	var worst := s.slice(int(n * 0.99), n)
	var worst_avg := 0.0
	for v in worst:
		worst_avg += v
	worst_avg /= max(1, worst.size())
	return {"avg": avg, "p50": s[int(n * 0.5)], "p95": s[min(n - 1, int(n * 0.95))], "p99": s[min(n - 1, int(n * 0.99))],
		"max": s[n - 1], "avg_fps": 1000.0 / max(avg, 0.001), "one_percent_low_fps": 1000.0 / max(worst_avg, 0.001)}
