extends Node
## Look and lighting upgrade of the Drekavac level (and only that level), driven by the graphics settings (UI/game_settings.gd).
##
## It adds nothing to the scene files. When a level starts it:
##   - gives the night levels without any sky light a moon that matches the painted one, with soft shadows
##   - tunes ambient occlusion, volumetric light, glow and the colour grade of the level's environment
##   - puts a lens pattern on the player's flashlight and lets its beam show in the mist
##   - lets thin leaves, needles and wax pass light, and gives skin subsurface scattering
##   - uses the AO channel that ARM textures already contain
##   - adds floating dust and falling needles around the player
##   - adds a planar reflection to the river
## Every part can be switched off in Settings > Graphics and is scaled by the presets.
## Notes and measured cost: optimization/reports/VISUAL_UPGRADE.md

const FOLDER := "res://optimization/graphics/visual_upgrade/"
const PlanarReflection := preload(FOLDER + "planar_reflection.gd")
const VIGNETTE := preload(FOLDER + "vignette.gdshader")
const LUT_SIZE := 24
const MATERIAL_BUDGET_USEC := 1200
## Render layer 17: detailed firs (31-71k triangles). Render layer 18: the four-triangle photo cards of the
## same firs, which only cast the moon's shadow. The moon skips the first and every other light skips the second.
const LAYER_DETAILED_FIRS := 1 << 16
const LAYER_MOON_CARDS := 1 << 17

## Leaves and needles that should glow softly when the light is behind them (matched in resource paths).
const FOLIAGE := {"weed_plant": Color(0.20, 0.26, 0.09), "nettle": Color(0.20, 0.27, 0.09), "fern": Color(0.19, 0.25, 0.09),
	"shrub": Color(0.17, 0.21, 0.08), "ivy": Color(0.15, 0.20, 0.07), "twig": Color(0.07, 0.10, 0.045),
	"tree_leaves": Color(0.16, 0.2, 0.07), "grass_bermuda": Color(0.17, 0.2, 0.08)}
const WAX := ["wax"]
## Characters whose skin gets subsurface scattering (node paths or groups that exist only in their level).
const SKIN_WORDS := ["skin", "flesh", "face", "hands"]
const NOT_SKIN := ["cloth", "shirt", "boot", "shoe", "hair", "metal", "leather", "dress", "coat", "pants", "eye", "teeth"]

## How dark the level is. 1.0 = the light it was built with, smaller = darker.
## moon: energy of the moonlight, ambient: light in the shadows, fog: glow of the distant mist,
## exposure: everything at once, lamps and flashlight included (so it stays at 1.0:
## the flashlight and the candles stay strong while the night around them gets darker).
const DARKNESS := {"moon": 1.6, "ambient": 0.56, "fog": 0.36, "exposure": 1.0}

## shadows / highlights tint, contrast, black lift, mid gamma, red restraint, saturation
const GRADE := {"shadow": Color(0.90, 1.00, 1.13), "light": Color(1.05, 1.01, 0.94), "contrast": 0.04, "lift": 0.003, "gamma": 0.96, "reds": 0.24, "saturation": 1.02}

var scene: Node
var player: CharacterBody3D
var environments: Array[Environment] = []
var moon: DirectionalLight3D
var reflection: Node
var vignette: ColorRect
var motes: GPUParticles3D
var needles: GPUParticles3D

var _lut: ImageTexture3D
var _baseline := {}
var _beam_baseline := {}
var _cookie: ImageTexture
var _pending_nodes: Array[Node] = []      # subtrees still to be walked
var _added_nodes: Array[Node] = []        # single nodes that appeared later (chunks, pickups, effects)
var _seen_materials := {}
var _skin_materials: Array[BaseMaterial3D] = []
var _skin_on := false
var _original := {}  # material -> {property: value} from before the upgrade
var _had_debanding := false
var _moon_cards: Array[MultiMeshInstance3D] = []
var _foliage := {}  # material -> translucency colour
var _roof_check := 0.0
var _under_roof := false


## Materials and the main viewport outlive the level. Leaving Drekavac puts them back, so nothing of this
## shows in the next level (the player's own materials, for example, are shared by all of them).
func _exit_tree() -> void:
	for material: BaseMaterial3D in _original:
		for property: String in _original[material]:
			material.set(property, _original[material][property])
	_original.clear()
	get_tree().root.use_debanding = _had_debanding
	RenderingServer.sub_surface_scattering_set_quality(ProjectSettings.get_setting("rendering/environment/subsurface_scattering/subsurface_scattering_quality", 1))


