extends SceneTree
## The insides of the Dancing Lady's buildings: every wall and floor is repainted, each flat has a
## number, the mailboxes downstairs match, and the doors still open.
## Run: godot --headless --script res://tests/building_interiors.gd

const LADY := "res://SerbianDancingLady.tscn"
const Interiors := preload("res://Models/SerbianDancingLady/building_interiors.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://building_interiors_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	await scene_changed
	for frame in 12:
		await physics_frame
	var city := current_scene
	var opened: Array[Node3D] = []
	for title: StringName in Interiors.STYLES:
		var building: Node3D = city.get_node(NodePath(title))
		_check_paint(city, building)
		if title == &"Hospital":
			continue
		_check_numbers(building)
		for door: Node3D in building.get_node(^"Doors").get_children() if building.has_node(^"Doors") else []:
			if door.name == &"FrontEntrance" or not door.has_node(^"Pivot/MeshInstance3D"):
				continue
			_check(not door.get_node(^"Pivot/MeshInstance3D").visible, "%s hides its old leaf" % door.get_path())
			_check(door.get_node(^"Pivot").find_children("FlatDoor*", "Node3D", false, false).size() == 1, "%s has a new leaf that turns with it" % door.get_path())
			door.locked = false
			door.toggle(false)
			opened.append(door)
	_check(opened.size() >= 14, "%d doors to open" % opened.size())
	await create_timer(1.0).timeout
	for door in opened:
		_check(absf(door.get_node(^"Pivot").rotation.y - door._closed_y) > 1.0, "%s swings open" % door.get_path())
	print("BUILDING INTERIORS %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(mini(_failures, 1))


func _check_paint(city: Node3D, building: Node3D) -> void:
	var painted := 0
	for part: MeshInstance3D in building.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.visible:
			continue
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface)
			if material is ShaderMaterial and material.shader == Interiors.SURFACE:
				painted += 1
				var layer: int = city.HOSPITAL_INTERIOR_LAYER if building.name == &"Hospital" else city.CITY_INTERIOR_LAYER
				_check(part.layers == layer, "%s is lit like a room" % part.get_path())
			elif material and part.layers & (city.CITY_INTERIOR_LAYER | city.HOSPITAL_INTERIOR_LAYER):
				_check(not material.resource_name in Interiors.SURFACES, "%s is repainted" % part.get_path())
	_check(painted > 4, "%s has %d painted parts" % [building.name, painted])


func _check_numbers(building: Node3D) -> void:
	var doors := {}
	for door: Node3D in building.find_children("FlatDoor*", "Node3D", true, false):
		var number := _digits(door)
		if number:
			_check(not doors.has(number), "%s has one flat %s" % [building.name, number])
			doors[number] = true
	var mailboxes := building.get_node_or_null(^"Mailboxes")
	if building.has_node(^"Hallway/Switchback_01"):
		_check(not doors.is_empty(), "%s has numbered flats" % building.name)
		_check(mailboxes != null or building.name == &"Motel", "%s has mailboxes" % building.name)
	if mailboxes == null:
		return
	_check(mailboxes.find_children("Mail*", "MeshInstance3D", false, false).size() == doors.size(), "%s has a mailbox for every flat" % building.name)
	for flap in mailboxes.get_children():
		if not flap is MeshInstance3D:
			_check(doors.has(_digits(flap)), "%s mailbox %s has a flat" % [building.name, _digits(flap)])


func _digits(holder: Node) -> String:
	var number := ""
	for digit in holder.get_children():
		if digit.name.begins_with("Digit"):
			number += digit.name.substr(5, 1)
	return number


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
