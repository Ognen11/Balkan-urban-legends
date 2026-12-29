extends Node
## Dawn after the Last Cry. A short silence, then the night lifts: the supernatural mist thins,
## the wind softens, the forest sounds return, birds begin, and light comes up over the valley
## (river, village, palace) to the south-east. The player keeps control and can look around; after
## a while the camera drifts to the sunrise viewpoint, the screen fades, DREKAVAC / "The Last Cry",
## then the credits.

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const BIRDS := preload(ROOT + "audio/rt_dawn_chorus_loop.wav")
const EndingTitles := preload(ROOT + "scripts/ending_titles.gd")

@export var sunrise_key_path: NodePath = ^"../../../../Lighting/RitualLightAnchors/SunriseKey"
@export var sunrise_camera_path: NodePath = ^"../../../../CinematicAnchors/SunriseCamera"
@export var local_fog_path: NodePath = ^"../../../../Atmosphere/LocalFog"
@export var mountain_wind_path: NodePath = ^"../../../../Audio/MountainWind"
@export var drone_path: NodePath = ^"../../../../Audio/SanctuaryAmbience/SanctuaryDrone"
@export var circle_path: NodePath = ^"../../BindingCircle"
@export var silence_time := 4.5
@export var dawn_time := 34.0
## Seconds of free looking before the camera drifts to the viewpoint.
@export var free_time := 24.0
@export var sun_energy := 2.4

var _played := false
var _sun: DirectionalLight3D
var _birds: AudioStreamPlayer


func play() -> void:
	if _played:
		return
	_played = true
	var tree := get_tree()
	var level := tree.current_scene
	var player := tree.get_first_node_in_group(&"player") as CharacterBody3D
	var tracker := tree.get_first_node_in_group(&"ritual_quest")
	if tracker:
		tracker.refresh()
	# --- silence
	var ambience := AudioServer.get_bus_index(&"Ambience")
	var ambience_db := AudioServer.get_bus_volume_db(ambience) if ambience >= 0 else 0.0
	if ambience >= 0:
		create_tween().tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(ambience, v), ambience_db, ambience_db - 26.0, 1.5)
	var drone := get_node_or_null(drone_path) as AudioStreamPlayer3D
	if drone:
		create_tween().tween_property(drone, "volume_db", -60.0, 3.0)
	tree.call_group(&"ritual_return_journey", "end_tension")
	await tree.create_timer(silence_time, false).timeout
	# --- dawn
	_start_dawn(level)
	if ambience >= 0:
		create_tween().tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(ambience, v), ambience_db - 26.0, ambience_db, 12.0)
	var audio := tree.get_first_node_in_group(&"world_audio")
	if audio and "ambience_scarcity" in audio:
		audio.set("ambience_scarcity", 0.0)
	var wind := get_node_or_null(mountain_wind_path)
	if wind:
		for w in wind.get_children():
			if w is AudioStreamPlayer3D:
				create_tween().tween_property(w, "volume_db", (w as AudioStreamPlayer3D).volume_db - 9.0, 20.0)
	_birds = AudioStreamPlayer.new()
	_birds.stream = RitualFX.looped(BIRDS)
	_birds.bus = &"Ambience"
	_birds.volume_db = -44.0
	add_child(_birds)
	_birds.play()
	var bt := create_tween()
	bt.tween_interval(6.0)
	bt.tween_property(_birds, "volume_db", -15.0, 16.0).set_trans(Tween.TRANS_SINE)
	await tree.create_timer(free_time, false).timeout
	# --- a gentle move to the view over the valley, then fade out
	var rig := RitualCinematic.take(self)
	var view := get_node_or_null(sunrise_camera_path) as Node3D
	if view:
		var aim := view.global_position - view.global_basis.z * 40.0
		await rig.look(aim, 7.0, view.global_position, 60.0).finished
	await tree.create_timer(4.5, false).timeout
	var titles := EndingTitles.new()
	level.add_child(titles)
	await titles.fade_out(3.0)
	_birds.stop()
	titles.run_titles_and_credits()


func _start_dawn(level: Node) -> void:
	var sun_dir := Vector3(0.58, 0.1, 0.81)
	var key := get_node_or_null(sunrise_key_path) as Node3D
	var circle := get_node_or_null(circle_path) as Node3D
	if key and circle:
		sun_dir = (key.global_position - circle.global_position)
		sun_dir.y = 0.0
		sun_dir = sun_dir.normalized()
	# sky: the night sky shader gets a dawn gradient (shader parameter "dawn", default 0 everywhere else)
	var env_node := level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env := env_node.environment if env_node else null
	if env and env.sky and env.sky.sky_material is ShaderMaterial:
		var sky_mat := env.sky.sky_material as ShaderMaterial
		create_tween().tween_method(func(v: float) -> void:
			var elevation := lerpf(-0.02, 0.2, v)
			sky_mat.set_shader_parameter(&"dawn", v)
			sky_mat.set_shader_parameter(&"dawn_direction", Vector3(sun_dir.x, elevation, sun_dir.z).normalized()), 0.0, 1.0, dawn_time)
	if env:
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		t.tween_property(env, "ambient_light_color", Color(0.66, 0.62, 0.58), dawn_time)
		t.tween_property(env, "ambient_light_energy", maxf(env.ambient_light_energy, 2.0), dawn_time)
		t.tween_property(env, "fog_light_color", Color(0.62, 0.55, 0.48), dawn_time)
		t.tween_property(env, "fog_density", env.fog_density * 0.45, dawn_time)
		t.tween_property(env, "volumetric_fog_density", env.volumetric_fog_density * 0.35, dawn_time)
		t.tween_property(env, "volumetric_fog_emission", Color(0.2, 0.17, 0.14), dawn_time)
		t.tween_property(env, "tonemap_exposure", env.tonemap_exposure * 1.25, dawn_time)
	# the sun: low in the south-east, over the valley with the river, the village and the palace
	_sun = DirectionalLight3D.new()
	_sun.name = "DawnSun"
	_sun.light_color = Color(1.0, 0.62, 0.38)
	_sun.light_energy = 0.0
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 160.0
	level.add_child(_sun)
	var st := create_tween().set_parallel()
	st.tween_method(func(v: float) -> void:
		var elevation := deg_to_rad(lerpf(1.5, 13.0, v))
		var to_sun := Vector3(sun_dir.x * cos(elevation), sin(elevation), sun_dir.z * cos(elevation)).normalized()
		_sun.global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO).looking_at(-to_sun, Vector3.UP), 0.0, 1.0, dawn_time)
	st.tween_property(_sun, "light_energy", sun_energy, dawn_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	st.tween_property(_sun, "light_color", Color(1.0, 0.84, 0.68), dawn_time)
	# the night lights recede (moonlight, river glow) and the supernatural mist thins away
	for light in level.find_children("*", "DirectionalLight3D", true, false):
		if light != _sun and (light as DirectionalLight3D).light_energy > 0.0:
			create_tween().tween_property(light, "light_energy", (light as DirectionalLight3D).light_energy * 0.3, dawn_time)
	var fogs: Array = []
	var local_fog := get_node_or_null(local_fog_path)
	if local_fog:
		fogs.append_array(local_fog.find_children("*", "FogVolume", true, false))
	if circle:
		fogs.append_array(circle.find_children("*", "FogVolume", true, false))
	for fog in fogs:
		var mat := (fog as FogVolume).material as FogMaterial
		if mat:
			mat = mat.duplicate() as FogMaterial
			(fog as FogVolume).material = mat
			create_tween().tween_property(mat, "density", 0.0, dawn_time * 0.8).set_trans(Tween.TRANS_SINE)
