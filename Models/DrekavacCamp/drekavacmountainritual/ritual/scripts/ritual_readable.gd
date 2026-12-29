extends "res://Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_readable.gd"
## A readable note/carving for the final chapter. Same behaviour as the palace notes (parchment
## overlay through the existing inventory menu), plus optional ritual flags and the map reveal.

## RitualState key set when read (e.g. "instructions_read").
@export var ritual_flag := ""
## Reveals the Forgotten Sanctuary (and the trail landmarks) on the existing world map.
@export var reveals_sanctuary := false


func interact(player: CharacterBody3D) -> void:
	super.interact(player)
	if not ritual_flag.is_empty():
		RitualState.set_flag(ritual_flag)
	if reveals_sanctuary and RitualState.reveal_sanctuary_on_map():
		RitualState.save_progress()
		await get_tree().create_timer(0.4, false).timeout
		player.show_interaction_message("Your map: a small mark high on the mountain, where the trail ends. The sanctuary.")
	get_tree().call_group(&"ritual_quest", "refresh")
