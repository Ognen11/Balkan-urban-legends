extends SceneTree
## One room with players from two connections, the way a Steam host has them. A second local
## connection stands in for Steam, because one PC cannot join itself over Steam.
## With the Steam client signed in, this also lists and finds a real room (it needs a window):
## godot --windowed --resolution 640x360 --script res://tests/party_steam.gd -- live

const Relay := preload("res://Multiplayer/party_relay.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if "live" in OS.get_cmdline_user_args():
		await _check_live()
	else:
		await _check_two_connections()
	print("Finished with %d failures." % failures)
	quit(1 if failures else 0)


func _check_two_connections() -> void:
	var relay := Relay.new()
	_check(relay.listen("127.0.0.1", 0) == OK, "the relay opens")
	var stand_in := ENetMultiplayerPeer.new()
	stand_in.set_bind_ip("127.0.0.1")
	_check(stand_in.create_server(0, 8) == OK, "the second connection opens")
	relay.carry(stand_in)
	root.add_child(relay)
	var host := await _connect(relay.peer.host.get_local_port())
	var guest := await _connect(stand_in.host.get_local_port())
	Relay.send(host, 1, ["create"])
	var code: String = (await _packet(host, "party"))[1]
	Relay.send(guest, 1, ["join", code])
	var lobby := await _packet(guest, "party")
	_check(lobby[2] == [host.get_unique_id(), guest.get_unique_id()], "a guest from the other connection joins")
	Relay.send(host, 1, ["start"])
	var epoch: int = (await _packet(guest, "load"))[2]
	_check(epoch == 1, "the start reaches the guest")
	var pose := [Transform3D.IDENTITY, 0.0, false, false, false, -1, 0.0, true, 0, false, false]
	Relay.send(host, 1, ["pose", epoch, pose], 1)
	Relay.send(guest, 1, ["pose", epoch, pose], 1)
	_check((await _packet(guest, "pose"))[2] == host.get_unique_id(), "the guest sees the host move")
	_check((await _packet(host, "pose"))[2] == guest.get_unique_id(), "the host sees the guest move")
	var voice := PackedByteArray()
	voice.resize(Relay.VOICE_BYTES)
	Relay.send(guest, 1, ["voice", epoch, voice], 2)
	_check((await _packet(host, "voice"))[2] == guest.get_unique_id(), "voice crosses over")
	Relay.send(guest, 1, ["call", epoch, ["ring", host.get_unique_id()]])
	_check((await _packet(host, "call"))[3] == "ring", "a phone call crosses over")
	Relay.send(guest, 1, ["leave"])
	_check((await _packet(guest, "closed")).size() == 2, "leaving is confirmed")
	Relay.send(guest, 1, ["join", code])
	_check((await _packet(guest, "error"))[1] == "That game has already started.", "whoever left can still ask again")
	guest.close()
	var late := await _connect(stand_in.host.get_local_port())
	late.close()
	await _wait(func(): return relay.carriers.size() == 1)
	_check(relay.carriers.keys() == [host.get_unique_id()], "nothing is kept about players who are gone")
	host.close()
	relay.free()


func _check_live() -> void:
	var party := root.get_node("Party")
	party.create_game()
	await _wait(func(): return not party.code.is_empty(), 8.0)
	var code: String = party.code
	_check(code.length() == 6, "the room opens")
	_check(party.last_message == "", "no Steam problem reported (%s)" % party.last_message)
	if party.last_message != "":
		return
	_check(party._local_relay.carries_steam(), "the room takes players over Steam")
	_check(await _found(party, code, true), "Steam finds the room by its code")
	party.leave_game()
	_check(await _found(party, code, false), "the room is gone from Steam after leaving")
	party.join_game(code)
	await _wait(func(): return not party.busy, 15.0)
	_check(party.last_message == "Room code not found.", "joining a closed room says so (%s)" % party.last_message)


func _found(party: Node, code: String, wanted: bool) -> bool:
	for _attempt in 10:
		if (await party._steam.find_host(code) == party._steam.my_id()) == wanted:
			return true
		await create_timer(1.0).timeout
	return false


func _connect(port: int) -> ENetMultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", port, 3)
	await _wait(func():
		peer.poll()
		return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	return peer


## The next packet with this command. Empty values if none comes, so the check fails and says which.
func _packet(peer: ENetMultiplayerPeer, command: String) -> Array:
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		peer.poll()
		while peer.get_available_packet_count() > 0:
			var data: Array = bytes_to_var(peer.get_packet())
			if data[0] == command:
				return data
		await process_frame
	_check(false, "a \"%s\" packet arrives" % command)
	return [command, "", 0, ""]


func _wait(condition: Callable, seconds := 3.0) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
