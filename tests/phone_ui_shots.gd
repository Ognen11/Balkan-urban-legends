extends SceneTree
## Saves a picture of every page of the flip phone's display.
## Run: godot --windowed --resolution 320x240 --script res://tests/phone_ui_shots.gd -- <output dir>

const Screen := preload("res://Models/Phone/phone_screen.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory: String = OS.get_cmdline_user_args()[0]
	var view := SubViewport.new()
	view.size = Vector2i(360, 480)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var screen := Screen.new()
	view.add_child(screen)
	screen.sanity = 72.0
	screen.set_task("Offerings found: 2/4", 0.5, "Hint: She keeps her jars down in the cellar", "")
	screen.add_finished("Open the chest", "You")
	screen.add_finished("Find a lighter near a campsite", "Player 2")
	screen.contacts = [{"id": 2, "name": "Player 2", "state": ""}, {"id": 3, "name": "Player 3", "state": "far"}, {"id": 4, "name": "Player 4", "state": "dead"}] as Array[Dictionary]
	screen.other_name = "Player 3"
	var shots := {"home": [Screen.Page.HOME, Vector2(100, 330)], "tasks": [Screen.Page.TASKS, Vector2(200, 380)],
		"calls": [Screen.Page.CALLS, Vector2(190, 200)], "dialing": [Screen.Page.DIALING, Vector2(250, 395)],
		"incoming": [Screen.Page.INCOMING, Vector2(110, 395)], "talking": [Screen.Page.TALKING, Vector2(300, 250)]}
	for title: String in shots:
		screen.show_page(shots[title][0])
		if title == "talking":
			screen.call_seconds = 47.0
		await _save(view, directory.path_join("ui_%s.png" % title), screen, shots[title][1])
	screen.sanity = 41.0
	screen.show_page(Screen.Page.CALLS)
	await _save(view, directory.path_join("ui_shaken.png"), screen, Vector2(190, 200))
	quit()


func _save(view: SubViewport, path: String, screen: Control, cursor: Vector2) -> void:
	await process_frame
	screen.queue_redraw()
	await process_frame
	screen.move_cursor(cursor - screen.cursor)
	for _frame in 3:
		await process_frame
	view.get_texture().get_image().save_png(path)
