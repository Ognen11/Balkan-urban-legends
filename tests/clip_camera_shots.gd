extends SceneTree
## Pictures of what clip_camera.gd films, from several places in town.
## Run: godot --windowed --script res://tests/clip_camera_shots.gd -- <picture folder>

const ClipCamera := preload("res://Models/Phone/clip_camera.gd")
const PLACES := {
	"road": [Vector3(-26.3, 1.12, 40.0), 0.0],
	"restaurant": [Vector3(-26.3, 1.12, 48.6), PI],
	"motel": [Vector3(19.4, 1.12, 12.6), 0.0],
	"street": [Vector3(40.0, 1.3, -20.0), 1.2],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://clip_shots_%d" % OS.get_process_id()
	change_scene_to_file("res://SerbianDancingLady.tscn")
	await scene_changed
	for frame in 30:
		await process_frame
	var city := current_scene
	var player: CharacterBody3D = city._player
	var video := city.get_node_or_null("ChapterOpening/PhoneVideoCutscene")
	if video:
		video.skip()
	city.get_node("CharacterBody3D").scripted = true
	var film := ClipCamera.new()
	city.add_child(film)
	film.setup(city, player)
	var places := PLACES.duplicate()
	var table: Node3D = city.get_node(city.GRAMOPHONES[1])
	places["flat"] = [table.global_position + table.global_basis.z * 1.3 + Vector3.UP * 0.6, 0.6]
	for place: String in places:
		player.global_position = places[place][0]
		player.velocity = Vector3.ZERO
		player.rotation.y = places[place][1]
		player.reset_physics_interpolation()
		for frame in 40:
			await physics_frame
		for shot in 3:
			var opened := film.open(shot)
			print("%s %d: %s, eye %s, %.1f m" % [place, shot, opened, film._eye, film._eye.distance_to(player.global_position)])
			if not opened:
				continue
			var time := 0.0
			var due: Array = [[1.5, 4.0, 7.5], [1.0, 5.0, 7.4], [1.5, 5.0, 8.5]][shot]
			var before := Time.get_ticks_usec()
			var frames := 0
			while not due.is_empty():
				await process_frame
				time += 1.0 / 30.0
				frames += 1
				film.film(time, 1.0 / 30.0)
				if time >= due[0]:
					film._view.render_target_update_mode = SubViewport.UPDATE_ONCE
					await RenderingServer.frame_post_draw
					film.picture().get_image().save_png(folder.path_join("%s_%d_%d.png" % [place, shot, 3 - due.size()]))
					due.pop_front()
			print("   %.1f ms a frame while filming" % ((Time.get_ticks_usec() - before) / 1000.0 / frames))
	film.close()
	quit()
