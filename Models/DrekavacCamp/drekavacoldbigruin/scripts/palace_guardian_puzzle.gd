extends Node3D
## "The Eye that witnesses, the Hand that takes, and the Heart that remembers.
## Only in this order shall the stone surrender."

signal solved

const WRONG := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wrong_order.wav")
const UNLOCKED := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_mechanism_unlocked.wav")

@export var order: Array[StringName] = [&"eye", &"hand", &"heart"]
@export var guardian_paths: Array[NodePath] = []
@export var secret_shelf_path: NodePath
@export var mechanism_sound_origin_path: NodePath

var guardians: Array[Node] = []
var progress := 0
var is_solved := false
var _resetting := false

@onready var secret_shelf: Node = get_node_or_null(secret_shelf_path)
@onready var sound_origin: Node3D = get_node_or_null(mechanism_sound_origin_path)


func _ready() -> void:
	for path in guardian_paths:
		var guardian := get_node(path)
		guardians.append(guardian)
		guardian.pressed.connect(_on_guardian_pressed)
	if PalaceState.get_flag("guardians_solved"):
		is_solved = true
		progress = order.size()
		for guardian in guardians:
			guardian.press_in(false)
		if secret_shelf:
			secret_shelf.open(false)


func pressed_symbols() -> Array[StringName]:
	var result: Array[StringName] = []
	for guardian in guardians:
		if guardian.is_pressed:
			result.append(guardian.symbol)
	return result


func _on_guardian_pressed(guardian: Node) -> void:
	if is_solved or _resetting:
		return
	var player := get_tree().get_first_node_in_group("player")
	guardian.press_in()
	if guardian.symbol == order[progress]:
		progress += 1
		get_tree().call_group("palace_quest", "on_guardian_progress")
		if progress == order.size():
			_complete(player)
		return
	_reset_sequence(player)


func _complete(player: Node) -> void:
	is_solved = true
	PalaceState.set_flag("guardians_solved")
	Party.share_progress("palace", [str(get_tree().current_scene.get_path_to(self))])
	await get_tree().create_timer(1.3, false).timeout
	var origin := sound_origin.global_position if sound_origin else global_position
	get_tree().call_group("world_audio", "play_at", UNLOCKED, origin, &"SFX", -2.0, 70.0)
	if is_instance_valid(player):
		player.show_interaction_message("Somewhere beneath the laboratory, stone grinds against stone.")
		_shake(player, 0.6, 0.012)
	solved.emit()
	get_tree().call_group("palace_quest", "on_guardians_solved")
	await get_tree().create_timer(1.6, false).timeout
	if secret_shelf:
		secret_shelf.open(true)
	PalaceState.save_progress()


## A friend solved it. Usually this side has seen the same presses and is solved already.
func apply_party_use() -> void:
	if is_solved:
		return
	progress = order.size()
	for guardian in guardians:
		if not guardian.is_pressed:
			guardian.press_in()
	_complete(get_tree().get_first_node_in_group("player"))


func _reset_sequence(player: Node) -> void:
	_resetting = true
	progress = 0
	await get_tree().create_timer(1.1, false).timeout
	if is_instance_valid(player):
		get_tree().call_group("world_audio", "play_at", WRONG, player.global_position + Vector3(0, -1.5, 0), &"SFX", -3.0, 30.0)
		player.show_interaction_message("A low groan runs through the walls. The carved stones grind back out.")
		_shake(player, 1.4, 0.008)
	await get_tree().create_timer(0.7, false).timeout
	for guardian in guardians:
		if guardian.is_pressed:
			guardian.release()
	get_tree().call_group("palace_quest", "on_guardian_progress")
	await get_tree().create_timer(0.9, false).timeout
	_resetting = false


func _shake(player: Node, duration: float, strength: float) -> void:
	var camera: Camera3D = player.get("camera")
	if not camera or not bool(player.get_meta(&"camera_shake", true)):
		return
	var tween := create_tween()
	var steps := int(duration / 0.05)
	for i in steps:
		var falloff := 1.0 - float(i) / steps
		tween.tween_property(camera, "h_offset", randf_range(-1, 1) * strength * falloff, 0.05)
		tween.parallel().tween_property(camera, "v_offset", randf_range(-1, 1) * strength * falloff, 0.05)
	tween.tween_property(camera, "h_offset", 0.0, 0.1)
	tween.parallel().tween_property(camera, "v_offset", 0.0, 0.1)
