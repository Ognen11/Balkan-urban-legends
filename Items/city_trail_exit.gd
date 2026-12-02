extends StaticBody3D

const CITY := "res://SerbianDancingLady.tscn"


func interaction_prompt(key_label: String) -> String:
	return "%s  Follow the trail to the city" % key_label


func interact(player: CharacterBody3D) -> void:
	if player.can_be_captured() and get_tree().change_scene_to_file(CITY) != OK:
		player.show_interaction_message("The trail to the city could not be loaded.")
