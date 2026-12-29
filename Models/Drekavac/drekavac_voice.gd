extends Node
## Everything he sounds like, apart from the scream itself (ScreamSound on his scene).
## Steps, joints, claws and throat follow the clip that is playing, so sound and movement can never
## drift apart. Every sound comes in several takes. They are dealt like cards: all of them come once
## before one comes again, never the same one twice in a row, and each time a little higher or lower.
## Sounds and where they come from: SFX/DrekavacSFX/demon/SOURCES.txt

const Moves := preload("res://Models/Drekavac/drekavac_moves.gd")
const FOLDER := "res://SFX/DrekavacSFX/demon/"

const TAKES := {
	&"bait": ["laugh_1"],
	&"rattle": ["rattle_1", "rattle_2"],
	&"notice": ["notice_1", "notice_2"],
	&"strike": ["strike_voice_1", "strike_voice_2"],
	&"swipe": ["swipe_1", "swipe_2"],
	&"land": ["land_1"],
	&"pant": ["pant_1", "pant_2", "pant_3", "pant_4"],
	&"burn": ["burn_1", "burn_2"],
	&"creep": ["step_creep_1", "step_creep_2", "step_creep_3", "step_creep_4"],
	&"run": ["step_run_1", "step_run_2", "step_run_3", "step_run_4"],
	&"hand": ["hand_1", "hand_2", "hand_3", "hand_4"],
	&"claw": ["claw_1", "claw_2", "claw_3", "claw_4"],
	&"crack": ["crack_1", "crack_2", "crack_3", "crack_4"],
	&"sizzle": ["sizzle_loop"],
	&"drag": ["drag_loop"],
	&"presence": ["presence_loop"],
}

## Which sound a foot makes in each clip, and how loud (dB).
const FOOTFALL := {&"Walk": [&"creep", 1.0], &"Limp": [&"creep", 2.0], &"Trot": [&"run", -9.0], &"Run": [&"run", -2.0],
	&"Gallop": [&"run", -3.0], &"Recoil": [&"creep", 1.0], &"Drag": [&"run", -6.0]}

## What else happens in a clip: [second, sound, dB, how often (0..1)].
const EVENTS := {
	&"Idle": [[2.0, &"crack", -8.0, 0.6], [2.42, &"crack", -6.0, 0.7], [3.3, &"rattle", -7.0, 0.5],
		[3.7, &"claw", -4.0, 0.8], [3.815, &"claw", -4.0, 0.8], [3.93, &"claw", -4.0, 0.8], [4.045, &"claw", -4.0, 0.8],
		[5.3, &"crack", -5.0, 0.6], [5.6, &"claw", -5.0, 0.7], [5.715, &"claw", -5.0, 0.7], [5.83, &"claw", -5.0, 0.7]],
	&"Watch": [[2.66, &"claw", -3.0, 0.9], [3.41, &"claw", -3.0, 0.9], [4.16, &"claw", -3.0, 0.9], [4.91, &"claw", -3.0, 0.9],
		[4.4, &"rattle", -3.0, 0.7], [5.9, &"crack", -9.0, 0.7], [7.36, &"crack", -1.0, 1.0], [7.62, &"bait", -8.0, 0.35]],
	&"Walk": [[2.03, &"crack", -10.0, 0.5], [2.74, &"crack", -12.0, 0.4]],
	&"Limp": [[1.09, &"crack", -8.0, 0.8], [2.24, &"crack", -10.0, 0.6], [2.9, &"rattle", -9.0, 0.25]],
	&"Search": [[0.3, &"rattle", -6.0, 0.6], [1.32, &"hand", -10.0, 1.0], [3.32, &"hand", -10.0, 1.0], [4.98, &"crack", -2.0, 1.0],
		[5.6, &"rattle", -4.0, 0.8], [5.62, &"claw", -3.0, 0.9], [5.74, &"claw", -3.0, 0.9], [5.86, &"claw", -3.0, 0.9], [7.45, &"hand", -11.0, 1.0]],
	&"Alert": [[0.0, &"notice", 1.0, 1.0], [0.09, &"crack", -4.0, 1.0], [0.34, &"crack", -2.0, 1.0]],
	&"Scream": [[2.3, &"crack", -4.0, 1.0], [3.26, &"run", 0.0, 1.0]],
	&"Trot": [[0.5, &"pant", -14.0, 0.4]],
	&"Run": [[0.12, &"pant", -6.0, 0.9], [0.92, &"pant", -6.0, 0.9]],
	&"Gallop": [[0.44, &"pant", -4.0, 0.85]],
	&"Drag": [[0.54, &"crack", -7.0, 0.5], [1.1, &"rattle", -5.0, 0.3]],
	&"Strike": [[0.0, &"strike", 2.0, 1.0], [0.34, &"creep", 0.0, 1.0], [0.64, &"swipe", 0.0, 1.0], [0.80, &"swipe", -6.0, 0.45],
		[1.0, &"land", 1.0, 1.0], [1.06, &"claw", 0.0, 0.7], [1.5, &"crack", -3.0, 0.8]],
}

