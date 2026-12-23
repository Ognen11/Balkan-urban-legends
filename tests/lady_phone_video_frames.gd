extends SceneTree
## Films the video the player is sent at the start of the Dancing Lady chapter, one picture a frame:
## she dances for 6.7 s, turns to whoever is filming and runs them down.
## tools/video/lady_phone_video.py turns the pictures into Models/Phone/Videos/dancing_lady.ogv.
## Run: godot --windowed --fixed-fps 60 --script res://tests/lady_phone_video_frames.gd -- <output dir> [first second] [last second] [every nth frame]

const TEETH := preload("res://Models/SerbianDancingLady/LadyTeeth.glb")
const RoofGrin := preload("res://Models/SerbianDancingLady/roof_grin.gd")
const FPS := 30.0
const SIZE := Vector2i(720, 960)
const DANCE_END := 6.7
const HEAD_TURN := 0.32
const BODY_TURN := 7.12
const RUN_START := 7.55
const FLEE_START := 7.75
## Whoever films turns to run, then looks back.
const LOOK_AWAY := 8.3
const LOOK_BACK := 8.8
const REACH := 0.72
const LADY_SPEED := 9.0
const LADY_ACCELERATION := 15.0
const FLEE_SPEED := 5.2
const START_DISTANCE := 7.6
## Where she is looking while she dances: past the side of the camera, so that she has to turn.
const DANCE_YAW := 1.0
## How far her jaw drops as she gets there.
const JAW_OPEN := 0.62

var _noise := FastNoiseLite.new()
var _gap := START_DISTANCE


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var directory := arguments[0]
	var first := float(arguments[1]) if arguments.size() > 1 else 0.0
	var last := float(arguments[2]) if arguments.size() > 2 else 20.0
	var step := int(arguments[3]) if arguments.size() > 3 else 1
	DirAccess.make_dir_recursive_absolute(directory)
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://lady_phone_video_%d" % OS.get_process_id()
	change_scene_to_file("res://SerbianDancingLady.tscn")
	await scene_changed
	for frame in 60:
		await process_frame
	var city := current_scene
	var player := city.get_node("CharacterBody3D2") as CharacterBody3D
	var lady := city.get_node("CharacterBody3D") as CharacterBody3D
	var opening := city.get_node("ChapterOpening")
	opening.set_physics_process(false)
	opening._remove_fill()
	lady.scripted = true
	lady.set_physics_process(false)
	player.set_physics_process(false)
	player.hide()

	var view := SubViewport.new()
	view.size = SIZE
	view.world_3d = root.world_3d
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.positional_shadow_atlas_size = 4096
	root.add_child(view)
	var lens := Camera3D.new()
	view.add_child(lens)
	lens.cull_mask = player.camera.cull_mask
	lens.near = 0.03
	lens.environment = _phone_environment(city.get_node("WorldEnvironment").environment)
	lens.make_current()
	var torch := SpotLight3D.new()
	torch.light_color = Color(0.86, 0.93, 1.0)
	torch.light_energy = 9.0
	torch.spot_range = 17.0
	torch.spot_angle = 34.0
	torch.spot_attenuation = 0.8
	torch.spot_angle_attenuation = 1.6
	torch.shadow_enabled = true
	torch.light_volumetric_fog_energy = 0.15
	lens.add_child(torch)
	torch.position = Vector3(0.04, 0.05, 0.0)

	# The lamp's beam is for the naked eye; seen this close through a lens it is only a wash.
	(opening.get_node("CrossingLamp/Beam") as MeshInstance3D).mesh.material.set_shader_parameter("strength", 0.045)

	var stage: Vector3 = opening._ground(opening.GLIMPSE_POINT)
	var south := Vector3(0.06, 0.0, 1.0).normalized()
	lady.global_position = stage + Vector3.UP * 0.05
	var facing := atan2(-south.x, -south.z)
	lady.rotation.y = facing + DANCE_YAW
	lady._set_dance_glow(true)
	var body: AnimationPlayer = lady.animation_player
	body.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	body.play(lady.DANCE, 0.0)
	body.speed_scale = 1.0
	body.advance(0.0)
	var skeleton: Skeleton3D = lady._skeleton
	_attach_teeth(skeleton)
	var grin := RoofGrin.new()
	grin.configure(skeleton)
	for eye: MeshInstance3D in grin._eyes.get_children():
		eye.position += Vector3(0.0, 0.015, -0.003)
	var jaw := skeleton.find_bone(&"Jaw")
	# The rain and the terrain follow the player's camera.
	player.global_position = stage + south * (START_DISTANCE + 1.5) + Vector3.UP
	for frame in 60:
		await process_frame

	var lady_run := 0.0
	var lady_speed := 0.0
	var fled := 0.0
	var frame := 0
	var delta := 1.0 / FPS
	while true:
		var time := frame * delta
		if time >= RUN_START:
			lady_speed = minf(LADY_SPEED, lady_speed + LADY_ACCELERATION * delta)
			lady_run += lady_speed * delta
		if time >= FLEE_START:
			fled += FLEE_SPEED * smoothstep(FLEE_START, FLEE_START + 0.4, time) * delta
		_gap = START_DISTANCE + fled - lady_run
		if _gap <= REACH or time > last:
			break
		var foot: Vector3 = stage + south * (START_DISTANCE + fled)
		_film(lens, time, foot, stage + south * lady_run, south)
		lady.global_position = stage + south * lady_run + Vector3.UP * 0.05
		if time < DANCE_END:
			body.advance(delta if frame > 0 else 0.0)
		elif time < RUN_START:
			lady._set_dance_glow(false)
			# Dead still, apart from the head, then the body follows it round.
			var turned := smoothstep(BODY_TURN, RUN_START, time)
			lady.rotation.y = lerp_angle(facing + DANCE_YAW, facing, turned)
			lady.gaze_at(lens.global_position, smoothstep(DANCE_END + 0.12, DANCE_END + 0.12 + HEAD_TURN, time))
		else:
			if body.current_animation != lady.HURRY:
				lady._end_gaze()
				lady.rotation.y = facing
				body.play(lady.HURRY, 0.12)
			body.speed_scale = maxf(0.6, lady_speed / lady.RUN_CLIP_SPEED)
			body.advance(delta)
			var bared := smoothstep(4.2, 1.3, _gap)
			lady._rotate_bone(jaw, (skeleton.global_basis.inverse() * lady.global_basis.x).normalized(), -JAW_OPEN * bared)
			grin.present(bared)
		# The light would burn her face out at arm's length.
		torch.light_energy = lerpf(9.0, 1.1, smoothstep(6.0, 1.2, _gap))
		if time >= first and frame % step == 0:
			await process_frame
			await RenderingServer.frame_post_draw
			view.get_texture().get_image().save_jpg(directory.path_join("frame_%04d.jpg" % frame), 0.96)
		frame += 1
	print("Filmed %d frames, she reaches the camera at %.2f s." % [frame, frame * delta])
	quit()


