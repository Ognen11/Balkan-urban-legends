extends CanvasLayer

signal closed

const CONFIG_PATH := "user://settings.cfg"
const FPS_SLIDER_UNCAPPED := 250.0
const PRESET_VERSION := 9
const FOG_REPROJECTION := 0.65
const PRESET_NAMES := ["Potato","Low","Medium","High","Ultra"]
# Every preset keeps the original 1K textures at full resolution; lower presets save GPU time
# through render scale, distance, density and effect settings instead of blurrier textures.
# High reproduces the authored look. The last line of each preset (light_beams, color_grade, ...) is the
# visual upgrade of the Drekavac level: the other levels ignore it.
const QUALITY_PRESETS := [
	{"msaa":0, "fxaa":true, "taa":false, "render_scale":70, "upscaler":1, "texture_detail":0, "anisotropic":1,
		"world_detail":0, "tree_detail":14, "tree_distance":200, "tree_shadows":false, "grass_quality":1,
		"terrain_detail":0, "shadows":true, "shadow_resolution":0, "shadow_quality":0, "shadow_distance":40,
		"sdfgi":false, "ssil":false, "ssao":false, "ssr":false, "reflections":0, "fog":true, "volumetric_fog":false,
		"particles":0, "detail_distance":0, "depth_of_field":false, "water_refraction":false,
		"light_beams":false, "color_grade":true, "vignette":true, "glow":false, "planar_reflections":0, "skin_light":false},
	{"msaa":0, "fxaa":true, "taa":false, "render_scale":85, "upscaler":1, "texture_detail":0, "anisotropic":2,
		"world_detail":1, "tree_detail":18, "tree_distance":250, "tree_shadows":true, "grass_quality":2,
		"terrain_detail":1, "shadows":true, "shadow_resolution":0, "shadow_quality":1, "shadow_distance":60,
		"sdfgi":false, "ssil":false, "ssao":false, "ssr":false, "reflections":0, "fog":true, "volumetric_fog":false,
		"particles":0, "detail_distance":0, "depth_of_field":false, "water_refraction":true,
		"light_beams":false, "color_grade":true, "vignette":true, "glow":false, "planar_reflections":0, "skin_light":false},
	{"msaa":1, "fxaa":false, "taa":false, "render_scale":100, "upscaler":0, "texture_detail":0, "anisotropic":3,
		"world_detail":2, "tree_detail":22, "tree_distance":350, "tree_shadows":true, "grass_quality":2,
		"terrain_detail":1, "shadows":true, "shadow_resolution":1, "shadow_quality":1, "shadow_distance":80,
		"sdfgi":false, "ssil":false, "ssao":false, "ssr":false, "reflections":0, "fog":true, "volumetric_fog":false,
		"particles":1, "detail_distance":1, "depth_of_field":false, "water_refraction":true,
		"light_beams":false, "color_grade":true, "vignette":true, "glow":true, "planar_reflections":0, "skin_light":false},
	{"msaa":1, "fxaa":false, "taa":false, "render_scale":100, "upscaler":0, "texture_detail":0, "anisotropic":4,
		"world_detail":3, "tree_detail":28, "tree_distance":450, "tree_shadows":true, "grass_quality":3,
		"terrain_detail":2, "shadows":true, "shadow_resolution":1, "shadow_quality":2, "shadow_distance":100,
		"sdfgi":false, "ssil":false, "ssao":true, "ssr":false, "reflections":0, "fog":true, "volumetric_fog":false,
		"particles":2, "detail_distance":1, "depth_of_field":true, "water_refraction":true,
		"light_beams":true, "color_grade":true, "vignette":true, "glow":true, "planar_reflections":1, "skin_light":true},
	{"msaa":2, "fxaa":false, "taa":false, "render_scale":100, "upscaler":0, "texture_detail":0, "anisotropic":4,
		"world_detail":3, "tree_detail":48, "tree_distance":600, "tree_shadows":true, "grass_quality":4,
		"terrain_detail":2, "shadows":true, "shadow_resolution":2, "shadow_quality":3, "shadow_distance":120,
		"sdfgi":true, "ssil":false, "ssao":true, "ssr":true, "reflections":2, "fog":true, "volumetric_fog":true,
		"particles":2, "detail_distance":2, "depth_of_field":true, "water_refraction":true,
		"light_beams":true, "color_grade":true, "vignette":true, "glow":true, "planar_reflections":2, "skin_light":true},
]
# Presets saved before version 5 (Low, Medium, High, Ultra) are migrated from this table.
const LEGACY_PRESETS := [
	{"msaa":1, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":1,
		"tree_detail":18, "tree_distance":250, "shadows":true, "shadow_resolution":0,
		"sdfgi":false, "ssao":false, "ssr":false, "fog":true, "volumetric_fog":false, "particles":0, "detail_distance":0},
	{"msaa":1, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":1,
		"tree_detail":22, "tree_distance":350, "shadows":true, "shadow_resolution":1,
		"sdfgi":false, "ssao":false, "ssr":false, "fog":true, "volumetric_fog":false, "particles":1, "detail_distance":1},
	{"msaa":1, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":2,
		"tree_detail":28, "tree_distance":450, "shadows":true, "shadow_resolution":1,
		"sdfgi":false, "ssao":true, "ssr":false, "fog":true, "volumetric_fog":false, "particles":2, "detail_distance":1},
	{"msaa":2, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":2,
		"tree_detail":48, "tree_distance":600, "shadows":true, "shadow_resolution":2,
		"sdfgi":true, "ssao":true, "ssr":true, "fog":true, "volumetric_fog":true, "particles":2, "detail_distance":2},
]
const NvidiaFeatures := preload("res://UI/nvidia_features.gd")
const UPSCALERS := ["Off (simple scaling)", "AMD FSR 1.0", "AMD FSR 2.2", "NVIDIA DLSS"]
const UPSCALE_QUALITIES := ["Native (best image)", "Quality", "Balanced", "Performance", "Ultra Performance"]
const FRAME_GENERATION := ["Off", "Auto", "2×", "3×", "4×"]
const TARGET_FPS := [30, 45, 60, 120]
const ANISOTROPY := [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X]
const LOD_THRESHOLDS := [8.0, 4.0, 2.0, 1.0]
const DIRECTIONAL_SHADOW_SIZES := [2048, 4096, 4096, 8192]
const POSITIONAL_SHADOW_SIZES := [1024, 2048, 4096, 8192]
const SOFT_SHADOW_QUALITY := [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
	RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM]
const AdaptiveResolution := preload("res://optimization/graphics/adaptive_resolution.gd")
const PerformanceOverlay := preload("res://optimization/tools/performance_overlay.gd")
const AutoDetect := preload("res://optimization/graphics/graphics_autodetect.gd")
const VisualUpgrade := preload("res://optimization/graphics/visual_upgrade/visual_upgrade.gd")
const RESOLUTIONS := [Vector2i(1280,720), Vector2i(1600,900), Vector2i(1920,1080), Vector2i(2560,1440)]
const ACTIONS := {"move_forward":KEY_W, "move_back":KEY_S, "move_left":KEY_A, "move_right":KEY_D,
	"jump":KEY_SPACE, "sprint":KEY_SHIFT, "crouch":KEY_CTRL, "interact":KEY_E, "flashlight_toggle":KEY_F,
	"camera_mode":KEY_C, "world_map":KEY_M, "whistle":KEY_H, "hold_breath":KEY_G, "phone":KEY_T}
const DETAIL_DISTANCE_SCALES := [0.65, 1.0, 1.6]