const THROAT := [&"bait", &"rattle", &"notice", &"strike", &"burn"]
## unit: distance at which a sound has its own loudness. reach: beyond this it is silent.
const CARRY := {
	&"throat": {unit = 4.5, reach = 48.0, category = &"Voice/Monster"},
	&"breath": {unit = 3.5, reach = 34.0, category = &"Voice/Monster"},
	&"body": {unit = 3.0, reach = 26.0, category = &"SFX"},
	&"feet": {unit = 3.5, reach = 40.0, category = &"SFX"},
	&"loop": {unit = 3.0, reach = 24.0, category = &"SFX"},
}
const PRESENCE_RANGE := 28.0
const BAIT_REST := 45.0

var creature: CharacterBody3D
## For tests: how often each sound was played, by name of the take.
var played: Dictionary = {}
var _streams: Dictionary = {}
var _hands: Dictionary = {}             # what is left of each deck
var _last: Dictionary = {}
var _throat: AudioStreamPlayer3D
var _breath: AudioStreamPlayer3D
var _body: Array[AudioStreamPlayer3D] = []
var _feet: Array[AudioStreamPlayer3D] = []
var _loop: AudioStreamPlayer3D
var _presence: AudioStreamPlayer3D
var _loop_kind := &""
var _clip := &""
var _at := 0.0
var _bait_rest := 0.0
var _baiting := false
var _head := -1
var _skeleton: Skeleton3D
var _audio: Node


func _ready() -> void:
	for kind: StringName in TAKES:
		var list: Array[AudioStream] = []
		for take: String in TAKES[kind]:
			var path := FOLDER + take + ".res"
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[kind] = list
	_throat = _player(&"throat")
	_breath = _player(&"breath")
	for index in 3:
		_body.append(_player(&"body"))
	for index in 4:
		_feet.append(_player(&"feet"))
	_loop = _player(&"loop")
	_presence = AudioStreamPlayer3D.new()
	_presence.name = "Presence"
	_presence.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_presence.max_distance = 0.0
	_presence.panning_strength = 0.0
	_presence.position = Vector3(0.0, 1.3, 0.0)
	_presence.volume_db = -60.0
	creature.add_child(_presence)
	_skeleton = creature.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton:
		_head = _skeleton.find_bone("Head")


## His sounds hang on his body itself: world_audio.gd leaves that body out when it looks for walls in between.
func _player(place: StringName) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	var carry: Dictionary = CARRY[place]
	player.unit_size = carry.unit
	player.max_distance = carry.reach
	player.max_db = 3.0
	if place == &"throat" or place == &"breath":
		# His voice depends on the distance only, not on where the player looks (world_audio.gd). Steps and
		# claws keep their direction: they tell where he is.
		player.max_db = 6.0
		player.panning_strength = 0.0
		player.set_meta(&"proximity_voice", true)
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.set_meta(&"category", carry.category)
	player.position = Vector3(0.0, 0.1 if place == &"feet" or place == &"loop" else 1.8, -0.2)
	creature.add_child(player)
	return player


