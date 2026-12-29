extends Node
## In-engine playthrough test of the final chapter with the real level, the real player controller
## (movement through the move_* input actions, interaction through the Interact action) and the real
## Drekavac AI. Writes log.txt and screenshots to --out. Run windowed (never headless):
##   Godot.exe --path . res://Models/DrekavacCamp/drekavacmountainritual/ritual/tools/test_final_quest.tscn -- --out=<dir>
## The player is kept alive (health topped up) so one run covers every stage; deaths are tested by
## the explicit reload steps instead.

const LEVEL := "res://Drekavac.tscn"
var args := {}
var out_dir := ""
var level: Node
var player: CharacterBody3D
var creature: CharacterBody3D
var sys: Node
var log_lines: PackedStringArray = []
var fails := 0
var _target := Vector3.INF
var _fps_samples: Array[float] = []
var _immortal := true


func _log(s: String) -> void:
	var line := "[%7.1f] %s" % [Time.get_ticks_msec() / 1000.0, s]
	print(line)
	log_lines.append(line)
	_flush()


func _flush() -> void:
	var f := FileAccess.open(out_dir + "/log.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
		f.close()


func check(cond: bool, what: String) -> void:
	_log(("PASS " if cond else "FAIL ") + what)
	if not cond:
		fails += 1


func shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_jpg("%s/%s.jpg" % [out_dir, name], 0.88)
	_log("shot " + name)


func _light_report(where: String) -> void:
	var lights: PackedStringArray = []
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var d := l as DirectionalLight3D
		if d.is_visible_in_tree() and d.light_energy > 0.0:
			lights.append("%s(%.2f, mask %d)" % [d.get_path(), d.light_energy, d.light_cull_mask])
	var env := get_viewport().find_world_3d().environment
	var envs: PackedStringArray = []
	for w in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		envs.append("%s:%s" % [w.name, (w as WorldEnvironment).environment.resource_path if (w as WorldEnvironment).environment else "none"])
	var sky_shader := ""
	if env and env.sky and env.sky.sky_material is ShaderMaterial:
		sky_shader = (env.sky.sky_material as ShaderMaterial).shader.resource_path
	elif env and env.sky and env.sky.sky_material:
		sky_shader = env.sky.sky_material.get_class()
	var cam := get_viewport().get_camera_3d()
	var attrs := cam.attributes if cam else null
	var world_attrs := get_viewport().find_world_3d().camera_attributes
	_log("  light@%s: env=%s bg=%d sky=%s exposure=%.2f lights=[%s] envs=[%s] cam_attr=%s world_attr=%s" % [where,
		env.resource_path if env else "none", env.background_mode if env else -1, sky_shader,
		env.tonemap_exposure if env else 0.0, ", ".join(lights), ", ".join(envs),
		attrs.get_class() if attrs else "none", world_attrs.get_class() if world_attrs else "none"])


func secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, false).timeout


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# chapters now resume from saved checkpoints: use a fresh folder so real saves are never touched
	AdventureInventory._checkpoint_store.directory = "user://final_quest_%d" % Time.get_unix_time_from_system()
	DirAccess.make_dir_recursive_absolute(AdventureInventory._checkpoint_store.directory)
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var parts := s.split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	out_dir = args.get("out", "user://final_quest_test")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_tree().create_timer(float(args.get("timeout", "1500")), true, false, true).timeout.connect(func():
		_log("TIME LIMIT reached")
		_finish())
	_run.call_deferred()


# ---------------------------------------------------------------- level helpers
func _load_level() -> void:
	level = load(LEVEL).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await secs(2.0)
	player = level.get_node("CharacterBody3D")
	creature = level.get_node_or_null("DrekavacCreature")
	sys = level.get_node("DrekavacMountainRitual/ForgottenSanctuary/RitualSystems")
	player.health_changed.connect(func(h: int) -> void:
		if _immortal and h < 40 and h > 0:
			player.health = 100
			player.health_changed.emit(100))


func _unload_level() -> void:
	_safe_pos = Vector3.INF
	Input.action_release(&"move_forward")
	Input.action_release(&"interact")
	get_tree().paused = false
	level.queue_free()
	await secs(1.0)


func _ground(p: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN * 60.0)
	var hit: Dictionary = space.intersect_ray(q)
	if hit:
		return hit.position
	var t := level.get_node_or_null("Terrain3D")
	if t and t.data:
		p.y = t.data.get_height(p)
	return p


