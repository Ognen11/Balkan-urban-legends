extends SceneTree
## Records the hospital roof throw: the cutscene when played alone (it takes over at 0.35 s).
## Godot --path . --fixed-fps 60 --resolution 1280x720 --write-movie roof_throw.avi --script res://tests/roof_throw_movie.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://roof_throw_%d" % OS.get_process_id()
	change_scene_to_file("res://SerbianDancingLady.tscn")
	await scene_changed
	var city := current_scene
	var player := city.get_node("CharacterBody3D2") as CharacterBody3D
	var lady := city.get_node("CharacterBody3D")
	# Skip the chapter's opening glimpse (it walks her itself), let her find the player, then grab.
	await _ticks(30)
	for node in city.find_children("*", "Node", true, false):
		if node.has_method(&"_release_lady"):
			node._glimpse = 1
			node._release_lady()
			node.set_process(false)
			node.set_physics_process(false)
	lady.scripted = true
	await _ticks(60)
	lady.scripted = false
	lady._begin_roof_capture()
	for step in 52:
		await _ticks(12)
		if OS.has_environment("ROOF_DEBUG"):
			print("t=%.2f lady=%s hands=%s player=%s cam=%s fov=%.1f" % [lady._capture_time, lady.global_position,
				lady._hands_center(), player.global_position, player.camera.global_position, player.camera.fov])
			var cut: Node = lady._roof_cutscene
			if is_instance_valid(cut):
				print("cutscene t=%.2f shot=%d camera=%s" % [cut.elapsed, cut.shot, root.get_viewport().get_camera_3d().name])
	quit()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
