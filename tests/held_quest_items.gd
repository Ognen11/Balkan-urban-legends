extends SceneTree
## Every quest item can be held in the hand with its number key, one at a time.
## Run: godot --headless --script res://tests/held_quest_items.gd

const HeldItems := preload("res://Models/Player/held_items.gd")
const Fit := preload("res://Models/Player/Emotes/hand_fit.gd")
const Relay := preload("res://Multiplayer/party_relay.gd")
const QUEST_ITEMS := {
	&"salt_jar": "Salt", &"lighter": "Lighter", &"cake_note": "Birthday Card", &"baba_roga_photo": "Photo of Baba Roga",
	&"house_key": "House Key", &"baba_roga_eye": "Baba Roga's Eye", &"drekavac_blood": "Blood of a Dead Drekavac",
	&"drekavac_world_map": "World Map", &"patient_list": "Patient list", &"rakija": "Rakija bottle",
	&"family_pipe": "Pipe", &"red_scarf": "Red scarf", &"wooden_horse": "Wooden horse", &"church_bell": "Bell",
}

var _failures := 0
var _inventory: Node
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_inventory = root.get_node("AdventureInventory")
	_inventory._checkpoint_store.directory = "user://held_items_%d" % OS.get_process_id()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20, 1, 20)
	ground.add_child(shape)
	ground.position.y = -0.5
	world.add_child(ground)
	_player = load("res://player.tscn").instantiate()
	world.add_child(_player)
	_player.position.y = 1.1
	await _ticks(20)
	var photo := ImageTexture.create_from_image(Image.create(32, 18, false, Image.FORMAT_RGB8))
	var arm: MeshInstance3D = _player.caretaker.skeleton.get_node("RightArm")

	for item: StringName in QUEST_ITEMS:
		_inventory.take(item, QUEST_ITEMS[item], "", null, photo if item == &"baba_roga_photo" else null)
		_player.use_inventory_slot(_inventory.find(item))
		await _ticks(3)
		var held: Node3D = _player.caretaker.held_item_node()
		_check(_player.item_in_hands() == item and held != null and held.is_visible_in_tree(), "%s is taken in hand" % item)
		if not held:
			_inventory.consume(_inventory.find(item))
			continue
		var wrist: Vector3 = _player.caretaker.skeleton.to_global(_player.caretaker.skeleton.get_bone_global_pose(_player.caretaker.wrist).origin)
		var solids := Fit.solids_of(held.find_children("*", "MeshInstance3D", true, false))
		# Papers are pinched, and their edge may well touch the skin.
		if HeldItems.ITEMS[item].hold != &"pinch":
			var inside := range(5).filter(func(digit: int) -> bool: return not _player.caretaker._finger_clears(solids, digit, 0))
			_check(inside.is_empty(), "%s: no finger goes into it %s" % [item, inside])
		_check(_nearest(held, wrist) < 0.16, "%s sits in the hand, not beside it" % item)
		_check(arm.layers & 4 != 0, "%s: the arm that holds it can be seen" % item)
		_check(not _player.inventory_menu.is_open(), "%s: taking it out opens no menu" % item)
		_check(_player.inventory_menu.icon_for(item) != null, "%s has a picture on its hotbar slot" % item)
		_player.use_inventory_slot(_inventory.find(item))
		await _ticks(3)
		_check(_player.item_in_hands() == &"" and _player.caretaker.held_item_node() == null and arm.layers & 4 == 0, "%s is put away again" % item)
		_inventory.consume(_inventory.find(item))
	_check(_inventory.equipped_slot == -1, "nothing stays equipped")

	# However much of the torn list there is, the fingers hold paper and not air.
	for piece in range(1, _inventory.PATIENT_LIST_PIECES + 1):
		_inventory.take(&"patient_list", "Patient list", "piece %d" % piece)
		if piece == 1:
			_player.use_inventory_slot(_inventory.find(&"patient_list"))
		await _ticks(3)
		var list: Node3D = _player.caretaker.held_item_node()
		var paper := Fit.solids_of(list.find_children("*", "MeshInstance3D", true, false))
		_check(Fit.crosses(paper, list.global_transform, list.grip() + Vector3.UP * 0.03, list.grip() + Vector3.DOWN * 0.03), "%d of the list's pieces: held by the paper" % piece)
	_player.use_inventory_slot(_inventory.find(&"patient_list"))
	await _ticks(3)
	_inventory.slots[_inventory.find(&"patient_list")] = {}

	# One thing at a time.
	for item: StringName in [&"lighter", &"salt_jar", &"cake_note", &"baba_roga_photo", &"sledgehammer"]:
		_inventory.take(item, String(item), "", null, photo if item == &"baba_roga_photo" else null)
	_player.use_inventory_slot(_inventory.find(&"lighter"))
	await _ticks(2)
	_player.use_inventory_slot(_inventory.find(&"salt_jar"))
	await _ticks(2)
	_check(_player.caretaker.held_item == &"salt_jar" and _player.item_in_hands() == &"salt_jar", "taking the salt puts the lighter away")
	_player.use_inventory_slot(_inventory.find(&"sledgehammer"))
	await _ticks(2)
	_check(_player.caretaker.held_item == &"" and _player.hammer_pivot.visible, "taking the hammer puts the salt away")
	_player.use_inventory_slot(_inventory.find(&"lighter"))
	_player.set_camcorder_active(true)
	await _ticks(2)
	_check(_player.caretaker.held_item == &"" and _inventory.equipped_slot == -1, "the camcorder puts the lighter away")
	_player.set_camcorder_active(false)

	# Papers are read with a click while they are in the hand.
	_player.use_inventory_slot(_inventory.find(&"cake_note"))
	await _ticks(2)
	_player.use_held_item()
	_check(_player.inventory_menu.cake_note_panel.is_visible_in_tree(), "clicking with the card in hand reads it")
	_player.inventory_menu.close()
	_player._update_equipped_model()
	await _ticks(2)
	_check(_player.caretaker.held_item == &"cake_note", "the card is still in hand after reading")
	_player.use_inventory_slot(_inventory.find(&"baba_roga_photo"))
	await _ticks(2)
	var picture: MeshInstance3D = _player.caretaker.held_item_node().find_child("Image", true, false)
	_check(picture != null and (picture.get_active_material(0) as StandardMaterial3D).albedo_texture == photo, "the print shows the photo that was taken")
	_player.use_held_item()
	_check(_player.inventory_menu.photo_panel.is_visible_in_tree(), "clicking with the photo in hand opens it")
	_player.inventory_menu.close()
	_player._update_equipped_model()

	_player.use_inventory_slot(_inventory.find(&"lighter"))
	await _ticks(2)
	_check(not _player.inventory_menu.status_label.text.contains("look at it"), "the hint for papers goes away with the paper")
	_player.use_inventory_slot(_inventory.find(&"baba_roga_photo"))
	await _ticks(2)

	# Giving the item away empties the hand.
	_inventory.consume(_inventory.find(&"baba_roga_photo"))
	_player._refresh_inventory()
	await _ticks(2)
	_check(_player.caretaker.held_item == &"", "placing the held item empties the hand")

	# The inventory says what its button does.
	var menu: Control = _player.inventory_menu
	menu.selected = _inventory.find(&"lighter")
	menu.refresh()
	_check(not menu.use_button.disabled and menu.use_button.text == "Take in hand", "the inventory can equip the lighter")
	menu.selected = _inventory.find(&"cake_note")
	menu.refresh()
	_check(menu.use_button.text == "Read", "the inventory still reads the card")

	# Other players see it.
	var pose := [Transform3D.IDENTITY, 0.0, false, false, false, -1, 0.0, true, 0, false, false, &"lighter"]
	_check(Relay.is_pose(pose), "the server passes a held item on")
	_check(Relay.is_pose(bytes_to_var(var_to_bytes(pose))), "also after it went over the network")
	pose[11] = 7
	_check(not Relay.is_pose(pose), "and refuses something that is no item name")
	pose.resize(11)
	_check(Relay.is_pose(pose), "empty hands need no extra value")
	var friend: Node3D = load("res://Models/Player/player_avatar.tscn").instantiate()
	world.add_child(friend)
	friend.set_first_person(false)
	friend.hold_item(&"lighter", 0.0)
	await _ticks(3)
	_check(friend.held_item_node() != null and friend.held_item_node().is_visible_in_tree(), "a friend's lighter shows in the friend's hand")
	friend.hold_item(&"nonsense", 0.0)
	_check(friend.held_item_node() == null, "an unknown item leaves the hand empty")
	friend.hold_item(&"lighter", 0.0)
	friend.hold_item(&"", 0.0)
	_check(friend.held_item_node() == null, "and goes away when put away")

	print("Held quest items: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _nearest(item: Node3D, point: Vector3) -> float:
	var best := INF
	for part: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		for corner: Vector3 in part.mesh.get_faces():
			best = minf(best, part.to_global(corner).distance_to(point))
	return best


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
