extends SceneTree
## The twelve gramophone rooms: each building has its own furniture, the old furniture is gone, and a player
## can walk from the front door to the stairs and from the landing to the gramophone.
## Run: godot --headless --script res://tests/gramophone_rooms.gd

const LADY := "res://SerbianDancingLady.tscn"
const Rooms := preload("res://Models/SerbianDancingLady/gramophone_rooms.gd")
const STEP := 0.1
## Near enough to hit the gramophone.
const REACH := 1.1

var _failures := 0
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://gramophone_rooms_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	# Four players, so that every gramophone the level can use is there.
	root.get_node("Party").chapter_player_count = 4
	await scene_changed
	for frame in 12:
		await physics_frame
	_player = current_scene.get_node(^"CharacterBody3D2")
	var doors: Dictionary[StringName, Node3D] = {}
	for title in Rooms.ROOMS:
		var building: Node3D = current_scene.get_node(NodePath(title))
		var gramophone: Node3D = building.find_children("GramophoneTable", "StaticBody3D", true, false)[0]
		var flat := gramophone.get_parent().name
		doors[title] = building.get_node(NodePath("Doors/ApartmentEntrance" if flat == &"EnterableApartment" else "Doors/%sDoor" % flat))
		doors[title].locked = false
		doors[title].toggle(false)
	await create_timer(doors[&"3_Story"].open_time + 0.5).timeout
	for title in Rooms.ROOMS:
		_check_building(current_scene.get_node(NodePath(title)), doors[title])
	print("GRAMOPHONE ROOMS %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(mini(_failures, 1))


func _check_building(building: Node3D, door: Node3D) -> void:
	var room: Node3D = building.get_node(^"GramophoneRoom")
	var inside: AABB = room.get_meta(&"room")
	var gramophone: Node3D = building.find_children("GramophoneTable", "StaticBody3D", true, false)[0]
	var at := building.to_local(gramophone.global_position)
	_check(inside.has_point(at), "%s has its gramophone in the room" % building.name)
	var front := at + building.global_basis.inverse() * gramophone.global_basis.z
	_check(inside.grow(-0.2).has_point(Vector3(front.x, 4.0, front.z)), "%s has its horn turned to the wall" % building.name)
	if building.has_node(^"Furnishings"):
		for thing: Node3D in building.get_node(^"Furnishings").get_children():
			_check(not inside.has_point(building.to_local(thing.global_position)), "%s still has its old %s" % [building.name, thing.name])
	var leaf: Node3D = door.get_node(^"Pivot").find_children("FlatDoor*", "Node3D", false, false)[0]
	var landing := Vector2(0, -7.1)
	var to_gramophone := _walk(building, 3.0, landing, Vector2(at.x, at.z), REACH)
	_check(to_gramophone == "", "%s: from the landing to the gramophone, %s" % [building.name, to_gramophone])
	var to_stairs := _walk(building, 0.066, Vector2(0, -0.9), landing, 0.3)
	_check(to_stairs == "", "%s: from the front door to the stairs, %s" % [building.name, to_stairs])
	_check(leaf.is_visible_in_tree(), "%s has a door" % building.name)


## Moves the player's own shape over one floor. Says what stopped it, or nothing when it arrived.
func _walk(building: Node3D, storey: float, from: Vector2, to: Vector2, near: float) -> String:
	var body: CollisionShape3D = _player.body_collider
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.shape
	query.collision_mask = _player.collision_mask
	query.exclude = [_player.get_rid()]
	var space := building.get_world_3d().direct_space_state
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	var seen: Dictionary[Vector2i, bool] = {Vector2i.ZERO: true}
	var stopped: Dictionary[String, bool] = {}
	var closest := INF
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_back()
		var spot := from + cell * STEP
		if spot.x < -11.4 or spot.x > 11.4 or spot.y < -7.9 or spot.y > 0.0:
			continue
		query.transform = Transform3D(Basis.IDENTITY, building.to_global(Vector3(spot.x, storey, spot.y)) + Vector3.UP * (body.shape.height / 2.0 + 0.06))
		var hits := space.intersect_shape(query, 4)
		if not hits.is_empty():
			for hit in hits:
				var solid: CollisionObject3D = hit.collider
				stopped[str(solid.shape_owner_get_owner(solid.shape_find_owner(hit.shape)).name)] = true
			continue
		closest = minf(closest, spot.distance_to(to))
		if closest < near:
			return ""
		for side: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not seen.has(cell + side):
				seen[cell + side] = true
				todo.append(cell + side)
	return "stops %.2f m short after %d steps at %s" % [closest, seen.size(), ", ".join(stopped.keys())]


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
