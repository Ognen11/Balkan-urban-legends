extends "res://tests/party_tasks.gd"
## Co-op: monsters hunt and catch a friend, a friend's cross, whistle and bag count, and the relay
## ignores a second press at the exit and drops connections that join no room.
## Run: godot --headless --script res://tests/party_monsters.gd -- relay|drekavac|lady|karakundzula

const Clearing := preload("res://tests/karakundzula_clearing.gd")

var pose: Array
var held := &""
var seen: Array = []


func run() -> void:
	party = root.get_node("Party")
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://party_monsters_%d" % OS.get_process_id()
	party.port = 0
	party._listen("127.0.0.1")
	party.port = party._local_relay.peer.host.get_local_port()
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "relay":
		"drekavac":
			await _drekavac()
		"lady":
			await _lady()
		"karakundzula":
			await _karakundzula()
		_:
			await _relay()
	party.leave_game()
	guest.close()
	await _until(func(): return false, 2500)
	print("Party monsters finished with %d failures." % failures)
	quit(1 if failures else 0)


func _relay() -> void:
	var stranger := ENetMultiplayerPeer.new()
	stranger.create_client("127.0.0.1", party.port, 3)
	guest.create_client("127.0.0.1", party.port, 3)
	var leader := ENetMultiplayerPeer.new()
	leader.create_client("127.0.0.1", party.port, 3)
	var clients := [stranger, leader, guest]
	await _until(func(): return clients.all(func(peer): peer.poll(); return peer.get_connection_status() == 2))
	Relay.send(leader, 1, ["create"])
	var lobby := []
	await _until(func():
		leader.poll()
		if leader.get_available_packet_count() > 0:
			lobby.assign(bytes_to_var(leader.get_packet()))
		return not lobby.is_empty())
	Relay.send(guest, 1, ["join", lobby[1]])
	await _until(func(): leader.poll(); return not _seen("party").is_empty())
	for packet: Array in [["start"], ["advance", 1], ["advance", 1], ["retry", 1]]:
		Relay.send(leader, 1, packet)
	await _until(func(): leader.poll(); return false, 500)
	_check(_seen("load").map(func(packet): return packet[1]) == [0, 1], "two presses at the exit move on one chapter")
	await _until(func():
		stranger.poll()
		leader.poll()
		return stranger.get_connection_status() == 0, Relay.IDLE_LIMIT + 4000)
	_check(stranger.get_connection_status() == 0, "a connection that joins no room is dropped")
	_check(leader.get_connection_status() == 2 and guest.get_connection_status() == 2, "players in a room stay connected")
	leader.close()


func _drekavac() -> void:
	var online := await _start(Relay.Chapter.DREKAVAC)
	var friend: CharacterBody3D = online.replicas[guest.get_unique_id()]
	var beast: Node3D = online.monster
	var inventory := root.get_node("AdventureInventory")
	await _until(func(): return beast.spawned, 10000)
	beast.set_physics_process(false)

	held = &"drekavac_cross"
	await _until(func(): return friend.has_raised_drekavac_cross())
	_check(friend.has_raised_drekavac_cross() and not online.local.has_raised_drekavac_cross(), "a friend's raised cross is seen")
	beast.global_position = friend.global_position - Vector3.UP + friend.global_basis * Vector3(0, 0, -5)
	friend.camera.look_at(beast.global_position + Vector3.UP * 1.1)
	beast.player = online.local
	beast._update_cross_encounter(0.016)
	_check(beast.player == friend and beast.cross_state == beast.CrossState.RECOILING, "and drives it back")
	friend.camera.rotation = Vector3.ZERO

	inventory.take(&"drekavac_cross", "Cross")
	_check(friend.hit_by_drekavac_charge(beast), "its charge hits a friend")
	await _until(func(): return not _battle("knockdown").is_empty())
	_check(not _battle("knockdown").is_empty() and inventory.find(&"drekavac_cross") >= 0, "the friend is told, and the host keeps their own cross")

	held = &""
	await _until(func(): return not friend.has_raised_drekavac_cross())
	beast.player = friend
	beast.cross_state = beast.CrossState.DRAGGING
	_check(friend.begin_drekavac_drag(beast), "it grabs a friend")
	beast.drag_damage_left = 0.0
	beast._drag_player(0.016)
	await _until(func(): return not _battle("hurt").is_empty())
	_check(not _battle("seize").is_empty() and not _battle("hurt").is_empty(), "the friend is told about the grab and the damage")
	held = &"drekavac_cross"
	await _until(func(): return friend.has_raised_drekavac_cross())
	beast._update_cross_encounter(0.016)
	_check(friend.captor == null and beast.cross_state == beast.CrossState.RECOILING, "and can break free with the cross")
	held = &""

	beast.cross_state = beast.CrossState.NORMAL
	beast.whistle_left = 0.0
	beast.global_position = friend.global_position + Vector3(12, 0, 0)
	_tell(["whistle"])
	await _until(func(): return beast.whistle_left > 0.0)
	_check(beast.whistle_left > 0.0 and beast.whistle_position.distance_to(friend.global_position) < 2.5, "a friend's whistle lures it")

	# The leader's own side of a full bag, which a guest's game shares.
	while inventory.has_space():
		inventory.take(&"battery", "Battery")
	online._receive_item([&"salt_jar", "Salt", "test:salt", ""])
	_check(inventory.find(&"salt_jar") < 0, "an item does not fit in a full bag")
	inventory.consume(inventory.find(&"battery"))
	await _until(func(): return inventory.find(&"salt_jar") >= 0)
	_check(inventory.find(&"salt_jar") >= 0, "but it arrives once there is room")


