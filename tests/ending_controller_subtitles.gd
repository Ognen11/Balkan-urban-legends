extends SceneTree
## Checks the ending (credits, return to menu, finished campaign), controller bindings and subtitles.
## Run: godot --headless --script res://tests/ending_controller_subtitles.gd

const CheckpointStore := preload("res://Items/checkpoint_store.gd")
const Relay := preload("res://Multiplayer/party_relay.gd")

const LADY := "res://SerbianDancingLady.tscn"

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var controller := root.get_node("Controller")
	var inventory := root.get_node("AdventureInventory")
	var subtitles := root.get_node("Subtitles")

	# Controller bindings sit next to the keyboard keys.
	for action: String in controller.PAD_DEFAULTS:
		_check(_has_pad_button(action, controller.PAD_DEFAULTS[action]), "%s has its controller button" % action)
		_check(action == "use_item" or _has_key(action), "%s keeps its keyboard key" % action)
	for action: String in controller.STICK_ACTIONS:
		_check(InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadMotion), "%s is on a stick" % action)
	InputMap.action_erase_events("jump")
	controller.apply_pad_bindings({"jump": JOY_BUTTON_Y})
	_check(_has_pad_button("jump", JOY_BUTTON_Y), "rebinding replaces the controller button")
	controller.apply_pad_bindings(controller.PAD_DEFAULTS)
	controller.using_gamepad = true
	_check(controller.binding_label(&"interact", "E") == "X", "prompts name the controller button")
	controller.using_gamepad = false
	_check(controller.binding_label(&"interact", "?") == "E", "prompts name the key")

	# A finished campaign is flagged in its save and in the profile.
	var store := CheckpointStore.new()
	store.directory = "user://ending_test_%d" % Time.get_ticks_usec()
	inventory._checkpoint_store = store
	var profile_backup := FileAccess.get_file_as_bytes(inventory.PROFILE_PATH)
	_check(inventory.open_solo_campaign("", LADY) == OK, "start a solo campaign at the last chapter")
	await _load(LADY)
	_check(inventory.has_campaign(), "the campaign is open")
	_check(inventory.mark_campaign_finished() == OK, "mark the campaign finished")
	var saves: Array = inventory.list_campaigns()
	_check(saves.size() == 1 and saves[0].get("finished") == true, "the save is flagged as finished")
	_check(inventory.campaign_finished(), "the profile remembers the finished campaign")
	inventory.write_campaign_checkpoint()
	_check(inventory.list_campaigns()[0].get("finished") == true, "later checkpoints keep the finished flag")

	# The ending rolls credits and returns to the menu.
	var ending: CanvasLayer = load("res://UI/last_dance_ending.tscn").instantiate()
	current_scene.add_child(ending)
	ending.present(ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGB8)))
	_check(ending.get_node("Veil/Credits/Scroll").get_child_count() > 20, "credits are built")
	_check(ending.get_node("Veil/Actions/ReturnToMenu").has_focus(), "Return to menu has focus for controllers")
	ending._start_roll()
	var start_y: float = ending.get_node("Veil/Credits/Scroll").position.y
	for frame in 10:
		await process_frame
	_check(ending.get_node("Veil/Credits/Scroll").position.y < start_y, "credits scroll")
	ending._return_to_menu()
	_check(await _load(Relay.MENU), "Return to menu opens the main menu")
	_check(not inventory.has_campaign(), "returning closes the campaign")
	await process_frame
	var picker: OptionButton = current_scene.solo_saves
	current_scene._open_solo()
	_check(picker.get_item_text(1).begins_with("Completed"), "the menu marks the save as completed")

	# Subtitles.
	subtitles.say("Baba Roga", "Well, well, well you want to enter my house? Ha....ha...ha")
	await process_frame
	_check(subtitles._panel.visible and subtitles._label.get_parsed_text() == "Baba Roga: Well, well, well you want to enter my house? Ha....ha...ha", "subtitle shows the exact line")
	subtitles.clear()
	_check(not subtitles._panel.visible, "subtitles clear")

	_cleanup(store.directory, inventory.PROFILE_PATH, profile_backup)
	print("Ending, controller and subtitles test: %d failures" % failures)
	quit(failures)


func _has_pad_button(action: String, button: int) -> bool:
	return InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadButton and e.button_index == button)


func _has_key(action: String) -> bool:
	return InputMap.action_get_events(action).any(func(e): return e is InputEventKey)


func _load(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while not (current_scene and current_scene.scene_file_path == path) and Time.get_ticks_msec() < deadline:
		await process_frame
	return current_scene != null and current_scene.scene_file_path == path


func _cleanup(directory: String, profile: String, backup: PackedByteArray) -> void:
	var campaigns := directory.path_join("campaigns")
	var folder := DirAccess.open(campaigns)
	if folder:
		for filename in folder.get_files():
			DirAccess.remove_absolute(campaigns.path_join(filename))
		DirAccess.remove_absolute(campaigns)
	DirAccess.remove_absolute(directory)
	if backup.is_empty():
		DirAccess.remove_absolute(profile)
	else:
		var file := FileAccess.open(profile, FileAccess.WRITE)
		file.store_buffer(backup)


func _check(passed: bool, label: String) -> void:
	if not passed:
		failures += 1
		print("FAIL: ", label)
