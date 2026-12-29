extends Node
## Optional dynamic resolution (Settings > Display > Dynamic resolution).
## Lowers the 3D render scale only while the GPU is the bottleneck and raises it again when there
## is headroom. Menus and the HUD are not affected (they are drawn at full resolution).
## - Smoothed GPU/CPU frame times (exponential moving average), evaluated twice per second.
## - Steps of 5 %, a cool-down after every change and a dead band between the down and up
##   thresholds, so the scale does not oscillate.
## - When the CPU is the limit, lowering resolution would not help, so the scale is left alone.

const STEP := 0.05
const MIN_SCALE := 0.5
const EVAL_INTERVAL := 0.5
const COOLDOWN := 1.5

var viewport: Viewport
var target_fps := 60
var max_scale := 1.0
var gpu_ms := 0.0
var cpu_ms := 0.0
var _timer := 0.0
var _cooldown := 0.0
var _frame_ms := 0.0

func configure(p_viewport: Viewport, p_target_fps: int, p_max_scale: float) -> void:
	viewport = p_viewport
	target_fps = p_target_fps
	max_scale = p_max_scale
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	viewport.scaling_3d_scale = clampf(viewport.scaling_3d_scale, MIN_SCALE, max_scale)

func _process(delta: float) -> void:
	if viewport == null or get_tree().paused:
		return
	var rid := viewport.get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
	gpu_ms = lerpf(gpu_ms, gpu, 0.1) if gpu_ms > 0.0 else gpu
	cpu_ms = lerpf(cpu_ms, cpu, 0.1) if cpu_ms > 0.0 else cpu
	_frame_ms = lerpf(_frame_ms, delta * 1000.0, 0.1) if _frame_ms > 0.0 else delta * 1000.0
	_cooldown = maxf(0.0, _cooldown - delta)
	_timer += delta
	if _timer < EVAL_INTERVAL or _cooldown > 0.0 or gpu_ms <= 0.0:
		return
	_timer = 0.0
	var budget := 1000.0 / float(target_fps)
	var scale := viewport.scaling_3d_scale
	var gpu_bound := gpu_ms >= cpu_ms * 0.9
	if gpu_ms > budget * 0.95 and gpu_bound and scale > MIN_SCALE + 0.001:
		scale = maxf(MIN_SCALE, scale - STEP)
	elif gpu_ms < budget * 0.72 and scale < max_scale - 0.001:
		scale = minf(max_scale, scale + STEP)
	else:
		return
	viewport.scaling_3d_scale = scale
	_cooldown = COOLDOWN
