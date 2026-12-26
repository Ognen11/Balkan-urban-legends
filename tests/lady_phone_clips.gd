extends SceneTree
## The videos that follow the first one in the Dancing Lady chapter: when they arrive, that they never
## come or go on playing while she is near, what is filmed, and that nothing is left behind afterwards.
## Run: godot --windowed --script res://tests/lady_phone_clips.gd [-- <picture folder>]
## A film of it: add --fixed-fps 60 --resolution 1280x720 --write-movie clips.avi, and "-- film".

const ROAD := Vector3(-26.3, 1.12, 40.0)
const FAR_AWAY := Vector3(60.0, 0.3, -60.0)

var _failures := 0
var _pictures := ""
var _city: Node3D
var _player: CharacterBody3D
var _phone: Node3D
var _lady: CharacterBody3D
var _clips: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var filming := arguments.size() > 0 and arguments[0] == "film"
	if arguments.size() > 0 and not filming:
		_pictures = arguments[0]
		DirAccess.make_dir_recursive_absolute(_pictures)
	var inventory: Node = root.get_node("AdventureInventory")
	var directory := "user://lady_phone_clips_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", "res://SerbianDancingLady.tscn") == OK, "a campaign opens in the city")
	await scene_changed
	_city = current_scene
	_player = _city._player
	_phone = _player.held_phone
	_lady = _city.get_node("CharacterBody3D")
	_clips = _city.get_node("PhoneClips")
	for total: int in [6, 8, 10, 12]:
		var steps := []
		for broken in range(1, total + 1):
			if _clips.arrived(broken, total) > _clips.arrived(broken - 1, total):
				steps.append(broken)
		_check(steps == [1, total / 2, total - 1], "%d gramophones: videos after %s" % [total, steps])
	_city.get_node("ChapterOpening/PhoneVideoCutscene").skip()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_stand(ROAD)
	_city.get_node("ChapterOpening")._release_lady()
	_lady.set_physics_process(false)
	_send_her(FAR_AWAY)
	await create_timer(0.5).timeout
	_check(_videos() == [0], "only the first video is on the phone")
	if filming:
		await _film()
	else:
		await _test_arrival()
		await _test_near()
		await _test_watching()
		await _test_her_dance_ends()
		await _test_folding()
	inventory.close_campaign()
	for folder in [directory.path_join("campaigns"), directory]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	print("Phone clips finished with %d failures." % _failures)
	quit(1 if _failures else 0)


func _test_arrival() -> void:
	_break(1)
	await create_timer(0.3).timeout
	_check(_clips._coming.has(1) and _videos() == [0], "the first gramophone sends one, but not at once")
	_send_her(_player.global_position + Vector3(10.0, -1.0, 0.0))
	_clips._coming[1] = 0.0
	await create_timer(0.4).timeout
	_check(_videos() == [0], "it waits while she is near")
	_send_her(FAR_AWAY)
	await create_timer(0.3).timeout
	_check(_videos() == [1, 0], "it arrives once she is gone")
	_break(1)
	await process_frame
	_check(_clips._coming.is_empty(), "the second gramophone sends nothing")
	_break(1)
	_hurry()
	await create_timer(0.3).timeout
	_break(2)
	_hurry()
	await create_timer(0.3).timeout
	_check(_videos() == [3, 2, 1, 0], "the third and the fifth send the others")


func _test_near() -> void:
	await _take_out()
	await _shot("home")
	_phone.screen.show_page(_phone.screen.Page.VIDEOS)
	await _shot("list")
	_send_her(_player.global_position + Vector3(10.0, -1.0, 0.0))
	_clips.play(1)
	_check(_clips._playing == -1 and _phone.screen.notice == "No signal.", "nothing plays while she is near")
	_send_her(FAR_AWAY)
	_clips.play(1)
	await create_timer(1.0).timeout
	_check(_clips._playing == 1, "it plays when she is gone")
	_check(_player.is_gameplay_input_available(), "the player can walk while watching")
	_send_her(_player.global_position + Vector3(10.0, -1.0, 0.0))
	await create_timer(0.3).timeout
	_check(_clips._static_left > 0.0, "it breaks up when she comes near")
	await create_timer(1.3).timeout
	_check(_clips._playing == -1 and not _seen(1), "and it still counts as new")
	_send_her(FAR_AWAY)


func _test_watching() -> void:
	var before := _count_nodes()
	var bones: Array = _bones()
	for number: int in [1, 2, 3]:
		_clips.play(number)
		_check(_clips._playing == number, "video %d plays" % number)
		var eye: Vector3 = _clips._camera._eye
		if number < 3:
			var wanted: float = _clips._camera.DISTANCE[number - 1]
			_check(absf(eye.distance_to(_player.global_position) - wanted) < wanted * 0.35, "it is filmed from %.1f m" % eye.distance_to(_player.global_position))
		for at: float in [1.0, 5.6, 7.4, 8.1]:
			await _until(func() -> bool: return _clips._time >= at, 9.0)
			await _shot("video_%d_%.1f" % [number, at])
		if number == 3:
			var back: Vector3 = _clips._camera._eye - _player.head.global_position
			_check(back.dot(_player.global_basis.z) > 0.5 and back.length() < 1.6, "the last is filmed right behind the player (%.1f m)" % back.length())
			_check(_clips._camera._lady.visible, "her hand comes in at the end")
		await _until(func() -> bool: return _clips._playing < 0, 4.0)
		_check(_seen(number), "it counts as watched")
	await create_timer(0.3).timeout
	_check(_count_nodes() == before, "nothing is left in the level")
	_check(_bones() == bones, "the player's body stands as it did")
	_check(_player.camera.cull_mask & _clips._camera.LAYER == 0, "the player cannot see what is only in the videos")


