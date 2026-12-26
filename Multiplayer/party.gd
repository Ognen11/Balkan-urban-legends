extends Node

signal lobby_changed
signal message_changed(message: String)
signal game_packet(command: String, sender: int, payload: Variant)

const Relay := preload("res://Multiplayer/party_relay.gd")
const SteamRooms := preload("res://Multiplayer/steam_rooms.gd")
const LastLook := preload("res://Models/BabaRoga/last_look_cutscene.gd")
const PHOTO_CHUNK := 1200
const MAX_PHOTO_CHUNKS := 64
## Finding a route to a friend over Steam takes longer than reaching a relay.
const STEAM_WAIT := 20000

var code := ""
var members: Array = []
var chapter := -1
var chapter_player_count := 0
var epoch := 0
var busy := false
var starting := false
var last_message := ""
var muted_members: Dictionary = {}
var endpoint := "127.0.0.1"
var port := Relay.PORT
var root_ca := ""
var relay_only := false
var _peer: MultiplayerPeer
var _local_relay: Node
var _steam := SteamRooms.new()
## Shown in the lobby, or instead of the usual message when the connection fails.
var _notice := ""
var _request: Array
var _deadline := 0
var _solo_checkpoint: Dictionary
var _start_checkpoint: Dictionary
var _start_chapter := -1
var _start_save_id := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var config := ConfigFile.new()
	var directory := OS.get_executable_path().get_base_dir() if not OS.has_feature("editor") else ProjectSettings.globalize_path("res://")
	if config.load(directory.path_join("party_relay.cfg")) == OK:
		endpoint = str(config.get_value("relay", "address", endpoint))
		port = int(config.get_value("relay", "port", port))
		root_ca = str(config.get_value("relay", "ca", ""))
		if not root_ca.is_empty():
			root_ca = directory.path_join(root_ca) if root_ca.is_relative_path() else root_ca
	var bind_address := "127.0.0.1"
	var certificate := ""
	var private_key := ""
	for argument in OS.get_cmdline_user_args():
		if argument == "--relay":
			relay_only = true
		elif argument.begins_with("--relay-address="):
			endpoint = argument.get_slice("=", 1)
		elif argument.begins_with("--relay-port="):
			port = argument.get_slice("=", 1).to_int()
		elif argument.begins_with("--bind="):
			bind_address = argument.get_slice("=", 1)
		elif argument.begins_with("--cert="):
			certificate = argument.get_slice("=", 1)
		elif argument.begins_with("--key="):
			private_key = argument.get_slice("=", 1)
	if relay_only:
		_run_relay.call_deferred(bind_address, certificate, private_key)
	_steam.listing_failed.connect(_on_listing_failed)
	get_tree().scene_changed.connect(_on_scene_changed)


func _run_relay(bind_address: String, certificate: String, private_key: String) -> void:
	var cert := X509Certificate.new()
	var key := CryptoKey.new()
	var options: TLSOptions
	if bind_address not in ["127.0.0.1", "::1"] or not certificate.is_empty() or not private_key.is_empty():
		if cert.load(certificate) != OK or key.load(private_key) != OK:
			push_error("A public party relay requires a valid TLS certificate and private key.")
			get_tree().quit(1)
			return
		options = TLSOptions.server(key, cert)
	var result := _listen(bind_address, options)
	if result != OK:
		push_error("Could not start party relay on UDP %d (%s)." % [port, error_string(result)])
		get_tree().quit(1)
		return
	print("Party relay listening on %s:%d" % [bind_address, _local_relay.peer.host.get_local_port()])


func _listen(address: String, options: TLSOptions = null) -> Error:
	var relay := Relay.new()
	var result := relay.listen(address, port)
	if result == OK and options:
		result = relay.peer.host.dtls_server_setup(options)
	if result == OK:
		_local_relay = relay
		add_child(relay)
	else:
		relay.free()
	return result


func player_id() -> int:
	return _peer.get_unique_id() if _peer and not code.is_empty() else 0


func is_leader() -> bool:
	return not members.is_empty() and members[0] == player_id()


