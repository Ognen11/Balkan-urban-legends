extends SceneTree
## The video message that opens the Dancing Lady chapter: it holds the player, plays to its static, and
## gives everything back. Then Enter skips it, and a retry does not play it again.
## Run: godot --windowed --script res://tests/lady_phone_video.gd [-- <picture folder>]
## A film of it: add --fixed-fps 60 --resolution 1280x720 --write-movie phone_video.avi, and "-- film".

const LADY := "res://SerbianDancingLady.tscn"

var _failures := 0
var _pictures := ""
var _inventory: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var filming := arguments.size() > 0 and arguments[0] == "film"
	if arguments.size() > 0 and not filming:
		_pictures = arguments[0]
	_inventory = root.get_node("AdventureInventory")
	var directory := "user://lady_phone_video_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	_inventory._checkpoint_store.directory = directory
	_check(_inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the city")
	await scene_changed
	var city := current_scene
	var player: CharacterBody3D = city._player
	var phone: Node3D = player.held_phone
	var lady: CharacterBody3D = city.get_node("CharacterBody3D")
	var video: Node = city.get_node_or_null("ChapterOpening/PhoneVideoCutscene")
	_check(video != null and phone.presenting, "the chapter opens with the video message")
	_check(not city.has_node("ElectricalWarningBox"), "the electrical box is gone")
	if not video:
		quit(1)
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var fov: float = player.camera.fov
	var watched: WeakRef = weakref(video)
	await _until(func() -> bool: return player.is_on_floor(), 2.0)
	var start := player.global_position
	Input.action_press(&"move_forward")
	_check(not player.is_gameplay_input_available(), "the player cannot act during it")
	await _at(video, 2.7)
	await _shot("1_phone_out")
	await _at(video, 3.9)
	await _shot("2_message")
	_check(phone.screen.page == phone.screen.Page.MESSAGE and phone.reading > 0.9, "the message is held up to read")
	await _at(video, 6.5)
	await _shot("3_dancing")
	_check(not player.get_node("HealthHUD").visible, "the HUD is hidden")
	_check(video._video != null and video._video.is_playing(), "the video plays")
	_check(player.camera.fov < 36.0, "the view closes in on it (%.1f)" % player.camera.fov)
	await _until(func() -> bool: return video._video.position_in_video() > 7.0, 12.0)
	await _shot("4_turned")
	await _until(func() -> bool: return video._video.position_in_video() > 9.05, 6.0)
	await _shot("5_chasing")
	await _until(func() -> bool: return video._static_since >= 0.0, 6.0)
	_check(video._video.noise == 1.0 and video._hiss.playing, "it ends in static")
	_check(absf(video._static_since - video.PLAY - video.VIDEO_LENGTH) < 0.8, "the whole video was seen (%.2f s)" % (video._static_since - video.PLAY))
	await create_timer(0.5).timeout
	await _shot("6_static")
	Input.action_release(&"move_forward")
	_check(player.global_position.distance_to(start) < 0.1, "the player stood still")
	_check(lady.scripted and lady.visible, "she waits at the crossing")
	await _until(func() -> bool: return not watched.get_ref() and not phone.is_raised(), 6.0)
	_check(not phone.presenting and phone.screen.page == phone.screen.Page.HOME, "the phone is the player's again")
	_check(is_equal_approx(player.camera.fov, fov), "the field of view is unchanged afterwards")
	_check(player.get_node("HealthHUD").visible == player.get_node("SettingsMenu").values.hud, "the HUD is back")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_check(player.is_gameplay_input_available(), "the player can act again")
	await _shot("7_after")
	if filming:
		await create_timer(1.5).timeout
	else:
		await _test_retry_and_skip(player)
	_inventory.close_campaign()
	for folder in [directory.path_join("campaigns"), directory]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	print("Phone video finished with %d failures." % _failures)
	quit(1 if _failures else 0)


func _test_retry_and_skip(player: CharacterBody3D) -> void:
	player.take_damage(1000)
	player._retry_level()
	await scene_changed
	_check(not current_scene.has_node("ChapterOpening/PhoneVideoCutscene"), "a retry does not play it again")
	await create_timer(0.5).timeout
	_inventory.close_campaign()
	_check(_inventory.open_solo_campaign("", LADY) == OK, "a new campaign opens")
	await scene_changed
	var video: Node = current_scene.get_node_or_null("ChapterOpening/PhoneVideoCutscene")
	var phone: Node3D = current_scene._player.held_phone
	_check(video != null, "a new campaign plays it")
	if not video:
		return
	var watched: WeakRef = weakref(video)
	await _at(video, 5.5)
	var enter := InputEventAction.new()
	enter.action = &"ui_accept"
	enter.pressed = true
	Input.parse_input_event(enter)
	await _until(func() -> bool: return not watched.get_ref() and not phone.is_raised(), 3.0)
	_check(not is_instance_valid(video) and not phone.presenting and not phone.visible, "Enter skips it")


func _at(video: Node, time: float) -> void:
	var watched: WeakRef = weakref(video)
	await _until(func() -> bool: return not watched.get_ref() or watched.get_ref().elapsed >= time, time + 5.0)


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
