extends SceneTree
## The painted trees become three kinds of fir, and each keeps its trunk collision after a retry.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://forest_trees_test"
	var failures := 0
	var before := 0
	for attempt in 2:
		var level: Node3D = load("res://baba_roga.tscn").instantiate()
		root.add_child(level)
		current_scene = level
		for tick in 5:
			await process_frame
		var trunks := 0
		for trees: Array in level.get_node("TerrainTreeCollision").cells.values():
			trunks += trees.size()
		var kinds := [0, 0, 0]
		for region: Terrain3DRegion in level.get_node("Terrain3D").get_data().get_regions_active():
			for kind in 3:
				for entry: Array in region.get_instances().get(kind, {}).values():
					kinds[kind] += entry[0].size()
		print("load %d: %d trunks, firs %s" % [attempt + 1, trunks, kinds])
		failures += int(trunks == 0 or trunks != kinds[0] + kinds[1] + kinds[2] or kinds.min() < trunks / 5)
		failures += int(attempt == 1 and trunks != before)
		before = trunks
		level.free()
		await process_frame
	print("Forest trees: %d failures" % failures)
	quit(failures)
