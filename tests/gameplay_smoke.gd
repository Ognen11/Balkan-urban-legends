extends SceneTree
## Run with Godot --headless --fixed-fps 60 --script res://tests/gameplay_smoke.gd.

const Avatar := preload("res://Models/Player/player_avatar.tscn")
const StepUp := preload("res://Models/step_up.gd")
const Gramophone := preload("res://CityAssets/Props/gramophone_table.tscn")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var checkpoint_directory := "user://gameplay_smoke_%d" % OS.get_process_id()
	root.get_node("AdventureInventory")._checkpoint_store.directory = checkpoint_directory
	DirAccess.make_dir_recursive_absolute(checkpoint_directory)
	change_scene_to_file("res://SerbianDancingLady.tscn")
	await scene_changed
	await _ticks(8)
	var city := current_scene
	var hospital := city.get_node("Hospital") as Node3D
	var player := city.get_node("CharacterBody3D2") as CharacterBody3D
	var lady := city.get_node("CharacterBody3D")
	lady.set_physics_process(false)
	for speed: float in [2.0, 4.0, 7.0]:
		var route := [Vector3(-0.725, 0.055, -7.4), Vector3(-0.725, 1.528, -11.6),
			Vector3(0.725, 1.528, -11.6), Vector3(0.725, 3.0, -7.4)]
		await _stairs(hospital, route, speed, "Hospital at %.0f m/s" % speed)
	player._update_crouch(true)
	_check(player.is_crouching and is_equal_approx(player.body_capsule.height, player.CROUCH_HEIGHT), "Crouch resizes the capsule")
	var overhead := StaticBody3D.new()
	var blocker := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3.ONE
	blocker.shape = volume
	overhead.position = player.global_position + Vector3.UP * 1.24
	overhead.add_child(blocker)
	city.add_child(overhead)
	await _ticks(2)
	player._update_crouch(false)
	_check(player.is_crouching, "Low ceiling prevents standing")
	overhead.queue_free()
	await _ticks(3)
	player._update_crouch(false)
	_check(not player.is_crouching, "Clear ceiling permits standing")
	_check((player.camera.cull_mask & player.caretaker.skeleton.get_node("Body").layers) == 0, "First-person body layer")
	await _hammer_hit(player)
	_check(lady._skeleton.find_bone(&"Hand.L") >= 0 and lady._skeleton.find_bone(&"Hand.R") >= 0,
		"Roof throw can ride the Lady's hands")
	_check(absf(lady.animation_player.get_animation(&"RoofThrow").length - 4.2) < 0.05, "Cinematic RoofThrow clip")
	lady._begin_roof_capture()
	lady.set_physics_process(true)
	await _ticks(24)
	# Played alone, the rest of the throw is the cutscene (the first-person throw is for online play).
	var cutscene: Node = lady._roof_cutscene
	_check(is_instance_valid(cutscene) and root.get_camera_3d() in cutscene.cameras, "Solo roof throw plays the cutscene")
	_check(is_instance_valid(cutscene) and cutscene.find_children("Lady body", "MeshInstance3D", true, false)[0].follow_jaw,
		"The Lady bares her teeth in the cutscene")
	_check(not player.visible, "The cutscene hides the first-person player")
	await _ticks(57)
	var grin_meshes: Array[Node] = lady._roof_grin.find_children("*", "MeshInstance3D", true, false)
	_check(grin_meshes.size() == 2 and grin_meshes.all(func(part: MeshInstance3D): return part.mesh is SphereMesh),
		"Rooftop effects contain only the glowing eyes")
	await _ticks(500)
	_check(player.health == 0, "The roof cutscene ends in death")
	paused = false
	change_scene_to_file("res://baba_roga.tscn")
	await scene_changed
	await _ticks(10)
	var house := current_scene.get_node("BabaRogasHouse") as Node3D
	var witch := get_first_node_in_group(&"baba_roga") as CharacterBody3D
	witch.set_physics_process(false)
	witch.collision_layer = 0
	await _stairs(house, [Vector3(13.0, 0.75, -0.53), Vector3(7.82, 4.75, -0.53)], 4.0, "Baba Roga main stairs")
	await _stairs(house, [Vector3(6.75, -2.4, -2.52), Vector3(12.7, 0.75, -2.52)], 4.0, "Baba Roga cellar stairs")
	await _network()
	var portal := current_scene.get_node("MountainEyeSocket")
	var survivor := current_scene.get_node("CharacterBody3D")
	portal.interact(survivor)
	_check(not portal.opening, "Baba Roga's exit requires the offerings")
	for recess: Node in portal.recesses:
		recess.filled = true
	portal.interact(survivor)
	await _ticks(60)
	_check(paused and current_scene.scene_file_path == "res://baba_roga.tscn", "the ritual starts the closing cutscene")
	for tick in 1500:
		if current_scene and current_scene.scene_file_path == "res://Drekavac.tscn":
			break
		await physics_frame
	_check(current_scene and current_scene.scene_file_path == "res://Drekavac.tscn", "the ritual opens Drekavac in solo play")
	_check(not paused, "Drekavac is running")
	_check(current_scene.has_node("CityTrailExit"), "Drekavac has a trail on to Karakundzula")
	current_scene.get_node("CityTrailExit").interact(current_scene.get_node("CharacterBody3D"))
	await _ticks(60)
	_check(current_scene and current_scene.scene_file_path == "res://Karakundzula.tscn", "the trail opens Karakundzula")
	current_scene._on_finished()  # the Karakundzula has burned
	current_scene.get_node("Player").global_position = current_scene.get_node("ChurchExit").global_position + Vector3.UP
	await _ticks(60)
	_check(current_scene and current_scene.scene_file_path == "res://SerbianDancingLady.tscn", "Karakundzula leads on to the town")
	for filename in DirAccess.get_files_at(checkpoint_directory):
		DirAccess.remove_absolute(checkpoint_directory.path_join(filename))
	DirAccess.remove_absolute(checkpoint_directory)
	print("Gameplay smoke test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _stairs(level: Node3D, route: Array, speed: float, label: String) -> void:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.floor_snap_length = 0.5
	var collider := CollisionShape3D.new()
	collider.shape = CapsuleShape3D.new()
	body.add_child(collider)
	body.position = level.to_global(route[0]) + Vector3.UP * 1.015
	current_scene.add_child(body)
	await _ticks(2)
	var steps := StepUp.new()
	var descent := route.slice(0, -1)
	descent.reverse()
	for point: Vector3 in route.slice(1) + descent:
		var target := level.to_global(point) + Vector3.UP
		for tick in 240:
			await physics_frame
			var offset := (target - body.global_position).slide(Vector3.UP)
			if offset.length() < 0.07 and absf(target.y - body.global_position.y) < 0.12:
				break
			var horizontal := offset.limit_length(speed / 60.0) * 60.0
			body.velocity = horizontal + Vector3.UP * (-0.16 if body.is_on_floor() else body.velocity.y - 9.8 / 60.0)
			var lift := steps.climb(body, horizontal / 60.0, 0.32)
			body.move_and_slide()
			if lift > 0.0:
				body.apply_floor_snap()
		_check(body.global_position.distance_to(target) < 0.2, "%s reached %s (landed at %s)" % [label, target, body.global_position])
	body.queue_free()


func _network() -> void:
	var host_root := Node3D.new()
	var observer_root := Node3D.new()
	host_root.name = "Host"
	observer_root.name = "Observer"
	root.add_child(host_root)
	root.add_child(observer_root)
	var host := SceneMultiplayer.new()
	var observer := SceneMultiplayer.new()
	set_multiplayer(host, host_root.get_path())
	set_multiplayer(observer, observer_root.get_path())
	var server_peer := ENetMultiplayerPeer.new()
	var client_peer := ENetMultiplayerPeer.new()
	if server_peer.create_server(0, 2) != OK:
		_check(false, "ENet server bind")
		return
	host.multiplayer_peer = server_peer
	if client_peer.create_client("127.0.0.1", server_peer.host.get_local_port()) != OK:
		_check(false, "ENet observer connect")
		return
	observer.multiplayer_peer = client_peer
	var active := Avatar.instantiate()
	var replica := Avatar.instantiate()
	host_root.add_child(active)
	observer_root.add_child(replica)
	active.set_first_person(true)
	active.position = Vector3(2, 2.5, 4)
	active.update_locomotion(3.8, false, true)
	await _network_frames()
	_check(replica.observed_crouch and replica.global_position.distance_to(active.position) < 0.1, "Observer receives movement and crouch")
	for action in [&"like", &"middle", &"hammer"]:
		active.broadcast_action(action)
		await _network_frames()
		_check(replica._action == action, "Observer receives %s" % action)
	var guest := Avatar.instantiate()
	var host_replica := Avatar.instantiate()
	for actor: Node in [guest, host_replica]:
		actor.name = "GuestCaretaker"
		actor.set_multiplayer_authority(client_peer.get_unique_id())
	observer_root.add_child(guest)
	host_root.add_child(host_replica)
	guest.broadcast_action(&"like")
	await _network_frames()
	_check(host_replica._action == &"like", "Host observes a gesture from the client")


func _hammer_hit(player: CharacterBody3D) -> void:
	await _ticks(14)
	var target := Gramophone.instantiate() as StaticBody3D
	current_scene.add_child(target)
	var lens: Camera3D = player.camera
	var strike_point := lens.global_position - lens.global_basis.z * 1.55
	var instrument := target.get_node("InstrumentCollision") as Node3D
	target.global_position = strike_point - instrument.position
	var inventory := root.get_node("AdventureInventory")
	inventory.take(&"sledgehammer", "Sledgehammer")
	var slot: int = inventory.find(&"sledgehammer")
	player.use_inventory_slot(slot)
	await _ticks(3)
	player._swing_sledgehammer()
	await _ticks(39)
	_check(target.broken, "Hammer animation hits the gramophone in front of the player")
	target.queue_free()
	inventory.consume(slot)
	player._refresh_inventory()


func _roof_aim(player: CharacterBody3D, lady: Node3D) -> float:
	return (-player.camera.global_basis.z).dot(player.camera.global_position.direction_to(lady._roof_face()))


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _network_frames() -> void:
	for frame in 28:
		await process_frame
		# ENet also needs wall time when physics is driven by --fixed-fps.
		OS.delay_msec(2)


func _check(passed: bool, label: String) -> void:
	if not passed:
		_failures += 1
		push_error(label)
