extends Node3D

const WOOD := preload("res://SFX/BabaRogaSFX/footsteps_wood.mp3")
const STEP_STREAMS := {
	&"wood": preload("res://SFX/Footsteps/wood.res"),
	&"stone": preload("res://SFX/Footsteps/stone.res"),
	&"gravel": preload("res://SFX/Footsteps/gravel.res"),
	&"grass": preload("res://SFX/Footsteps/grass.res"),
	&"dirt": preload("res://SFX/Footsteps/dirt.res"),
}
const BREATH := preload("res://SFX/player_exertion.res")
const WHISPERS := preload("res://SFX/BabaRogaSFX/whispers.mp3")
const CREAK := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")
const CATEGORIES := [&"Music", &"SFX", &"Ambience", &"Voice/Monster"]
const ROOM_WET := {"Outdoors": 0.0, "VillageInterior": 0.10, "SmallRoom": 0.10, "Hallway": 0.16, "Bedroom": 0.08, "Cellar": 0.23,
	"PalaceHall": 0.2, "PalaceVault": 0.3, "Street": 0.14}
const Tones := preload("res://SFX/ambience_tones.gd")
const STAFF_REACH := 26.0
const PLAYER_MOVEMENT_GAIN := 0.8

@export_group("Player Movement")
@export_range(-24.0, 0.0, 0.5, "suffix:dB") var player_movement_volume_offset_db := 0.0

@export_group("House Ambience")
@export var hush_radius := 10.0
@export var room_tone_volume := -33.0
@export var house_cue_min_delay := 11.0
@export var house_cue_max_delay := 23.0
@export_group("Monster Voice")
@export var signature_distance := 18.0
@export var signature_delay_min := 7.0
@export var signature_delay_max := 13.0
@export var signature_volume := -18.0

@onready var player := get_parent() as CharacterBody3D
var listener: Camera3D
var house: Node3D
var village_rooms: Dictionary[MeshInstance3D, AABB] = {}
## Box zones (CollisionShape3D with a BoxShape3D in group "acoustic_zone") with meta "room" and "surface".
var acoustic_zones: Array[CollisionShape3D] = []
var city: Node3D
var street_pilot: Node3D
var witch: CharacterBody3D
var drekavac: CharacterBody3D
var terrain_data: Object
var terrain_surfaces: Array[StringName] = []
var emitters: Dictionary = {}
var footsteps: AudioStreamPlayer3D
var monster_steps: AudioStreamPlayer3D
var breathing: AudioStreamPlayer
var music: AudioStreamPlayer
var step_distance := 0.0
var staff_taps: AudioStreamPlayer3D
var staff_tap_left := 0.0
var monster_step_left := 0.0
var acoustics_left := 0.0
var ambience_left := 8.0
var last_distant_cue := -1
var exertion := 0.0
var last_position := Vector3.INF
var bed: AudioStreamPlayer3D
var pulse: AudioStreamPlayer
var distant_sounds: Array[AudioStream] = []
var tones: Dictionary = {}
var current_room := ""
var hush := 0.0
## 0..1, set by the final chapter (ritual/return_journey_director.gd): the forest falls quiet.
var ambience_scarcity := 0.0
var bite_muted := false
var signature_left := 1.4
## Seconds the forest keeps quiet after the Drekavac has screamed nearby.
var dread_left := 0.0
const DREAD_SILENCE := 5.0
const DREAD_RANGE := 75.0
## Sources with this meta work like a proximity voice: only the distance decides how loud they are. The same
## in both ears whichever way the player looks (panning_strength 0), and never muffled by what stands in
## between. The eyes sit in front of the neck, so merely turning put a trunk in the way or took it out again,
## and the voice cut off and came back.
const PROXIMITY := &"proximity_voice"
var _drekavac_level := false


func _ready() -> void:
	if player.online_replica:
		set_physics_process(false)
		return
	add_to_group("world_audio")
	_setup.call_deferred()


