extends SceneTree
## How many players fit in each hiding spot in co-op, and that friends in a spot take up its places.
## Run: godot --headless --script res://tests/party_hiding.gd -- baba|lady

const Relay := preload("res://Multiplayer/party_relay.gd")
const BABA_SPOTS := {
	"BabaRogasHouse/Basement/PhotoCrate": 1,
	"BabaRogasHouse/Furniture/ClothingCabinet": 2,
	"Campsite/CampsiteTrashcan": 1,
}
const LADY_SPOTS := {
	"ParkedVehicles/CurbSedan3": 1,
	"ParkedVehicles/CurbHatchback4": 1,
	"ParkedVehicles/CurbTruck2": 4,
}

var party: Node
var online: Node
var player: CharacterBody3D
var guests: Array[ENetMultiplayerPeer] = []
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var lady := OS.get_cmdline_user_args().has("lady")
	party = root.get_node("Party")
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://party_hiding_%d" % OS.get_process_id()
	party.port = 0
	party._listen("127.0.0.1")
	party.port = party._local_relay.peer.host.get_local_port()
	party.create_game()
	await _wait(func(): return not party.code.is_empty())
	for index in 3:
		var guest := ENetMultiplayerPeer.new()
		guest.create_client("127.0.0.1", party.port, 3)
		guests.append(guest)
		await _wait(func(): return guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
		Relay.send(guest, 1, ["join", party.code])
		await _wait(func(): return party.members.size() == index + 2)
	var chapter: int = Relay.Chapter.SERBIAN_DANCING_LADY if lady else Relay.Chapter.BABA_ROGA
	party._start_chapter = chapter
	party._send(["start", chapter, {}])
	await _wait(func(): return current_scene != null and current_scene.has_node("OnlineChapter"), 60000)
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		_check(false, "the chapter loads")
		quit(1)
		return
	online = current_scene.get_node("OnlineChapter")
	player = online.local
	online.monster.set_physics_process(false)
	await _wait(func(): return false, 500)
	_check_all_spots()
	var spots: Dictionary = LADY_SPOTS if lady else BABA_SPOTS
	for path: String in spots:
		await _test_limit(path, spots[path])
	if lady:
		var truck: Node3D = current_scene.get_node("ParkedVehicles/CurbTruck2")
		await _test_leaving_every_seat(truck)
		await _test_friend_is_safe(truck)
	else:
		await _test_same_moment()
		await _test_news()
	party.leave_game()
	for guest in guests:
		guest.close()
	# Quitting in the middle of the change back to the menu can crash the engine.
	await create_timer(3.0).timeout
	print("Party hiding finished with %d failures." % failures)
	quit(1 if failures else 0)


## Every spot in the level has the right number of places, and a path that is the same in every game.
func _check_all_spots() -> void:
	var limits := {"wooden crate": 1, "clothing cabinet": 2, "trashcan": 1, "sedan trunk": 1,
		"hatchback trunk": 1, "truck cargo compartment": 4}
	var wrong: Array[String] = []
	var count := 0
	for node: Node in current_scene.find_children("*", "StaticBody3D", true, false):
		if node.has_method(&"interact") and node.get("spot_name") != null:
			count += 1
			var path := str(current_scene.get_path_to(node))
			if node.get_node("Seats").get_child_count() != limits.get(node.spot_name, 0) or "@" in path:
				wrong.append(path)
	_check(count > 0 and wrong.is_empty(), "all %d hiding spots have the right number of places %s" % [count, wrong])


func _test_limit(path: String, limit: int) -> void:
	var spot: Node3D = current_scene.get_node(path)
	var title: String = spot.spot_name
	await _stand_at(spot)
	# Friends take all places but one, and the last one is for this player.
	for index in limit - 1:
		_hide(index, path, index)
	await _wait(func(): return spot.get_player_count() == limit - 1)
	_check(spot.get_player_count() == limit - 1, "%s: %d friends are in it" % [title, limit - 1])
	spot.interact(player)
	_check(player.is_hiding(), "%s: player number %d fits" % [title, limit])
	if not player.is_hiding():
		return
	var seat: Node3D = spot.seats.get_child(limit - 1)
	_check(player.global_position.distance_to(seat.global_position) < 0.05, "%s: in the place nobody has" % title)
	await _wait(func(): return false, 300)
	spot.leave(player)
	_check(not player.is_hiding(), "%s: and can leave" % title)
	# Friends take every place, if there are that many friends.
	if limit <= guests.size():
		_hide(limit - 1, path, limit - 1)
		await _wait(func(): return spot.get_player_count() == limit)
		spot.interact(player)
		_check(not player.is_hiding(), "%s: nobody else fits with %d in it" % [title, limit])
		_check("occupied" in spot.interaction_prompt("E"), "%s: and the prompt says so" % title)
		if player.is_hiding():
			spot.leave(player)
	for index in limit:
		if index < guests.size():
			_hide(index, path, -1)
	await _wait(func(): return spot.get_player_count() == 0)
	_check(spot.get_player_count() == 0, "%s: empty when they leave" % title)


## Two players press the button before either hears of the other. The one who joined the party first stays.
func _test_same_moment() -> void:
	var crate_path := "BabaRogasHouse/Basement/PhotoCrate"
	var crate: Node3D = current_scene.get_node(crate_path)
	await _stand_at(crate)
	crate.interact(player)
	_hide(0, crate_path, 0)
	await _wait(func(): return crate.get_player_count() == 2)
	_check(player.is_hiding(), "same moment: the player who joined first keeps the crate")
	_hide(0, crate_path, -1)
	await _wait(func(): return crate.get_player_count() == 1)
	crate.leave(player)
	# The same again, as if the guest had joined first.
	var joined: Array = party.members.duplicate()
	var guest_first: Array = joined.duplicate()
	guest_first.erase(guests[0].get_unique_id())
	guest_first.push_front(guests[0].get_unique_id())
	await _stand_at(crate)
	crate.interact(player)
	party.members = guest_first
	_hide(0, crate_path, 0)
	await _wait(func(): return not player.is_hiding())
	_check(not player.is_hiding() and crate.get_player_count() == 1, "same moment: the other one is put outside")
	_hide(0, crate_path, -1)
	var cabinet_path := "BabaRogasHouse/Furniture/ClothingCabinet"
	var cabinet: Node3D = current_scene.get_node(cabinet_path)
	party.members = joined
	await _stand_at(cabinet)
	cabinet.interact(player)
	party.members = guest_first
	_hide(0, cabinet_path, 0)
	await _wait(func(): return cabinet.get_player_count() == 2)
	var other_seat: Node3D = cabinet.seats.get_child(1)
	_check(player.is_hiding() and player.global_position.distance_to(other_seat.global_position) < 0.05, "same moment: in a cabinet the other one moves over")
	party.members = joined
	cabinet.leave(player)
	_hide(0, cabinet_path, -1)
	await _wait(func(): return cabinet.get_player_count() == 0)


## What this game tells the others, and what happens when a friend quits.
func _test_news() -> void:
	var path := "BabaRogasHouse/Basement/PhotoCrate"
	var crate: Node3D = current_scene.get_node(path)
	await _stand_at(crate)
	_drain()
	crate.interact(player)
	_check(await _told(["hide", path, 0]), "friends hear that this player got in")
	# A friend whose game loads late has missed that.
	_pose(1)
	_check(await _told(["hide", path, 0]), "a friend who loads later hears it too")
	crate.leave(player)
	_check(await _told(["hide", path, -1]), "friends hear that this player got out")
	for odd: Array in [["hide"], ["hide", 5, 0], ["hide", path, "0"], ["hide", path, 7], ["hide", path, -2], ["hide", "CharacterBody3D", 0], ["hide", "../..", 0]]:
		Relay.send(guests[0], 1, ["progress", party.epoch, odd])
	await _wait(func(): return false, 300)
	_check(crate.get_player_count() == 0 and party.in_game(), "odd messages are ignored")
	_hide(2, path, 0)
	await _wait(func(): return crate.get_player_count() == 1)
	Relay.send(guests[2], 1, ["leave"])
	await _wait(func(): return crate.get_player_count() == 0)
	_check(crate.get_player_count() == 0, "a friend who quits the game frees the crate")
	crate.interact(player)
	_drain()
	player.take_damage(player.health)
	_check(crate.get_player_count() == 0 and await _told(["hide", path, -1]), "so does a player who dies in it")


func _test_leaving_every_seat(truck: Node3D) -> void:
	for index in truck.seats.get_child_count():
		await _stand_at(truck)
		for friend in index:
			_hide(friend, str(current_scene.get_path_to(truck)), friend)
		await _wait(func(): return truck.get_player_count() == index)
		truck.interact(player)
		await _wait(func(): return false, 200)
		truck.leave(player)
		_check(not player.is_hiding(), "truck: place %d can be left" % (index + 1))


## The Dancing Lady stops chasing a friend in any of the truck's places.
func _test_friend_is_safe(truck: Node3D) -> void:
	var lady: Node3D = online.monster
	var id := guests[0].get_unique_id()
	for seat: Node3D in truck.seats.get_children():
		Relay.send(guests[0], 1, ["pose", party.epoch, [seat.global_transform, 0.0, false, false, false, -1, 0.0, true, 0, true, false]])
		await _wait(func(): return online.replicas.has(id) and online.replicas[id].global_position.distance_to(seat.global_position) < 0.05)
		lady.scripted = false
		lady._hunt(online.replicas[id])
		lady.global_position = truck.exit_point.to_global(Vector3(0, 0, -10))
		lady._cooldown_left = 0.0
		lady._state = lady.State.CHASING
		lady._update_city_encounter(0.016)
		_check(lady._player.is_hiding() and lady._state == lady.State.PATROL, "truck: she stops chasing a friend in place %d" % (seat.get_index() + 1))


func _stand_at(spot: Node3D) -> void:
	player.global_position = spot.exit_point.global_position + Vector3.UP * 1.05
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	await _wait(func(): return false, 300)


func _hide(guest: int, path: String, seat: int) -> void:
	Relay.send(guests[guest], 1, ["progress", party.epoch, ["hide", path, seat]])


func _pose(guest: int) -> void:
	var pose: Transform3D = player.global_transform.translated(Vector3(30, 0, 0))
	Relay.send(guests[guest], 1, ["pose", party.epoch, [pose, 0.0, false, false, false, -1, 0.0, true, 0, false, false]])


func _drain() -> void:
	for guest in guests:
		guest.poll()
		while guest.get_available_packet_count() > 0:
			guest.get_packet()


func _told(expected: Array) -> bool:
	var found := [false]
	await _wait(func():
		while guests[0].get_available_packet_count() > 0:
			var packet: Array = bytes_to_var(guests[0].get_packet())
			if packet[0] == "progress" and packet[3] == expected:
				found[0] = true
				break
		return found[0])
	return found[0]


func _wait(condition: Callable, milliseconds := 1500) -> void:
	var deadline := Time.get_ticks_msec() + milliseconds
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
		for guest in guests:
			if guest.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				guest.poll()
		OS.delay_msec(2)


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
