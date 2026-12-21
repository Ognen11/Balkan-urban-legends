extends SceneTree
## Pictures of the phone in the player's hand, and checks of opening, pointing and folding.
## Run: godot --windowed --resolution 1280x720 --script res://tests/phone_in_hand_shots.gd -- <output dir>

var failures := 0
var player: CharacterBody3D
var phone: Node3D
var directory := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		directory = OS.get_cmdline_user_args()[0]
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = "user://phone_test_%d" % Time.get_ticks_usec()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40, 1, 40)
	floor_body.add_child(shape)
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.mesh.size = shape.shape.size
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.16, 0.15, 0.12)
	ground.material_override = soil
	floor_body.add_child(ground)
	floor_body.position.y = -0.5
	world.add_child(floor_body)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.03, 0.04, 0.06)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.45, 0.55, 0.75)
	sky.environment.ambient_light_energy = 0.5
	world.add_child(sky)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-48, 32, 0)
	moon.light_energy = 0.5
	world.add_child(moon)
	player = load("res://player.tscn").instantiate()
	world.add_child(player)
	player.position = Vector3(0, 1.1, 0)
	phone = player.held_phone
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	root.get_node("Controller").using_gamepad = false
	await _seconds(0.5)
	player.set_objective_text("Offerings found: 1/4", 0.25, "Hint: She keeps her jars down in the cellar")
	player.set_objective_text("Offerings found: 2/4", 0.5, "Hint: The birthday cake is upstairs")
	_check(phone.screen.finished.is_empty(), "progress on one task does not finish it")
	var fov: float = player.camera.fov
	_key(KEY_T)
	await _seconds(0.12)
	await _shot("hand_1_raising")
	_check(phone.is_open, "T takes the phone out")
	await _seconds(0.2)
	await _shot("hand_2_flipping")
	await _seconds(0.8)
	await _shot("hand_3_ready")
	_check(not phone.is_focused(), "looking ahead keeps the mouse on the view")
	player.head.rotation.x = deg_to_rad(-38.0)
	await _seconds(0.9)
	await _shot("hand_4_home")
	_check(phone.is_focused(), "looking down gives the mouse to the phone")
	var pitch: float = player.head.rotation.x
	player._apply_look(Vector2(-0.1, 0.05), false)
	_check(is_equal_approx(pitch, player.head.rotation.x), "the view holds still while pointing")
	phone.screen.move_cursor(Vector2(100, 330) - phone.screen.cursor)
	_check(phone.handle_input(_mouse()), "a click goes to the phone")
	_check(phone.screen.page == phone.screen.Page.TASKS, "clicking the icon opens Tasks")
	await _seconds(0.3)
	await _shot("hand_5_tasks")
	for step in 40:
		player._apply_look(Vector2(0, -0.05), false)
		await process_frame
	await _seconds(0.8)
	_check(not phone.is_focused() and player.head.rotation.x > deg_to_rad(-20), "pushing past the top edge looks up again")
	_check(absf(player.camera.fov - fov) < 0.5, "looking up restores the field of view")
	player.head.rotation.x = 0.0
	await _seconds(0.3)
	for step in 40:
		player.rotate_y(0.018)
		await create_timer(0.016).timeout
	await _seconds(0.5)
	_check(phone.is_focused(), "a slow glance to the left also reads the phone")
	await _shot("hand_6_glance")
	player.rotate_y(-1.2)
	await _seconds(0.4)
	_check(not phone.is_focused(), "turning away quickly leaves it")
	_key(KEY_T)
	await _seconds(1.0)
	_check(not phone.is_raised() and not phone.visible, "T folds and lowers it")
	_check(is_equal_approx(player.camera.fov, fov), "the field of view is unchanged afterwards")
	phone.take_out()
	player.head.rotation.x = deg_to_rad(-38.0)
	await _seconds(1.0)
	player.set_camcorder_active(true)
	player.set_camcorder_active(false)
	_check(not phone.is_raised() and is_equal_approx(player.camera.fov, fov), "the camcorder takes over cleanly")
	print("Phone in hand finished with %d failures." % failures)
	quit(1 if failures else 0)


func _mouse() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player._input(event)


func _seconds(time: float) -> void:
	await create_timer(time).timeout


func _shot(title: String) -> void:
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join(title + ".png"))


func _check(value: bool, message: String) -> void:
	print("ok   " if value else "FAIL ", message)
	if not value:
		failures += 1
