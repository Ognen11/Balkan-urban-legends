extends SceneTree
## Renders a mesh (or a scene) to PNG for visual checks: mesh_preview.gd -- <res path> <out.png> [yaw] [pitch] [dist_scale] [surface_only]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var res = load(a[0])
	var root3d := Node3D.new()
	root.add_child(root3d)
	var target: Node3D
	if res is Mesh:
		var mi := MeshInstance3D.new(); mi.mesh = res; target = mi
	else:
		target = res.instantiate()
	root3d.add_child(target)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.4, 0.45)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root3d.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); sun.light_energy = 1.4
	root3d.add_child(sun)
	await process_frame
	var box := AABB(); var first := true
	for mi in [target] + target.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and mi.mesh:
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b); first = false
	var yaw := deg_to_rad(float(a[2]) if a.size() > 2 else 35.0)
	var pitch := deg_to_rad(float(a[3]) if a.size() > 3 else 30.0)
	var ds := float(a[4]) if a.size() > 4 else 1.0
	var cam := Camera3D.new(); root3d.add_child(cam)
	var c := box.get_center()
	var r := box.size.length() * 0.75 * ds
	cam.global_position = c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * r
	cam.look_at(c, Vector3.UP); cam.far = r * 10.0; cam.current = true
	# PREVIEW_EYE="x,y,z,tx,ty,tz": place the camera explicitly (for example at eye height in a level dump).
	if OS.get_environment("PREVIEW_EYE") != "":
		var e := OS.get_environment("PREVIEW_EYE").split_floats(",")
		cam.global_position = Vector3(e[0], e[1], e[2]); cam.look_at(Vector3(e[3], e[4], e[5]), Vector3.UP); cam.fov = 70.0
	cam.attributes = CameraAttributesPractical.new()
	var ev := float(OS.get_environment("PREVIEW_EV")) if OS.get_environment("PREVIEW_EV") != "" else 1.0
	env.environment.tonemap_exposure = ev
	env.environment.ambient_light_energy = 1.0
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if OS.get_environment("PREVIEW_NOLOD") != "": root.get_viewport().mesh_lod_threshold = 0.0
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(a[1])
	print("SHOT ", a[1])
	quit()
