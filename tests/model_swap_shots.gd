extends SceneTree
## Loads the swapped models and the Karakundzula scene, and saves screenshots.
## Godot --path . --script res://tests/model_swap_shots.gd -- <out_dir>

var out_dir := "user://model_swap_shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("SHOT ", name)


func _stage(model: Node3D, cam_pos: Vector3, target: Vector3, anim: String, t: float) -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.26, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.62)
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	stage.add_child(sun)
	stage.add_child(model)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.look_at_from_position(cam_pos, target)
	cam.current = true
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player and anim != "":
		player.play(anim)
		player.seek(t, true)
		player.pause()
	return stage


func _run() -> void:
	var lady: Node3D = (load("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb") as PackedScene).instantiate()
	var anims := (lady.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_list()
	print("LADY ANIMS ", anims)
	var s := _stage(lady, Vector3(0, 1.3, 3.2), Vector3(0, 0.95, 0), "SerbianDance", 2.2)
	await _frames(10)
	await _shot("lady_dance")
	s.free()
	var drek: Node3D = (load("res://Models/Drekavac/drekavac.glb") as PackedScene).instantiate()
	print("DREK ANIMS ", (drek.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_list())
	s = _stage(drek, Vector3(2.2, 1.8, 4.2), Vector3(0, 1.3, 0), "Walk", 0.3)
	await _frames(10)
	await _shot("drekavac_walk")
	var ap := drek.find_child("AnimationPlayer", true, false) as AnimationPlayer
	ap.play("Scream"); ap.seek(1.6, true); ap.pause()
	await _frames(5)
	await _shot("drekavac_scream")
	s.free()
	var level: Node = (load("res://Karakundzula.tscn") as PackedScene).instantiate()
	root.add_child(level)
	await _frames(90)
	var player := level.find_child("Player", false, false) as Node3D
	print("PLAYER Y ", player.global_position.y if player else -1.0)
	await _shot("karakundzula_scene")
	quit()
