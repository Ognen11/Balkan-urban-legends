extends Node3D

const STREET := Rect2(-62.0, 26.1, 44.0, 15.7)
const LAMP_BUZZ := preload("res://SFX/SerbianDancingLady/StreetPilot/streetlamp_electrical_hum.mp3")
const COURTYARD_DOGS := preload("res://SFX/SerbianDancingLady/StreetPilot/distant_courtyard_dogs.mp3")
const ALLEY_WIND := preload("res://SFX/SerbianDancingLady/StreetPilot/alley_wind_gust.mp3")
const ASPHALT := preload("res://Textures/ground/asphalt_track_diff_1k.jpg")
const AGGREGATE_NORMAL := preload("res://CityAssets/Textures/sidewalk_concrete_normal.png")
const PLASTER := preload("res://Textures/walls/damaged_plaster_diff_2k.jpg")
const PLASTER_NORMAL := preload("res://Textures/walls/damaged_plaster_nor_gl_2k.jpg")
const ROAD_SHADER := preload("res://CityAssets/StreetPilot/wet_street.gdshader")
const PLASTER_SHADER := preload("res://CityAssets/StreetPilot/patchy_stucco.gdshader")
const CAUTION_POSTER := preload("res://CityAssets/Props/dancing_lady_caution_poster.png")
const SHADOW_MATERIALS := [&"Dirty concrete", &"Aged turquoise paint", &"Faded burgundy automotive enamel"]
const FIXTURES := {
	&"Streetlight167": [0.98, Color(1.0, 0.70, 0.39)],
	&"Streetlight168": [0.0, Color.WHITE],
	&"Streetlight169": [0.69, Color(0.69, 0.78, 0.80)],
	&"Streetlight170": [0.0, Color.WHITE],
	&"Streetlight217": [1.24, Color(1.0, 0.62, 0.31)],
	&"Streetlight218": [0.0, Color.WHITE],
	&"Streetlight219": [1.10, Color(1.0, 0.71, 0.42)],
	&"Streetlight220": [0.56, Color(0.76, 0.80, 0.71)],
}

var _player: CharacterBody3D
var _lady: CharacterBody3D
var _dogs: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _hum: AudioStreamPlayer3D
var _distant_music: AudioStreamPlayer3D
var _flicker: SpotLight3D
var _flicker_lens: StandardMaterial3D
var _window_light: OmniLight3D
var _timer := 0.0
var _elapsed := 0.0
var _hush := 1.0
var _wind_left := 9.0


func _ready() -> void:
	if OS.is_debug_build() and OS.has_environment("BUL_BASELINE_STREET"):
		hide()
		set_process(false)
		return
	add_to_group(&"residential_street_pilot")
	var city := get_parent()
	_player = city.get_node("CharacterBody3D2") as CharacterBody3D
	_lady = city.get_node("CharacterBody3D") as CharacterBody3D
	for batch: MeshInstance3D in $Dressing.find_children("*", "MeshInstance3D", true, false):
		batch.visibility_range_end = 72.0
		var material := batch.get_active_material(0)
		if material and material.resource_name not in SHADOW_MATERIALS:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_road(city.get_node("Terrain3D") as Terrain3D)
	_add_weathering()
	_set_streetlights(city.get_node("Streetlights"))
	_add_residential_lights()
	_add_static_blockers(city.get_node("ParkedVehicles"))
	_add_local_audio()


func contains(point: Vector3) -> bool:
	return point.y < 4.0 and STREET.has_point(Vector2(point.x, point.z))


func ambience_offset() -> float:
	return -5.0 + linear_to_db(_hush)