func _setup() -> void:
	var scene := get_tree().current_scene
	listener = player.camera
	house = scene.get_node_or_null("BabaRogasHouse") as Node3D
	for path in ["Campside/EastHouseRuin/WeatheredPlankFloor", "Campside/WestHouseRuin/WeatheredPlankFloor",
			"Campside/RuinedChurch/WeatheredPlankFloor/WeatheredPlankFloor"]:
		var floor_mesh := scene.get_node_or_null(path) as MeshInstance3D
		if floor_mesh:
			var bounds := floor_mesh.get_aabb()
			bounds.position.y -= 0.3
			bounds.size.y = 4.6 if "Church" in path else 3.6
			village_rooms[floor_mesh] = bounds
	for zone in get_tree().get_nodes_in_group("acoustic_zone"):
		if zone is CollisionShape3D and zone.shape is BoxShape3D:
			acoustic_zones.append(zone)
	city = scene as Node3D if scene.is_in_group("city_level") else null
	street_pilot = get_tree().get_first_node_in_group(&"residential_street_pilot") as Node3D
	witch = get_tree().get_first_node_in_group("baba_roga") as CharacterBody3D
	drekavac = scene.get_node_or_null("DrekavacCreature") as CharacterBody3D
	_drekavac_level = is_instance_valid(drekavac)
	var terrain := scene.get_node_or_null("Terrain3D") as Terrain3D
	if terrain:
		terrain_data = terrain.data
		if terrain.assets:
			for texture in terrain.assets.texture_list:
				terrain_surfaces.append(_terrain_surface(texture.name.to_lower()) if texture else &"dirt")
	for category in CATEGORIES:
		_bus(category, &"Master")
	_ensure_master_limiter()
	for source: AudioStreamPlayer3D in scene.find_children("*", "AudioStreamPlayer3D", true, false):
		if not village_rooms.is_empty() and source.bus == &"Master":
			source.bus = &"SFX"
		if source.bus in CATEGORIES:
			register_source(source)
	footsteps = _emitter(self, &"SFX", 1.4, 14.0)
	if is_instance_valid(witch):
		monster_steps = _emitter(witch, &"Voice/Monster", 2.2, 20.0)
		staff_taps = _emitter(witch, &"Voice/Monster", 3.4, STAFF_REACH)
		staff_taps.stream = Tones.stream(&"staff_tap")
		# The knock carries through walls, so the player hears her coming before she sees them.
		staff_taps.set_meta(&"long_range_voice", true)
	breathing = AudioStreamPlayer.new()
	breathing.bus = &"SFX"
	breathing.stream = BREATH
	breathing.volume_db = -60.0
	add_child(breathing)
	bed = _emitter(self, &"Ambience", 8.0, 56.0)
	bed.top_level = true
	bed.global_position = player.global_position + Vector3(5, 3, -5)
	bed.stream = Tones.stream(&"wind")
	tones = {"Outdoors": bed.stream}
	if house:
		tones["SmallRoom"] = Tones.stream(&"parlor")
		tones["Hallway"] = Tones.stream(&"hall")
		tones["Bedroom"] = Tones.stream(&"bedroom")
		tones["Cellar"] = Tones.stream(&"cellar")
	bed.volume_db = -27.0
	bed.play()
	distant_sounds = [Tones.stream(&"insects"), Tones.stream(&"dogs"), WHISPERS]
	music = AudioStreamPlayer.new()
	music.bus = &"Music"
	music.stream = Tones.stream(&"drone")
	music.volume_db = -58.0
	add_child(music)
	music.play()
	pulse = AudioStreamPlayer.new()
	pulse.bus = &"SFX"
	pulse.stream = Tones.stream(&"heartbeat")
	add_child(pulse)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(listener):
		return
	_update_steps(delta)
	_update_monster_steps(delta)
	_update_staff_taps(delta)
	_update_monster_voice(delta)
	acoustics_left -= delta
	if acoustics_left <= 0.0:
		acoustics_left = 0.20
		_update_room_tone()
		for source: AudioStreamPlayer3D in emitters.keys():
			if not is_instance_valid(source):
				emitters.erase(source)
			elif source.playing:
				_update_source(source)
	_update_breathing(delta)
	var on_pilot_street: bool = street_pilot and street_pilot.contains(listener.global_position)
	dread_left = maxf(0.0, dread_left - delta)
	if is_instance_valid(drekavac) and drekavac.is_inside_tree() and drekavac.voice_state() == 1 and player.global_position.distance_to(drekavac.global_position) < DREAD_RANGE:
		dread_left = DREAD_SILENCE
	if dread_left > 0.0:
		ambience_left = maxf(ambience_left, 2.0)
	ambience_left -= delta
	if ambience_left <= 0.0:
		if hush < 0.35 and not on_pilot_street and randf() >= ambience_scarcity * 0.8:
			_play_ambience()
		ambience_left = randf_range(house_cue_min_delay, house_cue_max_delay) * (1.0 + ambience_scarcity * 1.5)
	var tension := -58.0
	if is_instance_valid(witch) and witch.is_in_group("baba_roga") and not AdventureInventory.baba_roga_blinded:
		var distance := player.global_position.distance_to(witch.global_position)
		tension = lerpf(-58.0, -26.0, 1.0 - smoothstep(6.0, 26.0, distance))
		if witch.target == player and witch.chase_sound.playing:
			tension = -18.0
	if is_instance_valid(drekavac) and drekavac.chasing and player.oxygen > 0.0:
		var distance := player.global_position.distance_to(drekavac.global_position)
		tension = lerpf(-56.0, -30.0, 1.0 - smoothstep(5.0, 24.0, distance))
	music.volume_db = move_toward(music.volume_db, -72.0 if bite_muted else tension, delta * 10.0)
	var wind_reduction := 9.0 if current_room == "VillageInterior" else (6.0 if current_room == "PalaceHall" else (14.0 if current_room == "PalaceVault" else 0.0))
	var street_offset: float = street_pilot.ambience_offset() if on_pilot_street else 0.0
	bed.volume_db = move_toward(bed.volume_db, -72.0 if bite_muted or dread_left > 0.0 else room_tone_volume - wind_reduction - 43.0 * hush + street_offset, delta * (60.0 if dread_left > 0.0 else 25.0))


