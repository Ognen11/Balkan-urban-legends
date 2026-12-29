extends Node
## Screenshot + audit harness for the Drekavac level (world bounds / bridge / props work, Dec 2026).
## Run:  Godot.exe --path . res://Models/DrekavacCamp/worldbounds/tools/shot_capture.tscn -- --shots=<json> --out=<dir>
## The JSON is a list of {"name", "eye":[x,y,z] (y=null -> ground + 1.65), "look":[x,y,z], "fov", "warm"}.
## Optional flags: --audit (log untextured surfaces), --night / --day, --keep_player (first-person shots).

const LEVEL := "res://Drekavac.tscn"
var args := {}
var level: Node
var camera: Camera3D
var out_dir := ""
var log_lines: PackedStringArray = []


func _log(s: String) -> void:
	print(s)
	log_lines.append(s)


func _ready() -> void:
	Engine.set_meta(&"no_autodetect", true)
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var parts := s.split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	out_dir = args.get("out", "user://wb_shots")
	# Never cover the user's screen and never hang: windowed, and a hard time limit.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_tree().create_timer(float(args.get("timeout", "420")), true, false, true).timeout.connect(func():
		push_warning("shot_capture: time limit reached")
		get_tree().quit())
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ground(x: float, z: float, from_y := 600.0) -> float:
	var terrain := level.get_node_or_null("Terrain3D")
	var h := NAN
	if terrain and terrain.data:
		h = terrain.data.get_height(Vector3(x, 0, z))
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -200, z))
	var hit: Dictionary = space.intersect_ray(q)
	if hit and (is_nan(h) or hit.position.y > h - 0.05):
		return hit.position.y
	return 0.0 if is_nan(h) else h


func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]) if a[1] != null else NAN, float(a[2]))