## Terrain3D builds collision only around the camera, so after a jump the player is held in place
## until the ground under them has collision (otherwise they fall through the world).
func _teleport(p: Vector3, face: Vector3) -> void:
	var target := _ground(p) + Vector3.UP * 0.2
	var settled := false
	for i in 300:
		player.global_position = target
		player.velocity = Vector3.ZERO
		_face(face)
		player.reset_physics_interpolation()
		await get_tree().physics_frame
		# from high above, so the first hit is the top surface (stairs, paving) and never the
		# terrain underneath a collider the ray would start inside
		var q := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 40.0, target + Vector3.DOWN * 8.0, 1, [player.get_rid()])
		var hit: Dictionary = level.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target = hit.position + Vector3.UP * 0.1
			player.global_position = target
			player.velocity = Vector3.ZERO
			settled = true
			break
	if not settled:
		_log("  WARN no ground collision at %s" % target)
	_safe_pos = target
	await secs(0.6)
	if player.global_position.y < target.y - 3.0:
		_log("  WARN player fell after teleport: %s (target %s)" % [player.global_position, target])


func _face(point: Vector3, pitch := 0.0) -> void:
	var d := point - player.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	var head := player.get_node("Head") as Node3D
	# pitch from the real eye position (the body origin is not at the feet)
	var eye := (player.get("camera") as Node3D).global_position if player.get("camera") else player.global_position + Vector3.UP * 1.5
	var de := point - eye
	var flat := Vector2(de.x, de.z).length()
	head.rotation.x = clampf(atan2(de.y, flat) if pitch == 0.0 else pitch, -1.2, 1.2)


## Walk with the real controller (move_forward) towards `p`, steering by turning the body.
func _walk_to(p: Vector3, max_time: float, stop := 0.9) -> bool:
	var t := 0.0
	var last := player.global_position
	var stuck := 0.0
	Input.action_press(&"move_forward")
	while t < max_time:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var d := p - player.global_position
		d.y = 0.0
		if d.length() < stop:
			break
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-d.x, -d.z), 0.25)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if player.global_position.distance_to(last) < 0.02:
			stuck += get_physics_process_delta_time()
		else:
			stuck = 0.0
		last = player.global_position
		if stuck > 3.0:
			break
	Input.action_release(&"move_forward")
	var flat := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
	return flat < stop + 0.6


func _hold(target: Node3D, look_at: Vector3, seconds: float) -> void:
	_face(look_at)
	await secs(0.25)
	player.call("_update_pickup_target")
	var aimed: Variant = player.get("aimed_interaction")
	_log("  hold: player %s, %.2f m from %s, aiming at %s" % [player.global_position,
		player.global_position.distance_to(target.global_position), target.name,
		(aimed as Node).name if aimed is Node else "nothing"])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# the controller reacts to the real key (it ignores synthetic action events), so press E
	var press := InputEventKey.new()
	press.device = _interact_device()
	press.physical_keycode = KEY_E
	press.keycode = KEY_E
	press.pressed = true
	Input.parse_input_event(press)
	var t := 0.0
	while t < seconds:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await secs(0.1)
		t += 0.1
		if t > 0.15 and t < 0.25:
			var ch: Node = sys.get_node("Gameplay/RitualManager/Channel")
			_log("  interact held=%s channel_target=%s progress=%.2f" % [Input.is_action_pressed(&"interact"),
				ch.get("active_target"), ch.call("progress_of", target)])
	var release := InputEventKey.new()
	release.device = _interact_device()
	release.physical_keycode = KEY_E
	release.keycode = KEY_E
	release.pressed = false
	Input.parse_input_event(release)


## The project's Interact binding carries a device id (16 in Godot 4.7 project files); a synthetic
## key event only matches the action with the same id.
func _interact_device() -> int:
	for e in InputMap.action_get_events(&"interact"):
		if e is InputEventKey:
			return e.device
	return 0