func _update_room_tone() -> void:
	var room := _room(listener.global_position)
	hush = 0.0
	if is_instance_valid(witch) and witch.is_in_group("baba_roga") and not AdventureInventory.baba_roga_blinded:
		hush = 1.0 - smoothstep(hush_radius * 0.38, hush_radius, witch.global_position.distance_to(listener.global_position))
	if room in ["Outdoors", "VillageInterior"]:
		bed.global_position = listener.global_position + Vector3(5, 2, -5)
	if room == current_room:
		return
	current_room = room
	if not village_rooms.is_empty():
		player.get_node("Whistle").bus = _acoustic_bus(&"SFX", room, false, false)
	var origins := {"SmallRoom": Vector3(12, 2.6, 4), "Hallway": Vector3(13.5, 2.3, 0),
		"Bedroom": Vector3(10, 6.4, 4.1), "Cellar": Vector3(9, -1.3, -1.4)}
	if origins.has(room) and is_instance_valid(house):
		bed.global_position = house.to_global(origins[room])
	var next_tone: AudioStream = tones.get(room, tones["Outdoors"])
	if bed.stream == next_tone:
		return
	bed.stream = next_tone
	bed.volume_db = -55.0
	bed.play()


func _update_monster_voice(delta: float) -> void:
	if not is_instance_valid(witch) or not witch.is_in_group("baba_roga") or bite_muted:
		return
	signature_left = maxf(0.0, signature_left - delta)
	if signature_left > 0.0 or listener.global_position.distance_squared_to(witch.global_position) > signature_distance * signature_distance:
		return
	if witch.state in [witch.State.BLINDED, witch.State.POT, witch.State.DRAG, witch.State.ATTACK, witch.State.STIR]:
		return
	signature_left = randf_range(signature_delay_min, signature_delay_max)
	play_effect_at(&"humming", witch.global_position + Vector3.UP * 1.52, &"Voice/Monster", signature_volume, signature_distance)


func report_noise(origin: Vector3, radius: float) -> void:
	get_tree().call_group("baba_roga", "hear_noise", origin, radius)
	get_tree().call_group("karakundzula", "hear_noise", origin, radius)