func in_game() -> bool:
	return chapter >= 0


func create_game() -> void:
	if busy or not code.is_empty():
		return
	_notice = ""
	if endpoint in ["127.0.0.1", "::1"] and root_ca.is_empty() and not _local_relay:
		_listen(endpoint)
	if _uses_steam():
		var problem := _open_to_steam()
		if not problem.is_empty():
			_notice = problem + " Only this PC can join the room."
	begin_request(["create"])


## Rooms go over Steam unless a relay is set up. Tests run headless and stay off Steam.
func _uses_steam() -> bool:
	return endpoint in ["127.0.0.1", "::1"] and root_ca.is_empty() and DisplayServer.get_name() != "headless"


## Lets friends reach the relay in this game over Steam. Returns what is wrong, or "".
func _open_to_steam() -> String:
	var problem := _steam.start()
	if not problem.is_empty():
		return problem
	if not _local_relay:
		return "Another copy of the game is hosting on this PC."
	if not _local_relay.carries_steam():
		var host := _steam.open_host()
		if not host:
			return "Steam could not open the room."
		_local_relay.carry(host)
	return ""


func _on_listing_failed() -> void:
	_notice = "Steam could not list the room. Only this PC can join it."
	_report(_notice)


func join_game(room_code: String) -> void:
	room_code = room_code.strip_edges()
	if room_code.length() != 6:
		_report("Enter the six-digit room code.")
		return
	for digit in room_code:
		if digit not in "0123456789":
			_report("Use digits 0–9 for the room code.")
			return
	if busy or not code.is_empty():
		return
	_notice = ""
	var request := ["join", room_code]
	if _uses_steam():
		var problem := _steam.start()
		if problem.is_empty():
			_join_over_steam(request)
			return
		_notice = problem + " Start Steam and sign in to join a friend."
	begin_request(request)


func _join_over_steam(request: Array) -> void:
	_request = request
	_deadline = Time.get_ticks_msec() + STEAM_WAIT
	busy = true
	_report("Looking for the room on Steam…")
	var host := await _steam.find_host(request[1])
	if not busy or not is_same(_request, request):
		return  # gave up waiting
	if host == 0:
		_return_to_menu("Room code not found.")
	elif host == _steam.my_id():
		busy = false
		begin_request(request)  # the room is in another copy of the game on this PC
	else:
		_notice = "Could not reach the room over Steam. Try again."
		_deadline = Time.get_ticks_msec() + STEAM_WAIT
		_report("Connecting over Steam…")
		_peer = _steam.connect_to(host)
		if not _peer:
			_return_to_menu(_notice)


func begin_request(request: Array) -> void:
	if busy or not code.is_empty():
		return
	_request = request
	_deadline = Time.get_ticks_msec() + 5500
	busy = true
	_report("Connecting to party relay…")
	var enet := ENetMultiplayerPeer.new()
	_peer = enet
	var result := enet.create_client(endpoint, port, 3)
	if result == OK and (endpoint not in ["127.0.0.1", "::1"] or not root_ca.is_empty()):
		var trust: X509Certificate
		if not root_ca.is_empty():
			trust = X509Certificate.new()
			result = trust.load(root_ca)
		if result == OK:
			result = enet.host.dtls_client_setup(endpoint, TLSOptions.client(trust))
	if result != OK:
		_return_to_menu("Could not connect to the party relay.")


func leave_game() -> void:
	if _peer and not code.is_empty():
		_send(["leave"])
		if _peer is ENetMultiplayerPeer:
			(_peer as ENetMultiplayerPeer).host.flush()
	_return_to_menu("")


