extends SceneTree
## How every broken gramophone changes the Dancing Lady. With a folder it also saves pictures.
## Run: godot --headless --fixed-fps 60 --script res://tests/lady_stages.gd
## Pictures: godot --windowed --fixed-fps 60 --script res://tests/lady_stages.gd -- <folder>

const LADY := "res://SerbianDancingLady.tscn"
const STEP := preload("res://SFX/Footsteps/stone.res")
## Open street with buildings around it.
const OUTSIDE := Vector3(0, 1.12, 34)

var _failures := 0
var _shots := ""
var _city: Node3D
var _lady: CharacterBody3D
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var args := OS.get_cmdline_user_args()
	_shots = args[0] if not args.is_empty() else ""
	var inventory := root.get_node("AdventureInventory")
	var directory := "user://lady_stages_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the city")
	await scene_changed
	await _ticks(12)
	_find_actors()
	inventory.take(&"headlamp", "Headlamp", inventory.source_key(_city.get_node("Restaurant/EmptyInterior/DiningRoom/HeadlampPickup")))
	inventory.take(&"sledgehammer", "Sledgehammer", inventory.source_key(_city.get_node("Restaurant/SledgehammerPickup")))
	await _ticks(4)
	_test_steps()
	_check(_lady.stage == _lady.Stage.DANCES, "she starts out dancing")

	_break_until(2)
	_check(_lady.stage == _lady.Stage.FRENZY, "two broken gramophones quicken her")
	await _dance()
	_check(_lady.animation_player.current_animation == _lady.DANCE and _lady.animation_player.speed_scale > 1.3 and _lady.dance_music.playing, "she dances faster, to music")
	_lady._on_animation_finished(_lady.DANCE)
	_check(is_equal_approx(_lady._cooldown_left, _lady.FRENZY_COOLDOWN), "and dances again sooner")
	_lady._resume_patrol()

	_break_until(4)
	_check(_lady.stage == _lady.Stage.WATCHES, "four broken gramophones end her dancing")
	await _dance()
	_check(_lady.animation_player.current_animation == _lady.STARE and not _lady.dance_music.playing, "she stares where she used to dance")
	_lady._on_animation_finished(_lady.STARE)
	_check(_lady._state == _lady.State.PATROL, "a stare ends like a dance")
	await _test_corner("watching")

	_break_until(5)
	_check(_lady.stage == _lady.Stage.SILENCE, "the last gramophone brings silence")
	var last: Node3D = get_nodes_in_group(&"gramophone").filter(func(table): return not table.broken)[0]
	await _place(last.global_position + Vector3(0, 1.1, 1.0))
	await _ticks(90)
	_check(not last.is_playing_record(), "the last record does not play")
	await _place(OUTSIDE)
	_lady.global_position = OUTSIDE + Vector3(0, -1, 25)
	_lady.animation_player.play(_lady.WALK)
	var steps := _count_steps()
	await _ticks(180)
	_check(not _lady.get_node("DistantDanceMusic").playing, "she walks without her song")
	_check(steps.call() > 1, "but her steps can be heard (%d)" % steps.call())
	await _test_lamps()
	await _test_corner("silent")

	# A retry keeps her as she was.
	await _place(Vector3(18.0, 4.1, 47.0))
	_city._checkpoint.request()
	await _ticks(80)
	_player.take_damage(1000)
	_player._retry_level()
	await scene_changed
	await _ticks(12)
	_find_actors()
	_check(_city._gramophones_broken == 5 and _lady.stage == _lady.Stage.SILENCE, "a retry keeps the silence")

	_break_until(6)
	_check(_lady.stage == _lady.Stage.DANCES, "with none left she dances for herself")
	await _dance()
	_check(_lady.animation_player.current_animation == _lady.DANCE and is_equal_approx(_lady.animation_player.speed_scale, 1.0) and _lady.dance_music.playing, "and the last dance can be photographed")

	inventory.close_campaign()
	for folder in [directory.path_join("campaigns"), directory]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	print("Lady stages: %d failures" % _failures)
	quit(1 if _failures else 0)