func heartbeat(strength: float) -> void:
	if pulse:
		pulse.volume_db = lerpf(-26.0, -12.0, strength)
		pulse.play()


func play_effect_at(effect: StringName, origin: Vector3, category: StringName, volume: float, distance: float) -> void:
	play_at(Tones.stream(effect), origin, category, volume, distance, randf_range(0.93, 1.07))


func bite_silence() -> void:
	bite_muted = true
	music.stop()
	bed.stop()
	pulse.stop()


func play_at(clip: AudioStream, origin: Vector3, category: StringName, volume: float, distance: float, pitch: float = 1.0) -> void:
	if not clip:
		return
	var source := _emitter(self, category, 2.0, distance)
	source.top_level = true
	source.global_position = origin
	source.stream = clip
	source.volume_db = volume
	source.pitch_scale = pitch
	if _drekavac_level and category == &"Voice/Monster":
		source.panning_strength = 0.0   # his far cries
		source.set_meta(PROXIMITY, true)
	source.finished.connect(source.queue_free, CONNECT_ONE_SHOT)
	play_source(source)


func play_source(source: AudioStreamPlayer3D) -> void:
	_update_source(source)
	source.play()


func register_source(source: AudioStreamPlayer3D) -> void:
	if emitters.has(source):
		return
	emitters[source] = source.bus
	source.tree_exiting.connect(_forget_source.bind(source), CONNECT_ONE_SHOT)


func _forget_source(source: AudioStreamPlayer3D) -> void:
	source.stop()
	emitters.erase(source)


func _emitter(parent: Node3D, category: StringName, unit: float, reach: float) -> AudioStreamPlayer3D:
	var source := AudioStreamPlayer3D.new()
	source.bus = category
	source.unit_size = unit
	source.max_distance = reach
	source.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(source)
	register_source(source)
	return source


func _bus(label: StringName, destination: StringName) -> int:
	var index := AudioServer.get_bus_index(label)
	if index == -1:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, label)
		AudioServer.set_bus_send(index, destination)
	return index


func _ensure_master_limiter() -> void:
	var master := AudioServer.get_bus_index(&"Master")
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -3.0
	AudioServer.add_bus_effect(master, limiter)


func _acoustic_zone(point: Vector3) -> CollisionShape3D:
	for zone in acoustic_zones:
		if not is_instance_valid(zone):
			continue
		var local := zone.to_local(point)
		var half: Vector3 = zone.shape.size * 0.5
		if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
			return zone
	return null


func _room(point: Vector3) -> String:
	var zone := _acoustic_zone(point)
	if zone:
		return zone.get_meta(&"room", "PalaceHall")
	for floor_mesh in village_rooms:
		if village_rooms[floor_mesh].has_point(floor_mesh.to_local(point)):
			return "VillageInterior"
	if house:
		var local := house.to_local(point)
		if local.x > 4.0 and local.x < 16.0 and local.z > -4.0 and local.z < 8.0:
			if local.y < 0.1:
				return "Cellar"
			if local.y > 4.65:
				return "Bedroom"
			return "Hallway" if local.x > 11.3 else "SmallRoom"
	return "Outdoors"


func _update_source(source: AudioStreamPlayer3D) -> void:
	if not is_instance_valid(listener) or not emitters.has(source):
		return
	var category: StringName = emitters[source]
	if source.get_meta(PROXIMITY, false):
		source.bus = _acoustic_bus(category, _room(player.global_position), false, false)
		return
	var start := listener.global_position
	var end := source.global_position
	var blocked := false
	if start.distance_squared_to(end) > 1.0 and start.distance_to(end) < source.max_distance:
		var exclude: Array[RID] = [player.get_rid()]
		var body := source.get_parent() as CollisionObject3D
		if body:
			exclude.append(body.get_rid())
		var ray := PhysicsRayQueryParameters3D.create(start, end, 1, exclude)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		blocked = not hit.is_empty() and end.distance_squared_to(hit.position) > 0.09
	var room := _room(start)
	if source == footsteps and street_pilot and street_pilot.contains(start):
		room = "Street"
	source.bus = _acoustic_bus(category, room, blocked, source.get_meta(&"long_range_voice", false))


