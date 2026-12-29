extends RefCounted
## NVIDIA DLSS, DLSS Frame Generation and Reflex for the settings menu.
##
## Godot has none of these built in. They come from the add-on "Latency & Upscaling"
## (addons/latency_upscaling, singleton "LatencyUpscaling"), see UI/NVIDIA_DLSS.md. Everything here also
## works without the add-on: the options are then greyed out and describe() says what is missing.
##
## The add-on needs the Vulkan driver, and Frame Generation has to be permitted before the game window
## exists. Both are decided at start-up, so write_startup_file() leaves them in override.cfg, which Godot
## reads before anything else. Without DLSS that file is removed again and the game stays on Direct3D 12.

const SINGLETON := "LatencyUpscaling"
const RUNTIME_FILES: Array[String] = ["sl.interposer.dll", "sl.common.dll", "sl.dlss.dll", "nvngx_dlss.dll"]
const FRAME_GENERATION_FILES: Array[String] = ["sl.dlss_g.dll", "sl.reflex.dll", "sl.pcl.dll", "nvngx_dlssg.dll"]
## Render scale of the quality levels (native, Quality, Balanced, Performance, Ultra Performance).
const QUALITY_SCALES: Array[float] = [1.0, 0.667, 0.58, 0.5, 0.334]

var adapter := RenderingServer.get_video_adapter_name()
var driver := RenderingServer.get_current_rendering_driver_name()
var windows := OS.get_name() == "Windows"
var addon: Object = Engine.get_singleton(SINGLETON) if Engine.has_singleton(SINGLETON) else null
## What the next start will use, once something was written in this run.
var pending_restart := false


## GeForce RTX series: 20, 30, 40, 50 ... or 0 for any other graphics card.
func rtx_series() -> int:
	var expression := RegEx.create_from_string("(?i)RTX\\s*(\\d)0[5-9]0")
	var found := expression.search(adapter)
	return int(found.get_string(1)) * 10 if found else 0


func has_files(files: Array[String]) -> bool:
	var folders := ["res://addons/latency_upscaling/bin/nvidia", OS.get_executable_path().get_base_dir().path_join("nvidia")]
	for folder: String in folders:
		var complete := true
		for file in files:
			complete = complete and FileAccess.file_exists(folder.path_join(file))
		if complete:
			return true
	return false


## Why DLSS cannot be chosen on this computer. Empty when it can.
func dlss_problem() -> String:
	if not windows:
		return "NVIDIA DLSS is only available on Windows."
	if rtx_series() == 0:
		return "NVIDIA DLSS needs a GeForce RTX graphics card. This computer has: %s." % adapter
	if addon == null:
		return "The DLSS add-on is not installed in this copy of the game." + (" The steps are in UI/NVIDIA_DLSS.md." if OS.has_feature("editor") else "")
	if not has_files(RUNTIME_FILES):
		return "NVIDIA's DLSS files are missing." + (" In the Godot editor: Project > Tools > Latency & Upscaling: Get the NVIDIA DLSS Runtime." if OS.has_feature("editor") else "")
	return ""


func frame_generation_problem() -> String:
	var problem := dlss_problem()
	if not problem.is_empty():
		return problem
	if rtx_series() < 40:
		return "Frame generation needs a GeForce RTX 40 or 50 series graphics card."
	if not has_files(FRAME_GENERATION_FILES):
		return "NVIDIA's frame generation files are missing."
	return ""


## Largest frame generation multiplier for the menu: 4x needs an RTX 50 card.
func max_multiplier() -> int:
	return 4 if rtx_series() >= 50 else (2 if rtx_series() == 40 else 1)


func on_vulkan() -> bool:
	return driver == "vulkan"


## DLSS can draw in this run (add-on, graphics card and Vulkan are all there).
func dlss_ready() -> bool:
	return dlss_problem().is_empty() and on_vulkan() and bool(addon.is_dlss_supported())


## DLSS is switched on right now.
func is_drawing() -> bool:
	return addon != null and bool(addon.is_dlss_enabled()) and dlss_ready()


