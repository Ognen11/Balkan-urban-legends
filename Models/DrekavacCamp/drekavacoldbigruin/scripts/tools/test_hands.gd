extends SceneTree
## Diagnostic: loads the Drekavac level, equips flashlight + cross and captures first-person views and the map.

var out_dir := "C:/Games/Balkan_Urban_Legends/tmp/palace_ruins_work/hands/"
var player: CharacterBody3D
var inv: Node


func _initialize() -> void:
	run.call_deferred()


func secs(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func snap(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_jpg(out_dir + name + ".jpg", 0.9)
	print("SNAP ", name)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	inv = root.get_node("AdventureInventory")
	change_scene_to_file("res://Drekavac.tscn")
	await scene_changed
	await secs(3.0)
	var scene := current_scene
	var creature := scene.get_node_or_null("DrekavacCreature")
	if creature:
		creature.process_mode = Node.PROCESS_MODE_DISABLED
		creature.visible = false
	player = get_first_node_in_group("player") as CharacterBody3D
	var tod := scene.get_node_or_null("Sky3D/TimeOfDay")
	if tod and OS.get_environment("HANDS_NIGHT") == "":
		tod.set("current_time", 10.5)
	player.camera.make_current()
	# stand in the shade of the palace gate, facing the courtyard
	var palace := scene.get_node_or_null("PalaceRuins") as Node3D
	if palace:
		player.global_position = palace.to_global(Vector3(0, 0.2, 30.0))
		player.rotation.y = palace.global_rotation.y
		player.velocity = Vector3.ZERO
	inv.take(&"flashlight", "Flashlight")
	inv.take(&"drekavac_cross", "Metal Cross")
	inv.take(&"drekavac_world_map", "World Map")
	await secs(0.5)
	var light = player.flashlight
	light.cycle_mode()
	await secs(1.2)
	await snap("01_flashlight_only")
	player.use_inventory_slot(inv.find(&"drekavac_cross"))
	await secs(1.5)
	await snap("02_flashlight_and_cross")
	player.get_node("Head").rotation.x = -0.35
	await secs(0.8)
	await snap("03_both_hands_look_down")
	player.get_node("Head").rotation.x = 0.0
	light.switch_off()
	await secs(1.6)
	await snap("04_cross_only")
	player.get_node("Head").rotation.x = 0.45
	await secs(0.8)
	await snap("05_cross_only_look_up")
	player.get_node("Head").rotation.x = 0.0
	light.cycle_mode()
	await secs(1.4)
	await snap("06_flashlight_back_on")
	player.inventory_menu.open_world_map()
	await secs(0.6)
	await snap("07_world_map")
	player.inventory_menu.close()
	await secs(0.3)
	var settings: Node = null
	for child in player.get_children():
		if child.has_method("open_settings"):
			settings = child
	if settings:
		settings.open_pause()
		settings.open_settings()
		for tab in [1, 2, 4]:
			settings._select_category(tab)
			await secs(0.4)
			await snap("08_settings_tab_%d" % tab)
			if tab == 2:
				for sc in settings.find_children("*", "ScrollContainer", true, false):
					if sc.is_visible_in_tree():
						sc.scroll_vertical = 2000
				await secs(0.3)
				await snap("08_settings_tab_2_bottom")
	print("DONE")
	quit()
