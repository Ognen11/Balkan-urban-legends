extends CanvasLayer

const CONFIG_PATH := "user://settings.cfg"
const FPS_SLIDER_UNCAPPED := 250.0
const PRESET_VERSION := 2
const PRESET_NAMES := ["Low","Medium","High","Ultra"]
# Preserve full texture resolution and native rendering even on the faster presets.
const QUALITY_PRESETS := [
	{"msaa":1, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":1,
		"tree_detail":18, "tree_distance":250, "shadows":true, "shadow_resolution":0,
		"sdfgi":false, "ssao":false, "ssr":false, "fog":true, "volumetric_fog":false, "particles":0},
	{"msaa":1, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":1,
		"tree_detail":22, "tree_distance":350, "shadows":true, "shadow_resolution":1,
		"sdfgi":false, "ssao":false, "ssr":false, "fog":true, "volumetric_fog":false, "particles":1},
	{"msaa":1, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":2,
		"tree_detail":28, "tree_distance":450, "shadows":true, "shadow_resolution":1,
		"sdfgi":false, "ssao":true, "ssr":false, "fog":true, "volumetric_fog":false, "particles":2},
	{"msaa":2, "fxaa":false, "render_scale":100, "texture_detail":0, "world_detail":2,
		"tree_detail":32, "tree_distance":600, "shadows":true, "shadow_resolution":2,
		"sdfgi":false, "ssao":true, "ssr":false, "fog":true, "volumetric_fog":true, "particles":2},
]
const RESOLUTIONS := [Vector2i(1280,720), Vector2i(1600,900), Vector2i(1920,1080), Vector2i(2560,1440)]
const ACTIONS := {"move_forward":KEY_W, "move_back":KEY_S, "move_left":KEY_A, "move_right":KEY_D,
	"jump":KEY_SPACE, "sprint":KEY_SHIFT, "interact":KEY_E, "flashlight_toggle":KEY_F}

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
var previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var menu_open := false
var player: CharacterBody3D
var forest: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	player = get_parent()
	_initialize.call_deferred()


func _initialize() -> void:
	var scene := get_tree().current_scene
	forest = scene.get_node_or_null("FirForest")
	for node in scene.find_children("*", "", true, false):
		if node is WorldEnvironment and node.environment and not environments.has(node.environment):
			environments.append(node.environment)
		if node is Light3D:
			lights[node] = node.shadow_enabled
		if node is GPUParticles3D or node is CPUParticles3D:
			particles[node] = node.amount
		if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
			audio_sources.append(node)
	_setup_audio()
	_setup_actions()
	var env: Environment = player.get_world_3d().environment
	for environment in environments:
		if not environment.has_meta("settings_lighting_baseline"):
			environment.set_meta("settings_lighting_baseline",[
				environment.ambient_light_source,environment.ambient_light_color,
				environment.ambient_light_energy,environment.ambient_light_sky_contribution,
				environment.fog_density,environment.volumetric_fog_density])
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
		"particles":2, "fov":player.camera.fov, "sensitivity":player.mouse_sensitivity*1000,
		"invert_y":false, "master_volume":100, "music_volume":100, "effects_volume":100,
		"brightness":100, "show_fps":false, "crosshair":true, "hud":true}
	defaults.merge(QUALITY_PRESETS[2],true)
	defaults.quality_preset = 2
	if int(defaults.resolution) < 0:
		defaults.resolution = 2
	for action in ACTIONS:
		defaults["key_"+action] = ACTIONS[action]
	values = defaults.duplicate()
	var config := ConfigFile.new()
	var loaded_config := config.load(CONFIG_PATH) == OK
	if loaded_config:
		for key in defaults:
			var loaded = config.get_value("settings", key, defaults[key])
			if typeof(loaded) == typeof(defaults[key]) or (loaded is float and defaults[key] is int) or (loaded is int and defaults[key] is float):
				values[key] = loaded
	if loaded_config and int(config.get_value("meta","preset_version",0)) < PRESET_VERSION:
		# Upgrade old graphics values while retaining controls, display, audio and accessibility choices.
		var legacy_detail := int(values.tree_detail)
		var quality := [15,25,38,60].find(legacy_detail)
		if quality < 0:
			quality = 2
		values.merge(QUALITY_PRESETS[quality],true)
		values.quality_preset = quality
	values.fps_limit = 0 if float(values.fps_limit) <= 0 else clampi(int(values.fps_limit),30,240)
	draft = values.duplicate()
	_build_menu()
	_apply(values, loaded_config)
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		_route_audio.call_deferred(node)
	if node is GPUParticles3D or node is CPUParticles3D:
		_register_particle.call_deferred(node)


