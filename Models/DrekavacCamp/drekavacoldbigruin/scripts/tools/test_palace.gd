extends SceneTree
## Automated check of the palace ruins inside the real Drekavac level (run windowed).
## Verifies placement, collisions, the guardian puzzle (wrong + right order), the secret shelf,
## decoy/correct compartments, the vial pickup (single collection), checkpoint persistence,
## the horror event and the exit, then saves screenshots.
## godot --path <project> --windowed --resolution 1280x720 --script res://.../test_palace.gd -- <out_dir>

var out_dir := "C:/Games/Balkan_Urban_Legends/tmp/palace_ruins_work/test/"
var palace: Node3D
var player: CharacterBody3D
var failures: PackedStringArray = []
var log_lines: PackedStringArray = []
var messages: PackedStringArray = []
var inv: Node


func flag(key: String) -> bool:
	return bool(inv.world_flags.get("drekavac_palace/" + key, false))


func _initialize() -> void:
	run.call_deferred()


func say(text: String) -> void:
	log_lines.append(text)
	print(text)


func check(ok: bool, what: String) -> void:
	say(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures.append(what)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func secs(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	inv = root.get_node("AdventureInventory")
	change_scene_to_file("res://Drekavac.tscn")
	await scene_changed
	await frames(10)
	palace = current_scene.get_node_or_null("PalaceRuins")
	check(palace != null, "PalaceRuins instanced in Drekavac.tscn")
	if not palace:
		return finish()
	player = get_first_node_in_group("player") as CharacterBody3D
	check(player != null, "player found")
	for n in ["DrekavacCreature"]:
		var c := current_scene.get_node_or_null(n)
		if c:
			c.process_mode = Node.PROCESS_MODE_DISABLED
			c.visible = false
	# capture interaction messages
	if player.has_signal("interaction_message"):
		pass
	var groups := ["Architecture", "Exterior", "Courtyard", "Interior", "Laboratory", "UndergroundChamber", "Furniture", "Vegetation",
		"Decorations", "Collisions", "Lighting", "Audio", "PuzzleMechanisms", "InteractableObjects", "QuestItems", "HorrorEvents"]
	for g in groups:
		check(palace.has_node(g), "group node " + g)
	# ---- placement on terrain
	var terrain = current_scene.get_node("Terrain3D").data
	var gate_world := palace.to_global(Vector3(0, 0, 26.0))
	var h: float = terrain.get_height(gate_world)
	check(absf(h - gate_world.y) < 0.35, "gate threshold sits on the terrain (dy=%.2f)" % (h - gate_world.y))
	var court := palace.to_global(Vector3(-12, 0, 8))
	check(absf(terrain.get_height(court) - court.y) < 0.35, "courtyard ground matches terrain")
	# ---- collision probes
	var space := player.get_world_3d().direct_space_state
	var blocked := func(a: Vector3, b: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(palace.to_global(a), palace.to_global(b), 1, [player.get_rid()])
		return not space.intersect_ray(q).is_empty()
	await physics_frame
	await physics_frame
	check(not blocked.call(Vector3(0, 1.0, 34), Vector3(0, 1.0, 12)), "main gate passage is open")
	check(blocked.call(Vector3(-12, 1.0, 30), Vector3(-12, 1.0, 15)), "front curtain wall blocks")
	check(blocked.call(Vector3(36, 1.0, 8), Vector3(18, 1.0, 8)), "east breach is blocked by rubble")
	check(blocked.call(Vector3(36, 3.0, 8), Vector3(18, 3.0, 8)), "east breach blocked above the mounds")
	check(blocked.call(Vector3(-36, 1.0, 0), Vector3(-18, 1.0, 0)), "west curtain blocks")
	check(blocked.call(Vector3(0, 6.0, -40), Vector3(0, 6.0, -15)), "keep back wall blocks")
	check(blocked.call(Vector3(0, 1.0, -40), Vector3(0, 1.0, -15)), "keep base blocks")
	for p in [Vector3(0, 5.5, -14), Vector3(-12, 5.5, -16), Vector3(12, 5.5, -16), Vector3(18.8, 5.5, -20), Vector3(24, 5.5, -16),
			Vector3(-20, 5.5, -13), Vector3(-25.5, 2.5, -24.0), Vector3(-20, 2.5, -18), Vector3(-12, 2.5, -21), Vector3(-12, 2.5, -14)]:
		var q := PhysicsRayQueryParameters3D.create(palace.to_global(p), palace.to_global(p - Vector3(0, 3.0, 0)), 1)
		var hit := space.intersect_ray(q)
		check(not hit.is_empty(), "floor under %s" % p)
	# shelf blocks the hidden stair until solved
	check(blocked.call(Vector3(-25.5, 4.4, -17.5), Vector3(-25.5, 4.4, -21.0)), "secret shelf closes the stair")
	# ---- teleport + first-person screenshots
	await shot("01_overhead", Vector3(-40, 70, 70), Vector3(0, 0, -5), 55.0, true)
	await world_shot("00_existing_house_reference", Vector3(186.0, 5.2, -50.0), Vector3(200.1, 4.5, -42.5), 70.0)
	await shot("02_approach_path", Vector3(2.5, 2.0, 58), Vector3(0, 3.5, 24), 70.0)
	await shot("03_gate", Vector3(0.4, 1.7, 30), Vector3(0, 2.4, 18), 70.0)
	await shot("04_courtyard", Vector3(-3, 1.7, 19), Vector3(2, 3.5, -4), 70.0)
	await shot("05_throne_hall", Vector3(0.5, 5.1, -6.4), Vector3(-1.5, 5.0, -22), 70.0)
	await shot("06_eye_statue", Vector3(-3.2, 5.1, -21.2), Vector3(-6.4, 4.7, -24.6), 70.0)
	await shot("07_study_desk", Vector3(18.6, 5.1, -20.6), Vector3(18.7, 4.2, -23.8), 70.0)
	await shot("08_guard_hand", Vector3(23.2, 5.1, -15.4), Vector3(26.8, 4.7, -15.0), 70.0)
	await shot("09_chapel_heart", Vector3(-12.0, 5.1, -18.2), Vector3(-12.15, 4.3, -23.2), 70.0)
	await shot("10_laboratory", Vector3(-17.2, 5.1, -10.6), Vector3(-24.5, 4.2, -18.0), 70.0)
	# ---- puzzle: wrong order resets
	var puzzle = palace.get_node("PuzzleMechanisms/GuardianPuzzle")
	var eye = palace.get_node("PuzzleMechanisms/EyeGuardian")
	var hand = palace.get_node("PuzzleMechanisms/HandGuardian")
	var heart = palace.get_node("PuzzleMechanisms/HeartGuardian")
	var shelf := palace.get_node("PuzzleMechanisms/SecretShelf") as Node3D
	var shelf_closed: Vector3 = shelf.position
	hand.interact(player)
	await secs(0.3)
	check(hand.is_pressed, "hand panel presses in")
	await secs(3.2)
	check(not hand.is_pressed and puzzle.progress == 0, "wrong first guardian resets the sequence")
	eye.interact(player)
	await secs(1.4)
	heart.interact(player)
	await secs(3.5)
	check(not eye.is_pressed and not heart.is_pressed and puzzle.progress == 0, "eye then heart (wrong) resets")
	check(shelf.position.is_equal_approx(shelf_closed), "shelf stays closed after wrong attempts")
	# ---- right order
	eye.interact(player)
	await secs(1.4)
	hand.interact(player)
	await secs(1.4)
	heart.interact(player)
	await secs(1.0)
	check(puzzle.is_solved, "eye -> hand -> heart solves the puzzle")
	await secs(4.0)
	await shot("11_shelf_moving", Vector3(-23.4, 5.1, -14.8), Vector3(-25.3, 4.4, -19.4), 70.0)
	await secs(6.0)
	check(shelf.position.distance_to(shelf_closed) > 1.5, "secret shelf slid aside (%.2f m)" % shelf.position.distance_to(shelf_closed))
	await physics_frame
	await physics_frame
	check(not blocked.call(Vector3(-25.5, 4.4, -17.5), Vector3(-25.5, 4.4, -20.0)), "stair opening is clear after solving")
	check(flag("guardians_solved") and flag("shelf_open"), "puzzle flags set")
	await shot("12_secret_stair", Vector3(-25.4, 5.1, -16.8), Vector3(-25.5, 2.2, -22.5), 70.0)
	await shot("13_vault_corridor", Vector3(-25.3, 2.3, -23.8), Vector3(-17.0, 1.4, -23.8), 75.0)
	await shot("14_vault_storage", Vector3(-20.7, 2.3, -21.7), Vector3(-21.0, 1.3, -14.8), 75.0)
	await shot("15_cells", Vector3(-14.2, 2.3, -19.4), Vector3(-10.0, 1.2, -23.6), 75.0)
	await shot("16_specimen_chamber", Vector3(-12.6, 2.2, -11.0), Vector3(-11.8, 1.2, -17.3), 75.0)
	# ---- compartments
	var vial = palace.get_node("QuestItems/SpecimenCompartment/BloodVial")
	check(not vial.available, "vial not available before the compartment is found")
	var decoy = palace.get_node("InteractableObjects/CabinetDrawer")
	decoy.interact(player)
	await secs(1.2)
	check(decoy.is_open and not vial.available, "decoy cabinet opens but holds no vial")
	# interaction ray from the player eye toward the correct compartment
	player.global_position = palace.to_global(Vector3(-11.8, VFp(), -16.0))
	await physics_frame
	var eye_pos := palace.to_global(Vector3(-11.8, 0.65 + 1.0, -16.3))
	var aim := palace.to_global(Vector3(-11.8, 0.65 + 0.46, -17.25))
	var q2 := PhysicsRayQueryParameters3D.create(eye_pos, eye_pos + (aim - eye_pos).normalized() * 2.4, 129, [player.get_rid()])
	q2.collide_with_areas = true
	var hit2 := space.intersect_ray(q2)
	check(not hit2.is_empty() and hit2.collider.name == "SpecimenCompartment", "interaction ray finds the hidden compartment (%s)" % (hit2.collider.name if not hit2.is_empty() else "nothing"))
	var compartment = palace.get_node("QuestItems/SpecimenCompartment")
	compartment.interact(player)
	await secs(1.2)
	check(vial.available and vial.visible, "correct compartment reveals the vial")
	await physics_frame
	await physics_frame
	var aim2: Vector3 = vial.global_position + Vector3(0, 0.08, 0)
	var q3 := PhysicsRayQueryParameters3D.create(eye_pos, eye_pos + (aim2 - eye_pos).normalized() * 2.4, 129, [player.get_rid()])
	q3.collide_with_areas = true
	var hit3 := space.intersect_ray(q3)
	check(not hit3.is_empty() and hit3.collider == vial, "interaction ray reaches the vial (%s)" % (hit3.collider.name if not hit3.is_empty() else "nothing"))
	await shot("17_vial_revealed", Vector3(-11.8, 1.16, -16.75), Vector3(-11.8, 1.07, -17.7), 38.0)
	# ---- pickup
	var ok: bool = vial.collect(player)
	check(ok and inv.find(&"drekavac_blood") != -1, "vial collected into the inventory")
	var slot: int = inv.find(&"drekavac_blood")
	check(inv.slots[slot]["name"] == "Blood of a Dead Drekavac", "display name is correct")
	check(not vial.visible and vial.collected, "vial removed from the shelf")
	check(not vial.collect(player), "vial cannot be collected twice")
	var count := 0
	for s in inv.slots:
		if s.get("id", &"") == &"drekavac_blood":
			count += 1
	check(count == 1, "exactly one vial in the inventory")
	# ---- horror event runs, player keeps control
	await secs(2.8)
	check(flag("horror_done"), "horror event triggered")
	check(player.process_mode != Node.PROCESS_MODE_DISABLED and player.is_physics_processing(), "player keeps control during the event")
	await secs(10.0)
	check(inv.find(&"drekavac_blood") != -1, "item still held after the event")
	# ---- persistence through checkpoint restore
	inv.save_checkpoint()
	inv.restore_checkpoint()
	check(inv.find(&"drekavac_blood") != -1 and flag("blood_taken"), "inventory + flags survive checkpoint restore")
	# reload the level and confirm state restores without duplicates
	change_scene_to_file("res://Drekavac.tscn")
	await scene_changed
	await frames(12)
	palace = current_scene.get_node("PalaceRuins")
	player = get_first_node_in_group("player") as CharacterBody3D
	var vial2 = palace.get_node("QuestItems/SpecimenCompartment/BloodVial")
	var shelf2 := palace.get_node("PuzzleMechanisms/SecretShelf") as Node3D
	check(vial2.collected and not vial2.visible, "vial stays collected after reload")
	check(shelf2.position.distance_to(shelf_closed) > 1.5, "secret shelf stays open after reload")
	check(palace.get_node("PuzzleMechanisms/GuardianPuzzle").is_solved, "puzzle stays solved after reload")
	check(not vial2.collect(player), "no duplicate vial after reload")
	# ---- exit through the main gate
	var exitz := palace.get_node("Quest/ExitZone") as Area3D
	check(exitz != null, "exit zone exists")
	await shot("18_leaving", Vector3(0.0, 1.7, 14.0), Vector3(0, 2.0, 40.0), 70.0)
	finish()


func VFp() -> float:
	return 0.65


func world_shot(name: String, from: Vector3, at: Vector3, fov: float) -> void:
	await shot(name, palace.to_local(from), palace.to_local(at), fov, true)


func shot(name: String, from_local: Vector3, at_local: Vector3, fov: float, overhead := false) -> void:
	var cam := Camera3D.new()
	var torch := SpotLight3D.new()
	torch.spot_range = 28.0
	torch.spot_angle = 32.0
	torch.light_energy = 4.5
	torch.light_intensity_lumens = 480000.0  # same as the player's flashlight in Drekavac.tscn
	torch.shadow_enabled = true
	torch.position = Vector3(0.25, -0.25, 0)
	torch.visible = not overhead and from_local.z < -4.5
	cam.add_child(torch)
	cam.fov = fov
	cam.far = 900.0
	palace.add_child(cam)
	cam.position = from_local
	cam.look_at(palace.to_global(at_local), Vector3.UP)
	cam.make_current()
	var back := (from_local - at_local) * Vector3(1, 0, 1)
	back = back.normalized() * 1.4 if back.length() > 0.01 else Vector3.ZERO
	player.global_position = palace.to_global(from_local + back - Vector3(0, 1.6, 0)) if not overhead else player.global_position
	for hud_name in ["HealthHUD", "AdventureHUD"]:
		var hud := player.get_node_or_null(hud_name)
		if hud:
			hud.set("visible", false)
	await frames(24)
	var img := root.get_viewport().get_texture().get_image()
	img.save_jpg(out_dir + name + ".jpg", 0.86)
	cam.queue_free()
	await process_frame


func finish() -> void:
	say("RESULT %s (%d failures)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	for f in failures:
		say("  failed: " + f)
	var f := FileAccess.open(out_dir + "results.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	f.close()
	quit()
