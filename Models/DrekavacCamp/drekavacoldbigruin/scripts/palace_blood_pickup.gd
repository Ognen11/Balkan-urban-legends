extends "res://Items/pickup.gd"
## The sealed vial of Drekavac blood. Uses the shared pickup flow (prompt, outline, inventory,
## collected-state persistence) and adds the glass sound, quest flags and a checkpoint save.

const CLINK := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_glass_clink.wav")


func _ready() -> void:
	item_id = PalaceState.BLOOD_ITEM
	display_name = PalaceState.BLOOD_NAME
	super._ready()


func _set_collected(value: bool) -> void:
	super._set_collected(value)
	if value and Party.in_game():
		PalaceState.set_flag("blood_taken")
		get_tree().call_group(&"palace_quest", &"refresh")


func collect(player: CharacterBody3D) -> bool:
	# never hand out a second vial, even if the scene was reloaded around a saved inventory
	if AdventureInventory.find(PalaceState.BLOOD_ITEM) != -1 or PalaceState.get_flag("blood_taken"):
		_set_collected(true)
		return false
	if available and not collected and not AdventureInventory.has_space():
		player.show_interaction_message("Your pockets are full. Make room before taking the vial.")
		return false
	if not super.collect(player):
		return false
	get_tree().call_group("world_audio", "play_at", CLINK, global_position, &"SFX", -6.0, 8.0, 0.92)
	PalaceState.set_flag("blood_taken")
	PalaceState.save_progress()
	return true
