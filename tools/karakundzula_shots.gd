extends SceneTree
## Pictures of the Karakundzula's face, body and hands in the game's renderer, by moonlight with a warm light to one side.
## godot --windowed --resolution 900x900 --script res://tools/karakundzula_shots.gd -- <output dir>

const VIEWS := {
	"face": [Vector3(0.25, 1.85, 1.5), Vector3(0, 1.78, 0.35), 32.0],
	"face_side": [Vector3(1.2, 1.85, 0.95), Vector3(0, 1.75, 0.3), 32.0],
	"body": [Vector3(1.4, 1.3, 3.6), Vector3(0, 1.05, 0.1), 33.0],
	"back": [Vector3(-1.6, 1.7, -3.2), Vector3(0, 1.1, 0), 38.0],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.12, 0.14, 0.18)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.5, 0.58, 0.75)
	environment.environment.ambient_light_energy = 0.5
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.add_child(environment)
	_light(world, DirectionalLight3D.new(), Color(0.72, 0.82, 1.0), 1.6).rotation_degrees = Vector3(-35, 35, 0)
	_light(world, DirectionalLight3D.new(), Color(0.72, 0.82, 1.0), 1.2).rotation_degrees = Vector3(-25, 200, 0)
	var lamp: OmniLight3D = _light(world, OmniLight3D.new(), Color(1.0, 0.66, 0.36), 2.0)
	lamp.position = Vector3(-1.8, 1.6, 1.6)
	lamp.omni_range = 6.0
	var monster: Node3D = load("res://Models/Karakundzula/karakundzula_monster.tscn").instantiate()
	monster.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(monster)
	var model: Node3D = monster.get_node("Model")
	model.basis = Basis.IDENTITY
	monster.animation_player.process_mode = Node.PROCESS_MODE_ALWAYS
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.near = 0.03
	camera.current = true
	for view: String in VIEWS:
		camera.position = VIEWS[view][0]
		camera.look_at(VIEWS[view][1])
		camera.fov = VIEWS[view][2]
		await _save(out, view)
	# through the carrier's eyes
	monster.animation_player.play(&"Ride")
	monster.claw_light.show()
	camera.position = monster.RIDE_EYE
	camera.rotation = Vector3(0, PI, 0)
	camera.fov = 75.0
	await _save(out, "hands")
	quit()


func _light(world: Node3D, light: Light3D, color: Color, energy: float) -> Light3D:
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = true
	world.add_child(light)
	return light


func _save(out: String, title: String) -> void:
	for frame in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("kk_%s.png" % title))
