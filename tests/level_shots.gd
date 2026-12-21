extends Node
## Renders close-ups of the Dancing Lady level at points listed in SHOTS_IN (JSON:
## [{name, target:[x,y,z], dist, dir:[x,y,z] optional}]) into SHOTS_OUT.

func _ready() -> void:
	var shots: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SHOTS_IN")))
	var out := OS.get_environment("SHOTS_OUT")
	DirAccess.make_dir_recursive_absolute(out)
	var level: Node3D = load("res://SerbianDancingLady.tscn").instantiate()
	add_child(level)
	for i in 60:
		await get_tree().process_frame
	var we: WorldEnvironment = level.get_node("WorldEnvironment")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.4, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.75)
	env.ambient_light_energy = 1.2
	we.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.2
	level.add_child(sun)
	for fog in level.find_children("*", "FogVolume", true, false):
		fog.visible = false
	var cam := Camera3D.new()
	cam.fov = 55
	cam.near = 0.03
	level.add_child(cam)
	cam.current = true
	for s in shots:
		var t := Vector3(s.target[0], s.target[1], s.target[2])
		var d: Vector3 = Vector3(0.6, 0.45, 1.0)
		if s.has("dir"):
			d = Vector3(s.dir[0], s.dir[1], s.dir[2])
		cam.global_position = t + d.normalized() * float(s.get("dist", 3.0))
		cam.look_at(t, Vector3.UP)
		cam.current = true
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(s.name + ".png"))
	print("SHOTS DONE")
	get_tree().quit()
