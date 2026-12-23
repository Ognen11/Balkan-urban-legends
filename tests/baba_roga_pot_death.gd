extends Node
## Lets the struggle timer run out in Baba Roga's level and follows the death into her pot.
## Run tests/baba_roga_pot_death.tscn.

const Player := preload("res://character_body_3d.gd")

var failures := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _run() -> void:
	var tree := get_tree()
	tree.root.get_node("AdventureInventory")._checkpoint_store.directory = "user://pot_death_solo_%d" % OS.get_process_id()
	get_parent().remove_child(self)
	tree.root.add_child(self)
	tree.change_scene_to_file("res://baba_roga.tscn")
	await tree.scene_changed
	# A recording waits for her greeting to end, so its subtitle is not in the picture.
	for i in 40 if Engine.get_write_movie_path().is_empty() else 660:
		await tree.physics_frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var player := tree.get_first_node_in_group("player") as Player
	var witch := tree.get_first_node_in_group("baba_roga") as CharacterBody3D
	witch.activity_timer.stop()
	witch.set_physics_process(true)
	witch.global_position = player.global_position - Vector3.UP + Vector3(0.9, 0.0, 0.0)
	witch.target = player
	_check(witch._begin_drag(), "she grabs the player")
	await tree.physics_frame
	player.struggle_time = player.struggle_limit
	await tree.physics_frame
	await tree.physics_frame
	_check(witch.state == witch.State.POT, "running out of time sends her to the pot")
	var scene := player.pot_cutscene
	_check(is_instance_valid(scene), "the cutscene is playing")
	if not is_instance_valid(scene):
		tree.quit(1)
		return
	print("CUTSCENE_STARTS_AT_FRAME ", Engine.get_process_frames())
	_check(player.health > 0, "the player is still alive while it plays")
	_check(not witch.get_node("Model").visible, "only one Baba Roga is in shot")
	_check(not witch.apply_blinding_despair(1.0), "a potion can no longer interrupt her")
	var cameras := {}
	var bones_moved := false
	var rig := scene.find_child("BabaRogaRoot", true, false).get_node("BabaRogaRig/Skeleton3D") as Skeleton3D
	var first := rig.get_bone_pose_rotation(rig.find_bone("Forearm_L"))
	var victim := scene.find_child("CaretakerRoot", true, false).get_node("Caretaker_Rig/Skeleton3D") as Skeleton3D
	var head := victim.find_bone("head")
	var highest := -INF
	var lowest_after := INF
	var witch_start := rig.global_position
	var witch_walk := 0.0
	while player.health > 0 and scene.elapsed < 15.0:
		var camera := get_viewport().get_camera_3d()
		if camera:
			cameras[camera.name] = true
		bones_moved = bones_moved or first.angle_to(rig.get_bone_pose_rotation(rig.find_bone("Forearm_L"))) > 0.3
		witch_walk = maxf(witch_walk, witch_start.distance_to(rig.global_position))
		var head_height := scene.to_local(victim.to_global(victim.get_bone_global_pose(head).origin)).y
		if scene.elapsed < 4.0:
			highest = maxf(highest, head_height)
		else:
			lowest_after = minf(lowest_after, head_height)
		await tree.process_frame
	print("CUTSCENE_ENDS_AT_FRAME ", Engine.get_process_frames())
	_check(cameras.size() == 3 and cameras.has(&"Cam_Corner"), "all three hidden cameras were used: %s" % [cameras.keys()])
	_check(bones_moved, "the Blender animation drives her skeleton")
	_check(witch_walk > 0.5, "she drags him across to the pot (%.2f m)" % witch_walk)
	_check(highest > 1.5 and lowest_after < 1.24, "he goes over the rim and under the stew (%.2f m, then %.2f m)" % [highest, lowest_after])
	_check(player.health == 0 and player.death_screen.visible and tree.paused, "it ends on the game over screen")
	_check(player.death_subtitle.text == "Baba Roga threw you in her pot.", "the game over screen says why")
	for i in 30:
		await tree.process_frame
	# Online, a finished capture hands the screen back.
	player.end_capture()
	await tree.process_frame
	_check(player.visible and player.camera.current and witch.get_node("Model").visible, "letting go gives the screen back")
	print("RESULT  %d failed" % failures)
	tree.quit(1 if failures else 0)
