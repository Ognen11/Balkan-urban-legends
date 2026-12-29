extends Node3D

const LAMP_CELL_SIZE := 24.0
const LAMP_TRIANGLES := 9000
const Slimmer := preload("res://Models/mesh_slimmer.gd")
const CREAK := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")
const Quest := preload("res://Models/BabaRoga/baba_roga_quest.gd")
const Cauldron := preload("res://Models/BabaRoga/cauldron.gd")
const LightGround := preload("res://Models/BabaRoga/light_ground.gd")
const BookOfLegendsCutscene := preload("res://Models/BookOfLegends/book_of_legends_cutscene.gd")
const GLOW_LEVELS: Array[float] = [0.0, 0.3, 0.6, 0.6, 0.5, 0.25, 0.0]
# Distance in metres at which the night fog has covered everything except the moon.
const FOG_END := 70.0
# Indoors the eye opens up, so the moon would light the walls right through the house.
const INDOOR_MOONLIGHT := 0.27
const INTRO_DELAY := 1.5
const INTRO_LINE := "Well, well, well you want to enter my house? Ha....ha...ha"

@export_group("House Dread")
@export var candle_dread_radius := 6.0
@export var candle_flicker_rate := 6.0
@export_range(0.0, 1.0) var candle_flicker_strength := 0.60
@export var candle_energy := 0.92
@export var refuge_wait := 5.0
@export var refuge_blackout_seconds := 8.0
@export var refuge_center := Vector3(13.4, 1.75, 3.65)
@export var bedroom_refuge_center := Vector3(10.40, 5.75, 5.1)
@export var refuge_radius := 1.85
@export var cold_presence_radius := 8.0
@export var cold_breath_interval := 1.9

@export_group("Scene Nodes")
@export var dust: CPUParticles3D
@export var breath: CPUParticles3D
@export var post: ColorRect

@onready var house: Node3D = $BabaRogasHouse
@onready var player: CharacterBody3D = $CharacterBody3D
@onready var player_camera: Camera3D = $CharacterBody3D/Head/Camera3D
@onready var witch: CharacterBody3D = $BabaRogasHouse/BabaRoga
@onready var environment: Environment = $WorldEnvironment.environment
@onready var settings: CanvasLayer = $CharacterBody3D/SettingsMenu
@onready var audio: Node3D = $CharacterBody3D/WorldAudio
@onready var front_door: Node3D = $BabaRogasHouse/Door
@onready var dressing: Node3D = $BabaRogasHouse/HouseDread
@onready var window_moonlight: SpotLight3D = $BabaRogasHouse/WindowMoonlight
@onready var moon: Node3D = $BabaRogasHouse/YardDressing/DistantMoon
@onready var moonlight: DirectionalLight3D = $BabaRogasHouse/YardDressing/ColdMoonLight
@onready var outdoor_moonlight := moonlight.light_energy
@onready var stool: Node3D = $BabaRogasHouse/Furniture/BedsideStool
var candle_lights: Array[Node] = []
var candle_flames: Array[Node3D] = []
var post_material: ShaderMaterial
var post_enabled := false
var noise := FastNoiseLite.new()
var elapsed := 0.0
var update_left := 0.0
var breath_left := 0.0
var beat_age := 0.0
var fear := 0.0
var door_scare_played := false
var furniture_scare_played := false
var refuge_seconds := 0.0
var refuge_spent := false
var refuge_dark_until := 0.0
var bedroom_refuge_seconds := 0.0
var bedroom_refuge_spent := false
var bedroom_dark_until := 0.0
var indoor_environment: Environment
var outdoor_camera_environment: Environment
var player_was_inside := false
var clear_view := 0.0