func start_game(save_id := "") -> void:
	if not is_leader() or in_game() or starting:
		return
	var save := AdventureInventory.read_campaign(save_id) if not save_id.is_empty() else {"chapter": Relay.CHAPTERS[0], "state": {}}
	if save.is_empty():
		_report("Could not read that local save.")
		return
	var next := Relay.CHAPTERS.find(save["chapter"])
	var state := AdventureInventory.chapter_start(save["state"])
	var shared := AdventureInventory.shared_checkpoint(state)
	var packet := ["start", next, shared]
	if next < 0 or var_to_bytes(["load", next, 1, shared]).size() > Relay.MAX_START_PACKET:
		_report("This checkpoint could not be shared with the party.")
		return
	_start_checkpoint = state
	_start_chapter = next
	_start_save_id = save_id if save.get("mode") == "Co-op" else ""
	starting = true
	_deadline = Time.get_ticks_msec() + 5500
	_report("Starting campaign…")
	_send(packet)


func save_and_return() -> Error:
	var result := AdventureInventory.write_campaign_checkpoint()
	if result != OK:
		return result
	if in_game():
		leave_game()
	else:
		result = get_tree().change_scene_to_file(Relay.MENU)
		if result == OK:
			AdventureInventory.close_campaign()
			get_tree().paused = false
	return result


func next_chapter() -> void:
	if is_leader() and in_game():
		_send(["advance", epoch])


func retry_chapter() -> void:
	if is_leader() and in_game():
		_send(["retry", epoch])


func send_game(command: String, payload: Variant, channel := 0) -> void:
	if in_game():
		_send([command, epoch, payload], channel)


## Tells the other players that this player moved a shared objective along.
func share_progress(kind: String, details: Array = []) -> void:
	send_game("progress", [kind] + details)


## A photo as a small JPEG in several packets, so that the whole party has it.
func share_photo(kind: String, photo: Texture2D) -> void:
	if not in_game() or not photo:
		return
	var image := photo.get_image()
	if image.is_compressed():
		image.decompress()
	var shrink := minf(1.0, 400.0 / maxi(image.get_width(), image.get_height()))
	image.resize(maxi(1, int(image.get_width() * shrink)), maxi(1, int(image.get_height() * shrink)))
	var bytes := image.save_jpg_to_buffer(0.7)
	var total := ceili(bytes.size() / float(PHOTO_CHUNK))
	for index in total:
		share_progress("photo", [kind, index, total, bytes.slice(index * PHOTO_CHUNK, (index + 1) * PHOTO_CHUNK)])


func _send(data: Array, channel := 0) -> void:
	if _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		Relay.send(_peer, 1, data, channel)


func _process(_delta: float) -> void:
	var late := (busy or starting) and Time.get_ticks_msec() > _deadline
	if not _peer and not late:
		return
	if _peer:
		_peer.poll()
	var status := _peer.get_connection_status() if _peer else MultiplayerPeer.CONNECTION_DISCONNECTED
	if status == MultiplayerPeer.CONNECTION_DISCONNECTED or late:
		var unavailable := "Party relay unavailable. Check the connection and try again."
		_return_to_menu(unavailable if _notice.is_empty() or not busy else _notice)
		return
	if status != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if not _request.is_empty():
		_send(_request)
		_request.clear()
	for _packet in mini(_peer.get_available_packet_count(), 512):
		var sender := _peer.get_packet_peer()
		var bytes := _peer.get_packet()
		if sender != 1 or bytes.size() > Relay.MAX_START_PACKET:
			continue
		var data: Variant = bytes_to_var(bytes)
		if data is Array and not data.is_empty() and (bytes.size() <= Relay.MAX_PACKET or data[0] == "load"):
			_receive(data)
		if not _peer:
			break


