extends SceneTree
## The ground around the Dancing Lady's buildings: every plot has its own, none of it lies indoors, only
## the paving is solid, and the player can walk on it from the sidewalk to the doors.
## Run: godot --headless --script res://tests/plot_ground.gd

const LADY := "res://SerbianDancingLady.tscn"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://plot_ground_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	await scene_changed
	for frame in 5:
		await physics_frame
	var city := current_scene
	var plots := city.get_node("PlotGround")
	_check(plots.find_children("*", "CollisionObject3D", true, false).all(func(body: Node) -> bool:
		return "Paving" in body.get_parent().name), "only the paving is solid")
	var indoors: Array[Vector2] = []
	for table: Node3D in city.find_children("GramophoneTable*", "Node3D", true, false):
		indoors.append(Vector2(table.global_position.x, table.global_position.z))
	for anchor: Transform3D in [city.RESTAURANT_ANCHOR, city.MOTEL_ANCHOR]:
		indoors.append(Vector2(anchor.origin.x, anchor.origin.z))
	for title: StringName in plots.PLOTS:
		var ground := plots.get_node_or_null("%sGround" % title) as MeshInstance3D
		_check(ground != null and ground.mesh.get_surface_count() == 1, "%s has its ground" % title)
		if not ground:
			continue
		var arrays := ground.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for corner in range(0, indices.size(), 3):
			var piece := Rect2()
			for index in 3:
				var point := ground.global_transform * points[indices[corner + index]]
				var flat := Vector2(point.x, point.z)
				piece = Rect2(flat, Vector2.ZERO) if index == 0 else piece.expand(flat)
			for spot in indoors:
				_check(not piece.has_point(spot), "%s stays out of the room at %.1v" % [title, spot])
	_check(indoors.size() > 5, "there are rooms to look into")
	await _walk_up(city)
	var shrubs := city.get_node("StreetGreenery").find_children("Shrubs*", "MultiMeshInstance3D", true, false)
	_check(not shrubs.is_empty() and shrubs.all(func(shrub: MultiMeshInstance3D) -> bool:
		return shrub.multimesh.mesh is ArrayMesh), "the shrubs are plants, not domes")
	print("PLOT GROUND rooms %d, shrubs %d: %s" % [indoors.size(), shrubs.size(), "OK" if _failures == 0 else "%d FAILED" % _failures])
	quit(mini(_failures, 1))


## A body of the player's size, which cannot step up, goes from the sidewalk to the wall: along the steepest
## yard, the widest one, and the two long ways.
func _walk_up(city: Node3D) -> void:
	var player: CharacterBody3D = city.get_node("CharacterBody3D2")
	for way: Array in [["the flats close to the sidewalk", Vector2(-46.4, 28.5), Vector2(-46.4, 26.85)],
			["the restaurant", Vector2(-27.0, 57.5), Vector2(-27.0, 53.4)],
			["the hospital", Vector2(-29.0, -7.5), Vector2(-29.0, -14.0)],
			["the flats by the forest", Vector2(91.7, 42.6), Vector2(98.4, 49.3)]]:
		var goal: Vector2 = way[2]
		player.global_position = Vector3(goal.x, 1.5, goal.y) # roads are only solid near the player
		player.process_mode = Node.PROCESS_MODE_DISABLED
		var walker := CharacterBody3D.new()
		walker.collision_layer = 0
		walker.collision_mask = player.collision_mask
		walker.floor_snap_length = player.floor_snap_length
		var shape: CollisionShape3D = player.find_children("*", "CollisionShape3D", true, false)[0]
		walker.add_child(shape.duplicate())
		city.add_child(walker)
		walker.add_collision_exception_with(player)
		walker.global_position = Vector3(way[1].x, 1.6, way[1].y)
		var left := INF
		for frame in 360:
			await physics_frame
			var flat := goal - Vector2(walker.global_position.x, walker.global_position.z)
			left = flat.length()
			if left < 0.15 and walker.is_on_floor():
				break
			flat = flat.normalized() * 3.0 if walker.is_on_floor() else Vector2.ZERO
			walker.velocity = Vector3(flat.x, walker.velocity.y - 0.16, flat.y)
			walker.move_and_slide()
		_check(left < 0.15, "%s can be walked up to (%.1f m short, at height %.2f)" % [way[0], left, walker.global_position.y])
		walker.free()


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
