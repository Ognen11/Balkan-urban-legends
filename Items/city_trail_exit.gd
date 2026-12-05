extends StaticBody3D

const NEXT_CHAPTER := "res://Karakundzula.tscn"


func interaction_prompt(key_label: String) -> String:
	return "%s  Follow the trail to Karakundzula" % key_label


func interact(player: CharacterBody3D) -> void:
	if not player.can_be_captured():
		return
	if Party.in_game():
		Party.exit_when_ready(self, player)
	elif get_tree().change_scene_to_file(NEXT_CHAPTER) != OK:
		player.show_interaction_message("Could not load Karakundzula.")
