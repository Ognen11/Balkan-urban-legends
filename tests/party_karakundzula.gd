extends SceneTree
## The Karakundzula rides a guest and then the host, then burns at the Christmas table and lets both leave by the
## church, in two running copies of the game. Start both within a few
## seconds, sharing one folder and a free port:
## godot --headless --script res://tests/party_karakundzula.gd -- host|guest <folder> <port>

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
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://party_karakundzula_%d" % OS.get_process_id()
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
	var me: CharacterBody3D = online.local
	var friend: CharacterBody3D = online.replicas.values()[0]
	var monster: CharacterBody3D = online.monster
	_check(monster != null and friend != null, "each game has the friend and the monster")
	monster.respite = 4.0
	monster.global_position = Level.NEAR
	if hosting:
		me.global_position = Level.HEARTH  # it leaves anyone in a refuge alone
		await _as_friend(monster, friend, "the guest")
		# Back to where it caught the guest, who is the one who is safe now. Left to wander, it may take minutes.
		await _wait(func(): return monster.state == monster.State.ROAM, 15.0)
		monster.global_position = Level.NEAR
		me.global_position = Level.ROAD
		await _as_carrier(monster, me, "the host")
	else:
		me.global_position = Level.ROAD
		await _as_carrier(monster, me, "the guest")
		await _as_friend(monster, friend, "the host")
	await _the_end(monster, me, hosting)
	await create_timer(1.0).timeout
	print("%s finished with %d failures." % [arguments[0], failures])
	party.leave_game()
	# Quitting in the middle of the change back to the menu can crash the engine.
	await create_timer(3.0).timeout
	quit(1 if failures else 0)


func _as_carrier(monster: CharacterBody3D, me: CharacterBody3D, who: String) -> void:
	await _wait(func(): return me.rider == monster, 40.0)
	_check(me.rider == monster and monster.model.get_parent() == me.camera, who + " has it on their back, over their eyes")
	_check(monster.whispers.playing and not monster.breathing.playing, who + " hears it whisper")
	var sanity: float = me.mental_health
	await create_timer(3.0).timeout
	_check(me.rider == monster and me.mental_health < sanity, who + " loses sanity in their own game")
	me.global_position = Level.HEARTH
	await _wait(func(): return me.rider == null, 5.0)
	_check(me.rider == null and monster.model.get_parent() == monster and not monster.whispers.playing, who + " shakes it off at the refuge")


func _as_friend(monster: CharacterBody3D, friend: CharacterBody3D, who: String) -> void:
	await _wait(func(): return friend.rider == monster, 40.0)
	_check(friend.rider == monster and not monster.is_visible_in_tree(), "nobody else sees it on " + who)
	_check(monster.breathing.playing and not monster.whispers.playing, "they hear %s breathe heavily instead" % who)
	await create_timer(1.0).timeout
	_check(monster.breathing.global_position.distance_to(friend.global_position) < 1.5, "from where %s is" % who)
	await _wait(func(): return friend.rider == null, 15.0)
	await create_timer(0.3).timeout
	_check(friend.rider == null and monster.is_visible_in_tree() and not monster.breathing.playing, "it shows again when it falls off " + who)


## Only the host moves the table along. The guest must see the same.
func _the_end(monster: CharacterBody3D, me: CharacterBody3D, hosting: bool) -> void:
	var table: Node3D = get_first_node_in_group(&"christmas_table")
	me.global_position = table.seat.to_global(Vector3(0.6 if hosting else -0.6, 0.6, -2.4))
	if hosting:
		await create_timer(2.0).timeout
		table.placed = [true, true, true]
		table.lit = [true, true, true]
		table._enter(table.Stage.READY)
	await _wait(func(): return monster.state == monster.State.SIT, 20.0)
	await create_timer(1.0).timeout
	_check(monster.state == monster.State.SIT and monster.global_position.distance_to(table.seat.global_position) < 0.8, "it sits at the table")
	_check(monster.animation_player.current_animation == "Sit", "on its chair, not standing in it")
	if hosting:
		await create_timer(1.0).timeout
		table._enter(table.Stage.BELL)
	await _wait(func(): return monster.at_table.fire.playing, 25.0)
	_check(monster.at_table.fire.playing and monster.animation_player.current_animation == "Death", "it sets itself on fire")
	await _wait(func(): return table.stage == table.Stage.DONE, 15.0)
	_check(table.stage == table.Stage.DONE and monster.model.visible, "and dies at the table")
	await create_timer(1.0).timeout
	var level := current_scene
	var church: Vector3 = level.get_node("ChurchExit").global_position + Vector3.UP * 1.2
	if hosting:
		me.global_position = church
		await create_timer(3.0).timeout
		_check(current_scene == level, "one player at the church is not enough")
	else:
		await create_timer(5.0).timeout
		me.global_position = church
	await _wait(func(): return current_scene and current_scene.scene_file_path == "res://SerbianDancingLady.tscn", 40.0)
	_check(current_scene and current_scene.scene_file_path == "res://SerbianDancingLady.tscn", "together they go on to the town")


func _wait(condition: Callable, seconds := 3.0) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