## Remembers a material's own values before the first change.
func _remember(material: BaseMaterial3D, properties: Array) -> void:
	var kept: Dictionary = _original.get_or_add(material, {})
	for property: String in properties:
		if not kept.has(property):
			kept[property] = material.get(property)


func setup(level: Node, owner_player: CharacterBody3D, level_environments: Array[Environment], river_material: ShaderMaterial) -> void:
	scene = level
	player = owner_player
	environments = level_environments
	_had_debanding = get_tree().root.use_debanding
	for environment in environments:
		if not environment.has_meta(&"visual_baseline"):
			environment.set_meta(&"visual_baseline", {
				"glow_enabled": environment.glow_enabled, "glow_intensity": environment.glow_intensity,
				"glow_bloom": environment.glow_bloom, "glow_hdr_threshold": environment.glow_hdr_threshold,
				"glow_blend_mode": environment.glow_blend_mode,
				"ssao_radius": environment.ssao_radius, "ssao_intensity": environment.ssao_intensity,
				"ssao_power": environment.ssao_power, "ssao_light_affect": environment.ssao_light_affect,
				"ssao_ao_channel_affect": environment.ssao_ao_channel_affect,
				"adjustment_color_correction": environment.adjustment_color_correction,
				"fog_light_energy": environment.fog_light_energy, "tonemap_exposure": environment.tonemap_exposure,
				"ambient_light_energy": environment.ambient_light_energy,
				"volumetric_fog_emission_energy": environment.volumetric_fog_emission_energy,
				"volumetric_fog_albedo": environment.volumetric_fog_albedo,
				"volumetric_fog_gi_inject": environment.volumetric_fog_gi_inject})
		_baseline[environment] = environment.get_meta(&"visual_baseline")
	_add_moon()
	_add_vignette()
	_add_particles()
	var river := scene.get_node_or_null("River") as MeshInstance3D
	if river and river_material and river.has_method("_row_at") and river_material.shader:
		reflection = PlanarReflection.new()
		reflection.name = "PlanarReflection"
		reflection.material = river_material
		add_child(reflection)
		reflection.setup(scene, river)
	# Materials are visited a few per frame, so this never adds a loading hitch.
	_pending_nodes.assign([scene])
	get_tree().node_added.connect(_on_node_added)


## Puts everything back to how the level looked before the upgrade (used by the before/after tool).
func bypass(settings: Dictionary) -> void:
	var plain := settings.duplicate()
	for key in ["glow", "color_grade", "vignette", "skin_light", "light_beams"]:
		plain[key] = false
	plain.planar_reflections = 0
	apply(plain)
	for environment in environments:
		environment.volumetric_fog_enabled = false
		environment.sdfgi_enabled = bool(settings.sdfgi)
		for key: String in _baseline[environment]:
			environment.set(key, _baseline[environment][key])
	if moon:
		moon.visible = false
	motes.visible = false
	if needles:
		needles.process_mode = Node.PROCESS_MODE_DISABLED
		needles.visible = false
	for beam: SpotLight3D in _beam_baseline:
		if is_instance_valid(beam):
			beam.light_projector = _beam_baseline[beam]
			beam.shadow_blur = 1.0
			beam.light_volumetric_fog_energy = 1.0


## Called by game_settings.gd at the end of every _apply().
func apply(settings: Dictionary) -> void:
	var preset := clampi(int(settings.quality_preset), 0, 4)
	var shadow_quality := clampi(int(settings.shadow_quality), 0, 3)
	get_viewport().use_debanding = true
	for environment in environments:
		_apply_environment(environment, settings, preset)
	if moon:
		moon.visible = true
		moon.shadow_enabled = bool(settings.shadows)
		# The moon keeps its own, shorter shadow range: the light is weak, and far shadows vanish in the mist.
		moon.directional_shadow_max_distance = minf(float(settings.shadow_distance), [30.0, 45.0, 60.0, 80.0][shadow_quality])
		for card in _moon_cards:
			if is_instance_valid(card):
				card.visibility_range_end = moon.directional_shadow_max_distance + 45.0
		moon.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
			DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS][shadow_quality]
		moon.shadow_blur = [1.0, 1.3, 1.8, 2.2][shadow_quality]
	_apply_flashlight()
	vignette.visible = bool(settings.vignette)
	if motes:
		motes.emitting = true
		motes.visible = int(settings.particles) > 0
	if reflection:
		reflection.set_quality(int(settings.planar_reflections))
	RenderingServer.sub_surface_scattering_set_quality(
		RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM if preset == 4 else RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW)
	_set_skin(bool(settings.skin_light))


