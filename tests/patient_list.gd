extends SceneTree
## The hospital's torn patient list: four pieces in one slot, the ladder to the roof, and her trust fall.
## Run: godot --headless --fixed-fps 60 --script res://tests/patient_list.gd

const Probe := preload("res://Items/interaction_probe.gd")

var _failures := 0
var _inventory: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_inventory = root.get_node("AdventureInventory")
	_inventory._checkpoint_store.directory = "user://patient_list_%d" % OS.get_process_id()
	change_scene_to_file("res://SerbianDancingLady.tscn")
	await scene_changed
	await _ticks(30)
	var city := current_scene
	var player: CharacterBody3D = city._player
	var lady: CharacterBody3D = city.get_node("CharacterBody3D")
	lady.set_physics_process(false)
	var hospital: Node3D = city.get_node("Hospital")
	var pieces := get_nodes_in_group(&"patient_piece")
	_check(pieces.size() == _inventory.PATIENT_LIST_PIECES, "there are four pieces in the hospital")
	pieces.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.y < b.global_position.y)
	var probe := Probe.new()
	probe.exclude(player.get_rid())
	var eye := Camera3D.new()
	city.add_child(eye)
	var from: Array[Vector3] = [Vector3(1.2, 0.2, 1.0), Vector3(-0.6, 0.9, -1.4), Vector3(-1.3, 1.1, 0.1), Vector3(0.6, 1.4, -1.2)]
	for index in pieces.size():
		_check(not pieces[index].hint.is_empty(), "piece %d has a hint" % (index + 1))
		eye.global_position = pieces[index].global_position + from[index]
		eye.look_at(pieces[index].get_node("PickupShape").global_position)
		_check(probe.target(eye, 2.6) == pieces[index], "piece %d can be reached" % (index + 1))

	# The climb, up and down.
	var ladder: Area3D = hospital.get_node("Hallway/RoofLadder")
	_place(player, hospital.to_global(Vector3(3.3, 28.0, -6.8)))
	await _ticks(20)
	_check(ladder.interaction_prompt("E").contains("up"), "the ladder offers the way up")
	var access: Node3D = hospital.get_node("Roof/RoofAccess")
	_check(not access.open and is_zero_approx(access._lid.rotation.x), "the hatch door is shut")
	ladder.interact(player)
	while player.captor and not access.open:
		await physics_frame
	while player.captor and hospital.to_local(player.camera.global_position).y < 30.1:
		await physics_frame
	_check(access.open and access._lid.rotation.x < deg_to_rad(-60.0), "and swings open before the player's head reaches it (%d degrees)" % rad_to_deg(access._lid.rotation.x))
	await _ticks(200)
	var local := hospital.to_local(player.global_position)
	_check(absf(local.y - 31.0) < 0.25 and player.captor == null and player.is_on_floor(), "the ladder leads onto the roof (%s)" % local)
	ladder.interact(player)
	await _ticks(300)
	local = hospital.to_local(player.global_position)
	_check(absf(local.y - 28.0) < 0.25 and player.captor == null and player.is_on_floor(), "and back down (%s)" % local)

	# Nobody walks off the front.
	var scare: Node3D = hospital.get_node("Roof/RoofScare")
	_place(player, hospital.to_global(Vector3(-8.0, 31.05, -2.0)))
	await _ticks(10)
	_check(player.test_move(player.global_transform, hospital.global_basis.z * 3.0), "the front of the roof is closed to walkers")

	# Her trust fall.
	_check(scare.player == null, "nothing happens away from the piece")
	_place(player, hospital.to_global(Vector3(1.0, 31.05, -7.3)))
	await _ticks(10)
	_check(scare.player == null, "nothing happens at the back of the roof")
	_place(player, hospital.to_global(Vector3(1.0, 31.05, -5.4)))
	await _ticks(10)
	_check(player.captor == scare and lady.scripted and not lady.visible, "coming near the piece starts it")
	var health: float = player.health
	await _ticks(60 * 5)
	_check(scare.lady.visible and scare.lady.position.distance_to(scare.EDGE) < 0.4, "she dances on the edge")
	var rig: Skeleton3D = scare._skeleton
	var feet := [rig.get_bone_global_pose(rig.find_bone("Foot.L")).origin, rig.get_bone_global_pose(rig.find_bone("Foot.R")).origin]
	var hands := [rig.get_bone_global_pose(rig.find_bone("Hand.L")).origin, rig.get_bone_global_pose(rig.find_bone("Hand.R")).origin]
	_check(feet[0].distance_to(feet[1]) < 0.13, "with her feet together (%.2f m)" % feet[0].distance_to(feet[1]))
	_check(hands[0].distance_to(hands[1]) > 1.1, "and her arms straight out (%.2f m)" % hands[0].distance_to(hands[1]))
	await _until(func() -> bool: return scare.time > scare.LOOK_DOWN + 0.5)
	_check(not scare.lady.visible, "she has fallen out of sight")
	local = hospital.to_local(player.camera.global_position)
	_check(local.z > -0.6 and player.head.global_basis.z.y > 0.5, "the player looks down over the edge (%s)" % local)
	await _until(func() -> bool: return scare.time > scare.RISE + 0.3)
	_check(scare.lady.visible and is_equal_approx(player.mental_health, 20.0), "she comes up and leaves 20 sanity")
	await _until(func() -> bool: return scare.player == null)
	await _ticks(30)
	_check(player.captor == null and player.health == health and player.is_on_floor(), "nobody is caught or hurt")
	_check(lady.visible and not lady.scripted, "the game goes on")
	await _ticks(60)
	_check(player.captor == null, "it happens once")

	# Four pieces, one slot, even with a full bag.
	pieces[0].collect(player)
	_check(_inventory.patient_list_pieces() == 1 and not _inventory.quest_complete(&"patient_list"), "one piece is not the list")
	for index in _inventory.SLOT_COUNT:
		_inventory.take(&"rakija", "Rakija bottle")
	_check(not _inventory.has_space() and _inventory.has_space_for(&"patient_list"), "a full bag still has room for a piece")
	pieces[1].collect(player)
	pieces[1].collect(player)
	_inventory.take(&"patient_list", "again", _inventory.source_key(pieces[1]))
	_check(_inventory.patient_list_pieces() == 2, "a piece counts once")
	_inventory.save_checkpoint()
	pieces[2].collect(player)
	_inventory.restore_checkpoint()
	_check(_inventory.patient_list_pieces() == 2, "a checkpoint remembers how many")
	_inventory.take(&"patient_list", "third", "c")
	_check(not _inventory.quest_complete(&"patient_list"), "three pieces are not enough")
	pieces[3].collect(player)
	_check(_inventory.quest_complete(&"patient_list"), "four pieces make the list")
	print("Patient list: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _place(player: CharacterBody3D, point: Vector3) -> void:
	player.global_position = point
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _until(done: Callable) -> void:
	for tick in 60 * 25:
		if done.call():
			return
		await physics_frame
	_check(false, "gave up waiting")


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)