var defaults := {}
var values := {}
var draft := {}
var widgets := {}
var environments: Array[Environment] = []
var environment_baselines := {}
var ambient_fallback := [Color(0.235,0.279,0.35),0.8]
var lights := {}
var particles := {}
var audio_sources := []
var backdrop: ColorRect
var pause_panel: PanelContainer
var settings_panel: PanelContainer
var tabs: TabContainer
var status: Label
var fps_label: Label
var confirm: ConfirmationDialog
var confirmation_seconds := 0.0
var previous_values := {}
var listening_action := ""
var listening_pad_action := ""
var pause_hint: Label
var settings_hint: Label
var previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var menu_open := false
var _party_mute_row: HBoxContainer
## Null in the main menu, which has settings but no player.
var player: CharacterBody3D
var forest: Node3D
## Each one with the shadow range and mode its level was made with. The settings only go below them.
var directional_lights: Dictionary[Node, Array] = {}
var adaptive: Node
var overlay: CanvasLayer
var visuals: Node
var nvidia := NvidiaFeatures.new()
var upscaling_info: Label
var first_run := false
var terrain_tree_assets: Dictionary[Terrain3DMeshAsset, PackedFloat32Array] = {}
var woodland_batches: Array[GeometryInstance3D] = []
var depth_attributes: CameraAttributesPractical
var river_material: ShaderMaterial
var category_buttons: Array[Button] = []

const INK := Color("ede7d8")
const MUTED := Color("918c80")
const RED := Color("cb5148")


func _surface(color: Color, border: Color, padding: float = 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style


func _caption(text: String, size: int = 17) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _mono_font())
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",MUTED)
	return label


func _mono_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas","Liberation Mono","monospace"])
	return font


