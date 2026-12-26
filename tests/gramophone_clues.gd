extends SceneTree
## The clues that lead to the gramophones: every flat that has one shows a lit window with the Lady's
## shadow, light under the door and a marked mailbox, and it all goes dark when the gramophone breaks.
## Run: godot --headless --script res://tests/gramophone_clues.gd

const LADY := "res://SerbianDancingLady.tscn"
const Interiors := preload("res://Models/SerbianDancingLady/building_interiors.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://gramophone_clues_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	# Four players, so that every gramophone the level can use is there.
	root.get_node("Party").chapter_player_count = 4
	await scene_changed
	for frame in 12:
		await physics_frame
	var city := current_scene
	var gramophones := get_nodes_in_group("gramophone")
	_check(gramophones.size() == 12, "%d gramophones for four players" % gramophones.size())
	_check(city.find_children("RedRibbon", "", true, false).size() == gramophones.size(), "one ribbon for each gramophone")
	_check(city.find_children("DancingLadyCarving*", "", true, false).is_empty(), "the old signs are gone")
	for gramophone: Node3D in gramophones:
		await _check_flat(city, gramophone)
	print("GRAMOPHONE CLUES %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(mini(_failures, 1))


func _check_flat(city: Node3D, gramophone: Node3D) -> void:
	var building: Node3D = city.get_node(NodePath(city.get_path_to(gramophone).get_name(0)))
	var room := gramophone.get_parent().name
	var door: Node3D = building.get_node(NodePath("Doors/ApartmentEntrance" if room == &"EnterableApartment" else "Doors/%sDoor" % room))
	var ribbon: Node = building.find_children("RedRibbon", "", true, false)[0]
	var leaf: Node = door.get_node(^"Pivot").find_children("FlatDoor*", "Node3D", false, false)[0]
	_check(Interiors.number_on(ribbon.get_parent()) == Interiors.number_on(leaf), "%s marks the mailbox of its flat" % building.name)
	var curtains := building.find_children("GramophoneCurtain*", "MeshInstance3D", true, false)
	var dancers := 0
	for curtain: MeshInstance3D in curtains:
		var material: ShaderMaterial = curtain.mesh.surface_get_material(0)
		dancers += int(material.get_shader_parameter(&"dancer") == 1.0)
		_check(material.get_shader_parameter(&"brightness") > 0.0, "%s has a lit window" % building.name)
	_check(dancers == 1, "%s has her shadow on one window of %d" % [building.name, curtains.size()])
	var glow: Node3D = building.find_children("GramophoneDoorLight*", "Node3D", true, false)[0]
	var candle: Node3D = gramophone.get_node(^"InteriorLamp")
	_check(glow.visible and candle.get_node(^"Light").visible, "%s has light under the door" % building.name)
	door.locked = false
	door.toggle(false)
	await create_timer(door.open_time * 0.5).timeout
	_check(not glow.visible, "%s has no gap to shine through once the door opens" % building.name)
	gramophone.break_apart(false)
	await process_frame
	_check(not is_instance_valid(glow) and not candle.get_node(^"Light").visible, "%s goes dark" % building.name)
	for curtain: MeshInstance3D in curtains:
		_check(curtain.mesh.surface_get_material(0).get_shader_parameter(&"brightness") == 0.0, "%s's windows go dark" % building.name)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