func _apply_environment(environment: Environment, settings: Dictionary, preset: int) -> void:
	var base: Dictionary = _baseline[environment]
	var darkness: Dictionary = DARKNESS
	if moon:  # by day the level keeps its daylight
		environment.fog_light_energy = float(base.fog_light_energy) * float(darkness.fog)
		environment.volumetric_fog_emission_energy = float(base.volumetric_fog_emission_energy) * float(darkness.fog)
		environment.tonemap_exposure = float(base.tonemap_exposure) * float(darkness.exposure)
		if environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR:
			environment.ambient_light_energy = float(base.ambient_light_energy) * float(darkness.ambient)
	# Contact shadows that stay close to where things meet, instead of a wide grey veil.
	environment.ssao_radius = maxf(float(base.ssao_radius), 1.3)
	environment.ssao_intensity = maxf(float(base.ssao_intensity), 2.4)
	environment.ssao_power = 1.6
	environment.ssao_light_affect = 0.12
	environment.ssao_ao_channel_affect = 0.4
	if bool(settings.glow):
		environment.glow_enabled = true
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		environment.glow_intensity = 0.55
		environment.glow_bloom = 0.0
		environment.glow_hdr_threshold = 1.05
	else:
		environment.glow_enabled = bool(base.glow_enabled)
		environment.glow_blend_mode = base.glow_blend_mode
		environment.glow_intensity = base.glow_intensity
		environment.glow_bloom = base.glow_bloom
		environment.glow_hdr_threshold = base.glow_hdr_threshold
	# adjustment_enabled is already on for the brightness setting, so the grade is one extra texture read.
	if bool(settings.color_grade):
		if _lut == null:
			_lut = _build_lut(GRADE)
		environment.adjustment_color_correction = _lut
	else:
		environment.adjustment_color_correction = base.adjustment_color_correction
	if moon:
		# Global illumination replaces the ambient light with bounced light, and at night there is hardly
		# any to bounce: it cost 1.3-3.5 ms (RTX 5070) and turned the forest floor pitch black.
		environment.sdfgi_enabled = false
	if bool(settings.light_beams):
		environment.volumetric_fog_length = 64.0
		environment.volumetric_fog_detail_spread = 2.0
		environment.volumetric_fog_gi_inject = 0.0
		environment.volumetric_fog_ambient_inject = 0.0


# --- moonlight -----------------------------------------------------------------------------------

## Sky3D switches both of its lights off at midnight, which leaves the forest with flat ambient light
## and no shadows. The night sky shader paints its own moon: this light comes from exactly there.
func _add_moon() -> void:
	var sun := scene.get_node_or_null("Sky3D/SunLight") as DirectionalLight3D
	var sky_moon := scene.get_node_or_null("Sky3D/MoonLight") as DirectionalLight3D
	if (sun and sun.visible and sun.light_energy > 0.05) or (sky_moon and sky_moon.visible and sky_moon.light_energy > 0.05):
		return  # daytime, or Sky3D already lights the night
	var azimuth := -152.5
	var elevation := 39.8
	var environment: Environment = scene.get_world_3d().environment if scene is Node3D else null
	if environment and environment.sky and environment.sky.sky_material is ShaderMaterial:
		var sky := environment.sky.sky_material as ShaderMaterial
		var painted_azimuth = sky.get_shader_parameter(&"moon_azimuth")
		var painted_elevation = sky.get_shader_parameter(&"moon_elevation")
		if painted_azimuth != null:
			azimuth = painted_azimuth
		if painted_elevation != null:
			elevation = painted_elevation
	var to_moon := Vector3(sin(deg_to_rad(azimuth)) * cos(deg_to_rad(elevation)), sin(deg_to_rad(elevation)),
		cos(deg_to_rad(azimuth)) * cos(deg_to_rad(elevation)))
	moon = DirectionalLight3D.new()
	moon.name = "MoonKey"
	moon.light_color = Color(0.62, 0.76, 1.0)
	moon.light_energy = DARKNESS.moon
	moon.light_specular = 0.15
	moon.light_volumetric_fog_energy = 0.2
	moon.shadow_normal_bias = 1.0
	moon.directional_shadow_fade_start = 0.75
	moon.directional_shadow_split_1 = 0.22
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.basis = Basis.looking_at(-to_moon, Vector3.UP)
	scene.add_child(moon)
	# The river has a light of its own for highlights. Line it up, so the glitter lies under the moon.
	var glitter := scene.get_node_or_null("River/RiverSurfaceLight") as DirectionalLight3D
	if glitter:
		glitter.global_basis = moon.basis
		glitter.light_energy *= 0.2
	_add_moon_cards()