func _heading(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",size)
	return label


func _select_category(index: int) -> void:
	if tabs.current_tab != index:
		tabs.current_tab = index
	for i in category_buttons.size():
		category_buttons[i].set_pressed_no_signal(i == index)


func _ready() -> void:
	player = get_parent() as CharacterBody3D
	if player and player.online_replica:
		set_process(false)
		set_process_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_initialize.call_deferred()


func _initialize() -> void:
	if not is_inside_tree():
		return  # the scene was left in its first frame
	var scene := get_tree().current_scene if player else get_parent()
	forest = scene.get_node_or_null("FirForest")
	_setup_quality_targets(scene)
	for node in scene.find_children("*", "", true, false):
		if node is WorldEnvironment and node.environment and not environments.has(node.environment):
			environments.append(node.environment)
		if node is Light3D:
			lights[node] = node.shadow_enabled
			if node is DirectionalLight3D:
				directional_lights[node] = [node.directional_shadow_max_distance, node.directional_shadow_mode]
		if node is GPUParticles3D or node is CPUParticles3D:
			particles[node] = node.amount
		if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
			audio_sources.append(node)
	_setup_audio()
	_setup_actions()
	var env: Environment = player.get_world_3d().environment if player else null
	for environment in environments:
		if not environment.has_meta("settings_lighting_baseline"):
			environment.set_meta("settings_lighting_baseline",[
				environment.ambient_light_source,environment.ambient_light_color,
				environment.ambient_light_energy,environment.ambient_light_sky_contribution,
				environment.fog_density,environment.volumetric_fog_density,environment.ssil_enabled])
		environment_baselines[environment] = environment.get_meta("settings_lighting_baseline")
	var sky := scene.get_node_or_null("Sky3D") as WorldEnvironment
	if sky and sky.environment and sky.environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR:
		ambient_fallback = [sky.environment.ambient_light_color,sky.environment.ambient_light_energy*0.6]
	defaults = {"window_mode":0 if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED else 1,
		"resolution":RESOLUTIONS.find(DisplayServer.window_get_size()), "vsync":true, "fps_limit":0,
		"render_scale":100, "msaa":int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d",0)),
		"fxaa":int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa",0)) != 0,
		"texture_detail":0, "world_detail":1, "tree_detail":38, "tree_distance":500,
		"shadows":true, "shadow_resolution":1, "sdfgi":env.sdfgi_enabled if env else false,
		"ssao":env.ssao_enabled if env else false, "ssr":env.ssr_enabled if env else false,
		"fog":env.fog_enabled if env else false, "volumetric_fog":env.volumetric_fog_enabled if env else false,
		"particles":2, "fov":player.camera.fov if player else 75.0, "sensitivity":player.mouse_sensitivity*1000 if player else 2.0,
		"invert_y":false, "master_volume":100, "music_volume":100, "effects_volume":100,
		"ambience_volume":100, "monster_volume":100, "player_voice_volume":100,
		"look_speed":150.0, "invert_look_y":false, "vibration":true, "subtitles":true, "subtitle_size":1,
		"brightness":100, "show_fps":false, "crosshair":true, "hud":true, "camera_shake":true, "scream_effect":true, "motion_blur":false,
		"detail_distance":1}
	defaults.merge({"upscaler":0, "dynamic_resolution":false, "target_fps":2, "anisotropic":4, "taa":false,
		"tree_shadows":true, "grass_quality":3, "terrain_detail":2, "shadow_quality":2, "shadow_distance":100,
		"ssil":false, "reflections":0, "upscale_quality":1, "frame_generation":0, "reflex":1, "graphics_api":0}, true)
	defaults.merge(QUALITY_PRESETS[3],true)
	if forest:
		# Drekavac only. The other levels keep the look they were made with.
		visuals = VisualUpgrade.new()
		visuals.name = "VisualUpgrade"
		add_child(visuals)
		visuals.setup(scene, player, environments, river_material)
	defaults.quality_preset = 3
	if int(defaults.resolution) < 0:
		defaults.resolution = 2
	for action in ACTIONS:
		defaults["key_"+action] = ACTIONS[action]
	for action in Controller.PAD_DEFAULTS:
		defaults["pad_"+action] = Controller.PAD_DEFAULTS[action]
	values = defaults.duplicate()
	var config := ConfigFile.new()
	var loaded_config := config.load(CONFIG_PATH) == OK
	first_run = not loaded_config
	if loaded_config:
		var saved_preset := clampi(int(config.get_value("settings", "quality_preset", 3)), 0, QUALITY_PRESETS.size() - 1)
		for option in ["depth_of_field", "water_refraction"]:
			values[option] = QUALITY_PRESETS[saved_preset][option]
		for key in defaults:
			var loaded = config.get_value("settings", key, values[key])
			if typeof(loaded) == typeof(defaults[key]) or (loaded is float and defaults[key] is int) or (loaded is int and defaults[key] is float):
				values[key] = loaded
	var loaded_preset_version := int(config.get_value("meta", "preset_version", 0))
	if loaded_config and loaded_preset_version < 2:
		# Upgrade old graphics values while retaining controls, display, audio and accessibility choices.
		var legacy_detail := int(values.tree_detail)
		var quality := [15,25,38,60].find(legacy_detail)
		if quality < 0:
			quality = 2
		values.merge(LEGACY_PRESETS[quality],true)
		values.quality_preset = quality
	if loaded_config and loaded_preset_version < 3 and int(values.quality_preset) == 3:
		values.merge(LEGACY_PRESETS[3], true)
	elif loaded_preset_version == 3 and int(values.quality_preset) == 3:
		var old_ultra := {"msaa":3, "fxaa":true, "tree_detail":100, "tree_distance":1500, "shadow_resolution":3}
		for key in old_ultra:
			if values[key] == old_ultra[key]:
				values[key] = LEGACY_PRESETS[3][key]
	if loaded_config and loaded_preset_version < 5:
		# Version 5 inserted the Potato preset and a "Very low" geometry level in front of the old ones.
		var migrated := clampi(int(values.quality_preset), 0, 3) + 1
		values.quality_preset = migrated
		values.world_detail = clampi(int(config.get_value("settings", "world_detail", 1)) + 1, 0, 3)
		for key in QUALITY_PRESETS[migrated]:
			if not config.has_section_key("settings", key):
				values[key] = QUALITY_PRESETS[migrated][key]
		values.reflections = 2 if bool(values.ssr) else 0
	if loaded_config and loaded_preset_version < 6:
		# Version 6 added the visual upgrade options: start them at what the saved preset uses.
		var saved: Dictionary = QUALITY_PRESETS[clampi(int(values.quality_preset), 0, QUALITY_PRESETS.size() - 1)]
		for key in ["light_beams", "color_grade", "vignette", "glow", "planar_reflections", "skin_light"]:
			values[key] = saved[key]
	elif loaded_config and loaded_preset_version == 6:
		# Version 6 used the shared volumetric fog switch for Drekavac and turned it on for High.
		values.light_beams = values.volumetric_fog
		if int(values.quality_preset) == 3:
			values.volumetric_fog = false
	if loaded_config and loaded_preset_version < 8 and int(values.fps_limit) <= 0:
		# Version 8: without vertical sync and without a frame limit the picture tears on every fast turn.
		values.vsync = true
	if loaded_config and loaded_preset_version < 9 and int(values.upscaler) == 2:
		# Version 9: FSR 2.2 uses the quality levels it shares with DLSS instead of the resolution slider.
		var scale := float(values.render_scale) / 100.0
		values.upscale_quality = 0 if scale > 0.85 else (1 if scale > 0.62 else (2 if scale > 0.54 else 3))
	values.fps_limit = 0 if float(values.fps_limit) <= 0 else clampi(int(values.fps_limit),30,240)
	draft = values.duplicate()
	_build_menu()
	_apply(values, loaded_config)
	get_tree().node_added.connect(_on_node_added)
	if first_run and player and not OS.get_cmdline_user_args().has("--no-autodetect") and not Engine.has_meta(&"no_autodetect"):
		# First launch: measure this computer in the opening seconds and pick a starting preset.
		AutoDetect.run(self, true)


func _setup_quality_targets(scene: Node) -> void:
	if not player:
		return
	var camera: Camera3D = player.camera
	if camera.attributes is CameraAttributesPractical:
		depth_attributes = camera.attributes.duplicate()
		camera.attributes = depth_attributes
	var river := scene.get_node_or_null("River") as MeshInstance3D
	if river and river.material_override is ShaderMaterial:
		river_material = river.material_override.duplicate()
		river.material_override = river_material
	var terrain := scene.get_node_or_null("Terrain3D") as Terrain3D
	if terrain and scene.has_node("TerrainTreeCollision"):
		for index in [0, 1, 2, 3]:
			var asset := terrain.assets.get_mesh_asset(index)
			if asset == null or asset.lod_count < 2:
				continue
			var ranges := PackedFloat32Array()
			for lod in asset.lod_count:
				ranges.append(asset.get("lod%d_range" % lod))
			terrain_tree_assets[asset] = ranges
	var greenery := scene.get_node_or_null("StreetGreenery")
	if greenery:
		for grove in greenery.get_children():
			if grove.name.begins_with("Grove_"):
				for batch in grove.get_children():
					if batch is MultiMeshInstance3D and batch.visibility_range_end <= 0.0:
						woodland_batches.append(batch as MultiMeshInstance3D)


func _on_node_added(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		_route_audio.call_deferred(node)
	if node is GPUParticles3D or node is CPUParticles3D:
		_register_particle.call_deferred(node)


func _route_audio(source: Node) -> void:
	if is_instance_valid(source) and source.bus == &"Master":
		source.bus = &"SFX"


func _register_particle(effect: Node) -> void:
	if not is_instance_valid(effect) or particles.has(effect):
		return
	particles[effect] = effect.amount
	_apply_particle(effect, int(values.particles))


func _apply_particle(effect: Node, quality: int) -> void:
	var ratio: float = [0.25,0.5,1.0][clampi(quality,0,2)]
	if effect is GPUParticles3D:
		effect.amount_ratio = ratio
	else:
		effect.amount = maxi(1,roundi(particles[effect]*ratio))


func _setup_actions() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = ACTIONS[action]
			InputMap.action_add_event(action,event)


func _setup_audio() -> void:
	for bus in ["Music","SFX","Ambience","Voice/Monster","Player Voice"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
			AudioServer.set_bus_send(AudioServer.bus_count-1,"Master")
	for source in audio_sources:
		_route_audio(source)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3 and listening_action.is_empty():
		if PerformanceOverlay.is_allowed():
			toggle_performance_overlay()
			get_viewport().set_input_as_handled()
			return
	if not listening_pad_action.is_empty():
		_listen_for_pad_button(event)
		return
	if settings_panel and settings_panel.visible and event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var step := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			var index := wrapi(tabs.current_tab + step, 0, category_buttons.size())
			_select_category(index)
			category_buttons[index].grab_focus()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if not listening_action.is_empty():
			if event.keycode != KEY_ESCAPE:
				var key := int(event.physical_keycode)
				if key in [KEY_TAB,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_F1,KEY_F2]:
					status.text = "Tab, 1–5, and F1–F2 are reserved for inventory and gestures."
					listening_action = ""
					get_viewport().set_input_as_handled()
					return
				var conflict := ""
				for action in ACTIONS:
					if action != listening_action and draft["key_"+action] == key:
						conflict = action
				if conflict.is_empty():
					draft["key_"+listening_action] = key
					status.text = ""
				else:
					status.text = "That key is already assigned to " + conflict.replace("_"," ") + "."
			listening_action = ""
			_refresh_widgets()
			get_viewport().set_input_as_handled()
			return
		if not player:
			if event.keycode == KEY_ESCAPE and menu_open and not confirm.visible:
				_show_pause()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and (player.health > 0 or Party.in_game()) and confirm and not confirm.visible:
			if player.inventory_menu.is_open():
				return
			if menu_open:
				if settings_panel.visible:
					_show_pause()
				else:
					resume()
			else:
				open_pause()
			get_viewport().set_input_as_handled()


func _listen_for_pad_button(event: InputEvent) -> void:
	var cancel: bool = (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if cancel:
		listening_pad_action = ""
		status.text = ""
		_refresh_widgets()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventJoypadButton or not event.pressed:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	var button: int = event.button_index
	get_viewport().set_input_as_handled()
	if button in Controller.RESERVED_BUTTONS:
		status.text = "Menu, View and the D-pad ← ↓ → are reserved for the pause menu, inventory, hotbar and gestures."
		listening_pad_action = ""
		_refresh_widgets()
		return
	var conflict := ""
	for action in Controller.PAD_DEFAULTS:
		if action != listening_pad_action and int(draft["pad_"+action]) == button:
			conflict = action
	if conflict.is_empty():
		draft["pad_"+listening_pad_action] = button
		status.text = ""
	else:
		status.text = "That button is already assigned to " + conflict.replace("_"," ") + "."
	listening_pad_action = ""
	_refresh_widgets()


func _process(delta: float) -> void:
	if fps_label:
		var shown := nvidia.shown_per_frame()
		var drawn := int(Engine.get_frames_per_second())
		fps_label.text = "%d FPS" % drawn if shown == 1 else "%d FPS (%d drawn)" % [drawn * shown, drawn]
	if upscaling_info and upscaling_info.is_visible_in_tree() and Engine.get_process_frames() % 30 == 0:
		upscaling_info.text = nvidia.describe(draft)
	if confirmation_seconds > 0:
		confirmation_seconds -= delta
		confirm.dialog_text = "Keep these display settings?\nReverting in %d seconds." % ceili(confirmation_seconds)
		if confirmation_seconds <= 0:
			_revert_display()


func open_pause() -> void:
	if get_tree().paused:
		return
	player.set_camcorder_active(false)
	player.cancel_peek()
	previous_mouse_mode = Input.mouse_mode
	menu_open = true
	if not Party.in_game():
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	backdrop.show()
	_show_pause()


func resume() -> void:
	listening_action = ""
	listening_pad_action = ""
	menu_open = false
	backdrop.hide()
	if not Party.in_game():
		get_tree().paused = false
	Input.mouse_mode = previous_mouse_mode


## From the main menu: only the settings, and going back closes them.
func open_from_menu() -> void:
	menu_open = true
	backdrop.show()
	open_settings()


func _show_pause() -> void:
	listening_action = ""
	listening_pad_action = ""
	if not player:
		menu_open = false
		backdrop.hide()
		closed.emit()
		return
	pause_hint.text = Controller.pick("↑ ↓  Navigate     ENTER  Select     ESC  Resume", "D-pad  Navigate     A  Select     B  Resume")
	settings_panel.hide()
	pause_panel.show()
	if _party_mute_row:
		for chip in _party_mute_row.get_children():
			_party_mute_row.remove_child(chip)
			chip.queue_free()
		for index in Party.members.size():
			var member: int = Party.members[index]
			if member == Party.player_id():
				continue
			var mute := CheckButton.new()
			mute.text = "Mute P%d" % (index + 1)
			mute.button_pressed = Party.muted_members.has(member)
			mute.toggled.connect(func(pressed: bool):
				if pressed:
					Party.muted_members[member] = true
				else:
					Party.muted_members.erase(member)
			)
			_party_mute_row.add_child(mute)
	(backdrop.material as ShaderMaterial).set_shader_parameter("darkness",0.65)
	pause_panel.get_node("Buttons/Resume").grab_focus()


func open_settings() -> void:
	draft = values.duplicate()
	status.text = ""
	_refresh_widgets()
	pause_panel.hide()
	settings_panel.show()
	settings_hint.text = Controller.pick("↑ ↓  Navigate   ← →  Adjust   ESC  Back", "D-pad  Navigate   ← →  Adjust   LB RB  Category   B  Back")
	(backdrop.material as ShaderMaterial).set_shader_parameter("darkness",0.96)
	category_buttons[tabs.current_tab].grab_focus()


func _build_menu() -> void:
	var theme := Theme.new()
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Baskerville Old Face","Garamond","Times New Roman","Liberation Serif","serif"])
	theme.default_font = serif
	theme.default_font_size = 26
	for type in ["Label","Button","OptionButton","CheckButton"]:
		theme.set_color("font_color",type,INK)
		theme.set_color("font_hover_color",type,INK)
		theme.set_color("font_focus_color",type,INK)
	for type in ["Button","OptionButton"]:
		theme.set_font("font",type,_mono_font())
		theme.set_font_size("font_size",type,18)
		theme.set_stylebox("normal",type,_surface(Color("0b0a09"),Color("45413b"),14))
		theme.set_stylebox("hover",type,_surface(Color("241613"),RED,14))
		theme.set_stylebox("pressed",type,_surface(Color("542722"),RED,14))
		theme.set_stylebox("focus",type,_surface(Color.TRANSPARENT,RED,0))
		theme.set_stylebox("disabled",type,_surface(Color("0b0a09"),Color("26231f"),14))
	theme.set_stylebox("panel","PanelContainer",StyleBoxEmpty.new())
	theme.set_stylebox("panel","TabContainer",_surface(Color("0b0a09"),Color("302d28"),0))
	theme.set_stylebox("panel","PopupMenu",_surface(Color("14110f"),Color("45413b"),10))
	theme.set_font("font","PopupMenu",_mono_font())
	theme.set_font_size("font_size","PopupMenu",18)
	theme.set_color("font_color","PopupMenu",INK)
	theme.set_stylebox("hover","PopupMenu",_surface(Color("542722"),RED,8))
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		theme.set_stylebox(state,"HSlider",_surface(Color("716858") if state != "slider" else Color("302b25"),Color.TRANSPARENT,2))
	for icon in ["grabber","grabber_highlight","grabber_disabled"]:
		theme.set_icon(icon,"HSlider",load("res://UI/slider_dot.svg"))
	for icon in ["checked","checked_disabled"]:
		theme.set_icon(icon,"CheckButton",load("res://UI/toggle_on.svg"))
	for icon in ["unchecked","unchecked_disabled"]:
		theme.set_icon(icon,"CheckButton",load("res://UI/toggle_off.svg"))
	for state in ["normal","hover","pressed","disabled"]:
		theme.set_stylebox(state,"CheckButton",StyleBoxEmpty.new())
	backdrop = ColorRect.new()
	var background_material := ShaderMaterial.new()
	background_material.shader = preload("res://UI/menu_backdrop.gdshader")
	backdrop.material = background_material
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.theme = theme
	add_child(backdrop)
	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_panel.anchor_left = 0.075
	pause_panel.anchor_right = 0.51
	pause_panel.anchor_top = 0.09
	pause_panel.anchor_bottom = 0.94
	backdrop.add_child(pause_panel)
	var buttons := VBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation",24)
	pause_panel.add_child(buttons)
	buttons.add_child(_caption("B A L K A N   U R B A N   L E G E N D S"))
	var pause_gap := Control.new()
	pause_gap.custom_minimum_size.y = 24
	buttons.add_child(pause_gap)
	var paused := _caption("●  O N L I N E" if Party.in_game() else "●  P A U S E D")
	paused.add_theme_color_override("font_color",RED)
	buttons.add_child(paused)
	buttons.add_child(_heading("Hold still.",110))
	var title_gap := Control.new()
	title_gap.custom_minimum_size.y = 26
	buttons.add_child(title_gap)
	_pause_button(buttons,"Resume",resume).name = "Resume"
	_pause_button(buttons,"Settings",open_settings)
	if AdventureInventory.has_campaign():
		_pause_button(buttons,"Save Checkpoint & Exit",_save_campaign_and_exit)
	elif Party.in_game():
		_pause_button(buttons,"Leave Party",Party.leave_game)
	if Party.in_game():
		_party_mute_row = HBoxContainer.new()
		buttons.add_child(_party_mute_row)
	_pause_button(buttons,"Quit to desktop",func(): get_tree().quit())
	var pause_space := Control.new()
	pause_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	buttons.add_child(pause_space)
	pause_hint = _caption("↑ ↓  Navigate     ENTER  Select     ESC  Resume")
	buttons.add_child(pause_hint)
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.anchor_left = 0.075
	settings_panel.anchor_right = 0.925
	settings_panel.anchor_top = 0.06
	settings_panel.anchor_bottom = 0.94
	backdrop.add_child(settings_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",20)
	settings_panel.add_child(content)
	content.add_child(_caption("B A L K A N   U R B A N   L E G E N D S"))
	content.add_child(_heading("Settings",80))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",55)
	content.add_child(body)
	var categories := VBoxContainer.new()
	categories.custom_minimum_size.x = 340
	categories.add_theme_constant_override("separation",10)
	body.add_child(categories)
	tabs = TabContainer.new()
	tabs.tabs_visible = false
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	for category in ["Display","Upscaling","Graphics","Controls","Audio","Accessibility"]:
		var index := category_buttons.size()
		var button := _pause_button(categories,category,_select_category.bind(index))
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size",36)
		category_buttons.append(button)
	tabs.tab_changed.connect(_select_category)
	var display := _tab("Display")
	_choice(display,"Window mode","window_mode",["Windowed","Borderless fullscreen","Exclusive fullscreen"])
	_choice(display,"Resolution (windowed / exclusive)","resolution",["1280 × 720","1600 × 900","1920 × 1080","2560 × 1440"])
	_toggle(display,"Vertical sync","vsync")
	_slider(display,"FPS limit","fps_limit",30,FPS_SLIDER_UNCAPPED,10)
	_toggle(display,"Show FPS","show_fps")
	var upscaling := _tab("Upscaling")
	upscaling_info = _caption("",18)
	upscaling_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upscaling_info.add_theme_color_override("font_color",INK)
	upscaling.add_child(upscaling_info)
	_choice(upscaling,"Upscaling","upscaler",UPSCALERS)
	_choice(upscaling,"Upscaling quality (FSR 2.2 and DLSS)","upscale_quality",UPSCALE_QUALITIES)
	_choice(upscaling,"NVIDIA DLSS Frame Generation","frame_generation",FRAME_GENERATION)
	_choice(upscaling,"NVIDIA Reflex Low Latency","reflex",["Off","On","On + Boost"])
	if nvidia.windows:
		_choice(upscaling,"Graphics API (needs a restart)","graphics_api",["Direct3D 12","Vulkan"])
	_slider(upscaling,"3D resolution scale (%), without FSR 2.2 or DLSS","render_scale",50,100,5)
	_toggle(upscaling,"Dynamic resolution","dynamic_resolution")
	_choice(upscaling,"Dynamic resolution target","target_fps",["30 FPS","45 FPS","60 FPS","120 FPS"])
	widgets.upscaler.item_selected.connect(_on_upscaler_selected)
	widgets.frame_generation.item_selected.connect(_on_frame_generation_selected)
	if widgets.has("graphics_api"):
		widgets.graphics_api.item_selected.connect(_on_graphics_api_selected)
	var graphics := _tab("Graphics")
	var presets := HBoxContainer.new()
	graphics.add_child(presets)
	for quality in PRESET_NAMES:
		_button(presets,quality,_preset.bind(quality)).custom_minimum_size.x = 110
	if player:  # the main menu has no level to measure
		_button(presets,"Auto-detect",func(): AutoDetect.run(self, false)).custom_minimum_size.x = 150
	_choice(graphics,"MSAA","msaa",["Off","2×","4×","8×"])
	_toggle(graphics,"FXAA","fxaa")
	_toggle(graphics,"TAA (temporal anti-aliasing)","taa")
	_choice(graphics,"Texture detail","texture_detail",["High","Medium","Low"])
	_choice(graphics,"Anisotropic filtering","anisotropic",["Off","2×","4×","8×","16×"])
	_choice(graphics,"World geometry detail (mesh LOD)","world_detail",["Very low","Low","Medium","High"])
	_slider(graphics,"Tree detail distance (m)","tree_detail",10,60,1)
	_slider(graphics,"View distance (m)","tree_distance",150,800,10)
	_toggle(graphics,"Tree shadows","tree_shadows")
	_choice(graphics,"Grass & forest plants","grass_quality",["Off","Low","Medium","High","Ultra"])
	_choice(graphics,"Terrain detail","terrain_detail",["Low","Medium","High"])
	_toggle(graphics,"Shadows","shadows")
	_choice(graphics,"Shadow resolution","shadow_resolution",["Low","Medium","High","Ultra"])
	_choice(graphics,"Shadow filtering","shadow_quality",["Very low","Low","Medium","High"])
	_slider(graphics,"Shadow distance (m)","shadow_distance",30,200,10)
	_toggle(graphics,"Global illumination (SDFGI, not used in this level)" if visuals else "Global illumination (SDFGI)","sdfgi")
	_toggle(graphics,"Indirect light (SSIL)","ssil")
	_toggle(graphics,"Ambient occlusion (SSAO)","ssao")
	_choice(graphics,"Reflections (SSR)","reflections",["Off","Low","High"])
	if visuals:
		_choice(graphics,"Water reflections (planar)","planar_reflections",["Off","Low","High"])
	_toggle(graphics,"Distance fog","fog")
	if visuals:
		_toggle(graphics,"Volumetric fog and light beams","light_beams")
		_toggle(graphics,"Glow","glow")
		_toggle(graphics,"Colour grade","color_grade")
		_toggle(graphics,"Vignette","vignette")
		_toggle(graphics,"Skin light scattering","skin_light")
	else:
		_toggle(graphics,"Volumetric fog","volumetric_fog")
	_toggle(graphics,"Depth of field","depth_of_field")
	_toggle(graphics,"Motion blur","motion_blur")
	_toggle(graphics,"Water refraction","water_refraction")
	_choice(graphics,"Particle detail","particles",["Low","Medium","High"])
	_choice(graphics,"Small detail distance","detail_distance",["Short","Normal","Far"])
	var controls := _tab("Controls")
	_slider(controls,"Vertical field of view (degrees)","fov",55,110,1)
	_slider(controls,"Mouse sensitivity","sensitivity",0.2,6,0.1)
	_toggle(controls,"Invert mouse Y","invert_y")
	var binding_help := Label.new()
	binding_help.text = "Click a binding, then press a key. 1–5 control inventory. F1–F2 control gestures."
	binding_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(binding_help)
	for action in ACTIONS:
		var button := _button(_row(controls,action.replace("_"," ").capitalize()),"",_listen.bind(action))
		widgets["key_"+action] = button
	var pad_gap := Control.new()
	pad_gap.custom_minimum_size.y = 26
	controls.add_child(pad_gap)
	controls.add_child(_heading("Controller",32))
	controls.add_child(_caption("Left stick moves, right stick looks. RT uses, throws and photographs. LT peeks and lowers the camcorder."))
	_slider(controls,"Look speed (degrees per second)","look_speed",60,360,5)
	_toggle(controls,"Invert look Y","invert_look_y")
	_toggle(controls,"Vibration","vibration")
	var pad_help := Label.new()
	pad_help.text = "Select a binding, then press a controller button. Menu pauses, View opens the inventory, tapping push to talk opens the phone, D-pad ← → picks a hotbar slot and D-pad ↓ gestures (hold for the second gesture)."
	pad_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(pad_help)
	for action in Controller.PAD_DEFAULTS:
		var title: String = {"use_item":"Use hotbar item", "push_to_talk":"Push to talk (co-op)"}.get(action, action.replace("_"," ").capitalize())
		var button := _button(_row(controls,title),"",_listen_pad.bind(action))
		widgets["pad_"+action] = button
	var audio := _tab("Audio")
	_slider(audio,"Master volume (%)","master_volume",0,100,1)
	_slider(audio,"Music volume (%)","music_volume",0,100,1)
	_slider(audio,"SFX volume (%)","effects_volume",0,100,1)
	_slider(audio,"Ambience volume (%)","ambience_volume",0,100,1)
	_slider(audio,"Monster / voice volume (%)","monster_volume",0,100,1)
	_slider(audio,"Player voice volume (%)","player_voice_volume",0,100,1)
	var accessibility := _tab("Accessibility")
	_slider(accessibility,"Brightness (%)","brightness",60,150,5)
	_toggle(accessibility,"Crosshair","crosshair")
	_toggle(accessibility,"Health and inventory HUD","hud")
	_toggle(accessibility,"Camera shake","camera_shake")
	_toggle(accessibility,"Scream blur and rings","scream_effect")
	_toggle(accessibility,"Subtitles","subtitles")
	_choice(accessibility,"Subtitle size","subtitle_size",["Small","Medium","Large"])
	_select_category(0)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 30
	content.add_child(status)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",14)
	content.add_child(footer)
	settings_hint = _caption("↑ ↓  Navigate   ← →  Adjust   ESC  Back",16)
	settings_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(settings_hint)
	var apply := _button(footer,"Apply and save",apply_draft)
	apply.add_theme_stylebox_override("normal",_surface(Color("542722"),RED,14))
	_button(footer,"Reset to defaults",func():
		draft = defaults.duplicate()
		_refresh_widgets())
	_button(footer,"Back",_show_pause)
	confirm = ConfirmationDialog.new()
	confirm.title = "Confirm display settings"
	confirm.ok_button_text = "Keep changes"
	confirm.cancel_button_text = "Revert"
	confirm.confirmed.connect(_keep_display)
	confirm.canceled.connect(_revert_display)
	add_child(confirm)
	fps_label = Label.new()
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.add_theme_font_size_override("font_size",14)
	fps_label.add_theme_color_override("font_outline_color",Color.BLACK)
	fps_label.add_theme_constant_override("outline_size",2)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fps_label)
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps_label.offset_left = -260.0
	fps_label.offset_right = -24.0
	backdrop.hide()


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	tabs.add_child(scroll)

	var margins := MarginContainer.new()
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margins.add_theme_constant_override("margin_left", 40)
	margins.add_theme_constant_override("margin_top", 24)
	margins.add_theme_constant_override("margin_right", 40)
	margins.add_theme_constant_override("margin_bottom", 28)
	scroll.add_child(margins)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	margins.add_child(box)
	box.add_child(_heading(title,40))
	var descriptions := {"Display":"How the world looks on your screen.",
		"Upscaling":"DLSS, FSR and frame generation: more frames from the same graphics card.",
		"Graphics":"Find the balance between detail and performance.",
		"Controls":"Choose how you move through the dark.",
		"Audio":"Every sound has a place.",
		"Accessibility":"Make the experience your own."}
	box.add_child(_caption(descriptions[title]))
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	box.add_child(gap)
	return box


func _save_campaign_and_exit() -> void:
	var result := Party.save_and_return()
	if result == OK:
		return
	var error := AcceptDialog.new()
	error.title = "Could not save the campaign"
	error.dialog_text = error_string(result)
	error.confirmed.connect(error.queue_free)
	error.canceled.connect(error.queue_free)
	add_child(error)
	error.popup_centered()


func _pause_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := _button(parent,text,callback)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 68
	button.add_theme_font_override("font",backdrop.theme.default_font)
	button.add_theme_font_size_override("font_size",46)
	button.add_theme_color_override("font_color",MUTED)
	for state in ["normal","hover","pressed","focus"]:
		var style := _surface(Color.TRANSPARENT,Color.TRANSPARENT,0)
		style.set_border_width_all(0)
		style.content_margin_left = 24
		style.content_margin_right = 52
		if state != "normal":
			style.border_width_left = 2
			style.border_color = RED
		button.add_theme_stylebox_override(state,style)
	return button


func _row(parent: Node, text: String) -> HBoxContainer:
	var panel := PanelContainer.new()
	var style := _surface(Color.TRANSPARENT,Color("282520"),0)
	style.set_border_width_all(0)
	style.border_width_bottom = 1
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 52
	row.add_theme_constant_override("separation",20)
	panel.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	return row


func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150,50)
	parent.add_child(button)
	button.pressed.connect(callback)
	return button


func _choice(parent: Node, label: String, key: String, options: Array) -> void:
	var option := OptionButton.new()
	if key == "texture_detail":
		option.tooltip_text = "Adjusts mipmap sharpness. Lower detail uses coarser texture mipmaps."
	if key == "world_detail":
		option.tooltip_text = "Controls how quickly meshes switch to simpler geometry over distance."
	if key == "upscaler":
		option.tooltip_text = "Draws the 3D image smaller and enlarges it. Menus and HUD always stay at full resolution. DLSS needs a GeForce RTX card."
	if key == "upscale_quality":
		option.tooltip_text = "How small the 3D image is drawn. Native only smooths edges, Performance draws a quarter of the pixels."
	if key == "frame_generation":
		option.tooltip_text = "Adds AI-made frames between the drawn ones. Looks smoother, but does not make the controls faster. Best above 50 FPS. Turns vertical sync off."
	if key == "reflex":
		option.tooltip_text = "Shortens the delay between mouse and picture when the graphics card is at its limit. Always on with frame generation."
	if key == "graphics_api":
		option.tooltip_text = "DLSS, frame generation and Reflex only work with Vulkan. The first start after a change takes longer."
	if key == "grass_quality":
		option.tooltip_text = "Grass and forest-floor plants (weeds, nettles, ferns, moss): density and how far they are drawn."
	if key == "planar_reflections":
		option.tooltip_text = "The forest and the log crossings mirrored in the river. Costs nothing away from the water."
	if key == "detail_distance":
		option.tooltip_text = "How far away props, rubble, plants and stains stay visible (for example in the palace ruins)."
	option.custom_minimum_size.x = 240
	option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for text in options:
		option.add_item(text)
	_row(parent,label).add_child(option)
	option.item_selected.connect(func(index): draft[key] = index)
	widgets[key] = option


func _toggle(parent: Node, label: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = "Off"
	toggle.add_theme_font_override("font",_mono_font())
	toggle.add_theme_font_size_override("font_size",18)
	toggle.add_theme_color_override("font_color",MUTED)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle.custom_minimum_size.x = 130
	_row(parent,label).add_child(toggle)
	toggle.toggled.connect(func(enabled): draft[key] = enabled)
	toggle.toggled.connect(func(enabled): toggle.text = "On" if enabled else "Off")
	widgets[key] = toggle


func _slider(parent: Node, label: String, key: String, minimum: float, maximum: float, step: float) -> void:
	var row := _row(parent,label)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 200
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	row.add_child(slider)
	var number := Label.new()
	number.add_theme_font_override("font",_mono_font())
	number.add_theme_font_size_override("font_size",18)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	number.custom_minimum_size.x = 110 if key == "fps_limit" else 65
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	slider.value_changed.connect(func(value):
		if key == "fps_limit":
			draft[key] = 0 if value >= FPS_SLIDER_UNCAPPED else int(value)
			number.text = "Uncapped" if draft[key] == 0 else str(draft[key])
		else:
			draft[key] = value
			number.text = str(snappedf(value,0.1)))
	widgets[key] = [slider,number]


func _refresh_widgets() -> void:
	for key in widgets:
		var widget = widgets[key]
		if widget is Array:
			if key == "fps_limit":
				widget[0].set_value_no_signal(FPS_SLIDER_UNCAPPED if float(draft[key]) <= 0 else float(draft[key]))
				widget[1].text = "Uncapped" if float(draft[key]) <= 0 else str(int(draft[key]))
			else:
				widget[0].set_value_no_signal(float(draft[key]))
				widget[1].text = str(snappedf(float(draft[key]),0.1))
		elif widget is OptionButton:
			widget.select(clampi(int(draft[key]),0,widget.item_count-1))
		elif widget is CheckButton:
			widget.set_pressed_no_signal(bool(draft[key]))
			widget.text = "On" if bool(draft[key]) else "Off"
		elif widget is Button and key.begins_with("pad_"):
			widget.text = Controller.button_name(int(draft[key]))
		elif widget is Button:
			widget.text = OS.get_keycode_string(int(draft[key]))
	_refresh_upscaling()


func _on_upscaler_selected(index: int) -> void:
	if index == 3:
		draft.graphics_api = 1  # DLSS only runs on Vulkan
	else:
		draft.frame_generation = 0
	_refresh_widgets()


func _on_frame_generation_selected(index: int) -> void:
	if index > 0:
		draft.upscaler = 3
		draft.graphics_api = 1
	_refresh_widgets()


func _on_graphics_api_selected(index: int) -> void:
	if index == 0:
		draft.frame_generation = 0
		if int(draft.upscaler) == 3:
			draft.upscaler = 2
	_refresh_widgets()


## Greys out what has no effect with the chosen method or on this computer.
func _refresh_upscaling() -> void:
	if upscaling_info == null:
		return
	var method := int(draft.upscaler)
	var temporal := method >= 2
	var dlss_missing := not nvidia.dlss_problem().is_empty()
	widgets.upscaler.set_item_disabled(3, dlss_missing)
	widgets.upscale_quality.disabled = not temporal
	widgets.render_scale[0].editable = not temporal
	widgets.render_scale[0].get_parent().modulate.a = 0.45 if temporal else 1.0
	widgets.dynamic_resolution.disabled = temporal
	widgets.target_fps.disabled = temporal or not bool(draft.dynamic_resolution)
	for key in ["msaa", "fxaa", "taa"]:
		widgets[key].disabled = temporal
		widgets[key].tooltip_text = "FSR 2.2 and DLSS smooth the edges themselves." if temporal else ""
	widgets.frame_generation.disabled = not nvidia.frame_generation_problem().is_empty()
	for index in range(2, 5):
		widgets.frame_generation.set_item_disabled(index, index > nvidia.max_multiplier())
	widgets.reflex.disabled = nvidia.addon == null
	widgets.vsync.disabled = nvidia.wants_frame_generation(draft)
	widgets.vsync.tooltip_text = "Frame generation needs vertical sync off." if widgets.vsync.disabled else ""
	upscaling_info.text = nvidia.describe(draft)


func _listen(action: String) -> void:
	listening_pad_action = ""
	listening_action = action
	status.text = "Press a key for " + action.replace("_"," ") + ". Escape cancels."


func _listen_pad(action: String) -> void:
	listening_action = ""
	listening_pad_action = action
	widgets["pad_"+action].text = "…"
	status.text = "Press a controller button for " + action.replace("_"," ") + ". Menu or Escape cancels."


func _preset(quality: String) -> void:
	var index := PRESET_NAMES.find(quality)
	if index < 0:
		return
	_merge_preset(draft,index)
	_refresh_widgets()
	status.text = quality + " preset selected. Apply to save."


## A preset sets the upscaler too, but someone who chose DLSS keeps it.
func _merge_preset(target: Dictionary, index: int) -> void:
	var keep_dlss := int(target.upscaler) == 3
	target.merge(QUALITY_PRESETS[index],true)
	target.quality_preset = index
	if keep_dlss:
		target.upscaler = 3


func apply_draft() -> void:
	listening_action = ""
	listening_pad_action = ""
	previous_values = values.duplicate()
	var display_changed: bool = draft.window_mode != values.window_mode or draft.resolution != values.resolution
	values = draft.duplicate()
	_apply(values,display_changed)
	var restart := nvidia.write_startup_file(values)
	if display_changed:
		confirmation_seconds = 20
		confirm.popup_centered(Vector2i(480,180))
	else:
		_save()
	if not restart.is_empty():
		status.text = restart
	_refresh_upscaling()


func _keep_display() -> void:
	confirmation_seconds = 0
	_save()


func _revert_display() -> void:
	confirmation_seconds = 0
	confirm.hide()
	values = previous_values.duplicate()
	draft = values.duplicate()
	_apply(values,true)
	nvidia.write_startup_file(values)
	_refresh_widgets()
	status.text = "Previous settings restored."


func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("meta","preset_version",PRESET_VERSION)
	for key in values:
		config.set_value("settings",key,values[key])
	status.text = "Settings saved." if config.save(CONFIG_PATH) == OK else "Settings applied. Could not save to disk."


func _apply(settings: Dictionary, change_display: bool) -> void:
	var viewport := get_viewport()
	var upscaler := clampi(int(settings.upscaler), 0, 3)
	var dynamic := bool(settings.dynamic_resolution) and upscaler < 2
	if dynamic and upscaler == 0:
		upscaler = 1
	var was_dlss := nvidia.is_drawing()
	var dlss := nvidia.apply(settings)
	if upscaler == 3 and not dlss:
		upscaler = 2  # until DLSS can run (another computer, or before the restart), FSR 2.2 takes its place
	viewport.msaa_3d = 0 if upscaler >= 2 else clampi(int(settings.msaa),0,3)
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if settings.fxaa and upscaler < 2 else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_taa = bool(settings.taa) and upscaler < 2
	var quality_scale: float = NvidiaFeatures.QUALITY_SCALES[clampi(int(settings.upscale_quality), 0, 4)]
	var scale := quality_scale if upscaler >= 2 else clampf(float(settings.render_scale)/100,0.5,1)
	# While DLSS draws, the add-on sets scaling mode and scale itself.
	if not (dlss and bool(nvidia.addon.is_dlss_active())):
		_set_scaling(upscaler, scale, dynamic)
	if was_dlss and not dlss:
		# The add-on hands the picture back a frame later, with the scaling it found when it started.
		_scale_after_dlss(upscaler, scale, dynamic)
	viewport.anisotropic_filtering_level = ANISOTROPY[clampi(int(settings.anisotropic),0,4)]
	viewport.texture_mipmap_bias = [0.0,0.75,1.5][clampi(int(settings.texture_detail),0,2)]
	viewport.mesh_lod_threshold = LOD_THRESHOLDS[clampi(int(settings.world_detail),0,3)]
	var shadow_res := clampi(int(settings.shadow_resolution),0,3)
	viewport.positional_shadow_atlas_size = POSITIONAL_SHADOW_SIZES[shadow_res]
	RenderingServer.directional_shadow_atlas_set_size(DIRECTIONAL_SHADOW_SIZES[shadow_res], true)
	var soft_quality: int = SOFT_SHADOW_QUALITY[clampi(int(settings.shadow_quality),0,3)]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft_quality)
	for light in directional_lights:
		if is_instance_valid(light):
			light.directional_shadow_max_distance = minf(directional_lights[light][0], clampf(float(settings.shadow_distance), 20.0, 400.0))
			light.directional_shadow_mode = mini(directional_lights[light][1], [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
				DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][clampi(int(settings.shadow_quality),0,3)])
	_apply_world_systems(settings)
	_apply_adaptive(settings, dynamic, scale)
	var ultra := int(settings.quality_preset) == 4
	var ao_quality := RenderingServer.ENV_SSAO_QUALITY_HIGH if ultra else RenderingServer.ENV_SSAO_QUALITY_MEDIUM
	RenderingServer.environment_set_ssao_quality(ao_quality, true, 0.5, 2, 30.0, 80.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(96 if ultra else 64, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	# A third cheaper, and the glow looks the same.
	RenderingServer.environment_glow_set_use_bicubic_upscale(false)
	Engine.max_fps = 0 if float(settings.fps_limit) <= 0 else clampi(int(settings.fps_limit),30,240)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync and not (dlss and nvidia.wants_frame_generation(settings)) else DisplayServer.VSYNC_DISABLED)
	if change_display:
		var mode := clampi(int(settings.window_mode),0,2)
		DisplayServer.window_set_mode([DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][mode])
		if mode != 1:
			DisplayServer.window_set_size(RESOLUTIONS[clampi(int(settings.resolution),0,3)])
	if DisplayServer.get_name() != "headless":
		_apply_vegetation(settings)
	if depth_attributes:
		depth_attributes.dof_blur_far_enabled = settings.depth_of_field
	if river_material:
		river_material.set_shader_parameter("full_refraction", settings.water_refraction)
	var volumetric: bool = settings.light_beams if visuals else settings.volumetric_fog
	for environment in environments:
		var baseline: Array = environment_baselines[environment]
		environment.sdfgi_enabled = settings.sdfgi
		environment.ssao_enabled = settings.ssao
		var reflections := clampi(int(settings.reflections), 0, 2)
		environment.ssr_enabled = reflections > 0
		environment.ssr_max_steps = 64 if reflections == 2 else 32
		# Bounce light costs several milliseconds. Levels that ask for it get it with the other Ultra effects.
		environment.ssil_enabled = bool(settings.ssil) or (not visuals and baseline[6] and settings.ssao and settings.volumetric_fog)
		environment.fog_enabled = settings.fog
		# The Dancing Lady's street lamps light up the fog, which is cheap enough for Medium.
		var lamp_fog: bool = environment.has_meta(&"lamp_fog") and settings.fog and int(settings.quality_preset) > 1
		environment.volumetric_fog_enabled = volumetric or lamp_fog
		environment.fog_density = baseline[4]
		environment.volumetric_fog_density = baseline[5]
		if environment.volumetric_fog_enabled:
			environment.volumetric_fog_length = 64.0
			environment.volumetric_fog_temporal_reprojection_enabled = true
			# The default (0.9) keeps old light for about 20 frames: the flashlight beam dragged behind fast turns.
			environment.volumetric_fog_temporal_reprojection_amount = FOG_REPROJECTION
			environment.volumetric_fog_density = float(baseline[5])*0.25
			if settings.fog and not lamp_fog:
				environment.fog_density = float(baseline[4])*0.85
		environment.ambient_light_source = baseline[0]
		environment.ambient_light_color = baseline[1]
		environment.ambient_light_energy = baseline[2]
		environment.ambient_light_sky_contribution = baseline[3]
		if not settings.sdfgi and int(baseline[0]) == Environment.AMBIENT_SOURCE_BG:
			# Use the level's existing ambient palette as an inexpensive indirect-light fallback.
			environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			environment.ambient_light_color = ambient_fallback[0]
			environment.ambient_light_energy = ambient_fallback[1]
			environment.ambient_light_sky_contribution = 0.0
		environment.adjustment_enabled = true
		environment.adjustment_brightness = clampf(float(settings.brightness)/100,0.6,1.5)
	for light in lights:
		if is_instance_valid(light):
			light.shadow_enabled = bool(settings.shadows) and lights[light]
	if visuals:
		visuals.apply(settings)
	for effect in particles:
		if is_instance_valid(effect):
			_apply_particle(effect,int(settings.particles))
	if player:
		player.camera.fov = clampf(float(settings.fov),55,110)
		player.mouse_sensitivity = clampf(float(settings.sensitivity)/1000,0.0002,0.006)
		player.invert_mouse_y = settings.invert_y
		player.motion_blur_enabled = bool(settings.motion_blur)
		player.set_meta(&"camera_shake", bool(settings.camera_shake))
		player.set_meta(&"scream_effect", bool(settings.scream_effect))
		player.get_node("HealthHUD").visible = settings.hud and not player.held_phone.presenting
		player.get_node("HealthHUD/Crosshair").visible = settings.crosshair
	get_tree().call_group(&"detail_distance_listener", &"set_detail_scale",
		DETAIL_DISTANCE_SCALES[clampi(int(settings.detail_distance), 0, 2)])
	fps_label.visible = settings.show_fps
	var volume_buses := {"master_volume":"Master", "music_volume":"Music", "effects_volume":"SFX",
		"ambience_volume":"Ambience", "monster_volume":"Voice/Monster", "player_voice_volume":"Player Voice"}
	for key: String in volume_buses:
		var bus: String = volume_buses[key]
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus),linear_to_db(clampf(float(settings[key])/100,0.0001,1)))
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus),float(settings[key]) <= 0)
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		var key_event := InputEventKey.new()
		key_event.physical_keycode = int(settings["key_"+action])
		InputMap.action_add_event(action,key_event)
	var pad_bindings := {}
	for action in Controller.PAD_DEFAULTS:
		pad_bindings[action] = int(settings["pad_"+action])
	Controller.apply_pad_bindings(pad_bindings)
	Controller.look_speed = clampf(float(settings.look_speed),60,360)
	Controller.invert_look_y = settings.invert_look_y
	Controller.vibration = settings.vibration
	Subtitles.enabled = settings.subtitles
	Subtitles.size_index = int(settings.subtitle_size)
	if not settings.subtitles:
		Subtitles.clear()
	if player:
		player.inventory_menu.refresh_control_hints()


