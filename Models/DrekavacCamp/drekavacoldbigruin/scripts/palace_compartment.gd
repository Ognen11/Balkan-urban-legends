extends StaticBody3D
## A storage compartment in the underground chamber. One hides the Drekavac blood,
## the others only hold what spoiled.

const SLIDE := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wood_slide.wav")
const CLINK := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_glass_clink.wav")

@export var is_correct := false
@export var object_name := "the compartment"
@export_multiline var decoy_message := "Empty."
@export var moving_part_path: NodePath = ^"Panel"
@export var open_offset := Vector3(0.5, 0, 0)
@export var open_rotation_deg := Vector3.ZERO
@export var bottle_path: NodePath

var is_open := false

@onready var moving_part: Node3D = get_node_or_null(moving_part_path)
@onready var bottle: Node = get_node_or_null(bottle_path)


func _ready() -> void:
	add_to_group("interactable")
	if is_correct and PalaceState.get_flag("compartment_open"):
		_set_open(false)


func interaction_prompt(key_label: String) -> String:
	if is_open:
		return ""
	return "%s  Search %s" % [key_label, object_name]


func interact(player: CharacterBody3D) -> void:
	if is_open:
		return
	_set_open(true)
	Party.share_progress("palace", [str(get_tree().current_scene.get_path_to(self))])
	get_tree().call_group("world_audio", "play_at", SLIDE, global_position, &"SFX", -8.0, 10.0)
	if is_correct:
		PalaceState.set_flag("compartment_open")
		player.show_interaction_message("A false panel slides aside. Something made of glass rests in the hollow.")
		get_tree().call_group("palace_quest", "on_compartment_opened")
	else:
		await get_tree().create_timer(0.45, false).timeout
		get_tree().call_group("world_audio", "play_at", CLINK, global_position, &"SFX", -14.0, 8.0)
		player.show_interaction_message(decoy_message)


## A friend searched it.
func apply_party_use() -> void:
	if is_open:
		return
	_set_open(true)
	get_tree().call_group("world_audio", "play_at", SLIDE, global_position, &"SFX", -8.0, 10.0)
	if is_correct:
		PalaceState.set_flag("compartment_open")
		get_tree().call_group("palace_quest", "on_compartment_opened")


func _set_open(animated: bool) -> void:
	is_open = true
	remove_from_group("interactable")
	# let the interaction ray reach whatever was hidden behind the panel
	collision_layer = 0
	if bottle and bottle.has_method("set_available"):
		bottle.set_available(true)
	if not moving_part:
		return
	var target_pos := moving_part.position + open_offset
	var target_rot := moving_part.rotation_degrees + open_rotation_deg
	if not animated:
		moving_part.position = target_pos
		moving_part.rotation_degrees = target_rot
		return
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(moving_part, "position", target_pos, 0.8)
	tween.tween_property(moving_part, "rotation_degrees", target_rot, 0.8)