## Rendering the detailed firs into the moon's shadow map cost about 3 ms in dense forest. The distant
## version of each tree is a photo on two crossed cards: its shadow looks the same on the ground, costs
## almost nothing, and also covers the trees beyond the detail distance, which cast no shadow at all before.
func _add_moon_cards() -> void:
	var forest := scene.get_node_or_null("FirForest")
	if forest == null or not "batches" in forest:
		return
	for batch in forest.batches:
		if not is_instance_valid(batch.detailed) or batch.original_distant == null:
			continue
		batch.detailed.layers = (batch.detailed.layers & ~1) | LAYER_DETAILED_FIRS
		var card := MultiMeshInstance3D.new()
		card.name = "MoonShadow" + String(batch.distant.name)
		card.multimesh = batch.original_distant
		card.material_override = batch.distant.material_override
		card.layers = LAYER_MOON_CARDS
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		card.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		card.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		card.transform = batch.distant.transform
		batch.distant.get_parent().add_child(card)
		_moon_cards.append(card)
	moon.shadow_caster_mask = 0xFFFFFFFF & ~(LAYER_DETAILED_FIRS | PlanarReflection.REFLECT_LAYER)
	for light in scene.find_children("*", "Light3D", true, false):
		_hide_cards_from(light)


func _hide_cards_from(light: Light3D) -> void:
	if light != moon:
		light.shadow_caster_mask &= ~LAYER_MOON_CARDS


# --- flashlight ----------------------------------------------------------------------------------

func _apply_flashlight() -> void:
	var beams: Array[SpotLight3D] = []
	if player and player.get("flashlight") is SpotLight3D:
		beams.append(player.get("flashlight"))
	for beam in get_tree().get_nodes_in_group(&"player_flashlight"):
		if beam is SpotLight3D and not beams.has(beam):
			beams.append(beam)
	for beam in beams:
		if not _beam_baseline.has(beam):
			_beam_baseline[beam] = beam.light_projector
		if beam.light_projector == null:
			if _cookie == null:
				_cookie = _build_cookie()
			beam.light_projector = _cookie
		beam.shadow_blur = 1.7
		beam.light_volumetric_fog_energy = 1.5


## Bright centre, a faint reflector ring and slightly uneven glass, like a real torch.
func _build_cookie() -> ImageTexture:
	const SIZE := 128
	var data := PackedByteArray()
	data.resize(SIZE * SIZE)
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.045
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5) / SIZE * 2.0 - Vector2.ONE
			var r := p.length()
			# Almost as bright as the plain beam: the pattern must not cost the player any sight.
			var value := 0.86 + 0.14 * exp(-r * r * 9.0)
			value += 0.07 * exp(-pow((r - 0.62) / 0.05, 2.0)) - 0.08 * exp(-pow((r - 0.49) / 0.06, 2.0))
			value *= 1.0 + 0.07 * noise.get_noise_2d(x, y)
			value *= 1.0 - smoothstep(0.86, 0.99, r)
			data[y * SIZE + x] = clampi(roundi(value * 255.0), 0, 255)
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_L8, data)
	image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# --- colour grade --------------------------------------------------------------------------------