func _lady() -> void:
	var online := await _start(Relay.Chapter.SERBIAN_DANCING_LADY)
	var friend: CharacterBody3D = online.replicas[guest.get_unique_id()]
	var lady: Node3D = online.monster
	current_scene.get_node("ChapterOpening").process_mode = Node.PROCESS_MODE_DISABLED
	lady.release_to_patrol(0.0)
	online.local.global_position = lady.global_position + Vector3(0, 1, 45)
	var states := {}
	await _until(func():
		states[lady._state] = true
		if lady._state == lady.State.PATROL:
			pose[0] = Transform3D(Basis.IDENTITY, lady.global_position - lady.global_basis.z * 1.5 + Vector3.UP)
		return friend.health == 0, 40000)
	_check(states.has(lady.State.ROOF_CAPTURE), "she catches a friend standing in front of her")
	await _until(func(): return not _battle("death").is_empty())
	_check(friend.health == 0 and not _battle("seize").is_empty() and not _battle("death").is_empty(), "the friend sees it and dies of it")
	pose[7] = false
	await _until(func(): return friend.captor == null and lady._player == online.local, 8000)
	print("     she is now %s, holding the friend: %s" % [lady.State.keys()[lady._state], friend.captor != null])
	_check(friend.captor == null and lady._player == online.local, "then she lets go and hunts the host")
	_check(not online.local.bite_curtain or not online.local.bite_curtain.visible, "the host's own screen is left alone")


func _karakundzula() -> void:
	Clearing.fill(self)
	var online := await _start(Relay.Chapter.KARAKUNDZULA)
	var friend: CharacterBody3D = online.replicas[guest.get_unique_id()]
	var monster: Node3D = online.monster
	online.local.global_position = Clearing.REFUGE + Vector3.UP
	pose[0] = Transform3D(Basis.IDENTITY, Vector3(4, 1, -6))
	await _until(func(): return monster.state == monster.State.RIDE, 30000)
	_check(monster.carrier == friend and online.local.rider == null, "it climbs on a friend")
	_check(not monster.visible and monster.model.get_parent() == monster and not monster.whispers.playing, "the host neither sees nor hears it")
	_check(monster.breathing.playing, "but hears the friend breathe heavily")
	seen.clear()
	await _until(func(): return not _seen("world").is_empty())
	_check(_seen("world").back()[3][3] == [monster.State.RIDE, guest.get_unique_id()], "the friend is told it is on them")
	pose[9] = true
	await _until(func(): return monster.carrier == null)
	_check(monster.state == monster.State.SHAKEN and monster.visible, "it lets go of a friend who got into a hiding spot after all")
	pose[9] = false
	monster._respite_left = 0.0
	monster._enter(monster.State.ROAM)
	monster.global_position = Vector3(8, 0.05, -8)
	await _until(func(): return monster.state == monster.State.RIDE, 30000)
	_check(monster.carrier == friend, "and can catch them again")
	guest.close()
	await _until(func(): return monster.state == monster.State.SHAKEN, 15000)
	_check(monster.state == monster.State.SHAKEN and monster.visible and not monster.breathing.playing, "it lets go when the friend leaves the game")


func _start(chapter: int) -> Node:
	party.create_game()
	await _until(func(): return not party.code.is_empty())
	guest.create_client("127.0.0.1", party.port, 3)
	await _until(func(): return guest.get_connection_status() == 2)
	Relay.send(guest, 1, ["join", party.code])
	await _until(func(): return party.members.size() == 2)
	party._start_chapter = chapter
	party._send(["start", chapter, {}])
	await _until(func(): return current_scene != null and current_scene.has_node("OnlineChapter"), 90000)
	var online := current_scene.get_node("OnlineChapter")
	pose = [online.local.global_transform.translated(Vector3(1, 0, 0)), 0.0, false, false, false, -1, 0.0, true, 0, false, false]
	await _until(func(): return online.replicas.size() == 1, 5000)
	return online


## Like _wait, and it also keeps the guest's pose going out and everything it receives.
func _until(condition: Callable, milliseconds := 1500) -> void:
	var deadline := Time.get_ticks_msec() + milliseconds
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
		if guest.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			guest.poll()
		if guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			if not pose.is_empty():
				Relay.send(guest, 1, ["pose", party.epoch, pose + [held] if held != &"" else pose], 1)
			while guest.get_available_packet_count() > 0:
				seen.append(bytes_to_var(guest.get_packet()))
		OS.delay_msec(2)


func _seen(command: String) -> Array:
	return seen.filter(func(packet): return packet[0] == command)


func _battle(kind: String) -> Array:
	return _seen("battle").filter(func(packet): return packet[3][0] == kind)
