extends SceneTree
## A real call between two running copies of the game. Start both within a few seconds, sharing one
## folder and a free port:
## godot --headless --script res://tests/party_two_games.gd -- host|guest <folder> <port>

const Relay := preload("res://Multiplayer/party_relay.gd")

var party: Node
var failures := 0
var folder := ""


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var hosting := arguments[0] == "host"
	folder = arguments[1]
	party = root.get_node("Party")
	party.port = arguments[2].to_int()
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://two_games_%d" % OS.get_process_id()
	var note := folder.path_join("room_%s.txt" % arguments[2])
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
		and current_scene.get_node("OnlineChapter").replicas.size() == 1, 40.0)
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		_check(false, "both games load the chapter")
		quit(1)
		return
	var online := current_scene.get_node("OnlineChapter")
	var calls: Node = online.calls
	var player: CharacterBody3D = online.local
	var other: int = online.replicas.keys()[0] if not online.replicas.is_empty() else 0
	_check(other != 0, "each game sees the other player")
	await create_timer(1.5).timeout
	if hosting:
		await _wait(func(): return calls.phase == calls.Phase.INCOMING, 20.0)
		_check(calls.phase == calls.Phase.INCOMING, "the host's phone rings")
		var caller: Vector3 = online.replicas[other].global_position
		await _wait(func(): return online.monster.state == online.monster.State.INVESTIGATE, 3.0)
		_check(online.monster.last_known_position.distance_to(caller) < 1.0, "Baba Roga heads for the guest who dialed")
		calls.answer()
		await _wait(func(): return calls.phase == calls.Phase.TALKING)
		_check(calls.is_talking_to(other), "the host is on the line")
		_check(player.mental_health == 50.0, "answering is free")
		await _wait(func(): return calls.phase == calls.Phase.IDLE, 20.0)
		_check(calls.phase == calls.Phase.IDLE, "the guest hanging up ends the call")
		var inventory := root.get_node("AdventureInventory")
		await _wait(func(): return inventory.quest_complete(&"baba_roga_photo"), 10.0)
		_check(inventory.quest_complete(&"baba_roga_photo"), "the guest's photo arrives")
		await create_timer(1.0).timeout
	else:
		player.held_phone.take_out()
		calls.dial(other)
		await _wait(func(): return calls.phase == calls.Phase.TALKING, 15.0)
		_check(calls.is_talking_to(other), "the guest is on the line")
		_check(player.mental_health <= 20.5, "the call cost the guest 30 sanity (%.1f left)" % player.mental_health)
		await create_timer(2.0).timeout
		player.held_phone.put_away()
		_check(calls.phase == calls.Phase.IDLE, "folding the phone hangs up")
		party.share_photo("baba_roga", ImageTexture.create_from_image(Image.create(640, 360, false, Image.FORMAT_RGB8)))
		await create_timer(2.0).timeout
	print("%s finished with %d failures." % [arguments[0], failures])
	party.leave_game()
	# Quitting in the middle of the change back to the menu can crash the engine.
	await create_timer(3.0).timeout
	_check(current_scene != null and current_scene.scene_file_path == Relay.MENU, "leaving returns to the menu")
	quit(1 if failures else 0)


func _wait(condition: Callable, seconds := 3.0) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