func _attach_teeth(skeleton: Skeleton3D) -> void:
	var teeth := TEETH.instantiate()
	for mesh: MeshInstance3D in teeth.find_children("*", "MeshInstance3D", true, false):
		var bone := skeleton.find_bone(&"Head" if String(mesh.name).contains("Upper") else &"Jaw")
		var holder := BoneAttachment3D.new()
		skeleton.add_child(holder)
		holder.bone_idx = bone
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		# They were made for a mouth stretched sideways into a grin; hers only drops open here.
		var narrowed := Transform3D(Basis.from_scale(Vector3(0.74, 1.0, 1.0)), Vector3(0.0, 0.0, -0.005))
		copy.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * narrowed * mesh.transform
		holder.add_child(copy)
	teeth.free()


## A cheap phone sees more in the dark than the eye, with a grey-green cast.
func _phone_environment(night: Environment) -> Environment:
	var seen := night.duplicate() as Environment
	seen.tonemap_exposure = night.tonemap_exposure * 2.0
	seen.adjustment_enabled = true
	seen.adjustment_saturation = 0.72
	seen.adjustment_contrast = 1.05
	return seen


## Hand-held: a slow drift while filming, a jolt when she looks up, then running for it.
func _film(lens: Camera3D, time: float, foot: Vector3, target: Vector3, south: Vector3) -> void:
	var fear := smoothstep(DANCE_END + 0.2, RUN_START, time)
	var flight := smoothstep(FLEE_START, FLEE_START + 0.35, time)
	var stride := time * 17.0
	var eye := foot + Vector3.UP * (1.50 + absf(sin(stride)) * 0.09 * flight)
	eye += south.cross(Vector3.UP) * (0.22 + sin(stride) * 0.07 * flight)
	lens.global_position = eye
	var aim := target + Vector3.UP * lerpf(0.98, 1.38, smoothstep(5.0, 1.2, _gap))
	lens.look_at(aim, Vector3.UP)
	var away := smoothstep(LOOK_AWAY, LOOK_AWAY + 0.26, time) * (1.0 - smoothstep(LOOK_BACK - 0.05, LOOK_BACK + 0.17, time))
	lens.rotate_y(-2.5 * away)
	lens.rotate_object_local(Vector3.RIGHT, -0.42 * away)
	var slow := 0.016 + 0.012 * fear
	var hard := 0.075 * flight
	lens.rotate_object_local(Vector3.UP, _drift(time * 34.0, 0.0) * slow + _drift(time * 260.0, 40.0) * hard + _drift(time * 210.0, 9.0) * 0.012 * fear)
	lens.rotate_object_local(Vector3.RIGHT, _drift(time * 30.0, 80.0) * slow + _drift(time * 290.0, 120.0) * hard)
	lens.rotate_object_local(Vector3.BACK, _drift(time * 22.0, 160.0) * 0.03 + sin(stride * 0.5) * 0.10 * flight + 0.25 * away)
	lens.fov = lerpf(44.0 - 5.0 * smoothstep(1.2, 4.2, time), 62.0, smoothstep(FLEE_START - 0.2, FLEE_START + 0.5, time))


func _drift(time: float, lane: float) -> float:
	return _noise.get_noise_2d(time, lane * 13.0) * 2.0
