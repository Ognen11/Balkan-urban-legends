extends "res://tests/party_monsters.gd"
## Co-op: the torn patient list is shared piece by piece, and she leaves a friend alone while they watch her fall.
## Run: godot --headless --fixed-fps 60 --script res://tests/party_patient_list.gd


func run() -> void:
	party = root.get_node("Party")
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = "user://party_patient_list_%d" % OS.get_process_id()
	party.port = 0
	party._listen("127.0.0.1")
	party.port = party._local_relay.peer.host.get_local_port()
	var online := await _start(Relay.Chapter.SERBIAN_DANCING_LADY)
	var city := current_scene
	city.get_node("CharacterBody3D").set_physics_process(false)
	var hospital: Node3D = city.get_node("Hospital")
	var id := guest.get_unique_id()
	var friend: CharacterBody3D = online.replicas[id]
	var pieces := get_nodes_in_group(&"patient_piece")

	online.claim_pickup(pieces[0], friend, id)
	online.claim_pickup(pieces[0], online.local, party.player_id())
	_check(inventory.patient_list_pieces() == 1, "a friend's piece counts for the host, once")
	online.claim_pickup(pieces[1], online.local, party.player_id())
	var shares := func() -> Array: return _seen("shared").filter(func(packet): return packet[3][0] == "quest_item" and packet[3][1] == &"patient_list")
	await _until(func(): return shares.call().size() >= 2)
	var keys := {}
	for packet: Array in shares.call():
		keys[packet[3][3]] = true
	_check(keys.size() == 2, "every piece reaches the friend under its own name")
	# What a friend's game does with a piece somebody else found, first new and then sent twice.
	var third := ["quest_item", &"patient_list", "a piece of the patient list", inventory.source_key(pieces[2])]
	online._apply_shared(third)
	online._apply_shared(third)
	_check(inventory.patient_list_pieces() == 3 and not inventory.quest_complete(&"patient_list"), "a piece sent twice counts once")
	online.claim_pickup(pieces[3], friend, id)
	_check(inventory.quest_complete(&"patient_list"), "together they find the whole list")

	var scare: Node3D = hospital.get_node("Roof/RoofScare")
	pose[0] = Transform3D(Basis.IDENTITY, hospital.to_global(Vector3(1.0, 31.0, -4.0)))
	await _until(func(): return friend.replica_busy)
	_check(friend.replica_busy and not friend.can_be_captured(), "nothing catches a friend who is watching her fall")
	_check(scare.player == null and online.local.captor == null, "and the host is not pulled into it")
	await _until(func(): return not friend.replica_busy, 30000)
	_check(friend.can_be_captured(), "afterwards they are fair game again")
	online.local.global_position = hospital.to_global(Vector3(1.0, 31.05, -4.6))
	await _until(func(): return scare.player == online.local)
	_check(scare.player == online.local and city.get_node("CharacterBody3D").visible, "the host sees their own, and the real one stays for the others")
	await _until(func(): return scare.player == null, 30000)
	_check(is_equal_approx(online.local.mental_health, 20.0) and online.local.captor == null, "and comes out of it with 20 sanity")
	party.leave_game()
	guest.close()
	await _until(func(): return false, 2500)
	print("Party patient list finished with %d failures." % failures)
	quit(1 if failures else 0)