func _receive(data: Array) -> void:
	match data[0]:
		"party":
			var just_opened := code.is_empty()
			code = data[1]
			members = data[2]
			busy = false
			if just_opened and is_leader() and _uses_steam() and _notice.is_empty():
				_steam.list_room(code)
			_report(_notice if is_leader() else "")
		"error", "closed":
			_return_to_menu(data[1])
		"load":
			var next: int = data[1]
			if not next in range(Relay.CHAPTERS.size()):
				return
			if chapter == -1:
				var shared: Variant = data[3] if data.size() == 4 else {}
				if shared is not Dictionary or not AdventureInventory.is_shared_checkpoint(shared):
					_return_to_menu("Could not read the party's checkpoint.")
					return
				if is_leader() and (_start_chapter != next or (not _start_checkpoint.is_empty() and shared.is_empty())):
					_return_to_menu("The relay could not load the save. Update the relay to this version.")
					return
				AdventureInventory.save_checkpoint()
				_solo_checkpoint = AdventureInventory.checkpoint
				AdventureInventory.begin_party(_start_checkpoint if is_leader() else shared, is_leader(), _start_save_id)
				_start_checkpoint = {}
				_start_chapter = -1
				_start_save_id = ""
				starting = false
			elif chapter == next:
				AdventureInventory.restore_checkpoint()
			elif chapter == Relay.Chapter.BABA_ROGA and get_tree().current_scene.scene_file_path == Relay.CHAPTERS[chapter]:
				# Everyone watches it on their own screen. The new epoch starts afterwards, so nothing
				# sent from the next chapter reaches this one.
				var cutscene := LastLook.new()
				cutscene.play(get_tree().current_scene)
				await cutscene.finished
			chapter = next
			chapter_player_count = members.size()
			epoch = data[2]
			get_tree().paused = false
			if get_tree().change_scene_to_file(Relay.CHAPTERS[chapter]) != OK:
				_return_to_menu("Could not load the chapter.")
		_:
			if data.size() == 4 and in_game() and data[1] == epoch:
				game_packet.emit(data[0], data[2], data[3])


func _on_scene_changed() -> void:
	if in_game():
		var scene := get_tree().current_scene
		if scene and scene.scene_file_path == Relay.CHAPTERS[chapter]:
			var online: Node = load("res://Multiplayer/online_chapter.gd").new()
			online.name = "OnlineChapter"
			scene.add_child(online)


func route_interaction(target: Node, player: CharacterBody3D) -> bool:
	if not in_game():
		return false
	var scene := get_tree().current_scene
	if target.is_in_group(&"pickup"):
		if target == player.dropped_cross:
			return false  # only this game has it
		var item: StringName = target.item_id
		var city_gear := scene.is_in_group(&"city_level") and item in [&"headlamp", &"sledgehammer"]
		if city_gear and player.has_inventory_item(item):
			player.show_interaction_message("You already have this gear.")
		elif item not in [&"headlamp", &"flashlight"] and not AdventureInventory.has_space():
			player.show_interaction_message("Inventory full.")
		elif is_leader():
			scene.get_node("OnlineChapter").claim_pickup(target, player, player_id())
		else:
			send_game("interact", str(scene.get_path_to(target)))
		return true
	if not is_leader() and (target.is_in_group(&"interactable_door") or target.is_in_group(&"party_exit") or target.is_in_group(&"party_quest") or target.is_in_group(&"gramophone")):
		send_game("interact", str(scene.get_path_to(target)))
		return true
	return false


func exit_when_ready(exit: Node3D, requester: CharacterBody3D) -> void:
	if not is_leader():
		return
	var online := get_tree().current_scene.get_node("OnlineChapter")
	for member: int in members:
		var player: CharacterBody3D = online.local if member == player_id() else online.replicas.get(member)
		if not is_instance_valid(player) or (player.health > 0 and player.global_position.distance_squared_to(exit.global_position) > 25.0):
			requester.show_interaction_message("Gather the party at the exit.")
			if requester != online.local:
				online.local.show_interaction_message("Gather the party at the exit.")
			return
	next_chapter()


func _return_to_menu(message: String) -> void:
	var was_playing := in_game()
	if _peer:
		_peer.close()
	_peer = null
	_steam.unlist_room()
	_request.clear()
	busy = false
	starting = false
	_start_chapter = -1
	_start_save_id = ""
	_start_checkpoint = {}
	members = []
	muted_members.clear()
	code = ""
	chapter = -1
	chapter_player_count = 0
	epoch = 0
	if was_playing:
		AdventureInventory.end_party(_solo_checkpoint)
		get_tree().paused = false
		get_tree().change_scene_to_file(Relay.MENU)
	_report(message)


func _report(message: String) -> void:
	last_message = message
	message_changed.emit(message)
	lobby_changed.emit()