func _run() -> void:
	level = load(LEVEL).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _frames(5)
	var keep_player := args.has("keep_player")
	if not keep_player:
		for path in ["CharacterBody3D", "DrekavacCreature"]:
			var n := level.get_node_or_null(path)
			if n:
				n.process_mode = Node.PROCESS_MODE_DISABLED
				if n is Node3D and path == "DrekavacCreature":
					n.visible = false
		for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
			c.visible = false
	camera = Camera3D.new()
	var player_cam: Camera3D = level.get_node("CharacterBody3D").get("camera")
	if player_cam:
		camera.fov = player_cam.fov
		camera.attributes = player_cam.attributes
		camera.near = player_cam.near
	camera.far = 4000.0
	level.add_child(camera)
	if not keep_player:
		camera.make_current()
		# Terrain detail must follow this camera, not the player, or distant ground is drawn at a coarse LOD.
		var terrain := level.get_node_or_null("Terrain3D")
		if terrain:
			terrain.set_camera(camera)
	if args.has("audit"):
		_audit()
	var shots := []
	if args.has("shots"):
		shots = JSON.parse_string(FileAccess.get_file_as_string(args.shots))
	for shot in shots:
		var eye := _v3(shot.eye)
		if is_nan(eye.y):
			eye.y = _ground(eye.x, eye.z) + 1.65
		var look := _v3(shot.look)
		if is_nan(look.y):
			look.y = _ground(look.x, look.z) + 0.5
		camera.fov = float(shot.get("fov", 70.0))
		camera.global_position = eye
		camera.look_at(look, Vector3.UP)
		camera.reset_physics_interpolation()
		var calib: Node3D = null
		if shot.has("calib"):
			calib = _spawn_calib(_v3(shot.calib), look - eye)
		await _frames(int(shot.get("warm", 45)))
		if shot.has("calib"):
			_log_lighting()
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [out_dir, shot.name])
		_log("SHOT %s eye=%s look=%s" % [shot.name, eye, look])
		if calib:
			calib.queue_free()
	var f := FileAccess.open(out_dir + "/log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	f.close()
	get_tree().quit()


func _material_report(mat: Material) -> String:
	if mat == null:
		return "NULL"
	if mat is BaseMaterial3D:
		var m := mat as BaseMaterial3D
		return "%s Base albedo_tex=%s col=%s tri=%s uv1=%s" % [m.resource_name if m.resource_name else m.resource_path.get_file(), m.albedo_texture.resource_path.get_file() if m.albedo_texture else "NONE", m.albedo_color, m.uv1_triplanar, m.uv1_scale]
	if mat is ShaderMaterial:
		var s := mat as ShaderMaterial
		var t = s.get_shader_parameter("albedo_texture")
		return "%s Shader(%s) albedo_texture=%s" % [s.resource_name if s.resource_name else s.resource_path.get_file(), s.shader.resource_path.get_file() if s.shader else "?", t.resource_path.get_file() if t else "NONE"]
	return mat.get_class()


func _audit() -> void:
	for root_path in ["Campside", "PalaceRuins", "DrekavacMountainRitual"]:
		var root := level.get_node_or_null(root_path)
		if not root:
			continue
		var seen := {}
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not mi.mesh:
				continue
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				var fmt: int = mi.mesh.surface_get_format(s) if mi.mesh is ArrayMesh else 0
				var has_uv: bool = (fmt & Mesh.ARRAY_FORMAT_TEX_UV) != 0 if mi.mesh is ArrayMesh else true
				var key := "%s|%d" % [mi.mesh.resource_path if mi.mesh.resource_path else str(mi.mesh.get_rid()), s]
				if seen.has(key):
					continue
				seen[key] = true
				var rep := _material_report(mat)
				var flag := ""
				if rep.contains("NONE") or rep == "NULL" or not has_uv:
					flag = "  <<< UNTEXTURED"
				_log("AUDIT %s s%d uv=%s mat=%s%s" % [str(mi.get_path()).replace(str(level.get_path()), ""), s, has_uv, rep, flag])
		var mms := root.find_children("*", "MultiMeshInstance3D", true, false)
		for n in mms:
			var mmi := n as MultiMeshInstance3D
			if not mmi.multimesh or not mmi.multimesh.mesh:
				continue
			var mesh := mmi.multimesh.mesh
			var key2 := mesh.resource_path if mesh.resource_path else str(mesh.get_rid())
			if seen.has(key2):
				continue
			seen[key2] = true
			for s in mesh.get_surface_count():
				var mat := mmi.material_override if mmi.material_override else mesh.surface_get_material(s)
				var rep := _material_report(mat)
				_log("AUDIT_MM %s s%d mat=%s%s" % [str(mmi.get_path()).replace(str(level.get_path()), ""), s, rep, "  <<< UNTEXTURED" if rep.contains("NONE") or rep == "NULL" else ""])


## Calibration row: known-albedo cubes next to a test point, so exposure can be compared between places.
func _spawn_calib(at: Vector3, view_dir: Vector3) -> Node3D:
	var row := Node3D.new()
	level.add_child(row)
	var side := view_dir.cross(Vector3.UP).normalized()
	var mats: Array = []
	for c in [Color(0.46, 0.46, 0.46), Color(0.9, 0.9, 0.9)]:   # sRGB 0.46 = 18% linear grey
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		mats.append(m)
	mats.append(load("res://Models/Vegetation/DeadTreeTrunk/HewnLogBridge/hewn_log_top.tres"))
	var tm := StandardMaterial3D.new()
	tm.albedo_texture = load("res://Models/Vegetation/DeadTreeTrunk/HewnLogBridge/textures/hewn_wood_albedo.png")
	tm.roughness = 1.0
	mats.append(tm)
	mats.append(load("res://Models/Vegetation/DeadTreeTrunk/HewnLogBridge/hewn_log_bark.tres"))
	for i in mats.size():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.35, 0.35, 0.35)
		mi.mesh = bm
		mi.material_override = mats[i]
		row.add_child(mi)
		var p := at + side * (float(i) - 2.0) * 0.45
		p.y = _ground(p.x, p.z) + 0.18 if is_nan(at.y) else at.y
		mi.global_position = p
	return row


func _log_lighting() -> void:
	var vp_env := get_viewport().find_world_3d().environment
	if vp_env:
		_log("ENV tonemap=%d exposure=%.3f white=%.2f ambient_src=%d ambient_e=%.3f" % [vp_env.tonemap_mode, vp_env.tonemap_exposure, vp_env.tonemap_white, vp_env.ambient_light_source, vp_env.ambient_light_energy])
	var ca = get_viewport().find_world_3d().camera_attributes
	if camera.attributes:
		ca = camera.attributes
	if ca:
		_log("CAMATTR %s exposure_mult=%.3f auto=%s" % [ca.get_class(), ca.exposure_multiplier, ca.auto_exposure_enabled])
	for l in level.find_children("*", "DirectionalLight3D", true, false):
		var d := l as DirectionalLight3D
		if d.is_visible_in_tree():
			_log("SUN %s energy=%.3f color=%s rot=%s shadow=%s" % [d.get_path(), d.light_energy, d.light_color, d.global_rotation_degrees, d.shadow_enabled])