func _add_road(terrain: Terrain3D) -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = ROAD_SHADER
	asphalt.set_shader_parameter("aggregate", ASPHALT)
	asphalt.set_shader_parameter("grain_normal", AGGREGATE_NORMAL)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(asphalt)
	# Match painted terrain so the overlay never changes collision or road height.
	for z_index in range(10):
		for x_index in range(45):
			for offset: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1),
					Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := -63.0 + float(x_index + offset.x)
				var z := 29.1 + float(z_index + offset.y) * 0.96
				var sample := Vector3(x, 0.0, z)
				var terrain_height: float = terrain.data.get_height(sample)
				sample.y = (terrain_height if is_finite(terrain_height) else 0.0) + 0.019
				surface.set_normal(Vector3.UP)
				surface.set_uv(Vector2(x, z))
				surface.add_vertex(sample)
	surface.generate_tangents()
	var street := MeshInstance3D.new()
	street.name = "WetPatchedAsphalt"
	street.mesh = surface.commit()
	street.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(street)


func _add_weathering() -> void:
	var material := ShaderMaterial.new()
	material.shader = PLASTER_SHADER
	material.set_shader_parameter("plaster", PLASTER)
	material.set_shader_parameter("plaster_normal", PLASTER_NORMAL)
	# Apply irregular plaster repairs to solid brick bays at the street-facing plane.
	for patch: Vector4 in [Vector4(-50.65, 1.11, 1.05, 2.20), Vector4(-45.65, 0.94, 3.4, 1.85),
			Vector4(-37.38, 1.22, 2.65, 2.40), Vector4(-51.43, 4.45, 0.84, 2.5)]:
		var panel := QuadMesh.new()
		panel.size = Vector2(patch.z, patch.w)
		panel.material = material
		var repair := MeshInstance3D.new()
		repair.mesh = panel
		repair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		repair.position = Vector3(patch.x, patch.y, 40.84)
		repair.rotation.y = PI
		add_child(repair)
	var paper := Sprite3D.new()
	paper.name = "OldNoticeOverPlaster"
	paper.texture = CAUTION_POSTER
	paper.pixel_size = 0.00083
	paper.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	paper.shaded = true
	paper.modulate = Color(0.73, 0.68, 0.57)
	paper.position = Vector3(-44.97, 1.57, 40.816)
	paper.rotation = Vector3(0, PI, 0.045)
	add_child(paper)


func _set_streetlights(streetlights: Node) -> void:
	for lamp_name: StringName in FIXTURES:
		var fixture := streetlights.get_node_or_null(NodePath(lamp_name))
		if not fixture:
			continue
		var values: Array = FIXTURES[lamp_name]
		var lamp := fixture.get_node("WhiteLight") as SpotLight3D
		var lens := fixture.get_node("WhiteLens") as MeshInstance3D
		var bulb := StandardMaterial3D.new()
		bulb.albedo_color = Color(0.17, 0.16, 0.13)
		bulb.roughness = 0.55
		if values[0] > 0.0:
			bulb.emission_enabled = true
			bulb.emission = values[1]
			bulb.emission_energy_multiplier = 0.91
			lamp.light_color = values[1]
			lamp.light_energy = values[0]
			lamp.spot_range = 8.1
			lamp.spot_angle = 51.0
		else:
			lamp.hide()
		lens.material_override = bulb
		if lamp_name == &"Streetlight219":
			_flicker = lamp
			_flicker_lens = bulb


func _add_residential_lights() -> void:
	_add_omni(Vector3(-47.45, 2.35, 38.78), Color(1.0, 0.69, 0.36), 0.75, 5.0)
	_window_light = _add_omni(Vector3(-39.67, 4.52, 40.57), Color(0.45, 0.70, 0.91), 0.29, 4.1)
	_add_omni(Vector3(-29.35, 2.45, 28.45), Color(0.81, 0.72, 0.52), 0.27, 4.1)


