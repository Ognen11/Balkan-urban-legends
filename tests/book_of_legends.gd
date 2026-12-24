extends SceneTree
## The book that opens the game: it holds the player, plays through, fades into the view they start with and
## gives everything back. Then a retry does not play it, and Enter skips it.
## Run: godot --windowed --script res://tests/book_of_legends.gd [-- <picture folder>]

const BABA := "res://baba_roga.tscn"
const BOOK := ^"BookOfLegendsCutscene"

var _failures := 0
var _pictures := ""
var _inventory: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() > 0:
		_pictures = arguments[0]
	_inventory = root.get_node("AdventureInventory")
	var subtitles := root.get_node("Subtitles")
	var directory := "user://book_of_legends_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	_inventory._checkpoint_store.directory = directory
	_check(_inventory.open_solo_campaign("", BABA) == OK, "a campaign opens in the Baba Roga chapter")
	await scene_changed
	var player: CharacterBody3D = current_scene.player
	var book: Node = current_scene.get_node_or_null(BOOK)
	_check(book != null, "the game opens with the book")
	if not book:
		quit(1)
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var watched: WeakRef = weakref(book)
	await _until(func() -> bool: return player.is_on_floor(), 2.0)
	var start := player.global_position
	Input.action_press(&"move_forward")
	_check(not player.is_gameplay_input_available(), "the player cannot act during it")
	for moment: Array in [[1.8, "1_closed"], [11.5, "2_baba_roga"], [16.5, "3_drekavac"], [23.0, "4_karakondzula"], [29.0, "5_dancing_lady"], [33.0, "6_you"], [39.0, "7_eyes"], [40.4, "8_into_the_game"]]:
		await _at(book, moment[0])
		await _shot(moment[1])
		if moment[0] == 11.5:
			_check(book._film.is_playing() and not player.get_node("HealthHUD").visible, "the film plays and the HUD is hidden")
	_check(book._page.modulate.a > 0.0 and book._page.modulate.a < 1.0, "the game shows through the last drawing")
	Input.action_release(&"move_forward")
	_check(player.global_position.distance_to(start) < 0.1, "the player stood still")
	await _until(func() -> bool: return not watched.get_ref(), 6.0)
	_check(not player.held_phone.presenting, "the book is gone")
	_check(player.get_node("HealthHUD").visible == player.get_node("SettingsMenu").values.hud, "the HUD is back")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_check(player.is_gameplay_input_available(), "the player can act again")
	await _shot("9_after")
	await _until(func() -> bool: return subtitles._panel.visible, 4.0)
	_check(subtitles._label.text.contains("Baba Roga"), "then Baba Roga speaks")
	await _test_retry_and_skip(player)
	_inventory.close_campaign()
	for folder in [directory.path_join("campaigns"), directory]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	print("Book of legends finished with %d failures." % _failures)
	quit(1 if _failures else 0)


func _test_retry_and_skip(player: CharacterBody3D) -> void:
	player.take_damage(1000)
	player._retry_level()
	await scene_changed
	_check(not current_scene.has_node(BOOK), "a retry does not play it again")
	await create_timer(0.5).timeout
	_inventory.close_campaign()
	_check(_inventory.open_solo_campaign("", BABA) == OK, "a new campaign opens")
	await scene_changed
	var book: Node = current_scene.get_node_or_null(BOOK)
	_check(book != null, "a new campaign plays it")
	if not book:
		return
	var watched: WeakRef = weakref(book)
	await _at(book, 4.0)
	var enter := InputEventAction.new()
	enter.action = &"ui_accept"
	enter.pressed = true
	Input.parse_input_event(enter)
	await _until(func() -> bool: return not watched.get_ref(), 3.0)
	_check(not is_instance_valid(book) and not current_scene.player.held_phone.presenting, "Enter skips it")


func _at(book: Node, time: float) -> void:
	var watched: WeakRef = weakref(book)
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