func _route_audio(source: Node) -> void:
	if is_instance_valid(source) and source.bus == &"Master":
		source.bus = &"Music" if "music" in String(source.name).to_lower() or "ambient" in String(source.name).to_lower() else &"Effects"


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
	for bus in ["Music","Effects"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
			AudioServer.set_bus_send(AudioServer.bus_count-1,"Master")
	for source in audio_sources:
		_route_audio(source)


func _input(event: InputEvent) -> void:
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
		if event.keycode == KEY_ESCAPE and player.health > 0 and confirm and not confirm.visible:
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


func _process(delta: float) -> void:
	if fps_label:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if confirmation_seconds > 0:
		confirmation_seconds -= delta
		confirm.dialog_text = "Keep these display settings?\nReverting in %d seconds." % ceili(confirmation_seconds)
		if confirmation_seconds <= 0:
			_revert_display()


func open_pause() -> void:
	if get_tree().paused:
		return
	previous_mouse_mode = Input.mouse_mode
	menu_open = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	backdrop.show()
	_show_pause()


func resume() -> void:
	listening_action = ""
	menu_open = false
	backdrop.hide()
	get_tree().paused = false
	Input.mouse_mode = previous_mouse_mode


func _show_pause() -> void:
	listening_action = ""
	settings_panel.hide()
	pause_panel.show()
	pause_panel.get_node("Buttons/Resume").grab_focus()


func open_settings() -> void:
	draft = values.duplicate()
	status.text = ""
	_refresh_widgets()
	pause_panel.hide()
	settings_panel.show()


func _build_menu() -> void:
	var theme := Theme.new()
	theme.default_font_size = 20
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#14201f")
	panel_style.border_color = Color("#647c6b")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 28
	panel_style.content_margin_right = 28
	panel_style.content_margin_top = 22
	panel_style.content_margin_bottom = 22
	theme.set_stylebox("panel","PanelContainer",panel_style)
	backdrop = ColorRect.new()
	backdrop.color = Color(0.015,0.025,0.023,0.9)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.theme = theme
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)
	pause_panel = PanelContainer.new()
	pause_panel.custom_minimum_size = Vector2(340,0)
	center.add_child(pause_panel)
	var buttons := VBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation",18)
	pause_panel.add_child(buttons)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",30)
	buttons.add_child(title)
	_button(buttons,"Resume",resume).name = "Resume"
	_button(buttons,"Settings",open_settings)
	_button(buttons,"Quit to desktop",func(): get_tree().quit())
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.anchor_left = 0.14
	settings_panel.anchor_right = 0.86
	settings_panel.anchor_top = 0.08
	settings_panel.anchor_bottom = 0.92
	backdrop.add_child(settings_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",14)
	settings_panel.add_child(content)
	var header := Label.new()
	header.text = "SETTINGS"
	header.add_theme_font_size_override("font_size",28)
	content.add_child(header)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(tabs)
	var display := _tab("Display")
	_choice(display,"Window mode","window_mode",["Windowed","Borderless fullscreen","Exclusive fullscreen"])
	_choice(display,"Resolution (windowed / exclusive)","resolution",["1280 × 720","1600 × 900","1920 × 1080","2560 × 1440"])
	_toggle(display,"Vertical sync","vsync")
	_slider(display,"FPS limit","fps_limit",30,FPS_SLIDER_UNCAPPED,10)
	_slider(display,"3D resolution scale (%)","render_scale",50,100,5)
	_toggle(display,"Show FPS","show_fps")
	var graphics := _tab("Graphics")
	var presets := HBoxContainer.new()
	graphics.add_child(presets)
	for quality in ["Low","Medium","High","Ultra"]:
		_button(presets,quality,_preset.bind(quality))
	_choice(graphics,"MSAA","msaa",["Off","2×","4×","8×"])
	_toggle(graphics,"FXAA","fxaa")
	_choice(graphics,"Texture detail","texture_detail",["High","Medium","Low"])
	_choice(graphics,"World geometry detail","world_detail",["Low","Medium","High"])
	_toggle(graphics,"Shadows","shadows")
	_toggle(graphics,"Global illumination (SDFGI)","sdfgi")
	_toggle(graphics,"Ambient occlusion (SSAO)","ssao")
	_toggle(graphics,"Screen-space reflections","ssr")
	_toggle(graphics,"Distance fog","fog")
	_toggle(graphics,"Volumetric fog","volumetric_fog")
	_choice(graphics,"Particle detail","particles",["Low","Medium","High"])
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
	var audio := _tab("Audio")
	_slider(audio,"Master volume (%)","master_volume",0,100,1)
	_slider(audio,"Music / ambience volume (%)","music_volume",0,100,1)
	_slider(audio,"Effects volume (%)","effects_volume",0,100,1)
	var accessibility := _tab("Accessibility")
	_slider(accessibility,"Brightness (%)","brightness",60,150,5)
	_toggle(accessibility,"Crosshair","crosshair")
	_toggle(accessibility,"Health and inventory HUD","hud")
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 30
	content.add_child(status)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",14)
	content.add_child(footer)
	_button(footer,"Apply and save",apply_draft)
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
	fps_label.position = Vector2(24,100)
	add_child(fps_label)
	backdrop.hide()


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",14)
	scroll.add_child(box)
	return box


func _row(parent: Node, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	parent.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150,42)
	parent.add_child(button)
	button.pressed.connect(callback)
	return button


func _choice(parent: Node, label: String, key: String, options: Array) -> void:
	var option := OptionButton.new()
	if key == "texture_detail":
		option.tooltip_text = "Adjusts mipmap sharpness. Lower detail uses coarser texture mipmaps."
	if key == "world_detail":
		option.tooltip_text = "Controls how quickly meshes switch to simpler geometry over distance."
	option.custom_minimum_size.x = 240
	for text in options:
		option.add_item(text)
	_row(parent,label).add_child(option)
	option.item_selected.connect(func(index): draft[key] = index)
	widgets[key] = option


func _toggle(parent: Node, label: String, key: String) -> void:
	var toggle := CheckButton.new()
	_row(parent,label).add_child(toggle)
	toggle.toggled.connect(func(enabled): draft[key] = enabled)
	widgets[key] = toggle


func _slider(parent: Node, label: String, key: String, minimum: float, maximum: float, step: float) -> void:
	var row := _row(parent,label)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 200
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	row.add_child(slider)
	var number := Label.new()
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
		elif widget is Button:
			widget.text = OS.get_keycode_string(int(draft[key]))


func _listen(action: String) -> void:
	listening_action = action
	status.text = "Press a key for " + action.replace("_"," ") + ". Escape cancels."


func _preset(quality: String) -> void:
	var index := PRESET_NAMES.find(quality)
	if index < 0:
		return
	draft.merge(QUALITY_PRESETS[index],true)
	draft.quality_preset = index
	_refresh_widgets()
	status.text = quality + " preset selected. Apply to save."


func apply_draft() -> void:
	listening_action = ""
	previous_values = values.duplicate()
	var display_changed: bool = draft.window_mode != values.window_mode or draft.resolution != values.resolution
	values = draft.duplicate()
	_apply(values,display_changed)
	if display_changed:
		confirmation_seconds = 20
		confirm.popup_centered(Vector2i(480,180))
	else:
		_save()


func _keep_display() -> void:
	confirmation_seconds = 0
	_save()


func _revert_display() -> void:
	confirmation_seconds = 0
	confirm.hide()
	values = previous_values.duplicate()
	draft = values.duplicate()
	_apply(values,true)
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
	viewport.msaa_3d = clampi(int(settings.msaa),0,3)
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if settings.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_scale = clampf(float(settings.render_scale)/100,0.5,1)
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if viewport.scaling_3d_scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.fsr_sharpness = 0.2
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	viewport.texture_mipmap_bias = [0.0,0.75,1.5][clampi(int(settings.texture_detail),0,2)]
	viewport.mesh_lod_threshold = [4.0,2.0,1.0][clampi(int(settings.world_detail),0,2)]
	viewport.positional_shadow_atlas_size = [1024,2048,4096,8192][clampi(int(settings.shadow_resolution),0,3)]
	# Half-resolution AO and a small filtered fog volume keep the expensive effects bounded.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM,true,0.5,2,30.0,80.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(64,64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	Engine.max_fps = 0 if float(settings.fps_limit) <= 0 else clampi(int(settings.fps_limit),30,240)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	if change_display:
		var mode := clampi(int(settings.window_mode),0,2)
		DisplayServer.window_set_mode([DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][mode])
		if mode != 1:
			DisplayServer.window_set_size(RESOLUTIONS[clampi(int(settings.resolution),0,3)])
	if forest:
		forest.detail_distance = clampf(float(settings.tree_detail),10,100)
		forest.game_render_distance = maxf(float(settings.tree_distance),0)
		forest.last_camera_position = Vector3.INF
	for environment in environments:
		var baseline: Array = environment_baselines[environment]
		environment.sdfgi_enabled = settings.sdfgi
		environment.ssao_enabled = settings.ssao
		environment.ssr_enabled = settings.ssr
		environment.fog_enabled = settings.fog
		environment.volumetric_fog_enabled = settings.volumetric_fog
		environment.fog_density = baseline[4]
		environment.volumetric_fog_density = baseline[5]
		if settings.volumetric_fog:
			environment.volumetric_fog_length = 64.0
			environment.volumetric_fog_temporal_reprojection_enabled = true
			environment.volumetric_fog_density = float(baseline[5])*0.25
			if settings.fog:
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
	for effect in particles:
		if is_instance_valid(effect):
			_apply_particle(effect,int(settings.particles))
	player.camera.fov = clampf(float(settings.fov),55,110)
	player.mouse_sensitivity = clampf(float(settings.sensitivity)/1000,0.0002,0.006)
	player.invert_mouse_y = settings.invert_y
	player.get_node("HealthHUD").visible = settings.hud
	player.get_node("HealthHUD/Crosshair").visible = settings.crosshair
	fps_label.visible = settings.show_fps
	for key in ["master_volume","music_volume","effects_volume"]:
		var bus: String = {"master_volume":"Master","music_volume":"Music","effects_volume":"Effects"}[key]
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus),linear_to_db(clampf(float(settings[key])/100,0.0001,1)))
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus),float(settings[key]) <= 0)
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		var key_event := InputEventKey.new()
		key_event.physical_keycode = int(settings["key_"+action])
		InputMap.action_add_event(action,key_event)