func _ready() -> void:
	environment.tonemap_exposure = 0.23
	environment.adjustment_saturation = 0.91
	outdoor_camera_environment = player_camera.environment
	clear_view = player_camera.far
	indoor_environment = Environment.new()
	indoor_environment.background_mode = Environment.BG_COLOR
	indoor_environment.background_color = Color.BLACK
	indoor_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	indoor_environment.ambient_light_color = Color(0.29, 0.32, 0.40)
	indoor_environment.ambient_light_energy = 0.12
	indoor_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	indoor_environment.fog_enabled = false
	indoor_environment.volumetric_fog_enabled = false
	indoor_environment.adjustment_saturation = 0.94
	indoor_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	indoor_environment.tonemap_exposure = 1.7
	indoor_environment.glow_enabled = true
	indoor_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	indoor_environment.glow_intensity = 1.6
	indoor_environment.glow_bloom = 0.0
	indoor_environment.glow_hdr_threshold = 0.3
	for level in GLOW_LEVELS.size():
		indoor_environment.set_glow_level(level, GLOW_LEVELS[level])
	_update_house_environment()
	_batch_lamps()
	for plant: Terrain3DMeshAsset in ($Terrain3D as Terrain3D).assets.mesh_list:
		plant.visibility_layers = Cauldron.WOODS_LAYER
	LightGround.apply($Terrain3D)
	_setup_atmosphere()
	var quest := Quest.new()
	quest.name = "Quest"
	add_child(quest)
	quest.setup(self, player)
	if not quest.resumed():
		_speak_intro()


func _speak_intro() -> void:
	if BookOfLegendsCutscene.should_play():
		var book := BookOfLegendsCutscene.new()
		book.name = "BookOfLegendsCutscene"
		add_child(book)
		book.play(player)
		await book.finished
	# Pauses with the game, so the line is not missed behind the pause menu.
	await get_tree().create_timer(INTRO_DELAY, false).timeout
	if is_inside_tree():
		Subtitles.say("Baba Roga", INTRO_LINE)