func _test_steps() -> void:
	# For each party size: the first broken gramophone that brings each stage.
	for expected: Array in [[6, 2, 4, 5], [8, 3, 6, 7], [10, 4, 7, 9], [12, 4, 8, 11]]:
		var found := [expected[0], 0, 0, 0]
		for broken in range(expected[0] - 1, 0, -1):
			found[_lady.stage_for(broken, expected[0])] = broken
		found[0] = expected[0]
		_check(found == expected, "%d gramophones change her at %s" % [expected[0], found.slice(1)])
		_check(_lady.stage_for(0, expected[0]) == 0 and _lady.stage_for(expected[0], expected[0]) == 0, "she dances at both ends of %d" % expected[0])


func _find_actors() -> void:
	_city = current_scene
	_player = _city._player
	_lady = _city.get_node("CharacterBody3D")


func _break_until(count: int) -> void:
	for table in get_nodes_in_group(&"gramophone"):
		if _city._gramophones_broken < count and not table.broken:
			table.break_apart(false)


func _dance() -> void:
	_lady.set_physics_process(false)
	_lady._start_dance(_player.global_position - _lady.global_position, false)
	await _ticks(2)
	_lady.set_physics_process(true)


func _test_corner(label: String) -> void:
	await _place(OUTSIDE)
	_lady.global_position = OUTSIDE + Vector3(0, -1, 26)
	_lady._watch_spot = Vector3.INF
	_lady._watch_search_left = 0.0
	_lady._cooldown_left = 0.0
	_lady.release_to_patrol(0.0)
	var standing := 0
	for tick in 60 * 40:
		await physics_frame
		if _lady.animation_player.current_animation == _lady.STARE:
			standing += 1
			if standing == 60:
				break
		else:
			standing = 0
	var gap := (_player.global_position - _lady.global_position).slide(Vector3.UP)
	_check(standing == 60 and _lady._state == _lady.State.PATROL, "%s: she stops at a corner to stare" % label)
	_check(gap.length() > _lady.chase_start_range + 2.0, "%s: from %.1f m, too far to start a chase" % [label, gap.length()])
	_check((-_lady.global_basis.z).dot(gap.normalized()) > 0.95, "%s: she faces the player" % label)
	print("     %s corner %s" % [label, _lady.global_position])
	await _picture(label)
	# Stared back at, she leaves for another corner.
	var spot := _lady.global_position
	_look_at_her()
	await _ticks(60 * 5)
	_check(_lady.global_position.distance_to(spot) > 0.5, "%s: she leaves when stared at" % label)


func _test_lamps() -> void:
	var atmosphere: Node = _city.get_node("TownAtmosphere")
	var lamp: SpotLight3D = atmosphere._steady_lamps[0]
	var far: SpotLight3D = atmosphere._steady_lamps[-1]
	_lady.set_physics_process(false)
	_lady.global_position = lamp.global_position * Vector3(1, 0, 1)
	var dips := [0, 0]
	for tick in 90:
		await process_frame
		dips[0] += int(lamp.light_energy < 3.0)
		dips[1] += int(far.light_energy < 3.0)
	_check(dips[0] > 10 and dips[1] == 0, "lamps stutter only around her %s" % [dips])
	_lady.set_physics_process(true)


func _count_steps() -> Callable:
	var audio := get_first_node_in_group(&"world_audio")
	var heard := [0]
	audio.child_entered_tree.connect(func(source):
		await process_frame
		if is_instance_valid(source) and source.stream == STEP:
			heard[0] += 1)
	return func() -> int: return heard[0]


func _look_at_her() -> void:
	var gap: Vector3 = _lady.global_position + Vector3.UP * 1.2 - _player.camera.global_position
	_player.rotation.y = atan2(-gap.x, -gap.z)
	_player.head.rotation.x = 0.0


func _picture(label: String) -> void:
	if _shots.is_empty():
		return
	_look_at_her()
	await _ticks(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join("%s_player.png" % label))
	var camera := Camera3D.new()
	camera.fov = 40.0
	_city.add_child(camera)
	camera.look_at_from_position(_lady.global_position - _lady.global_basis.z * 3.2 + Vector3.UP * 1.4, _lady.global_position + Vector3.UP)
	var fill := OmniLight3D.new()
	fill.omni_range = 7.0
	camera.add_child(fill)
	camera.make_current()
	await _ticks(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join("%s_close.png" % label))
	_player.camera.make_current()
	camera.queue_free()


func _place(point: Vector3) -> void:
	_player.global_position = point
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	await _ticks(20)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(value: bool, message: String) -> void:
	print("%s %s" % ["  ok" if value else "FAIL", message])
	if not value:
		_failures += 1
