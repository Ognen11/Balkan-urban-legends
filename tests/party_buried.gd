extends SceneTree
## The Karakundzula buries the guest of an online game alive, and the host sees it happen. Start both copies within
## a few seconds, sharing one folder and a free port:
## godot --headless --script res://tests/party_buried.gd -- host|guest <folder> <port>

const Relay := preload("res://Multiplayer/party_relay.gd")
const Level := preload("res://tests/karakundzula_level.gd")

var party: Node
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var hosting := arguments[0] == "host"
	party = root.get_node("Party")
	party.port = arguments[2].to_int()
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://party_buried_%d" % OS.get_process_id()
	var note := arguments[1].path_join("room_%s.txt" % arguments[2])
	if hosting:
		party.create_game()
		await _wait(func(): return not party.code.is_empty())
		var file := FileAccess.open(note, FileAccess.WRITE)
		file.store_string(party.code)
		file.close()
		await _wait(func(): return party.members.size() == 2, 20.0)
		party._start_chapter = Relay.Chapter.KARAKUNDZULA
		party._send(["start", Relay.Chapter.KARAKUNDZULA, {}])
	else:
		await _wait(func(): return FileAccess.file_exists(note) and FileAccess.get_file_as_string(note).length() == 6, 20.0)
		party.join_game(FileAccess.get_file_as_string(note))
	await _wait(func(): return current_scene != null and current_scene.has_node("OnlineChapter") \
		and current_scene.get_node("OnlineChapter").replicas.size() == 1, 60.0)
	if current_scene == null or not current_scene.has_node("OnlineChapter"):
		_check(false, "both games load the chapter")
		quit(1)
		return
	var online := current_scene.get_node("OnlineChapter")
	var player: CharacterBody3D = online.local
	var friend: CharacterBody3D = online.replicas.values()[0]
	var monster: CharacterBody3D = online.monster
	# The ground they stand on is the floor of this one, so that the level needs no hole.
	var grave := Marker3D.new()
	grave.set_meta(&"size", Vector2(1.1, 2.3))
	grave.set_meta(&"depth", 1.6)
	current_scene.add_child(grave)
	grave.global_position = Level.ROAD + Vector3.UP * 0.5
	monster.global_position = Level.NEAR
	player.global_position = Level.HEARTH if hosting else Level.ROAD
	var victim := friend if hosting else player
	await _wait(func(): return victim.rider == monster, 40.0)
	_check(victim.rider == monster, "it rides the guest")
	await create_timer(1.0).timeout
	grave.add_to_group(&"open_grave")
	if not hosting:
		player.global_position = grave.global_position + Vector3.UP * 0.5
	await _wait(func(): return monster.state == monster.State.BURY, 10.0)
	_check(monster.state == monster.State.BURY and is_instance_valid(monster.burial), "both games play the burial")
	if not is_instance_valid(monster.burial):
		quit(1)
		return
	await create_timer(6.0).timeout
	var burial: Node3D = monster.burial
	_check(monster.model.get_parent() == burial and burial._limp != null, "with the monster and the body at the grave")
	_check(victim.health > 0 and not victim.visible, "the guest is alive, in the grave")
	if hosting:
		_check(player.camera.current and not burial._camera and not player.captor, "the host keeps their own view and can walk")
		_check(monster.model.is_visible_in_tree(), "and sees it dig")
	else:
		_check(player.captor == monster and burial._camera.current, "the guest watches from the grave")
	await create_timer(7.0).timeout
	_check(monster.animation_player.current_animation == "Dig" and burial._landed > 40, "the grave fills")
	await _wait(func(): return monster.state != monster.State.BURY, 12.0)
	await create_timer(1.0).timeout
	_check(monster.state != monster.State.BURY and monster.model.get_parent() == monster and monster.is_visible_in_tree(), "it goes back to hunting")
	_check(victim.health == 0, "the guest is dead")
	_check(player.health == (100 if hosting else 0), "only the guest")
	_check(not grave.is_in_group(&"open_grave") and grave.get_child_count() == 2, "the grave is closed")
	_check(not is_instance_valid(burial), "and the scene is gone")
	await create_timer(1.0).timeout
	print("%s finished with %d failures." % [arguments[0], failures])
	party.leave_game()
	await create_timer(3.0).timeout
	quit(1 if failures else 0)


func _wait(condition: Callable, seconds := 3.0) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
