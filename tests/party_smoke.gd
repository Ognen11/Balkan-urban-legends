extends SceneTree

const Relay := preload("res://Multiplayer/party_relay.gd")
var party: Node
var guests: Array[ENetMultiplayerPeer] = []
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	party = root.get_node("Party")
	var store: RefCounted = root.get_node("AdventureInventory")._checkpoint_store
	store.directory = "user://party_smoke_%d" % Time.get_ticks_usec()
	party.port = 0
	_check(party._listen("127.0.0.1") == OK, "relay binds")
	party.port = party._local_relay.peer.host.get_local_port()
	party.create_game()
	await _wait(func(): return not party.code.is_empty())
	_check(party.code.length() == 6 and party.code.is_valid_int(), "six-digit code")
	_check(party.is_leader(), "creator is leader")
	for index in 4:
		var guest := ENetMultiplayerPeer.new()
		guests.append(guest)
		_check(guest.create_client("127.0.0.1", party.port, 3) == OK, "guest connects")
		await _wait(func(): return guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
		Relay.send(guest, 1, ["join", party.code])
		var reply := await _packet(guest, "party" if index < 3 else "error")
		_check(not reply.is_empty(), "guest %d receives lobby response" % index)
	if not party.is_leader() or party.members.size() != 4:
		_check(false, "exactly four members")
		quit(1)
		return
	var first := guests[0]
	Relay.send(first, 1, ["start"])
	await _wait(func(): return false, 160)
	_check(not party.in_game(), "guest cannot start the game")
	party.start_game()
	var loaded := await _packet(first, "load")
	_check(not loaded.is_empty(), "guest receives start")
	await _wait(func(): return current_scene != null and current_scene.scene_file_path == Relay.CHAPTERS[0], 6500)
	_check(current_scene != null and current_scene.scene_file_path == Relay.CHAPTERS[0], "leader loads Baba Roga")
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		quit(1)
		return
	var online := current_scene.get_node("OnlineChapter")
	var spawn: Transform3D = online.local.global_transform
	spawn.origin += Vector3.RIGHT
	_check(await _report_position(first, online, spawn), "leader spawns a replica")
	var second := guests[1]
	var third := guests[2]
	var distant := spawn.translated(Vector3(25.0, 0.0, 0.0))
	_check(await _report_position(second, online, spawn), "nearby listener reports a position")
	_check(await _report_position(third, online, distant), "distant listener reports a position")
	var noise: Array = []
	party.game_packet.connect(func(command: String, _sender: int, payload: Variant):
		if command == "noise":
			noise.append(payload)
	)
	var pcm := PackedByteArray()
	pcm.resize(Relay.VOICE_BYTES)
	for index in range(0, pcm.size(), 2):
		pcm.encode_s16(index, 4500)
	for _frame in 12:
		Relay.send(first, 1, ["voice", party.epoch, pcm], 2)
		await _wait(func(): return false, 25)
	await _wait(func(): return not noise.is_empty())
	_check(not noise.is_empty() and noise[0].distance_to(spawn.origin) < 0.1, "speech makes an AI noise at the speaker")
	var heard := await _packet(second, "voice")
	_check(not heard.is_empty() and heard[2] == first.get_unique_id(), "nearby listener receives voice")
	var out_of_range := await _packet(third, "voice", 150)
	_check(out_of_range.is_empty(), "distant listener receives no voice packets")
	await _check_calls(online, spawn, distant, pcm)
	# A guest's photograph counts for everyone.
	var picture := Image.create(700, 380, false, Image.FORMAT_RGB8)
	for x in 700:
		for y in 380:
			picture.set_pixel(x, y, Color(randf(), randf() * 0.5, 0.1))
	picture.resize(400, 217)
	var jpeg := picture.save_jpg_to_buffer(0.7)
	var chunks := ceili(jpeg.size() / float(party.PHOTO_CHUNK))
	_check(chunks <= party.MAX_PHOTO_CHUNKS, "even a noisy photo fits (%d parts)" % chunks)
	for index in chunks:
		Relay.send(first, 1, ["progress", party.epoch, ["photo", "baba_roga", index, chunks,
			jpeg.slice(index * party.PHOTO_CHUNK, (index + 1) * party.PHOTO_CHUNK)]])
	var inventory := root.get_node("AdventureInventory")
	var tasks: Control = online.local.held_phone.screen
	await _wait(func(): return inventory.quest_complete(&"baba_roga_photo"))
	_check(inventory.photo_texture() != null, "a guest's photo reaches the host")
	await _wait(func(): return tasks.task_text.begins_with("Offerings found: 1/4") or tasks.finished.size() > 0)
	_check(inventory.SCROLL_QUESTS[&"baba_roga_photo"] in tasks.finished, "and the task is crossed off on the host's phone")
	online.monster._start_patrol()
	online.monster.hear_voice(online.monster.global_position + Vector3.RIGHT, 15.0)
	_check(online.monster.pending_voice, "Baba Roga reacts to speech within hearing range")
	var city: String = Relay.CHAPTERS[Relay.Chapter.SERBIAN_DANCING_LADY]
	var portal := current_scene.get_node("MountainEyeSocket") as Node3D
	for recess: Node in portal.recesses:
		recess.filled = true
	online.local.global_position = portal.global_position
	for replica: Node3D in online.replicas.values():
		replica.global_position = portal.global_position
	portal.interact(online.local)
	var forest: String = Relay.CHAPTERS[Relay.Chapter.DREKAVAC]
	await _wait(func(): return current_scene != null and current_scene.scene_file_path == forest, 40000)
	_check(current_scene != null and current_scene.scene_file_path == forest, "party goes from Baba Roga to Drekavac after the cutscene")
	_check(not paused and party.epoch == 2, "Drekavac is running for the party")
	var forest_load := await _packet(first, "load")
	_check(not forest_load.is_empty() and forest_load[1] == Relay.Chapter.DREKAVAC, "guest receives the Drekavac transition")
	party.next_chapter()
	await _packet(first, "load")
	var clearing: String = Relay.CHAPTERS[Relay.Chapter.KARAKUNDZULA]
	await _wait(func(): return current_scene != null and current_scene.scene_file_path == clearing, 20000)
	current_scene._on_finished()  # the Karakundzula has burned
	for player in get_nodes_in_group("player"):
		player.global_position = current_scene.get_node("ChurchExit").global_position + Vector3.UP
	await _wait(func(): return current_scene != null and current_scene.scene_file_path == city, 20000)
	_check(current_scene != null and current_scene.scene_file_path == city, "the party goes on through Karakundzula to the city")
	var city_load := await _packet(first, "load")
	_check(not city_load.is_empty() and city_load[1] == Relay.Chapter.SERBIAN_DANCING_LADY, "guest receives the city transition")
	if current_scene != null and current_scene.scene_file_path == city:
		await _check_city_gear()
	party.leave_game()
	var closed := await _packet(first, "closed")
	_check(not closed.is_empty(), "guests return to the menu when the leader leaves")
	for guest in guests:
		guest.close()
	await _encrypted_connection()
	var campaign_dir: String = store.directory.path_join("campaigns")
	for filename in DirAccess.get_files_at(campaign_dir):
		DirAccess.remove_absolute(campaign_dir.path_join(filename))
	DirAccess.remove_absolute(campaign_dir)
	DirAccess.remove_absolute(store.directory)
	print("Party smoke finished with %d failures." % failures)
	quit(1 if failures else 0)


## The host calls the guest 25 m away, and that guest then calls the host.
func _check_calls(online: Node, spawn: Transform3D, distant: Transform3D, pcm: PackedByteArray) -> void:
	var third := guests[2]
	var far_id := third.get_unique_id()
	var player: CharacterBody3D = online.local
	var screen: Control = player.held_phone.screen
	var calls: Node = online.calls
	var idle := calls.Phase.IDLE as int
	await _wait(func(): return screen.contacts.size() == 3)
	_check(screen.contacts.size() == 3 and screen.contacts[2]["name"] == "Player 4", "the phone lists every teammate")
	player.change_mental_health(49.0 - player.mental_health)
	calls.dial(far_id)
	_check(calls.phase == idle, "49 sanity is too little for a call")
	player.change_mental_health(50.0 - player.mental_health)
	online.monster._start_patrol()
	calls.dial(far_id)
	var ring := await _packet(third, "call")
	_check(not ring.is_empty() and ring[2] == party.player_id() and ring[3] == "ring", "50 sanity rings the other phone")
	await _wait(func(): return player.mental_health < 50.0)
	_check(is_equal_approx(player.mental_health, 20.0), "the call costs 30 sanity")
	await _wait(func(): return online.monster.state == online.monster.State.INVESTIGATE)
	_check(online.monster.last_known_position.distance_to(player.global_position) < 0.5
		and online.monster.state == online.monster.State.INVESTIGATE, "the monster heads for the caller's exact position")
	# A third party finds both lines busy.
	Relay.send(guests[0], 1, ["call", party.epoch, ["ring", far_id]])
	var busy := await _packet(guests[0], "call")
	_check(not busy.is_empty() and busy[3] == "busy", "a second caller gets the busy tone")
	# Nobody can answer for someone else, and the caller cannot answer the call themselves.
	Relay.send(guests[0], 1, ["call", party.epoch, ["answer", party.player_id()]])
	party.send_game("call", ["answer", far_id])
	await _wait(func(): return false, 150)
	_check(calls.phase == calls.Phase.DIALING, "only the person called can answer")
	Relay.send(third, 1, ["call", party.epoch, ["answer", party.player_id()]])
	await _wait(func(): return calls.phase == calls.Phase.TALKING)
	_check(calls.is_talking_to(far_id) and screen.page == screen.Page.TALKING, "answering connects the call")
	Relay.send(guests[0], 1, ["pose", party.epoch, [spawn, 0.0, false, false, false, -1, 0.0, true, 0, false, false]], 1)
	party.send_game("pose", [player.global_transform, 0.0, false, false, false, -1, 0.0, true, 0, false, false], 1)
	for _frame in 6:
		party.send_game("voice", pcm, 2)
		await _wait(func(): return false, 25)
	var line := await _packet(third, "voice")
	_check(not line.is_empty() and line[2] == party.player_id(), "a voice on a call carries past earshot")
	var spoken: Array = []
	var listen := func(command: String, sender: int, _payload: Variant):
		if command == "voice" and sender == far_id:
			spoken.append(sender)
	party.game_packet.connect(listen)
	for _frame in 6:
		Relay.send(third, 1, ["voice", party.epoch, pcm], 2)
		await _wait(func(): return false, 25)
	await _wait(func(): return not spoken.is_empty())
	_check(not spoken.is_empty(), "and both ways")
	party.game_packet.disconnect(listen)
	calls.hang_up()
	calls.dial(far_id)
	_check(calls.phase == idle, "20 sanity left is too little for another call")
	var ended := await _packet(third, "call", 1500, func(packet: Array): return packet[3] == "end")
	_check(not ended.is_empty(), "hanging up ends the call for both")
	Relay.send(third, 1, ["voice", party.epoch, pcm], 2)
	Relay.send(third, 1, ["call", party.epoch, ["ring", party.player_id()]])
	await _wait(func(): return calls.phase == calls.Phase.INCOMING)
	_check(calls.phase == calls.Phase.INCOMING and player.held_phone.ringing, "an incoming call rings")
	_check(online.monster.call_clue.distance_to(distant.origin) < 0.5
		or online.monster.last_known_position.distance_to(distant.origin) < 0.5, "a guest's call sends the monster to the guest")
	_check(is_equal_approx(player.mental_health, 20.0), "answering costs nothing")
	calls.answer()
	await _wait(func(): return calls.phase == calls.Phase.TALKING)
	_check(calls.is_talking_to(far_id), "the host can answer")
	Relay.send(third, 1, ["pose", party.epoch, [distant, 0.0, false, false, false, -1, 0.0, false, 0, false, false]], 1)
	await _wait(func(): return calls.phase == idle)
	_check(calls.phase == idle, "a death ends the call")
	Relay.send(third, 1, ["pose", party.epoch, [distant, 0.0, false, false, false, -1, 0.0, true, 0, false, false]], 1)
	await _wait(func(): return false, 80)



func _check_city_gear() -> void:
	var online := current_scene.get_node("OnlineChapter")
	for index in 3:
		var spawn: Transform3D = online.local.global_transform.translated(Vector3.RIGHT * (index + 1))
		if not await _report_position(guests[index], online, spawn):
			_check(false, "city guest reports a position")
			return
	# What a guest holds is seen in their hand, and only while they hold it.
	var holder: CharacterBody3D = online.replicas[guests[0].get_unique_id()]
	var stand: Transform3D = holder.global_transform
	for item: StringName in [&"rakija", &""]:
		var said: Array = [stand, 0.0, false, false, false, -1, 0.0, true, 0, false, false]
		if item != &"":
			said.append(item)
		Relay.send(guests[0], 1, ["pose", party.epoch, said], 1)
		await _wait(func(): return holder.caretaker.held_item == item)
		_check(holder.caretaker.held_item == item, "a guest's hand shows '%s'" % item)
	for item: StringName in [&"headlamp", &"sledgehammer"]:
		var pickups := get_nodes_in_group(&"pickup").filter(func(pickup: Area3D): return pickup.item_id == item)
		_check(pickups.size() == 4, "four players spawn four %s pickups" % item)
		if pickups.size() != 4:
			return
		party.route_interaction(pickups[0], online.local)
		_check(pickups[0].collected and online.local.has_inventory_item(item), "leader gets %s" % item)
		party.route_interaction(pickups[1], online.local)
		_check(not pickups[1].collected, "leader leaves a spare %s" % item)
		for index in 3:
			var guest := guests[index]
			var pickup: Area3D = pickups[index + 1]
			var camera: Camera3D = online.replicas[guest.get_unique_id()].camera
			var collision := pickup.get_child(-1) as CollisionShape3D
			_look_down(camera, collision.global_position)
			var path := str(current_scene.get_path_to(pickup))
			Relay.send(guest, 1, ["interact", party.epoch, path])
			var claim := await _packet(guest, "shared", 1500,
				func(packet: Array): return packet[3] == ["pickup", path, guest.get_unique_id(), false])
			_check(pickup.collected and not claim.is_empty(), "guest %d can collect %s" % [index + 1, item])
			if index < 2:
				var spare: Area3D = pickups[index + 2]
				_look_down(camera, spare.get_child(-1).global_position)
				Relay.send(guest, 1, ["interact", party.epoch, str(current_scene.get_path_to(spare))])
				await _wait(func(): return false, 70)
				_check(not spare.collected, "guest leaves a spare %s" % item)

	_check(get_nodes_in_group(&"gramophone").size() == 12, "four players have twelve gramophones")
	var guest := guests[0]
	var replica: CharacterBody3D = online.replicas[guest.get_unique_id()]
	var gramophone: StaticBody3D = get_first_node_in_group(&"gramophone")
	var instrument: Node3D = gramophone.get_node("InstrumentCollision")
	_look_down(replica.camera, instrument.global_position)
	replica.caretaker.hammer_equipped = true
	var path := str(current_scene.get_path_to(gramophone))
	Relay.send(guest, 1, ["interact", party.epoch, path])
	await _wait(func(): return gramophone.broken)
	_check(gramophone.broken, "a guest's sledgehammer hit breaks a gramophone on the host")
	var update := await _packet(guest, "shared", 1500, func(packet: Array): return packet[3] == ["gramophone", path])
	_check(not update.is_empty(), "the relay shares that the gramophone broke")

	# One survivor keeps the chapter going. When everyone is dead it starts over for the whole party.
	var epoch: int = party.epoch
	var fallen: Transform3D = online.local.global_transform
	for index in 2:
		Relay.send(guests[index], 1, ["pose", party.epoch, [fallen, 0.0, false, false, false, -1, 0.0, false, 0, false, false]], 1)
	online.local.take_damage(1000)
	await _wait(func(): return false, 300)
	_check(party.epoch == epoch and not online.local.death_screen.visible and not paused, "a dead player gets no retry while a friend is alive")
	Relay.send(guests[2], 1, ["pose", party.epoch, [fallen, 0.0, false, false, false, -1, 0.0, false, 0, false, false]], 1)
	await _wait(func(): return party.epoch == epoch + 1 and current_scene != null and current_scene.has_node("OnlineChapter"), 6500)
	_check(party.epoch == epoch + 1, "the chapter starts over when the whole party is dead")
	var restarted := await _packet(guest, "load")
	_check(not restarted.is_empty() and restarted[1] == Relay.Chapter.SERBIAN_DANCING_LADY, "guests start the chapter over too")
	var city := current_scene
	_check(city._gramophones_broken == 0 and city._gramophone_total == 12 and not city._checkpoint.resumed, "every gramophone is whole again")
	_check(city._player.health > 0 and not city._player.has_inventory_item(&"sledgehammer") and not city._player.has_inventory_item(&"headlamp"),
		"the party loses the gear from the failed attempt")


func _look_down(camera: Camera3D, point: Vector3) -> void:
	camera.global_position = point + Vector3.UP * 1.45
	camera.look_at(point, Vector3.FORWARD)


func _report_position(peer: ENetMultiplayerPeer, online: Node, pose: Transform3D) -> bool:
	var seen := func(): return online.replicas.has(peer.get_unique_id())
	for attempt in 10:
		Relay.send(peer, 1, ["pose", party.epoch, [pose, 0.0, false, false, false, -1, 0.0, true, 0, false, false]], 1)
		await _wait(seen, 50)
		if seen.call():
			return true
	return false


func _encrypted_connection() -> void:
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var cert := crypto.generate_self_signed_certificate(key, "CN=localhost,O=Party Smoke Test")
	var path := "user://party-smoke-%d.crt" % OS.get_process_id()
	if cert.save(path) != OK:
		_check(false, "test certificate is writable")
		return
	party.endpoint = "localhost"
	party.root_ca = path
	party.port = 0
	_check(party._listen(IP.resolve_hostname("localhost"), TLSOptions.server(key, cert)) == OK, "encrypted relay binds")
	party.port = party._local_relay.peer.host.get_local_port()
	party.create_game()
	await _wait(func(): return not party.code.is_empty() or not party.busy, 6500)
	_check(party.is_leader(), "client joins an encrypted relay with a checked certificate (%s)" % party.last_message)
	party.leave_game()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _wait(condition: Callable, milliseconds := 1500) -> void:
	var deadline := Time.get_ticks_msec() + milliseconds
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
		for guest in guests:
			if guest.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				guest.poll()
		OS.delay_msec(2)


func _packet(peer: ENetMultiplayerPeer, command: String, milliseconds := 1500, accept := Callable()) -> Array:
	var reply: Array = []
	await _wait(func():
		while peer.get_available_packet_count() > 0:
			var packet: Array = bytes_to_var(peer.get_packet())
			if packet[0] == command and (not accept.is_valid() or accept.call(packet)):
				reply.assign(packet)
				break
		return not reply.is_empty()
	, milliseconds)
	return reply


func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
