extends StaticBody3D
## Temporary sign that leads from the unfinished Karakundzula chapter to the city.


func _enter_tree() -> void:
	# This chapter has no OnlineChapter logic, so a guest's press must not be routed to the leader.
	remove_from_group(&"party_exit")


func interaction_prompt(key_label: String) -> String:
	return "%s  Continue to the town" % key_label


func interact(player: CharacterBody3D) -> void:
	if Party.in_game():
		if Party.is_leader():
			Party.next_chapter()
		else:
			player.show_interaction_message("Waiting for the party leader.")
	elif get_tree().change_scene_to_file(Party.Relay.CHAPTERS[Party.Relay.Chapter.SERBIAN_DANCING_LADY]) != OK:
		player.show_interaction_message("Could not load the town.")