## Level systems that are not part of the Environment: grass density, fir detail and shadows,
## terrain tessellation. Missing nodes (other levels) are simply skipped.
func _apply_world_systems(settings: Dictionary) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var grass := scene.get_node_or_null("ShortGrass")
	if grass and grass.has_method("set_quality_level"):
		grass.set_quality_level(clampi(int(settings.grass_quality), 0, 4))
	var plants := scene.get_node_or_null("ForestVegetation")
	if plants and plants.has_method("set_quality_level"):
		plants.set_quality_level(clampi(int(settings.grass_quality), 0, 4))
	if forest and "tree_shadows" in forest:
		forest.tree_shadows = bool(settings.tree_shadows)
	for terrain in scene.find_children("*", "Terrain3D", false, false):
		if not terrain.has_meta("authored_tessellation"):
			terrain.set_meta("authored_tessellation", int(terrain.get("tessellation_level")))
		var authored: int = terrain.get_meta("authored_tessellation")
		var wanted := mini(authored, [0, 1, authored][clampi(int(settings.terrain_detail), 0, 2)])
		if int(terrain.get("tessellation_level")) != wanted:
			terrain.set("tessellation_level", wanted)


func _set_scaling(upscaler: int, scale: float, dynamic: bool) -> void:
	var viewport := get_viewport()
	viewport.scaling_3d_scale = scale
	if upscaler >= 2:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		viewport.fsr_sharpness = 0.5
	elif upscaler == 1 and (scale < 1.0 or dynamic):
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		# Mild sharpening: strong FSR 1 sharpening makes the grass and fir needles shimmer.
		viewport.fsr_sharpness = 0.35
	else:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR


