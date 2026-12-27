extends SceneTree
## Rakija and cigarettes: how many each party finds, that they rest on something and can be reached,
## and what they do. Run: godot --headless --path . -s res://tests/supplies.gd [-- <level name>]

const Placing := preload("res://Items/Supplies/place_supplies.gd")
const EYE_HEIGHTS: Array[float] = [0.35, 0.8, 1.3]
const PACKS: Array[int] = [3, 4, 5, 6]
const BOTTLES: Array[int] = [2, 3, 4, 5]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://supplies_test_%d" % Time.get_ticks_usec()
	var only := OS.get_cmdline_user_args()
	for title: String in Placing.LEVELS:
		if only.is_empty() or title in only:
			await _check_level(title)
			if title == "baba_roga":
				await _check_witch()
	await _check_use()
	print("Supplies finished with %d failures." % failures)
	quit(1 if failures else 0)


func _check_level(title: String) -> void:
	var party := root.get_node("Party")
	party.chapter_player_count = 4
	change_scene_to_file(Placing.LEVELS[title][0])
	for i in 40:
		await physics_frame
	var level := current_scene
	for searched in level.find_children("*", "StaticBody3D", true, false):
		if searched.get("bottle_path"):
			searched._set_open(false)
	await physics_frame
	await physics_frame
	var supplies := get_nodes_in_group(&"pickup").filter(func(pickup: Node) -> bool:
		return pickup.get("item_id") in [&"rakija", &"cigarette_box"])
	for players in range(1, 5):
		party.chapter_player_count = players
		var found := {&"rakija": 0, &"cigarette_box": 0}
		for pickup in supplies:
			pickup._set_collected(false)
			if pickup.visible and pickup.collision_layer == 128:
				found[pickup.item_id] += 1
		_check(found[&"cigarette_box"] == PACKS[players - 1] and found[&"rakija"] == BOTTLES[players - 1],
			"%s, %d players: %d packs and %d bottles" % [title, players, found[&"cigarette_box"], found[&"rakija"]])
	await physics_frame
	await physics_frame
	for pickup: Area3D in supplies:
		_check(_reachable(pickup), "%s: %s can be picked up" % [title, pickup.name])
	for place: Array in Placing.LEVELS[title][1]:
		var pickup: Node3D = level.get_node("Supplies/" + place[0])
		var ground := Placing.surface_under(level, pickup.global_position + Vector3.UP * 0.1)
		_check(absf(pickup.global_position.y - ground.y) < 0.04, "%s: %s rests on something" % [title, pickup.name])
	party.chapter_player_count = 0


## Taking the potion from the bedroom shelf, blinding her with it and winning her eye.
func _check_witch() -> void:
	var level := current_scene
	var inventory := root.get_node("AdventureInventory")
	var potion: Area3D = level.get_node("Supplies/BlindingDespair")
	_check(_reachable(potion), "the potion can be picked up")
	var player: CharacterBody3D = get_first_node_in_group(&"player")
	var witch: CharacterBody3D = get_first_node_in_group(&"baba_roga")
	var photo := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGB8))
	inventory.take(inventory.PHOTO_QUEST, "Photo", "", null, photo)
	inventory.complete_quest(inventory.PHOTO_QUEST)
	_check(potion.collect(player), "the potion goes into the bag")
	witch.global_position = player.global_position - player.global_basis.z * 3.0
	player.look_at(witch.global_position * Vector3(1, 0, 1) + player.global_position * Vector3.UP)
	player.use_inventory_slot(inventory.find(&"blinding_despair"))
	player.head.rotation.x = 0.0
	player._throw_equipped_potion()
	for i in 90:
		await physics_frame
	_check(witch.state == witch.State.BLINDED, "a thrown potion blinds her")
	inventory.has_flashlight = true
	player.flashlight.recharge()
	player.flashlight._set_mode(player.flashlight.Mode.HIGH)
	for i in 420:
		player.flashlight.look_at(witch.global_position + Vector3.UP * 1.2)
		await physics_frame
	_check(inventory.baba_roga_defeated, "the high beam then defeats her")
	_check(witch.get_parent().has_node("BabaRogasEye"), "she drops her eye")


## Whether someone standing or crouching around it can aim at it, with the same ray the game uses.
func _reachable(pickup: Area3D) -> bool:
	var at: Vector3 = pickup.get_node(^"Reach").global_position if pickup.has_node(^"Reach") else pickup.global_position
	var space := pickup.get_world_3d().direct_space_state
	for up in EYE_HEIGHTS:
		for step in 32:
			var from := at + Vector3(0.9 if step < 16 else 1.4, 0, 0).rotated(Vector3.UP, TAU * step / 16) + Vector3.UP * up
			var ray := PhysicsRayQueryParameters3D.create(from, at, 129)
			ray.collide_with_areas = true
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and hit.collider == pickup:
				return true
	return false


func _check_use() -> void:
	if current_scene:
		unload_current_scene()
	await process_frame
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var player: CharacterBody3D = load("res://player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	await process_frame
	var inventory := root.get_node("AdventureInventory")
	inventory.take(&"rakija", "Rakija")
	var slot: int = inventory.find(&"rakija")
	player.use_inventory_slot(slot)
	player.health = player.MAX_HEALTH
	player.mental_health = 100.0
	player.use_held_item()
	await create_timer(0.3).timeout
	_check(not player._drinking and inventory.find(&"rakija") == slot, "someone who is fine keeps the bottle")
	player.health = 10
	player.mental_health = 5.0
	player.use_held_item()
	await create_timer(2.6).timeout
	_check(player.health == player.MAX_HEALTH and player.mental_health == 100.0, "rakija restores all health and sanity")
	_check(inventory.find(&"rakija") == -1, "the bottle is used up")
	inventory.take(&"cigarette_box", "Cigarettes")
	slot = inventory.find(&"cigarette_box")
	inventory.slots[slot].count = 1
	player.mental_health = 40.0
	player.emotes.smoke_from_slot(slot)
	await player.emotes.sequence.finished
	await process_frame
	_check(is_equal_approx(player.mental_health, 45.0), "a cigarette gives back 5 sanity")
	_check(inventory.find(&"cigarette_box") == -1, "a finished pack is gone for good")


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