## Why the AI's own BridgeRoute builder rejected a log (for the report).
func _probe_ai_bridges() -> void:
	var river: Node = creature.get("river")
	var terrain: Node = creature.get("terrain")
	for node in creature.get("log_bridges"):
		var mesh := (node as Node).get_node_or_null("Model/dead_tree_trunk") as MeshInstance3D
		var body := (node as Node).get_node_or_null("TrunkCollision") as StaticBody3D
		if not mesh or not body:
			_log("  probe %s: missing mesh/body" % node.name)
			continue
		var bounds := mesh.mesh.get_aabb()
		var c := bounds.get_center()
		var a := mesh.to_global(Vector3(bounds.position.x, c.y, c.z))
		var b := mesh.to_global(Vector3(bounds.end.x, c.y, c.z))
		var flat := b - a
		flat.y = 0.0
		var ax := flat.normalized()
		var st := a - ax * 1.5
		var sides := Vector2i(river.bank_side(st), river.bank_side(b + ax * 1.5))
		var why := "ok"
		if sides.x == 0 or sides.x != -sides.y:
			why = "bank sides %s" % sides
		else:
			var q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, body.collision_layer, [creature.get_rid(), player.get_rid()])
			var length := flat.length() + 3.0
			var n := ceili(length / 0.45)
			for i in n + 1:
				var p := st + ax * (length * i / n)
				q.from = p + Vector3.UP * 8.0
				q.to = p - Vector3.UP * 8.0
				var hit: Dictionary = level.get_world_3d().direct_space_state.intersect_ray(q)
				var h: float = terrain.data.get_height(p)
				if hit.get("collider") == body:
					h = maxf(h, hit.position.y) if is_finite(h) else hit.position.y
				p.y = h
				if not is_finite(h) or river.is_in_water(p, 0.015):
					why = "sample %d/%d wet at %s (hit %s, layer %d)" % [i, n, p, hit.get("collider"), body.collision_layer]
					break
		_log("  probe AI route %s: %s" % [node.name, why])


func R(key: String) -> Variant:
	return RitualState.get_flag(key)


## Watchdog: if the player drops far below the last safe spot, log where it happened and put
## them back (so one fall does not ruin every later step of the run).
var _safe_pos := Vector3.INF
var _falls := 0


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree() or not _safe_pos.is_finite():
		return
	if player.is_on_floor() and player.global_position.distance_to(_safe_pos) < 400.0:
		if player.global_position.y > _safe_pos.y - 6.0:
			_safe_pos = player.global_position
	elif player.global_position.y < _safe_pos.y - 25.0:
		_falls += 1
		_log("  FELL through the world near %s (now %s) - put back" % [_safe_pos, player.global_position])
		player.global_position = _safe_pos + Vector3.UP * 0.3
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()


func _process(_delta: float) -> void:
	if sys and RitualState.encounter_active():
		_fps_samples.append(Engine.get_frames_per_second())


