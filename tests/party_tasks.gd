extends SceneTree
## Shared objectives in the Drekavac chapter: what a guest does shows on the host's phone, and back.
## Run: godot --headless --script res://tests/party_tasks.gd

const Relay := preload("res://Multiplayer/party_relay.gd")
var party: Node
var guest := ENetMultiplayerPeer.new()
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	party = root.get_node("Party")
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = "user://party_tasks_%d" % OS.get_process_id()
	party.port = 0
	party._listen("127.0.0.1")
	party.port = party._local_relay.peer.host.get_local_port()
	party.create_game()
	await _wait(func(): return not party.code.is_empty())
	guest.create_client("127.0.0.1", party.port, 3)
	await _wait(func(): return guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	Relay.send(guest, 1, ["join", party.code])
	await _wait(func(): return party.members.size() == 2)
	party._start_chapter = Relay.Chapter.DREKAVAC
	party._send(["start", Relay.Chapter.DREKAVAC, {}])
	await _wait(func(): return current_scene != null and current_scene.has_node("OnlineChapter"), 20000)
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		_check(false, "the Drekavac chapter loads")
		quit(1)
		return
	var online := current_scene.get_node("OnlineChapter")
	var player: CharacterBody3D = online.local
	var screen: Control = player.held_phone.screen
	var pose: Transform3D = player.global_transform.translated(Vector3(1, 0, 0))
	for attempt in 10:
		Relay.send(guest, 1, ["pose", party.epoch, [pose, 0.0, false, false, false, -1, 0.0, true, 0, false, false]], 1)
		await _wait(func(): return online.replicas.size() == 1, 100)
	_check(online.replicas.size() == 1, "the guest appears")
	var camp := current_scene.get_node("Campside")
	camp._start_objectives()
	_check(screen.task_text == "Investigate the camp", "the chapter's first task is on the phone")
	_tell(["camp"])
	await _wait(func(): return screen.checklist.size() == 1)
	_check(screen.checklist == [["Find the map", false]] and "Investigate the camp" in screen.finished, "a guest reaching the camp moves the task on")
	var id := guest.get_unique_id()
	online.claim_pickup(camp._map, online.replicas[id], id)
	_check("Find the map" in screen.finished, "a guest's map counts for everyone")
	online.claim_pickup(camp._cross, online.replicas[id], id)
	_check("Find the cross" in screen.finished, "and the cross")

	var palace := current_scene.get_node("PalaceRuins")
	var quest: Node = get_first_node_in_group(&"palace_quest")
	quest._on_grounds_entered(player)
	_check(screen.task_text == "Explore the abandoned palace", "the palace takes over")
	_tell(["palace_flag", "read_journal"])
	await _wait(func(): return screen.checklist.size() == 3)
	_check(screen.checklist.size() == 3, "a journal a guest reads lists the guardians")
	var puzzle: Node = quest.puzzle
	var by_symbol := {}
	for guardian: Node in puzzle.guardians:
		by_symbol[guardian.symbol] = guardian
	_tell(["palace", str(current_scene.get_path_to(by_symbol[&"eye"]))])
	await _wait(func(): return by_symbol[&"eye"].is_pressed)
	_check(by_symbol[&"eye"].is_pressed and "The Eye that witnesses" in screen.finished, "a guest's stone goes in on the host's side")
	by_symbol[&"hand"].interact(player)
	var sent := await _packet("progress")
	_check(not sent.is_empty() and sent[3][0] == "palace", "the host's stone is shared with the guest")
	_tell(["palace", str(current_scene.get_path_to(by_symbol[&"heart"]))])
	await _wait(func(): return puzzle.secret_shelf.is_open, 6000)
	_check(puzzle.is_solved and puzzle.secret_shelf.is_open, "together they open the vault")
	var hidden: Node = null
	for node: Node in palace.find_children("*", "StaticBody3D", true, false):
		if node.get("is_correct") == true:
			hidden = node
	_tell(["palace", str(current_scene.get_path_to(hidden))])
	await _wait(func(): return screen.task_text == "Take the sealed vial")
	_check(screen.task_text == "Take the sealed vial", "a guest finds the vial")
	online.claim_pickup(hidden.bottle, online.replicas[id], id)
	_check(screen.task_text == "Leave the palace through the main gate" and "Take the sealed vial" in screen.finished, "the guest takes it for the party")
	_tell(["palace", "../../root"])
	_tell(["photo", "dance", 0, 900, PackedByteArray([1])])
	_tell(["nonsense", 5])
	await _wait(func(): return false, 200)
	_check(party.in_game(), "odd messages are ignored")
	party.leave_game()
	guest.close()
	print("Party tasks finished with %d failures." % failures)
	quit(1 if failures else 0)


func _tell(progress: Array) -> void:
	Relay.send(guest, 1, ["progress", party.epoch, progress])


func _wait(condition: Callable, milliseconds := 1500) -> void:
	var deadline := Time.get_ticks_msec() + milliseconds
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
		if guest.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			guest.poll()
		OS.delay_msec(2)


func _packet(command: String) -> Array:
	var reply: Array = []
	await _wait(func():
		while guest.get_available_packet_count() > 0:
			var packet: Array = bytes_to_var(guest.get_packet())
			if packet[0] == command:
				reply.assign(packet)
				break
		return not reply.is_empty())
	return reply


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