func wants_frame_generation(settings: Dictionary) -> bool:
	return int(settings.upscaler) == 3 and int(settings.frame_generation) > 0 and frame_generation_problem().is_empty()


## Applies what can change while the game runs. Returns true when DLSS draws the picture.
func apply(settings: Dictionary) -> bool:
	if addon == null:
		return false
	var dlss := int(settings.upscaler) == 3 and dlss_ready()
	addon.set_dlss_quality(clampi(int(settings.upscale_quality), 0, 4) + 1)  # the add-on's 0 is "Auto"
	addon.set_dlss_enabled(dlss)
	var generate := dlss and wants_frame_generation(settings)
	# 0 off, 1 automatic, 2-4 fixed
	addon.set_mfg_multiplier(0 if int(settings.frame_generation) <= 1 else mini(int(settings.frame_generation), max_multiplier()))
	addon.set_frame_generation_mode(1 if generate else 0)
	addon.set_reflex_mode(clampi(int(settings.reflex), 0, 2))
	return dlss


static func startup_file() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://override.cfg")
	return OS.get_executable_path().get_base_dir().path_join("override.cfg")


## Writes what the next start needs. Returns a message for the menu, or "" when nothing changes.
## Other entries that someone put into override.cfg are kept.
func write_startup_file(settings: Dictionary, path := startup_file()) -> String:
	if not windows:
		return ""
	var vulkan := int(settings.graphics_api) == 1
	var generate := vulkan and wants_frame_generation(settings)
	var config := ConfigFile.new()
	if FileAccess.file_exists(path) and config.load(path) != OK:
		return "override.cfg next to the game could not be read, so the graphics API was not changed."
	var before := config.encode_to_text()
	_put(config, "rendering", "rendering_device/driver.windows", "vulkan" if vulkan else null)
	_put(config, "latency_upscaling", "fg/enabled", true if generate else null)
	_put(config, "latency_upscaling", "fg/mode", 1 if generate else null)
	var text := config.encode_to_text()
	var failed := false
	if text != before:
		if text.strip_edges().is_empty():
			failed = DirAccess.remove_absolute(path) != OK
		else:
			failed = config.save(path) != OK
	if failed:
		return "The game folder is write-protected, so the graphics API could not be changed."
	pending_restart = vulkan != on_vulkan() or (generate and not _frame_generation_permitted())
	if not pending_restart:
		return ""
	return "Saved. Restart the game to %s." % ("switch to Vulkan" if vulkan and not on_vulkan() else ("switch to Direct3D 12" if not vulkan else "turn on frame generation"))


func _put(config: ConfigFile, section: String, key: String, value: Variant) -> void:
	if value != null:
		config.set_value(section, key, value)
	elif config.has_section_key(section, key):
		config.erase_section_key(section, key)


func _frame_generation_permitted() -> bool:
	return bool(ProjectSettings.get_setting("latency_upscaling/fg/enabled", false)) and int(ProjectSettings.get_setting("latency_upscaling/fg/mode", 0)) == 1


## The lines under the options: what is missing, what a restart will do, or what is running now.
func describe(settings: Dictionary) -> String:
	var problem := dlss_problem()
	if not problem.is_empty():
		return problem
	if pending_restart:
		return "Restart the game for the new graphics settings."
	var lines: Array[String] = []
	if int(settings.upscaler) == 3 and not on_vulkan():
		return "DLSS starts with the next launch: apply, then restart the game."
	if on_vulkan():
		lines.append("DLSS: %s" % addon.get_dlss_status())
		if int(settings.frame_generation) > 0:
			lines.append("Frame generation: %s" % addon.get_frame_generation_status())
		lines.append("Reflex: %s" % addon.get_reflex_status())
	var limit := frame_generation_problem()
	if not limit.is_empty():
		lines.append(limit)
	return "\n".join(lines)


## Frames shown on screen for every frame the game draws.
func shown_per_frame() -> int:
	if addon == null or not on_vulkan() or not bool(addon.is_frame_generation_active()):
		return 1
	var status: Dictionary = addon.get_status()
	var generation: Dictionary = status.get("upscaling", {}).get("frame_generation", {})
	return maxi(1, int(generation.get("num_frames_presented", 1)))
