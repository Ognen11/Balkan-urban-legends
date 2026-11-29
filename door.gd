extends Node3D

const LATCH := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")

@export var open_angle_deg: float = 90.0
@export var open_time: float = 0.4
@export var interact_distance: float = 2.5
@export var locked: bool = false
@export var opening_clip: AudioStream
@export var closing_clip: AudioStream

@onready var pivot: Node3D = $Pivot
@onready var movement_sound := get_node_or_null("MovementSound") as AudioStreamPlayer3D

var is_open := false
var _tween: Tween
var _closed_y: float

func _ready() -> void:
	_closed_y = pivot.rotation.y
	add_to_group("interactable_door")
	if movement_sound:
		movement_sound.unit_size = 2.0
		movement_sound.max_distance = 16.0
		movement_sound.volume_db = -9.0
		movement_sound.bus = &"SFX"

func toggle(report_to_enemy: bool = true, slam: bool = false) -> void:
	if locked:
		return
	is_open = not is_open
	if report_to_enemy:
		get_tree().call_group("world_audio", "report_noise", global_position + Vector3.UP, 15.0)
	if movement_sound:
		movement_sound.stream = opening_clip if is_open else closing_clip
		if movement_sound.stream:
			movement_sound.play()
	if _tween:
		_tween.kill()
	var target := _closed_y + deg_to_rad(open_angle_deg) if is_open else _closed_y
	_tween = create_tween().set_trans(Tween.TRANS_QUAD if slam else Tween.TRANS_SINE).set_ease(Tween.EASE_IN if slam else Tween.EASE_IN_OUT)
	_tween.tween_property(pivot, "rotation:y", target, open_time * (0.52 if slam else 1.0))
	if not is_open:
		_tween.tween_callback(_play_latch.bind(slam))


func _play_latch(slam: bool) -> void:
	var origin := movement_sound.global_position if movement_sound else global_position + Vector3.UP
	get_tree().call_group("world_audio", "play_at", LATCH, origin, &"SFX", -4.0 if slam else -14.0, 20.0 if slam else 12.0)
