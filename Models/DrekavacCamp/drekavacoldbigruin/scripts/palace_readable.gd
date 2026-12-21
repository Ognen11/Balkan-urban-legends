extends StaticBody3D
## A note, journal or carving the player can read through the existing interaction prompt.

signal read(readable: Node)

const PAPER := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_paper.wav")

@export var title := "Research Note"
@export_multiline var text := ""
@export var verb := "Read"
@export var object_name := "the note"
@export var flag_key := ""
@export var play_sound := true


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1


func interaction_prompt(key_label: String) -> String:
	return "%s  %s %s" % [key_label, verb, object_name]


func interact(player: CharacterBody3D) -> void:
	if play_sound:
		get_tree().call_group("world_audio", "play_at", PAPER, global_position, &"SFX", -14.0, 8.0)
	if player.inventory_menu.has_method("open_note"):
		player.inventory_menu.open_note(title, text)
	else:
		player.show_interaction_message(text)
	if not flag_key.is_empty():
		PalaceState.set_flag(flag_key)
		Party.share_progress("palace_flag", [flag_key])
	read.emit(self)
