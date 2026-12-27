extends Node3D

const LATCH := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")

@export var open_angle_deg: float = 90.0
@export var open_time: float = 0.4
@export var interact_distance: float = 2.5
@export var locked: bool = false
@export var requires_headlamp := false
@export var unlock_item: StringName
@export var opening_clip: AudioStream
@export var closing_clip: AudioStream
@export var handle_position := Vector3(1.15, 1.01, -0.092)

@onready var pivot: Node3D = $Pivot
@onready var movement_sound := get_node_or_null("MovementSound") as AudioStreamPlayer3D

var is_open := false
var party_open_angle := 0.0
var _tween: Tween
var _closed_y: float
var _passing_witch: Node3D
var _player_reaching := false

func _ready() -> void:
	_closed_y = pivot.rotation.y
	set_physics_process(false)
	add_to_group("interactable_door")
	if locked and AdventureInventory.unlocked_doors.has(AdventureInventory.source_key(self)):
		locked = false
	if movement_sound:
		movement_sound.unit_size = 2.0
		movement_sound.max_distance = 16.0
		movement_sound.volume_db = -9.0
		movement_sound.bus = &"SFX"


func interaction_prompt(key_label: String) -> String:
	if locked:
		return "%s  Try the locked door" % key_label
	return "%s  %s the door" % [key_label, "Close" if is_open else "Open"]


func _on_flashlight_cutoff_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		body.flashlight.switch_off()


func interact(player: CharacterBody3D) -> void:
	if _player_reaching:
		return
	if requires_headlamp and not player.has_inventory_item(&"headlamp"):
		player.show_interaction_message("Find the headlamp in the restaurant before entering the hospital.")
		return
	if locked:
		if unlock_item == &"" or not player.has_inventory_item(unlock_item):
			player.show_interaction_message("The door will not open." if unlock_item == &"" else "The door is locked. You need the house key.")
			return
		locked = false
		AdventureInventory.unlocked_doors[AdventureInventory.source_key(self)] = true
		player.show_interaction_message("You unlocked the door.")
	var contact := handle_position
	var player_side := pivot.to_local(player.camera.global_position).z - contact.z
	contact.z += 0.066 if player_side >= 0.0 else -0.066
	var away_angle := absf(open_angle_deg)
	if player_side * contact.x < 0.0:
		away_angle = -away_angle
	var reach_time: float = 0.0 if player.online_replica else player.emotes.reach_for_door(pivot, contact, open_time)
	if reach_time <= 0.0:
		_set_open(not is_open, true, false, away_angle)
		return
	_player_reaching = true
	var was_open := is_open
	await get_tree().create_timer(reach_time, false).timeout
	_player_reaching = false
	if is_open == was_open:
		_set_open(not is_open, true, false, away_angle)


func toggle(report_to_enemy: bool = true, slam: bool = false) -> void:
	if locked and not is_open:
		return
	_set_open(not is_open, report_to_enemy, slam)


func open_for_baba_roga(witch: Node3D) -> bool:
	if is_open:
		return false
	_set_open(true, false)
	if locked:
		_passing_witch = witch
		set_physics_process(true)
	return true


func _physics_process(_delta: float) -> void:
	if not locked or not is_open:
		set_physics_process(false)
		_passing_witch = null
		return
	var threshold := to_global(Vector3(0.65, 0.0, 0.0))
	if is_instance_valid(_passing_witch) and _passing_witch.global_position.distance_squared_to(threshold) < 9.0:
		return
	for player: Node3D in get_tree().get_nodes_in_group("player"):
		if player.global_position.distance_squared_to(threshold) < 6.25:
			return
	_set_open(false, false)


func _set_open(value: bool, report_to_enemy: bool, slam := false, player_angle := 0.0) -> void:
	is_open = value
	party_open_angle = player_angle
	if report_to_enemy:
		get_tree().call_group("world_audio", "report_noise", global_position + Vector3.UP, 15.0)
	if movement_sound:
		movement_sound.stream = opening_clip if is_open else closing_clip
		if movement_sound.stream:
			movement_sound.play()
	if _tween:
		_tween.kill()
	var angle := open_angle_deg if is_zero_approx(player_angle) else player_angle
	var target := _closed_y + deg_to_rad(angle) if is_open else _closed_y
	_tween = create_tween().set_trans(Tween.TRANS_QUAD if slam else Tween.TRANS_SINE).set_ease(Tween.EASE_IN if slam else Tween.EASE_IN_OUT)
	_tween.tween_property(pivot, "rotation:y", target, open_time * (0.52 if slam else 1.0))
	if not is_open:
		_tween.tween_callback(_play_latch.bind(slam))


func _play_latch(slam: bool) -> void:
	var origin := movement_sound.global_position if movement_sound else global_position + Vector3.UP
	get_tree().call_group("world_audio", "play_at", LATCH, origin, &"SFX", -4.0 if slam else -14.0, 20.0 if slam else 12.0)
