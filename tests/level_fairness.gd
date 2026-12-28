extends SceneTree
## Checkpoints, safe rooms, cover and warnings in the Dancing Lady and Baba Roga levels.
## Run one level per process: --script res://tests/level_fairness.gd -- lady|baba

const LADY := "res://SerbianDancingLady.tscn"
const BABA := "res://baba_roga.tscn"
const Probe := preload("res://Items/interaction_probe.gd")

var _failures := 0
var _inventory: Node
var _completed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_inventory = root.get_node("AdventureInventory")
	var directory := "user://level_fairness_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	_inventory._checkpoint_store.directory = directory
	var which := OS.get_cmdline_user_args()
	var expected := 2 if which.is_empty() else which.size()
	if which.is_empty() or "lady" in which:
		await _test_lady()
	if which.is_empty() or "baba" in which:
		await _test_baba()
	for folder in [directory.path_join("campaigns"), directory]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	_check(_completed == expected, "every level test ran to its end")
	print("Level fairness: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_lady() -> void:
	_check(_inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the city")
	await scene_changed
	await _ticks(12)
	var id: String = _inventory._campaign_id
	var city := current_scene
	var player: CharacterBody3D = city._player
	var lady: CharacterBody3D = city.get_node("CharacterBody3D")
	_check(not city._checkpoint.resumed and lady.scripted, "a new chapter starts with the opening")
	_check(root.use_occlusion_culling and city.get_node("CityOptimizer/WallOccluder").occluder != null, "buildings hide what is behind them from the renderer")
	var tyres := city.get_node("StreetDetail").find_children("Tyres*", "MultiMeshInstance3D", false, false)
	_check(DisplayServer.get_name() == "headless" or tyres.size() > 1, "the town's clutter is cut into squares")
	_check(tyres.reduce(func(sum: int, part: MultiMeshInstance3D) -> int: return sum + part.multimesh.instance_count, 0) == 61, "no tyre is lost in the cutting")
	_test_notes(city, player)
	_check(city._gramophone_total == 6 and get_nodes_in_group(&"gramophone").size() == 6, "one player has six gramophones")

	_inventory.take(&"headlamp", "Headlamp", _inventory.source_key(city.get_node("Restaurant/EmptyInterior/DiningRoom/HeadlampPickup")))
	_inventory.take(&"sledgehammer", "Sledgehammer", _inventory.source_key(city.get_node("Restaurant/SledgehammerPickup")))
	await _ticks(4)
	_check(not lady.scripted, "the hammer hands her back to her own behavior")

	# Safe rooms.
	lady.set_physics_process(false)
	for entry: Array in city.CURB_CARS:
		var car: StaticBody3D = city.get_node("ParkedVehicles").get_node(entry[0])
		await _place(player, car.exit_point.global_position + Vector3.UP * 1.05)
		car.interact(player)
		await _ticks(5)
		var hid: bool = player.is_hiding()
		car.leave(player)
		await _ticks(5)
		_check(hid and not player.is_hiding() and player.is_on_floor(), "the player can hide in %s and get out" % entry[0])
	# She runs up to a car trunk, but someone inside a truck is hidden from her.
	for entry: Array in [["Truck3", false], ["CurbTruck2", false], ["CurbSedan3", true], ["CurbHatchback4", true]]:
		var car: StaticBody3D = city.get_node("ParkedVehicles").get_node(entry[0])
		await _place(player, car.exit_point.global_position + Vector3.UP * 1.05)
		car.interact(player)
		lady.global_position = car.exit_point.to_global(Vector3(0, 0, -10))
		lady._cooldown_left = 0.0
		lady._state = lady.State.CHASING
		lady._update_city_encounter(0.016)
		_check(player.is_hiding() and (lady._state == lady.State.CHASING) == entry[1], "she %s someone in %s" % ["comes for" if entry[1] else "stops chasing", entry[0]])
		lady._resume_patrol()
		car.leave(player)
		await _ticks(5)
	await _place(player, Vector3(-26.3, 1.12, 48.6))
	player.change_mental_health(40.0 - player.mental_health)
	await _ticks(120)
	_check(player.mental_health > 41.0, "resting in the restaurant steadies the player (%.1f)" % player.mental_health)
	lady._cooldown_left = 0.0
	lady._state = lady.State.CHASING
	lady._update_city_encounter(0.016)
	_check(lady._state == lady.State.PATROL, "she gives up at the restaurant door")
	_check(not city.is_refuge(city.get_node("Hospital")), "the hospital is not a refuge")

	# Her song.
	var song: AudioStreamPlayer3D = lady.get_node("DistantDanceMusic")
	var loud: Array[float] = []
	var pitch: Array[float] = []
	lady.animation_player.play(lady.WALK)
	for gap: float in [40.0, 10.0]:
		lady.global_position = player.global_position + Vector3(0, -1, gap)
		var sum := 0.0
		await _ticks(150)
		for tick in 200:
			await physics_frame
			sum += song.pitch_scale
		loud.append(song.volume_db)
		pitch.append(sum / 200.0)
	_check(song.playing and loud[1] > loud[0] + 10.0, "her song grows louder as she nears %s" % [loud])
	_check(pitch[1] < pitch[0] - 0.08, "her song sinks out of tune as she nears %s" % [pitch])
	lady._begin_noticing()
	await _ticks(2)
	_check(not song.playing, "the song stops dead when she notices the player")
	lady._end_gaze()
	lady._resume_patrol()

	# Two gramophones, then a retry.
	var broken: Array[NodePath] = []
	for path: String in ["Apartments3Story2/EmptyInterior/Level_02/Apartment_04/GramophoneTable", "Apartments5Story/EmptyInterior/Level_02/Apartment_03/GramophoneTable"]:
		broken.append(NodePath(path))
		city.get_node(path).break_apart()
	await _place(player, Vector3(18.0, 4.1, 47.0))
	player.captor = lady
	await _ticks(80)
	_check(not _inventory.world_flags.has("checkpoint/serbian_dancing_lady/anchor") or city._checkpoint._pending, "nothing is saved while she holds the player")
	player.captor = null
	await _ticks(80)
	_check(not city._checkpoint._pending, "the milestone is saved once the player is free")
	player.take_damage(1000)
	player._retry_level()
	await scene_changed
	await _ticks(12)
	await _check_resumed_city(broken, "a retry")

	# The same checkpoint from disk, as after closing the game.
	_inventory.close_campaign()
	_inventory.world_flags = {}
	_check(_inventory.open_solo_campaign(id, LADY) == OK, "the campaign opens again")
	await scene_changed
	await _ticks(12)
	await _check_resumed_city(broken, "a reopened save")
	var saved: Dictionary = _inventory.read_campaign(id)["state"]
	var shared: Dictionary = _inventory.shared_checkpoint(_inventory.chapter_start(saved))
	_check(shared["collected"].is_empty() and shared["world_flags"].is_empty(), "co-op starts the chapter from its beginning")
	_check(_inventory.is_shared_checkpoint(shared), "the co-op start is a valid checkpoint")

	# The last dance ends the safety.
	city = current_scene
	for gramophone in get_nodes_in_group(&"gramophone"):
		gramophone.break_apart(false)
	for piece in _inventory.PATIENT_LIST_PIECES:
		_inventory.take(&"patient_list", "Patient List")
	await _ticks(130)
	_check(city.can_take_dance_photo() and not city.is_refuge(city.get_node("Restaurant")), "no refuge remains for the last dance")
	_check(city._refuges._over, "the warm lights go out for the last dance")
	_inventory.close_campaign()

	# Two more gramophones for every friend.
	for players: int in [2, 3]:
		root.get_node("Party").chapter_player_count = players
		change_scene_to_file(LADY)
		await scene_changed
		await _ticks(5)
		_check(current_scene._gramophone_total == 4 + 2 * players and get_nodes_in_group(&"gramophone").size() == 4 + 2 * players,
			"%d players have %d gramophones" % [players, current_scene._gramophone_total])
	root.get_node("Party").chapter_player_count = 0
	_completed += 1


func _check_resumed_city(broken: Array[NodePath], label: String) -> void:
	var city := current_scene
	var player: CharacterBody3D = city._player
	var lady: CharacterBody3D = city.get_node("CharacterBody3D")
	_check(city._checkpoint.resumed, "%s continues mid-chapter" % label)
	_check(player.has_inventory_item(&"sledgehammer") and player.has_inventory_item(&"headlamp"), "%s keeps the tools" % label)
	_check(broken.all(func(path: NodePath): return city.get_node(path).broken) and city._gramophones_broken == broken.size(),
		"%s keeps the broken gramophones (%d)" % [label, city._gramophones_broken])
	await _ticks(30)
	_check(city.building_at(player.global_position - Vector3.UP) == city.get_node("Motel"), "%s starts in the motel (%s)" % [label, player.global_position])
	_check(player.is_on_floor() or absf(player.velocity.y) < 0.5, "%s stands on the floor" % label)
	_check(not lady.scripted and lady._cooldown_left > 5.0, "%s gives the player a moment before she hunts" % label)
	_check(lady.global_position.distance_to(player.global_position) > 12.0, "%s starts away from her" % label)


func _test_notes(city: Node3D, player: CharacterBody3D) -> void:
	var probe := Probe.new()
	probe.exclude(player.get_rid())
	var camera := Camera3D.new()
	city.add_child(camera)
	for note: Node3D in city.get_node("TownNotes").get_children():
		var face := note.global_basis.z
		var sides := [Vector3.ZERO]
		if face.y > 0.5:
			sides = [Vector3(0.6, 0, 0), Vector3(-0.6, 0, 0)]
		var readable := false
		for side: Vector3 in sides:
			camera.look_at_from_position(note.global_position + face * 0.7 + side, note.global_position, Vector3.UP)
			readable = readable or probe.target(camera, 2.75) == note
		_check(readable, "%s can be read" % note.name)
		var back := PhysicsRayQueryParameters3D.create(note.global_position + face * 0.1, note.global_position - face * 0.15, 1, [note.get_rid()])
		_check(not city.get_world_3d().direct_space_state.intersect_ray(back).is_empty(), "%s lies against a surface" % note.name)
	# The added cars stand on clear asphalt with room to get in and out.
	for entry: Array in city.CURB_CARS:
		var car: StaticBody3D = city.get_node("ParkedVehicles").get_node(entry[0])
		var body: CollisionShape3D = car.get_node("BodyCollision")
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body.shape
		query.transform = body.global_transform.translated(Vector3.UP * 0.1)
		query.collision_mask = 1
		query.exclude = [car.get_rid()]
		var hits := city.get_world_3d().direct_space_state.intersect_shape(query)
		_check(car.is_in_group(&"city_vehicle") and hits.is_empty(), "%s is clear %s" % [entry[0], hits.map(func(hit): return hit.collider.name)])
	var first := city.get_node("TownNotes").get_child(0)
	first.interact(player)
	_check(player.inventory_menu.is_open(), "reading a note opens it")
	player.inventory_menu.close()
	camera.queue_free()


func _test_baba() -> void:
	_check(_inventory.open_solo_campaign("", BABA) == OK, "a campaign opens at Baba Roga's")
	await scene_changed
	await _ticks(20)
	var level := current_scene
	var player: CharacterBody3D = level.player
	var witch: CharacterBody3D = level.witch
	var quest := level.get_node("Quest")
	_check(not quest.resumed(), "a new chapter starts at the summit")
	var hearth: OmniLight3D = level.get_node("BabaRogasHouse/Basement/Cauldron/HearthLight")
	for plant: Terrain3DMeshAsset in level.get_node("Terrain3D").assets.mesh_list:
		_check(not plant.visibility_layers & hearth.shadow_caster_mask, "the cauldron leaves %s out of its shadows" % plant.name)
	_check(DisplayServer.get_name() == "headless" or level.get_node("Terrain3D").material.shader_override_enabled, "the ground uses the lighter shader")
	var heading := player.rotation.y
	var moon: Vector3 = level.moon.global_position
	player.look_at(Vector3(moon.x, player.global_position.y, moon.z))
	await _ticks(2)
	_check(player.camera.far == level.clear_view, "the moon still shines through the fog")
	player.rotation.y += PI
	await _ticks(2)
	await process_frame  # the reach is set once per drawn frame, and a slow one holds both ticks
	await process_frame
	_check(player.camera.far == level.FOG_END, "nothing behind the fog is drawn")
	level.settings.values.fog = false
	await _ticks(2)
	_check(player.camera.far == level.clear_view and level.clear_view > level.FOG_END, "the whole view is drawn when the fog is off")
	level.settings.values.fog = true
	player.rotation.y = heading
	var start := player.global_position
	witch.set_physics_process(false)

	# Every new hiding place can be entered and left.
	for label: String in ["CampCrate", "ParlorCabinet"]:
		var spot := quest.get_node(label)
		await _place(player, spot.exit_point.global_position + Vector3.UP * 1.05)
		spot.interact(player)
		await _ticks(5)
		_check(player.is_hiding(), "the player can hide in %s" % label)
		spot.leave(player)
		await _ticks(5)
		_check(not player.is_hiding(), "the player can leave %s" % label)
	# She still walks past the cabinet and the crate.
	var map: RID = witch.navigation.get_navigation_map()
	for marker in witch.patrol_markers:
		var on_map := NavigationServer3D.map_get_closest_point(map, marker.global_position)
		for label: String in ["CampCrate"]:
			_check(on_map.distance_to(quest.get_node(label).global_position) > 2.0, "%s stays clear of %s" % [label, marker.name])

	# Speeds: a sprint always wins, at any sanity.
	witch.target = player
	witch.since_seen = 0.0
	for sanity: float in [100.0, 50.0, 0.0]:
		player.change_mental_health(sanity - player.mental_health)
		witch.global_position = player.global_position + Vector3(3, -1, 0)
		var near: float = witch._current_chase_speed()
		_check(near < player.sprint_speed - 0.35, "at %d sanity she runs %.1f, under the player's sprint" % [sanity, near])
	player.change_mental_health(50.0)
	witch.target = null

	# Her staff.
	var audio: Node3D = level.audio
	witch.global_position = player.global_position + Vector3(8, -1, 0)
	audio.staff_tap_left = 0.0
	witch.state = witch.State.SNEAK
	witch.velocity = Vector3(1.2, 0, 0)
	audio.staff_taps.stop()
	audio._update_staff_taps(0.1)
	_check(not audio.staff_taps.playing, "her staff is silent while she creeps")
	# On patrol she walks past a player hidden in the campsite crate, knocking as she goes.
	var crate := quest.get_node("CampCrate")
	await _place(player, crate.exit_point.global_position + Vector3.UP * 1.05)
	crate.interact(player)
	witch.velocity = Vector3.ZERO
	witch.global_position = NavigationServer3D.map_get_closest_point(map, Vector3(-35, 0, 9))
	witch.reset_physics_interpolation()
	witch.roam_stage = 2
	witch.leaving_cauldron = false
	witch.cauldron_time = 60.0
	witch.patrol_marker_index = 4
	witch._start_patrol()
	witch.patrol_left = 60.0
	witch.set_physics_process(true)
	var taps := 0
	# Counted by the timer: headless runs faster than the sound plays.
	var countdown: float = audio.staff_tap_left
	var walked := 0.0
	var last := witch.global_position
	for tick in 480:
		await physics_frame
		taps += int(audio.staff_tap_left > countdown)
		countdown = audio.staff_tap_left
		walked += witch.global_position.distance_to(last)
		last = witch.global_position
	_check(walked > 8.0 and witch.state == witch.State.PATROL, "she passes the crate without noticing (%.1f m, state %d)" % [walked, witch.state])
	_check(taps >= 4, "her staff knocks as she walks (%d knocks)" % taps)
	witch.set_physics_process(false)
	crate.leave(player)
	await _ticks(3)

	# Offerings, a photo among them, survive a retry.
	for item: Array in [[&"flashlight", "Flashlight"], [&"salt_jar", "Salt"], [&"lighter", "Lighter"], [&"cake_note", "Birthday Card"]]:
		_inventory.take(item[0], item[1])
	var image := Image.create(900, 600, false, Image.FORMAT_RGB8)
	image.fill(Color.DARK_OLIVE_GREEN)
	_inventory.take(&"baba_roga_photo", "Photo", "", null, ImageTexture.create_from_image(image))
	_inventory.flashlight_charge = 3.0
	await _place(player, Vector3(-108.2, 17.2, -20.0))
	var offerings := level.get_node("MountainEyeSocket/Offerings")
	offerings.get_node("Photo").interact(player)
	offerings.get_node("Salt").interact(player)
	await _ticks(80)
	player.take_damage(1000)
	player._retry_level()
	await scene_changed
	await _ticks(40)
	level = current_scene
	player = level.player
	offerings = level.get_node("MountainEyeSocket/Offerings")
	_check(level.get_node("Quest").resumed(), "a retry continues mid-chapter")
	_check(offerings.get_node("Photo").filled and offerings.get_node("Salt").filled and not offerings.get_node("Lighter").filled,
		"placed offerings stay placed")
	_check(offerings.get_node("Photo").placed_photo() != null, "the placed photo keeps its picture")
	_check(_inventory.find(&"lighter") >= 0 and _inventory.find(&"salt_jar") < 0, "carried offerings stay carried")
	_check(_inventory.flashlight_charge >= 49.0, "a retry never starts with a dead flashlight")
	_check(player.global_position.distance_to(Vector3(-106.5, 16, -17.6)) < 3.5 and player.global_position.distance_to(start) > 50.0,
		"a retry starts by the ritual hollow (%s)" % player.global_position)
	_check(player.is_on_floor(), "the player stands on the ground after a retry")
	# Moving on drops the old chapter's notes from the save.
	_inventory.save_checkpoint()
	change_scene_to_file(LADY)
	await scene_changed
	await _ticks(10)
	_check(not _inventory.world_flags.keys().any(func(key): return str(key).begins_with("checkpoint/")), "the next chapter starts clean")
	_check(not current_scene._checkpoint.resumed, "the next chapter starts at its beginning")
	_inventory.close_campaign()
	_completed += 1


func _place(player: CharacterBody3D, point: Vector3) -> void:
	player.global_position = point
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	await _ticks(20)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