func _acoustic_bus(category: StringName, room: String, blocked: bool, long_range: bool) -> StringName:
	var wet: float = ROOM_WET[room]
	if not blocked and wet == 0.0:
		return category
	var obstruction := ""
	if blocked:
		obstruction = " Distant Occluded" if long_range else " Occluded"
	var label := StringName("%s %s%s" % [category, room, obstruction])
	if AudioServer.get_bus_index(label) < 0:
		var index := _bus(label, category)
		if blocked:
			var filter := AudioEffectLowPassFilter.new()
			filter.cutoff_hz = 3200.0 if long_range else 850.0
			AudioServer.add_bus_effect(index, filter)
			AudioServer.set_bus_volume_db(index, -3.0 if long_range else -12.0)
		if wet > 0.0:
			var reverb := AudioEffectReverb.new()
			reverb.room_size = 0.28 + wet
			reverb.damping = 0.66
			reverb.wet = wet
			AudioServer.add_bus_effect(index, reverb)
	return label


func _update_steps(delta: float) -> void:
	var point := player.global_position
	var traveled := (point - last_position).slide(Vector3.UP).length() if last_position.is_finite() else 0.0
	last_position = point
	if not player.is_gameplay_input_available() or not player.is_on_floor() or traveled > 0.50:
		step_distance = 0.0
		return
	if traveled < 0.003:
		step_distance = move_toward(step_distance, 0.0, delta * 1.7)
		return
	var running: bool = player.is_sprinting
	var crouched: bool = player.is_crouching
	var stride := 1.75 if running else (0.73 if crouched else 1.21)
	step_distance += traveled
	if step_distance < stride:
		return
	step_distance -= stride
	var surface := _surface(point - Vector3.UP)
	var clip: AudioStream = STEP_STREAMS.get(surface, STEP_STREAMS[&"dirt"])
	if footsteps.stream != clip:
		footsteps.stream = clip
	footsteps.pitch_scale = 1.10 if running else (0.92 if crouched else 1.0)
	footsteps.volume_db = -22.0 + (3.0 if running else (-4.0 if crouched else 0.0)) + player_movement_volume_offset_db
	footsteps.position.y = -0.75
	footsteps.attenuation_filter_cutoff_hz = 2600.0 if surface == &"grass" else 8500.0
	_update_source(footsteps)
	footsteps.play()
	report_noise(point, 19.0 if running else (2.0 if crouched else 6.0))


func _update_breathing(delta: float) -> void:
	var running: bool = is_instance_valid(player.rider) or player.is_sprinting and player.get_real_velocity().length_squared() > 18.0
	exertion = move_toward(exertion, 1.0 if running else 0.0, delta * (0.44 if running else 0.19))
	var active: bool = (not bite_muted and not is_instance_valid(player.captor) and player.oxygen >= player.MAX_OXYGEN
		and not player.is_hiding())
	var gain := lerpf(-50.0, -26.0, smoothstep(0.13, 0.87, exertion)) if active else -60.0
	gain = maxf(gain + player_movement_volume_offset_db, -60.0)
	breathing.volume_db = move_toward(breathing.volume_db, gain, delta * 20.0)
	if active and exertion > 0.26 and not breathing.playing:
		breathing.pitch_scale = randf_range(0.91, 1.00)
		breathing.play()
	elif breathing.playing and breathing.volume_db <= -48.0:
		breathing.stop()


func _update_monster_steps(delta: float) -> void:
	if not is_instance_valid(monster_steps):
		return
	monster_step_left -= delta
	if monster_step_left > 0.0 or not witch.is_on_floor() or not witch.is_in_group("baba_roga"):
		return
	if listener.global_position.distance_squared_to(witch.global_position) > 20.0 * 20.0:
		return
	var speed := witch.velocity.slide(Vector3.UP).length()
	if speed < 0.55:
		return
	var surface := _surface(witch.global_position)
	var clip: AudioStream = STEP_STREAMS[surface]
	if monster_steps.stream != clip:
		monster_steps.stream = clip
	monster_steps.pitch_scale = randf_range(0.64, 0.78)
	monster_steps.volume_db = randf_range(-15.0, -11.5)
	_update_source(monster_steps)
	monster_steps.play()
	monster_step_left = clampf(1.35 / speed, 0.35, 0.80)