## The next take of a sound. The same one never comes twice in a row when there are others.
func take(kind: StringName) -> AudioStream:
	var all: Array = _streams.get(kind, [])
	if all.is_empty():
		return null
	var deck: Array = _hands.get(kind, [])
	if deck.is_empty():
		deck = all.duplicate()
		deck.shuffle()
		if deck.size() > 1 and deck[-1] == _last.get(kind):
			deck.push_front(deck.pop_back())
		_hands[kind] = deck
	var next: AudioStream = deck.pop_back()
	_last[kind] = next
	var label := next.resource_path.get_file().get_basename()
	played[label] = int(played.get(label, 0)) + 1
	return next


func _play(player: AudioStreamPlayer3D, kind: StringName, volume: float, spread := 0.07) -> void:
	var stream := take(kind)
	if not stream:
		return
	player.stream = stream
	player.volume_db = volume + randf_range(-1.5, 1.0)
	player.pitch_scale = randf_range(1.0 - spread, 1.0 + spread)
	_start(player)


## Through the level's own sound system (walls, rooms), or plainly where there is none.
func _start(player: AudioStreamPlayer3D) -> void:
	if not is_instance_valid(_audio):
		_audio = get_tree().get_first_node_in_group(&"world_audio")
	if _audio and _audio.get("listener"):
		if not player.has_meta(&"registered"):
			player.set_meta(&"registered", true)
			player.bus = player.get_meta(&"category")
			_audio.register_source(player)
		_audio.play_source(player)
	else:
		player.play()


func _sound(kind: StringName, volume: float) -> void:
	if kind == &"bait":
		bait(volume)
	elif kind in THROAT:
		_say(kind, volume)
	elif kind == &"pant":
		if not _throat.playing and not creature.get_node("ScreamSound").playing:
			_play(_breath, kind, volume)
	elif kind in [&"creep", &"run", &"hand", &"land"]:
		_step(kind, volume)
	else:
		_play(_free(_body), kind, volume, 0.1)


func _say(kind: StringName, volume: float) -> void:
	# The end of a scream may still be ringing when he strikes. Nothing small is said over it.
	if creature.is_screaming or (kind == &"rattle" and (_throat.playing or creature.get_node("ScreamSound").playing)):
		return
	_baiting = false
	_throat.unit_size = CARRY[&"throat"].unit * (1.6 if kind in [&"strike", &"notice"] else 1.0)
	_throat.max_distance = CARRY[&"throat"].reach
	_play(_throat, kind, volume, 0.08)


func _step(kind: StringName, volume: float) -> void:
	# Leaves and earth where there are some. On stone and boards the claws are heard instead.
	var hard := false
	if is_instance_valid(_audio) and _audio.has_method("_surface") and _audio.get("listener") \
			and _audio.listener.global_position.distance_to(creature.global_position) < 40.0:
		hard = _audio._surface(creature.global_position) in [&"stone", &"wood"]
	_play(_free(_feet), kind, volume - (5.0 if hard else 0.0), 0.09)
	if hard:
		_play(_free(_body), &"claw", volume + 4.0, 0.12)


func _free(players: Array[AudioStreamPlayer3D]) -> AudioStreamPlayer3D:
	var oldest := players[0]
	for player in players:
		if not player.playing:
			return player
		if player.get_playback_position() > oldest.get_playback_position():
			oldest = player
	return oldest


# ---------------------------------------------------------------- called by his mind and by the story
## A child laughing somewhere in the trees, and then something else laughing with it.
func bait(volume := 2.0) -> bool:
	if _bait_rest > 0.0 or _throat.playing or creature.get_node("ScreamSound").playing or _streams[&"bait"].is_empty():
		return false
	_bait_rest = BAIT_REST
	_baiting = true
	_throat.unit_size = 13.0
	_throat.max_distance = 95.0
	_play(_throat, &"bait", volume, 0.03)
	return true


func is_baiting() -> bool:
	return _baiting and _throat.playing


func growl(gain := 0.0) -> void:
	_say(&"rattle", 1.0 + gain)


func breathe() -> void:
	if not _throat.playing:
		_play(_breath, &"pant", -9.0)


