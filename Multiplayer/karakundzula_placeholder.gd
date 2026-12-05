extends Node3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AdventureInventory.save_checkpoint(scene_file_path)
	var layer := CanvasLayer.new()
	add_child(layer)
	var center := CenterContainer.new()
	layer.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 20)
	center.add_child(panel)
	var title := Label.new()
	title.text = "Karakundzula"
	title.add_theme_font_size_override("font_size", 58)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)
	var note := Label.new()
	note.text = "Chapter placeholder"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(note)
	var next := Button.new()
	next.text = "Continue to Serbian Dancing Lady" if not Party.in_game() or Party.is_leader() else "Waiting for the party leader"
	next.disabled = Party.in_game() and not Party.is_leader()
	next.custom_minimum_size.y = 50
	next.pressed.connect(_continue)
	panel.add_child(next)
	if AdventureInventory.has_campaign():
		var save := Button.new()
		save.text = "Save Checkpoint & Exit"
		save.pressed.connect(func():
			var result := Party.save_and_return()
			if result != OK:
				note.text = "Could not save the campaign. " + error_string(result)
		)
		panel.add_child(save)
	elif Party.in_game():
		var leave := Button.new()
		leave.text = "Leave Party"
		leave.pressed.connect(Party.leave_game)
		panel.add_child(leave)


func _continue() -> void:
	if Party.in_game():
		Party.next_chapter()
	else:
		get_tree().change_scene_to_file(Party.Relay.CHAPTERS[3])
