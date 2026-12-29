extends Node3D
## Mountain soundscape: positional wind beds (placed as AudioStreamPlayer3D children of the
## Audio sections) plus sparse one-shots near the passage, the shelter and the sanctuary.
## Mostly silence and wind; an odd unexplained sound now and then. Existing Drekavac sounds
## and behaviour are not touched.

const TRICKLE := [preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_stones_trickle_1.wav"),
	preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_stones_trickle_2.wav"),
	preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_stones_trickle_3.wav")]
const CREAKS := [preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_1.wav"),
	preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_2.wav"),
	preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_3.wav")]
const KNOCK := preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_knock_echo.wav")
const GROAN := preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_stone_groan.wav")

## Each zone: centre marker, radius (m) and which cue set plays there.
@export var passage_marker: NodePath
@export var shelter_marker: NodePath
@export var sanctuary_marker: NodePath
@export var mountain_marker: NodePath

var suppressed := false
var _player: Node3D
var _next := 12.0
var _rare_played := {}


func set_suppressed(value: bool) -> void:
	suppressed = value
	for child in find_children("*", "AudioStreamPlayer3D", true, false):
		child.stream_paused = value


func _process(delta: float) -> void:
	if suppressed:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	_next -= delta
	if _next > 0.0:
		return
	var p := _player.global_position
	var zone := ""
	if _near(passage_marker, p, 55.0): zone = "passage"
	elif _near(shelter_marker, p, 22.0): zone = "shelter"
	elif _near(sanctuary_marker, p, 70.0): zone = "sanctuary"
	elif _near(mountain_marker, p, 420.0): zone = "mountain"
	if zone == "":
		_next = 6.0
		return
	var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	match zone:
		"passage":
			_next = randf_range(11.0, 24.0)
			if randf() < 0.25 and not _rare_played.has("knock"):
				_rare_played["knock"] = true
				_play(KNOCK, p + dir * 30.0 + Vector3.UP * 6.0, -14.0, 60.0)
			else:
				_play(TRICKLE.pick_random(), p + dir * randf_range(6.0, 18.0) + Vector3.UP * randf_range(3.0, 9.0), -15.0, 30.0)
		"shelter":
			_next = randf_range(9.0, 20.0)
			_play(CREAKS.pick_random(), p + dir * randf_range(2.0, 5.0) + Vector3.UP * 2.2, -17.0, 14.0)
		"sanctuary":
			_next = randf_range(16.0, 32.0)
			if randf() < 0.3:
				_play(GROAN, p + dir * randf_range(15.0, 30.0), -19.0, 60.0, randf_range(0.85, 1.0))
			else:
				_play(TRICKLE.pick_random(), p + dir * randf_range(10.0, 25.0) + Vector3.UP * 4.0, -18.0, 35.0)
		_:
			_next = randf_range(18.0, 40.0)
			_play(TRICKLE.pick_random(), p + dir * randf_range(12.0, 30.0) + Vector3.UP * 3.0, -20.0, 40.0)


func _near(path: NodePath, p: Vector3, radius: float) -> bool:
	var n := get_node_or_null(path) as Node3D
	return n != null and n.global_position.distance_to(p) < radius


func _play(clip: AudioStream, at: Vector3, volume: float, distance: float, pitch: float = 1.0) -> void:
	get_tree().call_group("world_audio", "play_at", clip, at, &"Ambience", volume, distance, pitch * randf_range(0.94, 1.06))
