extends SceneTree
## The ground around the Dancing Lady's buildings: every plot has its own, none of it is solid or lies
## indoors, and a path leads to the doors.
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
	_check(plots.find_children("*", "CollisionObject3D", true, false).is_empty(), "the ground has nothing solid on it")
	var indoors: Array[Vector2] = []
	for table: Node3D in city.find_children("GramophoneTable*", "Node3D", true, false):
		indoors.append(Vector2(table.global_position.x, table.global_position.z))
	for anchor: Transform3D in [city.RESTAURANT_ANCHOR, city.MOTEL_ANCHOR]:
		indoors.append(Vector2(anchor.origin.x, anchor.origin.z))
	var paths := 0
	for title: StringName in plots.PLOTS:
		var ground := plots.get_node_or_null("%sGround" % title) as MeshInstance3D
		_check(ground != null and ground.mesh.get_surface_count() == 1, "%s has its ground" % title)
		if not ground:
			continue
		var arrays := ground.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if Array(arrays[Mesh.ARRAY_COLOR]).any(func(mix: Color) -> bool: return mix.r > 0.9):
			paths += 1
		for corner in range(0, indices.size(), 3):
			var piece := Rect2()
			for index in 3:
				var point := ground.global_transform * points[indices[corner + index]]
				var flat := Vector2(point.x, point.z)
				piece = Rect2(flat, Vector2.ZERO) if index == 0 else piece.expand(flat)
			for spot in indoors:
				_check(not piece.has_point(spot), "%s stays out of the room at %.1v" % [title, spot])
	_check(indoors.size() > 5, "there are rooms to look into")
	_check(paths >= 8, "paths lead to the doors")
	var shrubs := city.get_node("StreetGreenery").find_children("Shrubs*", "MultiMeshInstance3D", true, false)
	_check(not shrubs.is_empty() and shrubs.all(func(shrub: MultiMeshInstance3D) -> bool:
		return shrub.multimesh.mesh is ArrayMesh), "the shrubs are plants, not domes")
	print("PLOT GROUND rooms %d, paths %d, shrubs %d: %s" % [indoors.size(), paths, shrubs.size(), "OK" if _failures == 0 else "%d FAILED" % _failures])
	quit(mini(_failures, 1))


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