func _batch_lamps() -> void:
	var meshes := {}
	var batches := {}
	for child in get_children():
		if not child.name.begins_with("Lamp"):
			continue
		var source := child.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if not source:
			continue
		var light := child.get_node_or_null("SpotLight3D") as SpotLight3D
		if light:
			light.light_color = Color(1.0, 0.69, 0.39)
			light.light_energy = clampf(light.light_energy * 0.58, 0.14, 1.14)
			light.spot_attenuation = maxf(light.spot_attenuation, 1.2)
			light.light_volumetric_fog_energy = 0.45
			light.distance_fade_enabled = true
			light.distance_fade_begin = 35.0
			light.distance_fade_length = 15.0
			if light.global_position.distance_squared_to(house.to_global(Vector3(8, 1, 10))) < 28.0 * 28.0:
				# The porch lantern is the only warm exterior source immediately around the house.
				light.hide()
		var materials: Array[Material] = []
		for surface in source.mesh.get_surface_count():
			materials.append(source.get_active_material(surface))
		var key := [source.mesh, materials]
		if not meshes.has(key):
			# A merged multimesh loses its LODs, so the post is given new ones here.
			meshes[key] = Slimmer.slim(_merge_surfaces(source.mesh, materials), LAMP_TRIANGLES)
		var location := source.global_position / LAMP_CELL_SIZE
		var cell := Vector2i(floori(location.x), floori(location.z))
		var batch_key := [key, cell]
		if not batches.has(batch_key):
			batches[batch_key] = []
		batches[batch_key].append(global_transform.affine_inverse() * source.global_transform)
		source.hide()
		source.queue_free()
	for key: Array in batches:
		var instances: Array = batches[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = meshes[key[0]]
		multimesh.instance_count = instances.size()
		for index in instances.size():
			multimesh.set_instance_transform(index, instances[index])
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = multimesh
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = 70.0
		batch.visibility_range_end_margin = 10.0
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(batch)


func _merge_surfaces(mesh: Mesh, materials: Array[Material]) -> ArrayMesh:
	var by_material := {}
	for surface in materials.size():
		var material := materials[surface]
		if not by_material.has(material):
			var builder := SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_material[material] = builder
		by_material[material].append_from(mesh, surface, Transform3D.IDENTITY)
	var result := ArrayMesh.new()
	for material: Material in by_material:
		var builder: SurfaceTool = by_material[material]
		builder.set_material(material)
		builder.commit(result)
	return result


func _setup_atmosphere() -> void:
	candle_lights = get_tree().get_nodes_in_group("baba_room_light")
	for lamp: Node in candle_lights:
		candle_flames.append(lamp.get_parent().get_node("Flame") as Node3D)
	noise.frequency = 0.7
	if post:
		post_enabled = post.visible
		post_material = post.material as ShaderMaterial


func _process(delta: float) -> void:
	_update_house_environment()
	elapsed += delta
	update_left -= delta
	beat_age += delta
	var point := house.to_local(player.global_position)
	var near_house := point.distance_squared_to(Vector3(10, 2, 4)) < 34.0 * 34.0
	if near_house:
		_update_candles(delta)
	if update_left <= 0.0:
		update_left = 0.09
		_update_atmosphere(point, near_house)


func _update_house_environment() -> void:
	var point := house.to_local(player_camera.global_position)
	var inside := point.x > 4.1 and point.x < 16.0 and point.z > -4.0 and point.z < 8.4 and point.y < 8.4
	if inside and not player_was_inside and player.health > 0 and not player.is_hiding():
		witch.notice_house_entry(player.get_sneak_approach())
	if inside != player_was_inside:
		# The walls already stop the flashlight, so the woods outside need no shadows from it.
		var beam: SpotLight3D = player.find_child("Beam", true, false)
		if inside:
			beam.shadow_caster_mask &= ~Cauldron.WOODS_LAYER
		else:
			beam.shadow_caster_mask |= Cauldron.WOODS_LAYER
		moonlight.light_energy = INDOOR_MOONLIGHT if inside else outdoor_moonlight
	player_was_inside = inside
	var next_environment := indoor_environment if inside else outdoor_camera_environment
	if player_camera.environment != next_environment:
		player_camera.environment = next_environment
	player_camera.far = FOG_END if settings.values.get("fog", true) and not _moon_in_view() else clear_view
	# The yard fog volume also uses the world environment's volumetric fog setting.
	var use_fog: bool = not inside and settings.values.get("fog", true)
	var use_volumetric_fog: bool = not inside and settings.values.get("volumetric_fog", false)
	if environment.fog_enabled != use_fog:
		environment.fog_enabled = use_fog
	if environment.volumetric_fog_enabled != use_volumetric_fog:
		environment.volumetric_fog_enabled = use_volumetric_fog
	indoor_environment.adjustment_enabled = true
	indoor_environment.adjustment_brightness = clampf(float(settings.values.get("brightness", 100)) / 100.0, 0.6, 1.5)


## The moon shines through the fog, and the hills in front of it have to cover it.
func _moon_in_view() -> bool:
	if player_camera.is_position_behind(moon.global_position):
		return false
	var screen := get_viewport().get_visible_rect()
	# The margin covers the glow, and a fast turn before the next frame.
	return screen.grow(screen.size.y * 0.25).has_point(player_camera.unproject_position(moon.global_position))


func _update_candles(delta: float) -> void:
	var response := 1.0 - exp(-delta * 18.0)
	var witch_dims_lights := witch.is_in_group("baba_roga") and not AdventureInventory.baba_roga_blinded
	for index in candle_lights.size():
		var lamp := candle_lights[index] as OmniLight3D
		var lit := 1.0
		if witch_dims_lights:
			var threat_distance := witch.global_position.distance_to(lamp.global_position)
			lit = smoothstep(candle_dread_radius * 0.42, candle_dread_radius, threat_distance)
		var fixture := lamp.get_parent().name
		if (fixture == &"ParlorCandle" and elapsed < refuge_dark_until) or (fixture == &"BedroomCandle" and elapsed < bedroom_dark_until):
			lit *= 0.04
		var flicker := noise.get_noise_1d(elapsed * candle_flicker_rate + index * 13.0)
		var energy := candle_energy * (1.0 + flicker * candle_flicker_strength) * lit
		lamp.light_energy = lerpf(lamp.light_energy, energy, response)
		candle_flames[index].visible = lamp.light_energy > 0.065


func _update_atmosphere(point: Vector3, near_house: bool) -> void:
	var inside := point.x > 4.1 and point.x < 16.0 and point.z > -4.0 and point.z < 8.4 and point.y < 8.4
	var quality: int = settings.values.get("world_detail", 2)
	var particles: int = settings.values.get("particles", 1)
	var capture: float = player.capture_pressure
	if dust:
		dust.emitting = near_house and particles > 0
	if post:
		post.visible = post_enabled and (quality >= 2 or capture > 0.0)
	var high_quality: bool = settings.values.get("volumetric_fog", false)
	environment.ssil_enabled = inside and high_quality and environment.ssao_enabled
	window_moonlight.shadow_enabled = inside and high_quality and settings.values.get("shadows", true)
	dressing.animate_dressing(0.09, near_house)
	var close_chill := witch.is_in_group("baba_roga") and player.global_position.distance_squared_to(witch.global_position) < cold_presence_radius * cold_presence_radius
	if breath and (not inside or close_chill) and particles > 0 and elapsed >= breath_left:
		breath_left = elapsed + (cold_breath_interval if close_chill else 3.8)
		breath.restart()
		breath.emitting = true
	var threat := 0.0
	if witch.is_in_group("baba_roga") and not AdventureInventory.baba_roga_blinded:
		threat = 1.0 - smoothstep(3.5, 18.0, player.global_position.distance_to(witch.global_position))
	var sanity: float = player.mental_health
	fear = lerpf(fear, maxf(threat, (1.0 - sanity / 100.0) * 0.3), 0.18)
	if post_material:
		post_material.set_shader_parameter("fear", fear)
		post_material.set_shader_parameter("capture", capture)
	var pulse := maxf(fear, capture)
	if pulse > 0.33 and beat_age >= lerpf(1.1, 0.34, pulse):
		beat_age = 0.0
		audio.heartbeat(pulse)
	_update_scares(point, inside)


func _update_scares(point: Vector3, inside: bool) -> void:
	if inside and not door_scare_played and front_door.is_open and point.z < 6.0 and point.y < 3.6:
		var view: Camera3D = player.camera
		var facing_door := (-view.global_basis.z).dot(view.global_position.direction_to(front_door.global_position + Vector3.UP))
		if player.global_position.distance_to(front_door.global_position) > 3.2 and fear < 0.49 and facing_door < 0.2:
			door_scare_played = true
			front_door.toggle(false)
	if inside and not refuge_spent and point.distance_to(refuge_center) < refuge_radius:
		refuge_seconds += 0.09
		if refuge_seconds >= refuge_wait:
			refuge_spent = true
			refuge_dark_until = elapsed + refuge_blackout_seconds
			audio.play_at(CREAK, house.to_global(Vector3(13.0, 4.82, 4.9)), &"Ambience", -26.0, 15.0)
	else:
		refuge_seconds = 0.0
	if inside and not bedroom_refuge_spent and point.distance_to(bedroom_refuge_center) < refuge_radius:
		bedroom_refuge_seconds += 0.09
		if bedroom_refuge_seconds >= refuge_wait:
			bedroom_refuge_spent = true
			bedroom_dark_until = elapsed + refuge_blackout_seconds
			audio.play_at(CREAK, house.to_global(Vector3(9.4, 5.6, 1.1)), &"Ambience", -29.0, 12.0, 0.66)
	else:
		bedroom_refuge_seconds = 0.0
	if inside and not furniture_scare_played and point.y > 4.0:
		var distance := player.global_position.distance_to(stool.global_position)
		if distance > 2.0 and distance < 5.5:
			furniture_scare_played = true
			var move := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			move.tween_property(stool, "position:z", stool.position.z - 0.22, 0.29)
			move.tween_property(stool, "rotation:y", stool.rotation.y + 0.27, 0.35)
			audio.play_at(CREAK, stool.global_position, &"Ambience", -14.0, 15.0)
