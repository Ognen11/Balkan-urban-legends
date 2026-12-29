extends SceneTree

const Relay := preload("res://Multiplayer/party_relay.gd")

var inventory: Node
var party: Node
var guest: ENetMultiplayerPeer
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	inventory = root.get_node("AdventureInventory")
	party = root.get_node("Party")
	var directory := "user://campaign_saves_test_%d" % Time.get_ticks_usec()
	inventory._checkpoint_store.directory = directory
	change_scene_to_file(Relay.MENU)
	await scene_changed
	current_scene._open_solo()
	current_scene._start_solo()
	if not await _load(Relay.CHAPTERS[0]):
		_finish(directory)
		return
	var saves: Array = inventory.list_campaigns()
	_check(saves.size() == 1 and saves[0]["mode"] == "Solo", "new game writes its own local save")
	if saves.is_empty():
		_finish(directory)
		return
	var solo_id: String = saves[0]["id"]
	inventory.take(&"house_key", "House Key")
	inventory.take(&"battery", "Battery")
	change_scene_to_file(Relay.CHAPTERS[1])
	if not await _load(Relay.CHAPTERS[1]):
		_finish(directory)
		return
	_check(party.save_and_return() == OK, "save checkpoint and return to menu")
	if not await _load(Relay.MENU):
		_finish(directory)
		return
	current_scene._open_solo()
	_check(current_scene.solo_saves.item_count == 2, "solo menu lists the saved game")
	current_scene.solo_saves.select(1)
	current_scene._start_solo()
	if not await _load(Relay.CHAPTERS[1]):
		_finish(directory)
		return
	_check(inventory.find(&"battery") >= 0, "loading restores the player's carried inventory")
	party.save_and_return()
	if not await _load(Relay.MENU):
		_finish(directory)
		return
	party.port = 0
	_check(party._listen("127.0.0.1") == OK, "party relay binds")
	party.port = party._local_relay.peer.host.get_local_port()
	party.create_game()
	await _wait(func(): return party.is_leader())
	_check(party.is_leader() and current_scene.party_saves.item_count == 2, "leader sees the local save in the lobby")
	guest = ENetMultiplayerPeer.new()
	_check(guest.create_client("127.0.0.1", party.port, 3) == OK, "guest can connect")
	await _wait(func(): return guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	Relay.send(guest, 1, ["join", party.code])
	await _wait(func(): return party.members.size() == 2)
	current_scene.party_saves.select(1)
	current_scene.start_button.pressed.emit()
	if not await _load(Relay.CHAPTERS[1]):
		_finish(directory)
		return
	var reply := await _guest_load()
	_check(reply.size() == 4 and reply[1] == 1, "guest receives the chosen chapter and checkpoint")
	if reply.size() == 4:
		var shared_slots: Array = reply[3]["slots"]
		_check(shared_slots.any(func(item: Dictionary): return item.get("id") == &"house_key"), "guest receives shared quest gear")
		_check(not shared_slots.any(func(item: Dictionary): return item.get("id") == &"battery"), "host keeps personal gear")
	_check(inventory.find(&"battery") >= 0, "host resumes personal inventory in the party")
	party.next_chapter()
	if not await _load(Relay.CHAPTERS[2]):
		_finish(directory)
		return
	saves = inventory.list_campaigns()
	var co_op := saves.filter(func(save: Dictionary): return save["mode"] == "Co-op")
	_check(co_op.size() == 1 and co_op[0]["chapter"] == Relay.CHAPTERS[2], "co-op autosaves into its own local campaign")
	_check(inventory.read_campaign(solo_id).get("chapter") == Relay.CHAPTERS[1], "solo save stays at its original checkpoint")
	_check(party.save_and_return() == OK, "leader can save and end the party")
	if await _load(Relay.MENU) and co_op.size() == 1:
		party.create_game()
		await _wait(func(): return party.is_leader())
		party.start_game(co_op[0]["id"])
		if await _load(Relay.CHAPTERS[2]):
			_check(inventory.list_campaigns().size() == 2, "resuming a co-op save reuses its campaign")
			party.save_and_return()
			await _load(Relay.MENU)
	_check_old_save(solo_id)
	_finish(directory)


## A save from before the bag grew has 15 slots. It must open with its items and the new empty slots.
func _check_old_save(id: String) -> void:
	var store: RefCounted = inventory._checkpoint_store
	for copy in 2:
		var path: String = store._campaign_path(id, copy)
		if not FileAccess.file_exists(path):
			continue
		var payload: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(path).slice(32))
		payload["state"]["slots"].resize(15)
		if payload["state"].has("chapter_start"):
			payload["state"]["chapter_start"]["slots"].resize(15)
		var bytes := var_to_bytes(payload)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(store._digest(bytes))
		file.store_buffer(bytes)
		file.close()
	var slots: Array = inventory.read_campaign(id).get("state", {}).get("slots", [])
	_check(slots.size() == inventory.SLOT_COUNT, "a save with 15 slots still opens, with room for the new ones")
	_check(slots.any(func(item: Dictionary): return item.get("id") == &"battery"), "and keeps its items")


func _wait(condition: Callable, timeout := 6000) -> void:
	var deadline := Time.get_ticks_msec() + timeout
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
		if guest and guest.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			guest.poll()
		OS.delay_msec(2)


func _load(path: String) -> bool:
	var loaded := func(): return current_scene and current_scene.scene_file_path == path
	await _wait(loaded)
	if not loaded.call():
		_check(false, "loads %s" % path)
		return false
	return true


func _guest_load() -> Array:
	var result: Array = []
	await _wait(func():
		while guest.get_available_packet_count() > 0:
			var packet: Array = bytes_to_var(guest.get_packet())
			if packet[0] == "load":
				result.assign(packet)
				return true
		return false
	)
	return result


func _finish(directory: String) -> void:
	if guest:
		guest.close()
	var campaigns := directory.path_join("campaigns")
	var folder := DirAccess.open(campaigns)
	if folder:
		for filename in folder.get_files():
			DirAccess.remove_absolute(campaigns.path_join(filename))
		DirAccess.remove_absolute(campaigns)
		DirAccess.remove_absolute(directory)
	print("Campaign saves test: %d failures" % failures)
	quit(failures)


func _check(state: bool, message: String) -> void:
	if not state:
		failures += 1
		push_error(message)
