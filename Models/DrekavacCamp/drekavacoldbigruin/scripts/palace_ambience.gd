extends Node3D
## Sparse, unexplained sounds inside the ruins: creaking timber, distant knocks, dripping
## water and the odd scrape. Nothing ever shows itself; the sounds only keep the player uneasy.

const CREAKS := [preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_1.wav"),
	preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_2.wav"),
	preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_3.wav")]
const DRIPS := [preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_1.wav"),
	preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_2.wav"),
	preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_3.wav")]
const THUMP := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_distant_thump.wav")
const SCRAPE := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_scrape_distant.wav")
const WHISPERS := preload("res://SFX/BabaRogaSFX/creepyswhispers.mp3")

@export var grounds_path: NodePath
@export var vault_zone_path: NodePath
@export var drip_points: Array[NodePath] = []

var suppressed := false
var _player: Node3D
var _next_cue := 9.0
var _next_drip := 2.0
var _rare_played := false

@onready var grounds: Area3D = get_node_or_null(grounds_path)
@onready var vault_zone: Area3D = get_node_or_null(vault_zone_path)


func _ready() -> void:
	add_to_group("palace_ambience")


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
	var inside := grounds != null and grounds.overlaps_body(_player)
	var in_vault := vault_zone != null and vault_zone.overlaps_body(_player)
	if in_vault:
		_next_drip -= delta
		if _next_drip <= 0.0 and not drip_points.is_empty():
			_next_drip = randf_range(1.4, 4.5)
			var point := get_node_or_null(drip_points.pick_random()) as Node3D
			if point:
				get_tree().call_group("world_audio", "play_at", DRIPS.pick_random(), point.global_position, &"Ambience", -16.0, 16.0, randf_range(0.9, 1.12))
	if not inside:
		return
	_next_cue -= delta
	if _next_cue > 0.0:
		return
	_next_cue = randf_range(14.0, 30.0) if not in_vault else randf_range(10.0, 22.0)
	var direction := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var origin := _player.global_position + direction * randf_range(7.0, 16.0) + Vector3.UP * randf_range(1.5, 4.0)
	var roll := randf()
	if in_vault and roll < 0.25:
		get_tree().call_group("world_audio", "play_at", SCRAPE, _player.global_position + direction * 9.0, &"Ambience", -20.0, 24.0, randf_range(0.85, 1.0))
	elif in_vault and roll < 0.4 and not _rare_played:
		_rare_played = true
		get_tree().call_group("world_audio", "play_at", WHISPERS, _player.global_position + direction * 6.0, &"Ambience", -30.0, 14.0, 0.8)
	elif roll < 0.55:
		get_tree().call_group("world_audio", "play_at", THUMP, origin + Vector3.UP * 3.0, &"Ambience", -20.0, 40.0, randf_range(0.85, 1.05))
	else:
		get_tree().call_group("world_audio", "play_at", CREAKS.pick_random(), origin, &"Ambience", -18.0, 26.0, randf_range(0.8, 1.1))