# ---------------------------------------------------------------- the run
func _run() -> void:
	_log("=== final quest test (Godot %s)" % Engine.get_version_info().string)
	AdventureInventory.world_flags.clear()
	await _load_level()
	var boss := sys.get_node("Gameplay/BossEncounterManager")
	var manager := sys.get_node("Gameplay/RitualManager")
	var altar := sys.get_node("AltarRitual") as Node3D
	var circle := sys.get_node("BindingCircle") as Node3D
	# --- items found the normal way: map and cross in the village, blood in the palace vault
	var map_pickup := level.get_node_or_null("Campside/EastHouseRuin/painted_wooden_cabinet_1k/WorldMap")
	var cross_pickup := level.get_node_or_null("Campside/RuinedChurch/Altar stone/AltarCross")
	var vial := level.get_node_or_null("PalaceRuins/QuestItems/SpecimenCompartment/BloodVial")
	check(map_pickup != null and cross_pickup != null and vial != null, "map, cross and vial pickups exist in the level")
	if map_pickup:
		map_pickup.collect(player)
	if cross_pickup:
		cross_pickup.collect(player)
	for f in ["visited", "read_journal", "guardians_solved", "entered_vault", "read_final_note", "compartment_open"]:
		PalaceState.set_flag(f)
	if vial:
		vial.set_available(true)
		vial.collect(player)
	check(RitualState.has_cross() and RitualState.has_blood(), "cross and blood in the inventory")
	PalaceState.set_flag("left_with_blood")
	var note := level.get_node_or_null("PalaceRuins/QuestItems/SpecimenCompartment/RitualResearchNote")
	check(note != null, "research note next to the vial")
	if note:
		note.interact(player)
		await secs(0.8)
		await shot("01_research_note")
		player.inventory_menu.close()
	check(AdventureInventory.world_flags.get("drekavac_mountain/hidden_sanctuary_location_revealed", false), "sanctuary revealed on the map by the note")
	player.inventory_menu.open_world_map()
	await secs(0.6)
	await shot("02_map_with_sanctuary")
	_light_report("start")
	player.inventory_menu.close()
	var clue := level.get_node_or_null("Campside/RuinedChurch/Altar stone/ParishPage")
	check(clue != null, "parish page placed beside the village cross")
	AdventureInventory.save_checkpoint()
	# --- the log crossing: real walk west over the south log while carrying the blood
	if creature:
		_log("  creature: spawned=%s can_process=%s pos=%s home=%s director=%s log_bridges=%d group=%d" % [
			creature.get("spawned"), creature.can_process(), creature.global_position, creature.get("home"),
			creature.get("director"), (creature.get("log_bridges") as Array).size(),
			get_tree().get_nodes_in_group(&"drekavac_log_bridge").size()])
	if creature and (creature.get("bridges") as Array).is_empty():
		_probe_ai_bridges()
	var bridges: Array = boss.call("log_routes")
	check(bridges.size() >= 1, "%d log crossings available for the creature" % bridges.size())
	if bridges.size() > 0:
		var route = bridges[0]
		var east: int = route.entry_index(creature.get("home"))
		var start: Vector3 = route.entry(east)
		var end: Vector3 = route.entry(1 - east)
		var axis := (end - start).normalized()
		await _teleport(start - axis * 6.0, end)
		_log("walking over the log %s -> %s" % [start, end])
		var on_log_samples := 0
		var creature_on_log := false
		var bridge_shot := false
		Input.action_press(&"move_forward")
		var t := 0.0
		while t < 30.0 and player.global_position.distance_to(end) > 2.0:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			var d := end - player.global_position
			player.rotation.y = atan2(-d.x, -d.z)
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if route.covers(player.global_position):
				on_log_samples += 1
			if is_instance_valid(creature) and route.covers(creature.global_position):
				creature_on_log = true
			if t > 4.0 and not bridge_shot:
				bridge_shot = true
				Input.action_release(&"move_forward")
				_face(creature.global_position if is_instance_valid(creature) else start)
				await shot("03_bridge_encounter")
				Input.action_press(&"move_forward")
		Input.action_release(&"move_forward")
		check(R(RitualState.BRIDGE_ENCOUNTER), "bridge encounter triggered on the log")
		check(not creature_on_log, "creature never stepped onto the log during the encounter")
		var river := level.get_node("River")
		check(not river.is_in_water(player.global_position + Vector3.UP * 0.22), "player crossed without falling in (%d samples on the log)" % on_log_samples)
		await _walk_to(end + axis * 25.0, 10.0)
		await secs(8.0)
		var journey := get_tree().get_first_node_in_group(&"ritual_return_journey")
		var wait := 0.0
		while creature.get("director") != null and wait < 40.0:
			await secs(0.5)
			wait += 0.5
		_log("  the bridge scene let go of it after %.1f s (state %d, step %d)" % [wait, journey.state, journey._bridge_step])
		check(creature.visible and creature.get("director") == null and creature.get("shadow_only"),
			"creature follows on its own, without attacking, while the player carries the blood")
	# --- up the mountain: a stretch of the real trail on foot
	var curve := level.get_node("DrekavacMountainRitual/MountainPaths/MainWindingPath/RouteCurve") as Path3D
	var baked := curve.curve.get_baked_points()
	await _teleport(curve.to_global(baked[0]), curve.to_global(baked[10]))
	var start_climb := player.global_position
	var idx := 0
	var t2 := 0.0
	while t2 < 45.0 and idx < baked.size() - 1:
		var p := curve.to_global(baked[idx])
		while idx < baked.size() - 1 and Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < 3.0:
			idx += 1
			p = curve.to_global(baked[idx])
		var ok := await _walk_to(p, 4.0, 2.5)
		t2 += 4.0 if not ok else 1.0
	_log("climbed %.0f m of trail on foot (reached point %d/%d)" % [start_climb.distance_to(player.global_position), idx, baked.size()])
	await shot("04_trail")
	# --- it comes after the player: over the river and up the mountain, at a distance
	var follow := 0.0
	while follow < 300.0 and creature.global_position.distance_to(player.global_position) > 60.0:
		await secs(1.0)
		follow += 1.0
	var river_side: Node = level.get_node("River")
	check(river_side.bank_side(creature.global_position) == river_side.bank_side(player.global_position),
		"creature followed the player over the river (%.0f m away after %.0f s)" % [creature.global_position.distance_to(player.global_position), follow])
	check(player.health == 100, "it did not attack on the way")
	# --- the sanctuary
	var gate := curve.to_global(baked[baked.size() - 30])
	await _teleport(gate, circle.global_position)
	# the Heart guardian stands on the gate axis, so aim a little to the side of it
	var inside := circle.global_position + (gate - circle.global_position).normalized().rotated(Vector3.UP, 0.55) * 8.0
	var walked_in := await _walk_to(inside, 25.0, 1.5)
	_log("  walked from the gate onto the platform: %s (at %s)" % [walked_in, player.global_position])
	if not walked_in:
		await _teleport(inside, circle.global_position)
	await secs(1.0)
	check(R(RitualState.SANCTUARY_DISCOVERED), "sanctuary discovered on entering")
	check(boss.phase == 0, "the creature does not attack on entry")
	await shot("05_sanctuary_arrival")
	_light_report("sanctuary")
	# --- the cross
	var altar_front := altar.to_global(Vector3(0, 0, 2.0))
	if not await _walk_to(altar_front, 20.0, 0.5):
		_log("  could not walk to the altar (at %s) - placed in front of it" % player.global_position)
		await _teleport(altar_front, altar.to_global(Vector3(0, 1.6, 0)))
	await _hold(altar, altar.to_global(Vector3(0, 1.6, 0)), 2.8)
	check(R(RitualState.CROSS_PLACED) and not RitualState.has_cross(), "cross set into the altar (not duplicated)")
	await secs(1.5)
	_face(altar.to_global(Vector3(0, 1.66, -0.45)))
	player.get_node("Head").rotation.x = -0.25
	await shot("06_cross_in_altar")
	# --- the blood
	await _hold(altar, altar.to_global(Vector3(0, 1.4, 0.1)), 2.0)
	await shot("07_pouring")
	await _hold(altar, altar.to_global(Vector3(0, 1.4, 0.1)), 1.6)
	check(R(RitualState.BLOOD_POURED) and not RitualState.has_blood(), "blood poured, vial consumed")
	await secs(5.0)
	await shot("08_blood_in_channels")
	await secs(9.0)
	check(boss.phase in [1, 2, 3], "the Drekavac answers and comes")
	# --- the lure, sped up
	var river2 := level.get_node("River")
	var in_water := 0
	var crossed_on_log: bool = river2.bank_side(creature.global_position) == river2.bank_side(player.global_position)
	Engine.time_scale = 4.0
	var t3 := 0.0
	while not boss.creature_has_arrived() and t3 < 200.0:
		await secs(0.5)
		t3 += 0.5
		if is_instance_valid(creature):
			if river2.is_in_water(creature.global_position + Vector3.UP * 0.3):
				in_water += 1
			for r in boss.call("log_routes"):
				if r.covers(creature.global_position):
					crossed_on_log = true
		if int(t3 * 2) % 20 == 0 and is_instance_valid(creature):
			_log("  lure: creature at %s, stage %d" % [creature.global_position, RitualState.lure_stage()])
	Engine.time_scale = 1.0
	check(crossed_on_log, "the creature crossed the river on the log, or was over already")
	check(in_water == 0, "the creature never entered the water")
	check(boss.creature_has_arrived(), "the creature reached the sanctuary (%.0f game seconds)" % (t3 * 4.0))
	_face(creature.global_position + Vector3.UP)
	await shot("09_creature_arrives")
	# --- guardians: wrong order first, then Eye, Hand, Heart, with the creature hunting
	var pillars: Array = manager.pillars
	await _pillar(pillars[1], 6.0)
	await secs(1.0)
	check(RitualState.pillar_progress() == 0, "Hand first is rejected and resets")
	await _pillar(pillars[0], 90.0)
	check(pillars[0].is_awake, "Eye awake")
	await shot("10_eye_awake")
	# --- death retry: reload from the checkpoint in the middle of the encounter
	_log("reloading from checkpoint mid-encounter")
	var snapshot := AdventureInventory.checkpoint.duplicate(true)
	await _unload_level()
	AdventureInventory.checkpoint = snapshot
	AdventureInventory.restore_checkpoint()
	await _load_level()
	await secs(2.0)
	boss = sys.get_node("Gameplay/BossEncounterManager")
	manager = sys.get_node("Gameplay/RitualManager")
	altar = sys.get_node("AltarRitual")
	circle = sys.get_node("BindingCircle")
	pillars = manager.pillars
	var start_marker := level.get_node("DrekavacMountainRitual/GameplayAnchors/RitualStartPoint") as Node3D
	check(player.global_position.distance_to(start_marker.global_position) < 3.0, "player wakes at the sanctuary gate")
	check(pillars[0].is_awake and not pillars[1].is_awake, "guardian progress restored")
	check(is_instance_valid(altar.placed_cross), "cross still in the altar")
	check(boss.phase == 3, "the creature hunts again (single instance)")
	var drekavacs := 0
	for n in level.find_children("*", "CharacterBody3D", true, false):
		var scr: Script = n.get_script()
		if scr and scr.resource_path.ends_with("drekavac_ai.gd"):
			drekavacs += 1
	check(drekavacs == 1, "exactly one Drekavac in the level (%d)" % drekavacs)
	await _pillar(pillars[1], 90.0)
	check(pillars[1].is_awake, "Hand awake")
	await _pillar(pillars[2], 90.0)
	check(pillars[2].is_awake, "Heart awake")
	await secs(1.0)
	check(R(RitualState.CIRCLE_ACTIVE), "binding circle active")
	_face(circle.global_position)
	await secs(3.0)
	await shot("11_circle_active")
	# --- lure it into the circle: stand across the circle from it
	# Counted in physics frames: _walk_to returns at once when already there, and the pull itself needs 24 s.
	var circle_frame := Engine.get_physics_frames()
	while not R(RitualState.TRAPPED) and Engine.get_physics_frames() - circle_frame < 60 * 60:
		if is_instance_valid(creature):
			var away := circle.global_position + (circle.global_position - creature.global_position).normalized() * 8.0
			away.y = player.global_position.y
			await _walk_to(away, 1.5, 1.0)
		else:
			await secs(1.5)
		await secs(0.2)
	_log("  %.0f s from the circle waking to the binding" % ((Engine.get_physics_frames() - circle_frame) / 60.0))
	check(R(RitualState.TRAPPED), "the Drekavac is bound inside the circle")
	await secs(4.0)
	await shot("12_binding")
	await secs(6.0)
	await shot("13_cross_and_pillars")
	await secs(6.0)
	await shot("14_final_pulse")
	await secs(4.0)
	await shot("15_ash_and_smoke")
	var t5 := 0.0
	while not R(RitualState.DEFEATED) and t5 < 40.0:
		await secs(0.5)
		t5 += 0.5
	check(R(RitualState.DEFEATED), "the Drekavac is destroyed")
	await secs(1.0)
	check(level.get_node_or_null("DrekavacCreature") == null, "creature removed from the level")
	await secs(12.0)
	await shot("16_dawn_coming")
	await secs(14.0)
	await shot("17_dawn")
	var fps := 0.0
	for f in _fps_samples:
		fps += f
	if not _fps_samples.is_empty():
		_fps_samples.sort()
		_log("FPS during encounter: avg %.1f, 5th percentile %.1f (%d samples)" % [fps / _fps_samples.size(), _fps_samples[int(_fps_samples.size() * 0.05)], _fps_samples.size()])
	await secs(12.0)
	await shot("18_viewpoint")
	await secs(10.0)
	await shot("19_title")
	# --- after the victory: reload must not bring anything back
	var won := AdventureInventory.checkpoint.duplicate(true)
	get_tree().paused = false
	await _unload_level()
	AdventureInventory.checkpoint = won
	AdventureInventory.restore_checkpoint()
	await _load_level()
	await secs(3.0)
	check(level.get_node_or_null("DrekavacCreature") == null, "no Drekavac after reloading a finished game")
	check(sys.get_node("Gameplay/BossEncounterManager").phase == 0, "the encounter does not restart")
	check(not RitualState.has_blood() and not RitualState.has_cross(), "no duplicated quest items")
	_finish()


func _pillar(pillar: Node3D, max_time: float) -> void:
	var front: Vector3 = pillar.keystone.global_position + pillar.global_basis.z * 1.1
	var t := 0.0
	while not pillar.is_awake and t < max_time:
		if player.global_position.distance_to(front) > 1.2:
			if not await _walk_to(front, 12.0, 0.5):
				await _teleport(front, pillar.keystone.global_position)
		await _hold(pillar, pillar.keystone.global_position, 1.0)
		t += 1.5
		if RitualState.pillar_progress() == 0 and pillar != sys.get_node("Gameplay/RitualManager").pillars[0] and not pillar.is_awake and t > 4.0:
			break
	_log("  %s after %.0f s (health %d)" % [pillar.display_name, t, player.health])


func _finish() -> void:
	_log("  falls caught by the watchdog: %d" % _falls)
	_log("=== DONE fails=%d" % fails)
	_flush()
	get_tree().paused = false
	get_tree().quit()