## Her staff knocks once a stride while she walks. When she creeps up on the player she lifts it, so
## the knocking stopping is a warning too.
func _update_staff_taps(delta: float) -> void:
	if not is_instance_valid(staff_taps):
		return
	staff_tap_left -= delta
	if staff_tap_left > 0.0 or not witch.is_on_floor() or not witch.is_in_group("baba_roga") or bite_muted:
		return
	if witch.state in [witch.State.SNEAK, witch.State.CHASE, witch.State.ATTACK, witch.State.DRAG, witch.State.POT, witch.State.FLEE]:
		return
	var speed := witch.velocity.slide(Vector3.UP).length()
	if speed < 0.55 or listener.global_position.distance_squared_to(witch.global_position) > STAFF_REACH * STAFF_REACH:
		return
	staff_taps.pitch_scale = randf_range(0.92, 1.06)
	staff_taps.volume_db = randf_range(-7.0, -4.5)
	play_source(staff_taps)
	staff_tap_left = clampf(2.3 / speed, 0.7, 1.4)


func _surface(point: Vector3) -> StringName:
	var zone := _acoustic_zone(point + Vector3.UP * 0.25)
	if zone:
		return zone.get_meta(&"surface", &"stone")
	match _room(point + Vector3.UP * 0.25):
		"Cellar":
			return &"stone"
		"Hallway", "SmallRoom", "Bedroom", "VillageInterior":
			return &"wood"
	var ground := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.42,
		point - Vector3.UP * 0.48, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ground)
	var collider := hit.get("collider") as Node
	if collider:
		var override: StringName = collider.get_meta(&"footstep_surface", &"")
		if STEP_STREAMS.has(override):
			return override
		var names := str(collider.name).to_lower()
		if collider is CollisionObject3D:
			var shape := collider.shape_owner_get_owner(collider.shape_find_owner(hit["shape"])) as Node
			if shape:
				var shape_name := str(shape.name).to_lower()
				if shape_name.ends_with("_floor") and collider.get_parent().has_meta(&"wood_room_floors"):
					return &"wood"
				names += " " + shape_name
		if "wood" in names or "plank" in names or "trunk" in names:
			return &"wood"
		if collider.name == &"WalkableSurfaces":
			return &"stone"
	if city and city.building_at(point):
		return &"stone"
	if terrain_data:
		var texture: Vector3 = terrain_data.get_texture_id(hit.get("position", point))
		if texture.is_finite():
			if not village_rooms.is_empty():
				var layer := int(texture.y if texture.z >= 0.5 else texture.x)
				match layer:
					0, 3: return &"grass"
					1, 2, 5: return &"stone"
					_: return &"dirt"
			var index := int(texture.y if texture.z > 0.5 else texture.x)
			if index >= 0 and index < terrain_surfaces.size():
				return terrain_surfaces[index]
	return &"dirt"


func _terrain_surface(label: String) -> StringName:
	if "gravel" in label or "gray rocks" in label or "gray_rocks" in label:
		return &"gravel"
	if "grass" in label:
		return &"grass"
	if "asphalt" in label or "rock face" in label or "rock_face" in label:
		return &"stone"
	return &"dirt"


func _play_ambience() -> void:
	if house and current_room != "Outdoors":
		var cue: Vector3 = [Vector3(7, 2, 8), Vector3(9, 4.9, 2), Vector3(10, -1.7, -0.8)].pick_random()
		var clip := CREAK if randf() < 0.5 else WOOD
		play_at(clip, house.to_global(cue), &"Ambience", -31.0, 12.0, 0.72)
		return
	var angle := randf() * TAU
	var direction := Vector3(cos(angle), 0, sin(angle))
	if last_distant_cue < 0:
		last_distant_cue = randi_range(0, distant_sounds.size() - 1)
	else:
		last_distant_cue = (last_distant_cue + randi_range(1, distant_sounds.size() - 1)) % distant_sounds.size()
	play_at(distant_sounds[last_distant_cue], player.global_position + direction * randf_range(15.0, 27.0), &"Ambience", -26.0, 46.0)
