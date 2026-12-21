extends SceneTree
## Baba Roga catches the guest of an online game and the timer runs out. Start both copies within
## a few seconds, sharing one folder and a free port:
## godot --headless --script res://tests/party_pot_death.gd -- host|guest <folder> <port>

var party: Node
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var hosting := arguments[0] == "host"
	party = root.get_node("Party")
	party.port = arguments[2].to_int()
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://pot_death_%d" % OS.get_process_id()
	var note := arguments[1].path_join("room_%s.txt" % arguments[2])
	if hosting:
		party.create_game()
		await _wait(func(): return not party.code.is_empty())
		var file := FileAccess.open(note, FileAccess.WRITE)
		file.store_string(party.code)
		file.close()
		await _wait(func(): return party.members.size() == 2, 20.0)
		party.start_game()
	else:
		await _wait(func(): return FileAccess.file_exists(note) and FileAccess.get_file_as_string(note).length() == 6, 20.0)
		party.join_game(FileAccess.get_file_as_string(note))
	await _wait(func(): return current_scene != null and current_scene.has_node("OnlineChapter") \
		and current_scene.get_node("OnlineChapter").replicas.size() == 1, 60.0)
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		_check(false, "both games load the chapter")
		quit(1)
		return
	var online := current_scene.get_node("OnlineChapter")
	var player: CharacterBody3D = online.local
	var witch: CharacterBody3D = online.monster
	await create_timer(2.0).timeout
	if hosting:
		var friend: CharacterBody3D = online.replicas.values()[0]
		witch.activity_timer.stop()
		witch.set_physics_process(true)
		witch.global_position = friend.global_position - Vector3.UP + Vector3(0.9, 0.0, 0.0)
		witch.target = friend
		_check(witch._begin_drag(), "she grabs the guest")
		await create_timer(1.0).timeout
		friend.struggle_time = friend.struggle_limit
		await _wait(func(): return witch.state == witch.State.POT)
		_check(witch.state == witch.State.POT, "the guest runs out of time")
		await create_timer(2.0).timeout
		_check(not is_instance_valid(player.pot_cutscene) and player.camera.current, "the host keeps their own view")
		_check(witch.get_node("Model").visible and witch.cauldron.spoon.visible, "the host can find her stirring the pot")
		_check(not friend.visible, "the guest is not standing around")
		await _wait(func(): return witch.state != witch.State.POT, 12.0)
		_check(witch.state != witch.State.POT, "she goes back to hunting")
		_check(not witch.cauldron.spoon.visible, "she lets go of the ladle")
		_check(player.health > 0, "the host is still alive")
		await create_timer(3.0).timeout
	else:
		await _wait(func(): return is_instance_valid(player.captor), 20.0)
		_check(is_instance_valid(player.captor), "she has me")
		await _wait(func(): return is_instance_valid(player.pot_cutscene), 15.0)
		_check(is_instance_valid(player.pot_cutscene), "I see the cutscene")
		if is_instance_valid(player.pot_cutscene):
			var last := [0.0, 0]
			var ending: float = player.pot_cutscene.CUT_TO_BLACK
			await _wait(func():
				if is_instance_valid(player.pot_cutscene):
					last[0] = player.pot_cutscene.elapsed
					last[1] = player.pot_cutscene.shot
				return player.health <= 0, 15.0)
			_check(last[0] > ending, "all of it plays before I die (%.1f s, shot %d)" % [last[0], last[1] + 1])
		_check(player.health <= 0, "then I am dead")
		await create_timer(0.5).timeout
		_check(not is_instance_valid(player.pot_cutscene) and witch.get_node("Model").visible, "the hidden cameras are gone")
	print("%s finished with %d failures." % [arguments[0], failures])
	party.leave_game()
	await create_timer(3.0).timeout
	quit(1 if failures else 0)


func _wait(condition: Callable, seconds := 3.0) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