## The videos film a copy of her that shares its clips with the real one.
func _test_her_dance_ends() -> void:
	_lady._hunt(_player)
	_lady.set_stage(0, 6)
	_lady._start_dance(Vector3.FORWARD, false)
	_lady.animation_player.speed_scale = 10.0
	await create_timer(2.0).timeout
	_check(_lady._state == _lady.State.PATROL, "her own dance still ends after the videos")
	await _take_out()  # her dance puts the phone away


func _test_folding() -> void:
	_clips.play(2)
	await create_timer(0.5).timeout
	_phone.put_away()
	await create_timer(1.0).timeout
	_check(_clips._playing == -1 and not _phone.visible and is_zero_approx(_phone.presented_zoom), "folding the phone stops it")
	_player.take_damage(1000)
	await create_timer(0.2).timeout
	_clips._coming[3] = 0.0
	await create_timer(0.3).timeout
	_check(_videos().size() == 4, "nobody writes to the dead")


## What a player sees: each message comes in, the phone goes up, and the video plays.
func _film() -> void:
	var places := [ROAD, Vector3(40.0, 1.3, -20.0), Vector3(-26.3, 1.12, 48.6)]
	var broken := [1, 2, 2]
	for index in 3:
		_stand(places[index])
		_player.rotation.y = [0.0, 1.2, PI][index]
		_player.head.rotation.x = 0.0
		await create_timer(0.8).timeout
		_break(broken[index])
		_hurry()
		await create_timer(1.6).timeout
		_phone.take_out()
		var look := create_tween()
		look.tween_property(_player.head, "rotation:x", -0.62, 0.8).set_trans(Tween.TRANS_SINE)
		await create_timer(1.2).timeout
		if _phone.screen.page == _phone.screen.Page.HOME:  # it opens on the page it was folded on
			await _point_at(Vector2(302, 330))
			_phone.screen.click()
			await create_timer(0.5).timeout
		await _point_at(Vector2(180, 115))
		await create_timer(0.3).timeout
		_phone.screen.click()
		await _until(func() -> bool: return _clips._playing < 0, 14.0)
		if index == 2:
			await create_timer(0.3).timeout
			_phone.put_away()
			var turn := create_tween().set_parallel()
			turn.tween_property(_player, "rotation:y", _player.rotation.y + PI, 0.7).set_trans(Tween.TRANS_SINE)
			turn.tween_property(_player.head, "rotation:x", 0.0, 0.6)
			await create_timer(2.2).timeout
		else:
			await create_timer(0.8).timeout
			_phone.put_away()
			await create_timer(0.5).timeout


func _point_at(point: Vector2) -> void:
	var screen: Control = _phone.screen
	var move := create_tween()
	move.tween_method(func(at: Vector2) -> void: screen.move_cursor(at - screen.cursor), screen.cursor, point, 0.45).set_trans(Tween.TRANS_SINE)
	await move.finished


func _take_out() -> void:
	_phone.take_out()
	_player.head.rotation.x = -0.62
	await create_timer(1.5).timeout


func _stand(place: Vector3) -> void:
	_player.global_position = place
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


func _send_her(place: Vector3) -> void:
	_lady.visible = true
	_lady.global_position = place
	_lady.reset_physics_interpolation()


func _break(count: int) -> void:
	for gramophone: Node in get_nodes_in_group(&"gramophone"):
		if count > 0 and not gramophone.broken:
			gramophone.break_apart(false)
			count -= 1


func _hurry() -> void:
	for number: int in _clips._coming:
		_clips._coming[number] = 0.0


func _videos() -> Array:
	return _phone.screen.videos.map(func(video: Dictionary) -> int: return video["id"])


func _seen(number: int) -> bool:
	return _phone.screen.videos.any(func(video: Dictionary) -> bool: return video["id"] == number and video["seen"])


func _count_nodes() -> int:
	return _city.get_child_count() + _player.get_child_count() + _player.caretaker.get_child_count() + _clips._camera.get_child_count()


func _bones() -> Array:
	var skeleton: Skeleton3D = _player.caretaker.skeleton
	return ["head", "neck01", "upperarm01.L", "lowerarm01.L", "wrist.L"].map(func(bone: String) -> Vector3:
		return skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin.snappedf(0.02))


func _until(condition: Callable, patience: float) -> void:
	while patience > 0.0 and not condition.call():
		await process_frame
		patience -= root.get_process_delta_time()


func _shot(title: String) -> void:
	if _pictures.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_pictures.path_join(title + ".png"))


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		_failures += 1