func _add_omni(point: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = point
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.28
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38.0
	light.distance_fade_length = 10.0
	add_child(light)
	return light


func _add_static_blockers(vehicles: Node) -> void:
	_obstacle(vehicles, &"ClosedHatchback", Vector3(-36.65, 0.66, 36.46), Vector3(3.85, 1.30, 1.61))
	_obstacle(self, &"KioskWalls", Vector3(-48.0, 1.31, 39.73), Vector3(2.51, 2.19, 1.29))
	_obstacle(self, &"ShelterBacking", Vector3(-29.4, 1.45, 27.57), Vector3(2.78, 2.31, 0.17))
	_obstacle(self, &"ShelterBench", Vector3(-29.4, 0.53, 28.12), Vector3(2.32, 0.58, 0.46))


func _obstacle(parent: Node, label: StringName, position_in_parent: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = position_in_parent
	var collider := CollisionShape3D.new()
	collider.name = "BodyCollision"
	var box := BoxShape3D.new()
	box.size = dimensions
	collider.shape = box
	body.add_child(collider)
	parent.add_child(body)


func _add_local_audio() -> void:
	_dogs = _emitter(self, &"DistantCourtyardDogs", COURTYARD_DOGS, Vector3(-54.0, 1.8, 45.0), 44.0, true)
	_wind = _emitter(self, &"AlleyWind", ALLEY_WIND, Vector3(-23.5, 2.3, 39.8), 29.0)
	_hum = _emitter(self, &"ElectricalHum", LAMP_BUZZ, Vector3(-34.75, 4.55, 37.50), 15.0, true)
	var dance := _lady.get_node("DanceMusic") as AudioStreamPlayer3D
	if dance.stream is AudioStreamMP3:
		var song := dance.stream as AudioStreamMP3
		_distant_music = _emitter(_lady, &"DistantDanceMusic", song, Vector3.UP * 1.1, 45.0, true)
		_distant_music.bus = &"Music"
		_distant_music.unit_size = 7.0
		_distant_music.attenuation_filter_cutoff_hz = 2200.0
		_distant_music.set_meta(&"long_range_voice", true)


func _emitter(parent: Node, label: StringName, sample: AudioStreamMP3, location: Vector3,
		distance: float, looped := false) -> AudioStreamPlayer3D:
	var source := AudioStreamPlayer3D.new()
	source.name = label
	var stream := sample.duplicate() as AudioStreamMP3
	stream.loop = looped
	source.stream = stream
	source.position = location
	source.max_distance = distance
	source.unit_size = 6.0
	source.bus = &"Ambience"
	source.volume_db = -70.0
	parent.add_child(source)
	return source


func _process(delta: float) -> void:
	_elapsed += delta
	_timer += delta
	if _timer < 0.075:
		return
	var dt := _timer
	_timer = 0.0
	var nearby := contains(_player.global_position)
	var lady_state: int = _lady._state
	var distance := _player.global_position.distance_to(_lady.global_position)
	var dangerous: bool = distance < 24.0 and lady_state != _lady.State.PATROL
	_hush = move_toward(_hush, 0.02 if dangerous else 1.0, dt * (3.5 if dangerous else 0.7))
	var gain := linear_to_db(_hush)
	_fade(_dogs, nearby, -22.0 + gain, dt)
	_fade(_hum, nearby, -31.0 + gain, dt)
	_wind.volume_db = move_toward(_wind.volume_db, (-29.0 + gain) if nearby else -70.0, dt * 30.0)
	if nearby and not dangerous:
		_wind_left -= dt
		if _wind_left <= 0.0:
			_wind_left = 24.0 + fmod(_elapsed * 0.785, 18.0)
			_wind.play()
	if _distant_music:
		var cue: bool = nearby and lady_state == _lady.State.PATROL and distance > 8.0 and distance < 43.0
		_fade(_distant_music, cue, -32.0 - smoothstep(22.0, 43.0, distance) * 12.0, dt)
	if _flicker:
		var failed := nearby and fposmod(_elapsed + 4.2, 12.0) < 0.42
		var flicker := 0.17 + 0.18 * absf(sin(_elapsed * 21.0)) if failed else 1.0
		_flicker.light_energy = 1.10 * flicker
		_flicker_lens.emission_energy_multiplier = 0.91 * flicker
	if nearby:
		_window_light.light_energy = 0.27 + sin(_elapsed * 5.7) * sin(_elapsed * 2.41) * 0.08


func _fade(source: AudioStreamPlayer3D, on: bool, level: float, delta: float) -> void:
	if on and not source.playing:
		source.play()
	source.volume_db = move_toward(source.volume_db, level if on else -70.0, delta * (55.0 if on else 68.0))
	if not on and source.playing and source.volume_db <= -69.0:
		source.stop()