func _scale_after_dlss(upscaler: int, scale: float, dynamic: bool) -> void:
	for i in 3:
		await get_tree().process_frame
	if not nvidia.is_drawing():
		_set_scaling(upscaler, scale, dynamic)


func _apply_adaptive(settings: Dictionary, dynamic: bool, scale: float) -> void:
	if dynamic:
		if adaptive == null:
			adaptive = AdaptiveResolution.new()
			add_child(adaptive)
		adaptive.configure(get_viewport(), TARGET_FPS[clampi(int(settings.target_fps), 0, 3)],
			clampf(float(settings.render_scale) / 100.0, 0.5, 1.0))
	elif adaptive:
		adaptive.queue_free()
		adaptive = null
		get_viewport().scaling_3d_scale = scale


func toggle_performance_overlay() -> void:
	if overlay and is_instance_valid(overlay):
		overlay.queue_free()
		overlay = null
	else:
		overlay = PerformanceOverlay.new()
		overlay.settings = self
		get_tree().root.add_child(overlay)


## Applies a preset by index and saves it (used by Auto-detect).
func apply_preset_index(index: int, message: String) -> void:
	index = clampi(index, 0, QUALITY_PRESETS.size() - 1)
	_merge_preset(values, index)
	draft = values.duplicate()
	_apply(values, false)
	_save()
	_refresh_widgets()
	if status:
		status.text = message


func _apply_vegetation(settings: Dictionary) -> void:
	var near_distance := clampf(float(settings.tree_detail), 10.0, 100.0)
	var far_distance := maxf(float(settings.tree_distance), 0.0)
	if forest:
		forest.set_quality(near_distance, far_distance, settings.shadows and bool(settings.tree_shadows))
	for asset in terrain_tree_assets:
		var ranges := terrain_tree_assets[asset]
		for lod in ranges.size():
			var property := "lod%d_range" % lod
			var distance := ranges[lod] * (minf(near_distance / 28.0, 1.2) if lod == 0 else 1.0)
			if far_distance > 0.0:
				distance = minf(distance, far_distance)
			if not is_equal_approx(float(asset.get(property)), distance):
				asset.set(property, distance)
	for batch in woodland_batches:
		if is_instance_valid(batch):
			batch.lod_bias = clampf(near_distance / 28.0, 0.55, 1.15)
			batch.visibility_range_end = far_distance