## What the strike clip sounds like between two moments of it.
func strike(from: float, to: float) -> void:
	_fire(&"Strike", from, to)


# ---------------------------------------------------------------- following the clip
func _process(delta: float) -> void:
	_bait_rest = maxf(0.0, _bait_rest - delta)
	var animation: AnimationPlayer = creature.animation_player
	if not animation:
		return
	_place_players()
	_follow_clip(animation)
	_update_loop(animation)
	_update_presence(delta)


func _place_players() -> void:
	if _head < 0 or not (_throat.playing or _breath.playing):
		return
	var mouth := creature.global_transform.affine_inverse() * (_skeleton.global_transform * _skeleton.get_bone_global_pose(_head).origin)
	_throat.position = mouth
	_breath.position = mouth


func _follow_clip(animation: AnimationPlayer) -> void:
	if not animation.is_playing():
		_clip = &""
		return
	var clip := StringName(animation.current_animation)
	var now := animation.current_animation_position
	var from := _at
	if clip != _clip:
		_clip = clip
		from = -0.001 if now < 0.12 else now
	_at = now
	# The strike has its own clock while he really strikes (drekavac_ai.gd).
	if clip == &"Strike" and creature.strike_clock >= 0.0:
		return
	if now >= from:
		_fire(clip, from, now)
	elif from - now > animation.current_animation_length * 0.5:
		_fire(clip, from, animation.current_animation_length)
		_fire(clip, -0.001, now)


func _fire(clip: StringName, from: float, to: float) -> void:
	if not creature.visible:
		return
	for event: Array in EVENTS.get(clip, []):
		if event[0] > from and event[0] <= to and randf() < event[3]:
			_sound(event[1], event[2])
	var move: Dictionary = Moves.TABLE.get(clip, {})
	if not move.has("feet") or (creature.gait_velocity.length() < 0.1 and creature.pinned_move == &"" and not creature.standalone):
		return
	var length: float = creature.animation_player.current_animation_length
	var footfall: Array = FOOTFALL[clip]
	for side: String in ["L", "R"]:
		for window: Array in move.feet[side]:
			var at: float = window[0] * length + 0.001
			if at > from and at <= to:
				# He limps: the good foot falls harder.
				_step(footfall[0], footfall[1] - (4.0 if clip == &"Limp" and side == "R" else 0.0))
		for window: Array in (move.hands[side] if move.has("hands") else []):
			var at: float = window[0] * length
			if at > from and at <= to:
				_step(&"hand", -2.0)


func _update_loop(animation: AnimationPlayer) -> void:
	var kind := &""
	if animation.is_playing() and creature.visible:
		match StringName(animation.current_animation):
			&"Recoil":
				kind = &"sizzle"
			&"Drag":
				kind = &"drag" if creature.gait_velocity.length() > 0.3 else &""
	if kind == _loop_kind:
		return
	_loop_kind = kind
	if kind == &"":
		_loop.stop()
	else:
		_play(_loop, kind, 4.0 if kind == &"sizzle" else 0.0)


## A pressure in the air that is there before he is seen. Walls do not stop it.
func _update_presence(delta: float) -> void:
	var camera := creature.get_viewport().get_camera_3d()
	var wanted := -60.0
	if camera and creature.visible and creature.is_inside_tree() and not creature.standalone:
		var near := 1.0 - camera.global_position.distance_to(creature.global_position) / PRESENCE_RANGE
		if near > 0.0:
			wanted = lerpf(-44.0, -11.0, pow(near, 0.8)) + (3.0 if creature.get("chasing") else 0.0)
	_presence.volume_db = move_toward(_presence.volume_db, wanted, delta * (14.0 if wanted > _presence.volume_db else 9.0))
	if _presence.volume_db > -58.0:
		if not _presence.playing:
			_presence.stream = take(&"presence")
			if AudioServer.get_bus_index(&"Voice/Monster") >= 0:
				_presence.bus = &"Voice/Monster"
			if _presence.stream:
				_presence.play()
	elif _presence.playing:
		_presence.stop()
