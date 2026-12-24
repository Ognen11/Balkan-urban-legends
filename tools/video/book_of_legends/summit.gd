extends SceneTree
## Films the mountain top from behind the player: colour, normals and depth, for ink.py. It opens a window.
const MAPS := "shader_type spatial; render_mode unshaded, fog_disabled, depth_test_disabled, shadows_disabled, cull_disabled;
uniform sampler2D dep : hint_depth_texture; uniform sampler2D nor : hint_normal_roughness_texture; uniform int what;
vec3 lin(vec3 c){ return mix(pow((c+0.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(0.04045))); }
void vertex(){ POSITION=vec4(VERTEX.xy*2.0,1.0,1.0);} void fragment(){ float d=texture(dep,SCREEN_UV).r; vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,d,1.0); float z=-v.z/v.w;
if(what==1) ALBEDO=lin(texture(nor,SCREEN_UV).rgb); else { float l=clamp(log(max(z,0.05)/0.05)/log(20000.0),0.0,1.0)*255.0; ALBEDO=lin(vec3(floor(l)/255.0,fract(l),d<=0.0?1.0:0.0)); } }"
func _initialize() -> void:
	_go.call_deferred()
func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	root.size = Vector2i(int(a[1]), int(a[2]))
	var level: Node3D = load("res://baba_roga.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	for i in 40: await process_frame
	var player: CharacterBody3D = level.get_node("CharacterBody3D")
	var eye: Camera3D = level.get_node("CharacterBody3D/Head/Camera3D")
	print("EYE ", eye.global_transform, " fov ", eye.fov, " player ", player.global_transform, " house ", level.get_node("BabaRogasHouse").global_position)
	for c in root.find_children("*", "CanvasLayer", true, false): c.visible = false
	var cam := Camera3D.new(); level.add_child(cam); cam.fov = float(a[3]); cam.far = 1500; cam.near = 0.05
	var e := eye.global_transform
	await _shot(eye, out.path_join("real"), e)
	for c in level.find_children("*", "GPUParticles3D", true, false): c.visible = false
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color.WHITE; env.ambient_light_energy = 0.35
	level.get_node("WorldEnvironment").environment = env; eye.environment = null
	for f in level.find_children("*", "FogVolume", true, false): f.visible = false
	var sun := DirectionalLight3D.new(); level.add_child(sun); sun.rotation_degrees = Vector3(-32, float(a[4]), 0); sun.light_energy = 1.1; sun.shadow_enabled = true; sun.directional_shadow_max_distance = 200
	var body: Node3D = null
	for s in player.find_children("*", "Skeleton3D", true, false): print("SKEL ", player.get_path_to(s), " ", s.is_visible_in_tree()); body = body if body else s
	var quad := MeshInstance3D.new(); quad.mesh = QuadMesh.new(); var m := ShaderMaterial.new(); m.shader = Shader.new(); m.shader.code = MAPS; m.render_priority = 127; quad.material_override = m; quad.extra_cull_margin = 16000; quad.visible = false; cam.add_child(quad)
	for i in range(5, a.size()):
		var p := a[i].split(","); var t := e
		t.origin += e.basis * Vector3(float(p[1]), float(p[2]), float(p[3]))
		t.basis = t.basis * Basis.from_euler(Vector3(deg_to_rad(float(p[4])), deg_to_rad(float(p[5])), 0))
		cam.fov = float(p[6])
		if absf(float(p[3])) < 0.26: body.visible = false
		await _shot(cam, out.path_join(p[0] + "_c"), t); quad.visible = true
		m.set_shader_parameter("what", 1); await _shot(cam, out.path_join(p[0] + "_n"), t)
		m.set_shader_parameter("what", 2); await _shot(cam, out.path_join(p[0] + "_d"), t); quad.visible = false
	quit()
func _shot(c: Camera3D, path: String, t: Transform3D) -> void:
	c.current = true; c.global_transform = t
	for i in 4: await process_frame
	c.global_transform = t
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path + ".png")
