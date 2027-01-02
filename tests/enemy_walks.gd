extends SceneTree
## Walks Baba Roga or the Dancing Lady through the real level. Checks that every clip moves and
## that planted feet stay put, and saves side-on screenshots when given a folder.
## Godot --path . --fixed-fps 60 --script res://tests/enemy_walks.gd -- baba|lady [shots_dir]

const HALL := Vector3(12.8, 0.85, 1.3)
const BEDROOM := Vector3(10.9, 4.85, 2.4)
const MAX_SLIDE := 0.25

var _failures := 0
var _shots := ""
var _actor: CharacterBody3D
var _rig: Skeleton3D
var _camera: Camera3D
var _feet := {}
var _foot_names: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://enemy_walks_%d" % OS.get_process_id()
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		_shots = args[1]
	if args.is_empty() or args[0] == "baba":
		await _baba()
	else:
		await _lady()
	print("Enemy walks: %d failures" % _failures)
	quit(_failures)


func _follow(actor: CharacterBody3D, rig: Skeleton3D, feet: Array[String]) -> void:
	_actor = actor
	_rig = rig
	_foot_names = feet
	_rig.skeleton_updated.connect(func():
		for foot in _foot_names:
			_feet[foot] = _rig.to_global(_rig.get_bone_global_pose(_rig.find_bone(foot)).origin))
	_camera = Camera3D.new()
	_camera.fov = 42.0
	_camera.near = 0.3
	current_scene.add_child(_camera)
	_camera.make_current()
	var lamp := OmniLight3D.new()
	lamp.omni_range = 9.0
	lamp.light_energy = 2.5
	_camera.add_child(lamp)


## Drives the actor for some seconds with `step`, and reports how its feet behave.
func _watch(label: String, seconds: float, clip: Callable, step: Callable) -> void:
	var slides: Array[float] = []
	var last := {}
	var spans := {}
	var clips := {}
	var travelled := 0.0
	var before := _actor.global_position
	var faced := _actor.rotation.y
	var frames := int(seconds * 60.0)
	for frame in frames:
		await physics_frame
		step.call()
		await process_frame
		_camera.global_position = _actor.global_position + _actor.global_basis.orthonormalized() * Vector3(2.6, 1.3, 1.6 if (frame / 11) % 2 else -1.6)
		_camera.look_at(_actor.global_position + Vector3.UP * 0.95)
		travelled += (_actor.global_position - before).slide(Vector3.UP).length()
		var climbed := _actor.global_position.y - before.y
		before = _actor.global_position
		# Nobody turns round on a planted foot without twisting it, so only walking on counts.
		var turning := absf(angle_difference(faced, _actor.rotation.y)) * 60.0 > 1.0
		faced = _actor.rotation.y
		var now: StringName = clip.call()
		clips[now] = clips.get(now, 0) + 1
		for foot in _foot_names:
			# the first moments still hold the pose from wherever she stood before
			if frame < 40 or not _feet.has(foot):
				continue
			var point: Vector3 = _feet[foot]
			var height: float = point.y - _actor.global_position.y
			var span: Vector2 = spans.get(foot, Vector2(9.0, -9.0))
			spans[foot] = Vector2(minf(span.x, height), maxf(span.y, height))
			if last.has(foot):
				var shift := point - (last[foot] as Vector3)
				# on stairs a planted foot rises along with her
				var rise := absf(shift.y - climbed) if label.contains("stairs") else absf(shift.y)
				if not turning and rise < (0.004 if label.contains("stairs") else 0.0006) and height < spans[foot].x + 0.035:
					slides.append(shift.slide(Vector3.UP).length() * 60.0)
			last[foot] = point
		if _shots and frame > 60 and frame % 11 == 5 and frame < 60 + 11 * 8:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%03d.png" % [_shots, label.replace(" ", "_"), frame])
	slides.sort()
	var slide := slides[slides.size() / 2] if slides.size() else -1.0
	var lift := 0.0
	for foot in spans:
		lift = maxf(lift, spans[foot].y - spans[foot].x)
	print("%s: %.2f m/s, clips %s, foot lift %.2f m, planted slide %.3f m/s (%d samples)" % [
		label, travelled / seconds, clips, lift, slide, slides.size()])
	_check(lift > 0.04, label + " lifts its feet")
	# a run may have no moment with a foot flat and still
	_check(slide < MAX_SLIDE if slides.size() > 3 else label.contains("run"), label + " keeps planted feet still")


