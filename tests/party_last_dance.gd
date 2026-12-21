extends "res://tests/party_tasks.gd"
## The Dancing Lady chapter in co-op: a guest's photograph and upload finish it for the host too.
## Run: godot --headless --script res://tests/party_last_dance.gd


func run() -> void:
	party = root.get_node("Party")
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://party_dance_%d" % OS.get_process_id()
	party.port = 0
	party._listen("127.0.0.1")
	party.port = party._local_relay.peer.host.get_local_port()
	party.create_game()
	await _wait(func(): return not party.code.is_empty())
	guest.create_client("127.0.0.1", party.port, 3)
	await _wait(func(): return guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	Relay.send(guest, 1, ["join", party.code])
	await _wait(func(): return party.members.size() == 2)
	party._start_chapter = Relay.Chapter.SERBIAN_DANCING_LADY
	party._send(["start", Relay.Chapter.SERBIAN_DANCING_LADY, {}])
	await _wait(func(): return current_scene != null and current_scene.has_node("OnlineChapter"), 30000)
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		_check(false, "the city loads")
		quit(1)
		return
	var city := current_scene
	_tell(["last_dance"])
	await _wait(func(): return false, 400)
	_check(not city.level_finished, "the chapter cannot end without a photo")
	var bytes := Image.create(400, 225, false, Image.FORMAT_RGB8).save_jpg_to_buffer(0.7)
	var total := ceili(bytes.size() / float(party.PHOTO_CHUNK))
	for index in total:
		_tell(["photo", "dance", index, total, bytes.slice(index * party.PHOTO_CHUNK, (index + 1) * party.PHOTO_CHUNK)])
	await _wait(func(): return city.dance_photo != null)
	_check(city.dance_photo != null, "a guest's photograph of her reaches the host")
	_tell(["last_dance"])
	await _wait(func(): return city.level_finished)
	_check(city.level_finished, "a guest uploading it ends the chapter for the host")
	_check(city.find_children("*", "", false, false).any(func(node: Node): return node.has_method(&"present")), "and the ending plays")
	party.leave_game()
	guest.close()
	print("Party last dance finished with %d failures." % failures)
	quit(1 if failures else 0)