func _build_lut(grade: Dictionary) -> ImageTexture3D:
	var slices: Array[Image] = []
	var last := float(LUT_SIZE - 1)
	var shadow: Color = grade.shadow
	var light: Color = grade.light
	for b in LUT_SIZE:
		var data := PackedFloat32Array()
		data.resize(LUT_SIZE * LUT_SIZE * 4)
		var o := 0
		for g in LUT_SIZE:
			for r in LUT_SIZE:
				var c := Vector3(r / last, g / last, b / last)
				var y := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				# Keep strong earth reds from dominating the frame.
				var red := clampf((c.x - maxf(c.y, c.z)) / maxf(c.x, 0.001), 0.0, 1.0)
				var warm := red * (1.0 - smoothstep(0.75, 1.0, c.x))
				c = c.lerp(Vector3.ONE * y, warm * float(grade.reds))
				c = (Vector3.ONE * y).lerp(c, float(grade.saturation))
				# Cool shadows, slightly warm lights.
				var t := smoothstep(0.02, 0.62, y)
				c *= Vector3(lerpf(shadow.r, light.r, t), lerpf(shadow.g, light.g, t), lerpf(shadow.b, light.b, t))
				for axis in 3:
					var v := clampf(c[axis], 0.0, 1.0)
					v = pow(v, float(grade.gamma))
					v = lerpf(v, v * v * (3.0 - 2.0 * v), float(grade.contrast))
					c[axis] = float(grade.lift) * (1.0 - v) + v
				data[o] = c.x
				data[o + 1] = c.y
				data[o + 2] = c.z
				data[o + 3] = 1.0
				o += 4
		var image := Image.create_from_data(LUT_SIZE, LUT_SIZE, false, Image.FORMAT_RGBAF, data.to_byte_array())
		image.convert(Image.FORMAT_RGBAH)
		slices.append(image)
	var texture := ImageTexture3D.new()
	texture.create(Image.FORMAT_RGBAH, LUT_SIZE, LUT_SIZE, LUT_SIZE, false, slices)
	return texture


func _add_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Vignette"
	layer.layer = -1  # over the 3D picture, under every HUD and screen effect
	add_child(layer)
	vignette = ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = VIGNETTE
	material.set_shader_parameter(&"strength", 0.42)
	vignette.material = material
	layer.add_child(vignette)


# --- particles -----------------------------------------------------------------------------------

