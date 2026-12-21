extends SceneTree
## Records the hospital roof throw from the player's eyes.
## Godot --path . --fixed-fps 60 --resolution 1280x720 --write-movie roof_throw.avi --script res://tests/roof_throw_movie.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
	for step in 34:
		await _ticks(12)
		if OS.has_environment("ROOF_DEBUG"):
			print("t=%.2f lady=%s hands=%s player=%s cam=%s fov=%.1f" % [lady._capture_time, lady.global_position,
				lady._hands_center(), player.global_position, player.camera.global_position, player.camera.fov])
	quit()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
