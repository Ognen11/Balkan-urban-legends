extends SceneTree
## The player holds one thing at a time, and the Baba Roga chest holds only the flashlight.
## Run: godot --headless --script res://tests/hands_one_item.gd

const BABA := "res://baba_roga.tscn"

var _failures := 0
var _inventory: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_inventory = root.get_node("AdventureInventory")
	var directory := "user://hands_one_item_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	_inventory._checkpoint_store.directory = directory
	_check(_inventory.open_solo_campaign("", BABA) == OK, "a campaign opens in the Baba Roga chapter")
	await scene_changed
	await _ticks(12)
	var level := current_scene
	var player: CharacterBody3D = level.player
	var chest: Node3D = level.get_node("SummitChest")

	# The chest: only the flashlight, no task scroll.
	_check(not chest.has_node("Scroll"), "the chest has no scroll in it")
	_check(not player.has_node("Head/Camera3D/HeldFieldScroll"), "the player has no held scroll")
	_check(not player.has_inventory_item(&"flashlight"), "the chapter starts without a flashlight")
	chest.interact(player)
	_check(player.has_inventory_item(&"flashlight"), "the chest gives the flashlight")
	_check(_inventory.find(&"field_scroll") < 0, "and no scroll")
	_check(chest.interaction_prompt("E") == "The chest is empty", "the chest is empty after")

	# One thing in hand.
	_inventory.take(&"sledgehammer", "Sledgehammer")
	_inventory.take(&"blinding_despair", "Blinding Despair")
	var hammer: int = _inventory.find(&"sledgehammer")
	var potion: int = _inventory.find(&"blinding_despair")
	var light = player.flashlight
	light.cycle_mode()
	await _ticks(40)
	_check(player.item_in_hands() == &"flashlight", "the flashlight is in hand")
	player.use_inventory_slot(hammer)
	_check(light.mode == 0 and _inventory.equipped_slot == hammer, "equipping the hammer switches the flashlight off")
	_check(player.item_in_hands() == &"sledgehammer", "the hammer is in hand")
	_check(not player.hammer_pivot.visible, "the hammer waits for the flashlight to lower")
	await _ticks(60)
	_check(player.hammer_pivot.visible, "then the hammer comes up")
	player.use_inventory_slot(potion)
	await _ticks(2)
	_check(_inventory.equipped_slot == potion and not player.hammer_pivot.visible and player.potion_in_hand.visible,
		"switching to the potion puts the hammer away")
	light.cycle_mode()
	await _ticks(2)
	_check(_inventory.equipped_slot == -1 and not player.potion_in_hand.visible and player.item_in_hands() == &"flashlight",
		"taking out the flashlight puts the potion away")
	player.held_phone.take_out()
	_check(light.mode == 0 and player.item_in_hands() == &"phone", "taking out the phone switches the flashlight off")
	player.held_phone.put_away(true)
	player.use_inventory_slot(hammer)
	player.set_camcorder_active(true)
	_check(_inventory.equipped_slot == -1 and player.item_in_hands() == &"camcorder", "raising the camcorder puts the hammer away")
	player.set_camcorder_active(false)

	# The Drekavac exception: the cross in the right hand and the flashlight in the left.
	_inventory.take(&"drekavac_cross", "Metal Cross")
	var cross: int = _inventory.find(&"drekavac_cross")
	light.cycle_mode()
	await _ticks(10)
	player.use_inventory_slot(cross)
	await _ticks(10)
	_check(light.mode != 0 and _inventory.equipped_slot == cross and player.has_raised_drekavac_cross(),
		"the cross comes up without putting the flashlight away")
	_check(player.caretaker.cross_side == ".R" and player.caretaker.flashlight_side == ".L",
		"the cross is in the right hand and the flashlight in the left")
	light.switch_off()
	light.cycle_mode()
	await _ticks(10)
	_check(_inventory.equipped_slot == cross and player.has_raised_drekavac_cross(), "turning the flashlight on keeps the cross up")
	player.use_inventory_slot(cross)
	await _ticks(10)
	_check(player.caretaker.flashlight_side == ".R" and light.mode != 0, "lowering the cross moves the flashlight back to the right hand")
	player.use_inventory_slot(hammer)
	_check(light.mode == 0, "other items still put the flashlight away")

	# The thumbs up keeps the wrist straight.
	light.switch_off()
	var emotes: Node3D = player.emotes
	emotes.play_gesture(&"like")
	await _ticks(45)
	var forearm: int = emotes.skeleton.find_bone("Forearm")
	var bend: float = emotes.skeleton.get_bone_pose_rotation(forearm).angle_to(emotes.skeleton.get_bone_rest(forearm).basis.get_rotation_quaternion())
	_check(emotes.hand.visible and bend < 0.02, "the thumbs up arm has no bend at the wrist")

	# Old saves that still carry the scroll lose it on load.
	var snapshot: Dictionary = _inventory.checkpoint.duplicate(true)
	snapshot["slots"][4] = {"id": &"field_scroll", "name": "Buried Scroll", "key": "", "count": 1}
	_inventory.checkpoint = snapshot
	_inventory.restore_checkpoint()
	_check(_inventory.find(&"field_scroll") < 0, "an old save drops the task scroll")

	for folder in [directory.path_join("campaigns"), directory]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	print("Hands, one item: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