func _add_particles() -> void:
	motes = _emitter("DustMotes", 110, 9.0, Vector3(9.0, 3.5, 9.0), 0.011, Color(0.86, 0.88, 0.84, 0.55), 0.03)
	var drift := motes.process_material as ParticleProcessMaterial
	drift.gravity = Vector3(0.0, -0.008, 0.0)
	drift.turbulence_enabled = true
	drift.turbulence_noise_strength = 0.12
	drift.turbulence_noise_scale = 3.0
	drift.turbulence_influence_min = 0.03
	drift.turbulence_influence_max = 0.09
	needles = _emitter("FallingNeedles", 36, 8.0, Vector3(13.0, 1.0, 13.0), 0.03, Color(0.34, 0.27, 0.15, 1.0), 0.12)
	var fall := needles.process_material as ParticleProcessMaterial
	fall.emission_shape_offset = Vector3(0.0, 6.5, 0.0)
	fall.gravity = Vector3(0.05, -0.16, 0.03)
	fall.angle_min = 0.0
	fall.angle_max = 360.0
	fall.angular_velocity_min = -160.0
	fall.angular_velocity_max = 160.0
	(needles.draw_pass_1 as QuadMesh).size = Vector2(0.034, 0.0045)
	((needles.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_texture = null


func _emitter(title: String, amount: int, life: float, box: Vector3, size: float, tint: Color, speed: float) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = box
	process.spread = 180.0
	process.initial_velocity_min = 0.0
	process.initial_velocity_max = speed
	process.scale_min = 0.45
	process.scale_max = 1.2
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	ramp.width = 32
	process.color_ramp = ramp
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Lit per vertex: the flecks appear in the flashlight beam and in moonlight, and stay dark elsewhere.
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_color = tint
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	dot.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	material.albedo_texture = dot
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 0.25
	material.distance_fade_max_distance = 0.9
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = material
	var emitter := GPUParticles3D.new()
	emitter.name = title
	emitter.amount = amount
	emitter.lifetime = life
	emitter.preprocess = life
	emitter.randomness = 0.6
	emitter.fixed_fps = 30
	emitter.local_coords = false
	emitter.process_material = process
	emitter.draw_pass_1 = quad
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	emitter.visibility_aabb = AABB(-box - Vector3.ONE * 4.0, box * 2.0 + Vector3(8.0, 12.0, 8.0))
	emitter.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	scene.add_child(emitter)
	return emitter


func _process(delta: float) -> void:
	if not _pending_nodes.is_empty() or not _added_nodes.is_empty():
		_visit_materials()
	var camera := get_viewport().get_camera_3d()
	if camera == null or motes == null:
		return
	var eye := camera.global_position
	motes.global_position = eye
	if needles == null:
		return
	needles.global_position = eye
	_roof_check -= delta
	if _roof_check <= 0.0:
		_roof_check = 0.5
		# No needles indoors, in the vault or under water.
		var query := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.UP * 14.0, 1)
		query.exclude = [player.get_rid()] if player else []
		_under_roof = not camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
		var river := scene.get_node_or_null("River")
		var submerged: bool = river != null and river.get("player_submerged") == true
		needles.emitting = not _under_roof and not submerged
		needles.visible = motes.visible and not _under_roof


# --- materials -----------------------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is GeometryInstance3D:
		_added_nodes.append(node)
	elif node is Light3D and moon:
		_hide_cards_from(node)


func _visit_materials() -> void:
	var start := Time.get_ticks_usec()
	while not _added_nodes.is_empty() and Time.get_ticks_usec() - start < MATERIAL_BUDGET_USEC:
		var added = _added_nodes.pop_back()
		if is_instance_valid(added) and added != motes and added != needles:
			_visit_geometry(added)
	while not _pending_nodes.is_empty() and Time.get_ticks_usec() - start < MATERIAL_BUDGET_USEC:
		var node = _pending_nodes.pop_back()
		if not is_instance_valid(node):
			continue
		if node == motes or node == needles or node == self:
			continue
		if node is GeometryInstance3D:
			_visit_geometry(node)
		if (node as Node).is_inside_tree():
			for child in node.get_children(true):
				if not child is CanvasItem and not child is CanvasLayer:
					_pending_nodes.append(child)


func _visit_geometry(node: GeometryInstance3D) -> void:
	_visit_material(node.material_override, node)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
		for index in node.get_surface_override_material_count():
			_visit_material(node.get_surface_override_material(index), node)
	elif node is MultiMeshInstance3D and node.multimesh:
		mesh = node.multimesh.mesh
	if mesh and not _seen_materials.has(mesh):
		_seen_materials[mesh] = true
		for surface in mesh.get_surface_count():
			_visit_material(mesh.surface_get_material(surface), node)


func _visit_material(material: Material, node: Node) -> void:
	if material == null or _seen_materials.has(material) or not material is BaseMaterial3D:
		return
	_seen_materials[material] = true
	var base := material as BaseMaterial3D
	var texture := base.albedo_texture.resource_path if base.albedo_texture else ""
	var where := (texture + " " + base.resource_path + " " + base.resource_name).to_lower()
	# ARM and ORM textures carry baked occlusion in the red channel that nothing was using.
	if base is StandardMaterial3D and not base.ao_enabled and base.roughness_texture \
			and "_arm" in base.roughness_texture.resource_path.get_file() and base.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
		_remember(base, ["ao_enabled", "ao_texture", "ao_texture_channel", "ao_light_affect"])
		base.ao_enabled = true
		base.ao_texture = base.roughness_texture
		base.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		base.ao_light_affect = 0.25
	if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	for word: String in FOLIAGE:
		if word in where and not base.backlight_enabled:
			_remember(base, ["backlight_enabled", "backlight"])
			base.backlight_enabled = true
			base.backlight = FOLIAGE[word]
			_foliage[base] = FOLIAGE[word]
			return
	for word: String in WAX:
		if word in where and not base.backlight_enabled:
			_remember(base, ["backlight_enabled", "backlight"])
			base.backlight_enabled = true
			base.backlight = Color(0.42, 0.27, 0.13)
			return
	if _is_character(node) and _looks_like_skin((texture.get_file() + " " + base.resource_name).to_lower()):
		_remember(base, ["subsurf_scatter_enabled", "subsurf_scatter_strength", "subsurf_scatter_skin_mode"])
		_skin_materials.append(base)
		_apply_skin(base, _skin_on)


func _is_character(node: Node) -> bool:
	var walk := node
	while walk and walk != scene:
		if walk is Skeleton3D or walk is CharacterBody3D:
			return true
		walk = walk.get_parent()
	return false


func _looks_like_skin(where: String) -> bool:
	for word: String in NOT_SKIN:
		if word in where:
			return false
	for word: String in SKIN_WORDS:
		if word in where:
			return true
	return false


func _set_skin(enabled: bool) -> void:
	_skin_on = enabled
	for material in _skin_materials:
		_apply_skin(material, enabled)


func _apply_skin(material: BaseMaterial3D, enabled: bool) -> void:
	material.subsurf_scatter_enabled = enabled
	material.subsurf_scatter_strength = 0.22
	material.subsurf_scatter_skin_mode = true