func _baba() -> void:
	change_scene_to_file("res://baba_roga.tscn")
	await scene_changed
	var house := current_scene.get_node("BabaRogasHouse")
	var witch: CharacterBody3D = house.get_node("BabaRoga")
	var player: CharacterBody3D = current_scene.get_node("CharacterBody3D")
	witch.activity_timer.stop()
	witch.set_physics_process(false)
	player.set_physics_process(false)
	player.collision_layer = 0
	for frame in 12:
		await physics_frame
	paused = false
	_follow(witch, witch.skeleton, ["Foot_L", "Foot_R"])
	var loco: Node
	for child in witch.skeleton.get_children():
		if child.get("playback"):
			loco = child
	var clip := func() -> StringName: return loco.playback.get_current_node()
	var place := func(point: Vector3) -> void:
		witch.global_position = house.to_global(point + Vector3.UP * 0.12)
		witch.velocity = Vector3.ZERO
		witch._stair_direction = 0
	place.call(HALL)
	witch._start_patrol()
	witch.roam_stage = 0
	witch.navigation_ready = false
	await _watch("baba patrol", 6.0, clip, func(): witch._patrol(1.0 / 60.0))
	# hunt across the ground floor, whichever way the patrol went
	var goal: Vector3 = house.to_global(HALL)
	place.call(Vector3(7.2, 0.85, 6.4))
	witch._enter_state(witch.State.HUNT, 60.0)
	await _watch("baba hunt", 3.6, clip, func(): witch._travel_to(goal, 1.0 / 60.0))
	goal = house.to_global(BEDROOM)
	place.call(Vector3(12.6, 0.85, -0.42))
	witch._enter_state(witch.State.PATROL)
	await _watch("baba stairs", 3.6, clip, func(): witch._travel_to(goal, 1.0 / 60.0))
	place.call(HALL)
	player.global_position = goal + Vector3.UP
	witch.target = player
	witch.last_known_position = goal
	witch._enter_state(witch.State.CHASE)
	await _watch("baba chase run", 2.6, clip, func():
		witch.since_seen = 0.0
		witch._chase(1.0 / 60.0, false))


func _lady() -> void:
	change_scene_to_file("res://SerbianDancingLady.tscn")
	await scene_changed
	for frame in 30:
		await physics_frame
	paused = false
	var lady: CharacterBody3D
	for body in current_scene.find_children("*", "CharacterBody3D", true, false):
		if body.has_method(&"release_to_patrol"):
			lady = body
	for node in current_scene.find_children("*", "", true, false):
		if node.get("_lady") == lady:
			node.set_process(false)
			node.set_physics_process(false)
	var player := get_first_node_in_group(&"player") as CharacterBody3D
	player.set_physics_process(false)
	var animation: AnimationPlayer = lady.animation_player
	for clip_name in animation.get_animation_list():
		if clip_name == lady.STARE:
			continue  # she stands still on purpose
		var clip := animation.get_animation(clip_name)
		var moving := 0
		for track in clip.get_track_count():
			var first: Variant = clip.track_get_key_value(track, 0)
			if first is float:
				continue  # the shape of her face, not a bone
			for key in clip.track_get_key_count(track):
				if not first.is_equal_approx(clip.track_get_key_value(track, key)):
					moving += 1
					break
		print("%s: %d moving tracks" % [clip_name, moving])
		_check(moving > 5, String(clip_name) + " is not frozen")
	lady.visible = true
	lady.body_shape.disabled = false
	lady.global_position = lady._city.to_global(lady.patrol_waypoints[0]) + Vector3.UP * 0.1
	lady.release_to_patrol(1000.0)
	_follow(lady, lady._skeleton, ["Foot.L", "Foot.R"])
	var now := func() -> StringName: return animation.current_animation
	var ahead: Vector3 = (lady._city.to_global(lady.patrol_waypoints[1]) - lady.global_position).slide(Vector3.UP).normalized() * 22.0
	await _watch("lady walk", 5.0, now, func(): player.global_position = lady.global_position + ahead)
	await _watch("lady catching up run", 2.5, now, func():
		player.global_position = lady._city.to_global(lady.patrol_waypoints[2]) + Vector3.RIGHT * 200.0)
	lady._start_chase()
	var target: Vector3 = lady._city.to_global(lady.patrol_waypoints[2])
	await _watch("lady run", 3.0, now, func(): lady._run_toward(target, 1.0 / 60.0))


func _check(passed: bool, label: String) -> void:
	if passed:
		print("PASS ", label)
	else:
		_failures += 1
		print("FAIL ", label)
