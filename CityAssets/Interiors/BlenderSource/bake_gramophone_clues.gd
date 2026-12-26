extends SceneTree
## Makes the scratches and the ribbon that mark a gramophone flat's mailbox, and the outlines of the
## Lady's dance for its window. Run with a window open:
##   godot --path . --script CityAssets/Interiors/BlenderSource/bake_gramophone_clues.gd

const OUT := "res://CityAssets/Interiors/GramophoneClues/"
const CELLS := Vector2i(8, 4)
const CELL := Vector2i(256, 256)

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rng.seed = 11
	_scratches().save_png(OUT + "scratched_name.png")
	ResourceSaver.save(_bow(), OUT + "red_ribbon.res")
	(await _dance()).save_png(OUT + "dance_shadow.png")
	print("BAKED GRAMOPHONE CLUES")
	quit()


func _dance() -> Image:
	var view := SubViewport.new()
	view.size = CELL
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_8X
	root.add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.WHITE
	view.add_child(world)
	var lady: Node3D = load("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb").instantiate()
	view.add_child(lady)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mesh: MeshInstance3D in lady.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = black
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.7
	view.add_child(camera)
	camera.position = Vector3(0, 1.1, 5)
	camera.make_current()
	var player: AnimationPlayer = lady.get_node("AnimationPlayer")
	var sheet := Image.create(CELL.x * CELLS.x, CELL.y * CELLS.y, false, Image.FORMAT_L8)
	var count := CELLS.x * CELLS.y
	for index in count:
		player.play("SerbianDance")
		lady.rotation.y = TAU * index / count
		player.seek(player.current_animation_length * index / count, true)
		player.pause()
		for wait in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_L8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(index % CELLS.x, index / CELLS.x) * CELL)
	return sheet


func _scratches() -> Image:
	var image := Image.create(512, 192, false, Image.FORMAT_RGBA8); image.fill(Color(0.05, 0.03, 0.02, 0.0))
	for line in 17:
		var from := Vector2(_rng.randf_range(20, 190), _rng.randf_range(45, 150)); var to := Vector2(_rng.randf_range(320, 492), clampf(from.y + _rng.randf_range(-55, 55), 25, 168))
		var wide := _rng.randf_range(1.2, 4.2); var bend := _rng.randf_range(-14, 14)
		for step in 700:
			var f := step / 700.0; var p := from.lerp(to, f) + Vector2(0, sin(f * PI) * bend + sin(f * 40.0 + line) * 0.8); var r := wide * sin(PI * clampf(f * 1.02, 0.02, 0.98)) + 0.3
			for y in range(-5, 6):
				for x in range(-1, 2):
					var q := Vector2i(p) + Vector2i(x, y)
					if absf(y) <= r and Rect2i(0, 0, 512, 192).has_point(q):
						image.set_pixelv(q, Color(0.42, 0.30, 0.22, 0.95) if y >= r - 1.2 else Color(0.035, 0.022, 0.018, 0.97))
	return image
func _strip(tool: SurfaceTool, path: Callable, across: Callable, length: int) -> void:
	const N := 8
	for i in length:
		for j in N:
			for c: Vector2i in [Vector2i(0,0), Vector2i(1,0), Vector2i(1,1), Vector2i(0,0), Vector2i(1,1), Vector2i(0,1)]:
				var f := (i + c.x) / float(length); var g := (j + c.y) / float(N) * 2.0 - 1.0
				tool.set_uv(Vector2(f, g)); tool.add_vertex(path.call(f) + across.call(f, g))
func _bow() -> ArrayMesh:
	var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES); tool.set_smooth_group(0)
	for hand: float in [-1.0, 1.0]:
		var loop := func(f: float) -> Vector3:
			var a := f * TAU; return Vector3(hand * 0.030 * (1.0 - cos(a)) * 0.95, -0.006 * (1.0 - cos(a)) * 0.5 * (1.4 if hand > 0 else 0.5), 0.006 + 0.010 * sin(a) + 0.004)
		var wide := func(f: float, g: float) -> Vector3:
			var o := sin(f * PI); return Vector3(0, g * (0.0035 + 0.0125 * pow(o, 0.8)), 0.0016 * sin(g * 7.0 + f * 2.0) * (1.0 - o * 0.7))
		_strip(tool, loop, wide, 30)
		var tail := func(f: float) -> Vector3:
			return Vector3(hand * (0.004 + 0.022 * f + 0.004 * sin(f * 5.0)), -0.005 - (0.098 if hand > 0 else 0.074) * f, 0.006 + 0.003 * sin(f * 6.0 + hand))
		var spread := func(f: float, g: float) -> Vector3:
			return Vector3(g * (0.0035 + 0.0085 * smoothstep(0.0, 0.35, f)), -0.010 * absf(g) * smoothstep(0.75, 1.0, f) * 1.4, 0.0018 * sin(g * 5.0 + f * 9.0))
		_strip(tool, tail, spread, 24)
	var knot := func(f: float) -> Vector3: return Vector3(0, 0.0075 * cos(f * TAU), 0.009 + 0.0065 * sin(f * TAU))
	_strip(tool, knot, func(_f: float, g: float) -> Vector3: return Vector3(g * 0.0055, 0, 0.0008 * cos(g * 6.0)), 18)
	tool.generate_normals()
	var red := StandardMaterial3D.new(); red.roughness = 0.85; red.cull_mode = BaseMaterial3D.CULL_DISABLED; red.disable_ambient_light = true; red.disable_fog = true
	red.albedo_texture = load("res://CityAssets/Streets/blotches.png"); red.albedo_color = Color(0.36, 0.014, 0.018); red.uv1_scale = Vector3(0.35, 0.12, 1)
	tool.set_material(red); return tool.commit()
