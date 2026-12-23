extends SceneTree
## The flashlight, phone, camcorder, inventory and cigarettes work inside every kind of hiding spot.
## Needs a window, because it captures the mouse:
## godot --windowed --resolution 640x360 --script res://tests/hiding_items.gd
## For pictures: godot --windowed --resolution 1280x720 --script res://tests/hiding_items.gd -- <output dir>

const SPOTS := {
	"crate": "res://Models/Hiding/photo_crate.tscn",
	"trashcan": "res://Models/Hiding/trashcan_hiding_spot.tscn",
	"cabinet": "res://Models/Hiding/clothing_cabinet.tscn",
	"trunk": "res://Models/SerbianDancingLady/Landmarks/StreetDetail.tscn",
}

var _failures := 0
var _directory := ""
var _inventory: Node
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_directory = OS.get_cmdline_user_args()[0]
	_inventory = root.get_node("AdventureInventory")
	_inventory._checkpoint_store.directory = "user://hiding_items_%d" % OS.get_process_id()
	root.get_node("Controller").using_gamepad = false
	for title: String in SPOTS:
		await _test_spot(title, title == "trunk")
	print("Hiding with items: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_spot(title: String, headlamp: bool) -> void:
	_inventory.checkpoint = _inventory._empty_checkpoint()
	_inventory.restore_checkpoint()
	var world := _build_world()
	var scene: Node3D = load(SPOTS[title]).instantiate()
	world.add_child(scene)
	var spot: Node3D = scene.get_node("BurnedOutSedan") if headlamp else scene
	_player = load("res://player.tscn").instantiate()
	_player.uses_headlamp = headlamp
	_player.position = spot.get_node("Exit").global_position + Vector3.UP * 1.06
	world.add_child(_player)
	_inventory.take(&"headlamp" if headlamp else &"flashlight", "Light")
	_inventory.take(&"cigarette_box", "Cigarettes")
	_inventory.take(&"sledgehammer", "Sledgehammer")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _seconds(0.4)
	var light = _player.flashlight
	var phone = _player.held_phone
	var fov: float = _player.camera.fov
	spot.interact(_player)
	await _seconds(0.5)
	_check(_player.is_hiding(), title + ": the player hides")
	await _shot(title + "_1_dark")
	light._unhandled_key_input(_key_event(KEY_F))
	await _seconds(0.6)
	_check(light.mode == 1 and light.is_visible_in_tree(), title + ": F switches the light on")
	await _shot(title + "_2_light")
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _seconds(0.6)
	_check(_player.is_peeking(), title + ": peeking works with the light on")
	_player._apply_look(Vector2(-0.4, 0.0), false)
	await _seconds(0.2)
	var aim: float = (-light.global_basis.z).angle_to(-_player.camera.global_basis.z)
	_check(aim < 0.2, title + ": the light follows the peeking view (%.2f)" % aim)
	_check(light.global_position.distance_to(_player.camera.global_position) < 0.9, title + ": the light leans out with the head")
	await _shot(title + "_3_peek_light")
	_player._input(_key_event(KEY_C))
	_check(_player.camcorder.visible, title + ": the camcorder comes up while peeking")
	await _seconds(0.1)
	await _shot(title + "_4_camcorder")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _seconds(0.4)
	_check(not _player.camcorder.visible and is_equal_approx(_player.camera.fov, fov), title + ": ducking back lowers it")
	_player._input(_key_event(KEY_T))
	await _seconds(1.3)
	_check(phone.is_open and phone.is_focused(), title + ": T brings the phone up to read")
	var cursor: Vector2 = phone.screen.cursor
	_player._apply_look(Vector2(-0.1, 0.05), false)
	_check(phone.screen.cursor != cursor and _player.head.rotation.length() < 0.01, title + ": the mouse moves its cursor")
	await _shot(title + "_5_phone")
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _seconds(0.7)
	_check(phone.is_open and not phone.is_focused() and _player.is_peeking(), title + ": peeking lowers the phone without folding it")
	await _shot(title + "_6_phone_peek")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_player._input(_key_event(KEY_T))
	await _seconds(1.0)
	_check(not phone.is_raised() and is_equal_approx(_player.camera.fov, fov), title + ": T folds it")
	_player.use_inventory_slot(_inventory.find(&"sledgehammer"))
	_check(_inventory.equipped_slot == -1, title + ": the sledgehammer stays put away")
	_player._input(_key_event(KEY_TAB))
	_check(_player.inventory_menu.is_open(), title + ": Tab opens the inventory")
	_player._input(_key_event(KEY_E))
	_check(_player.is_hiding(), title + ": E does not leave while it is open")
	_player._input(_key_event(KEY_TAB))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_player.emotes.smoke_from_slot(_inventory.find(&"cigarette_box"))
	await _seconds(1.9)
	_check(_player.emotes.hand.is_visible_in_tree(), title + ": a cigarette can be smoked")
	await _shot(title + "_7_smoke")
	await _seconds(6.5)
	light.switch_on()
	await _seconds(0.2)
	_player._input(_key_event(KEY_E))
	await _seconds(0.6)
	_check(not _player.is_hiding() and _player.is_on_floor(), title + ": E leaves")
	_check(_player.caretaker.transform.is_equal_approx(Transform3D.IDENTITY) and _player.caretaker.visible, title + ": the body is back in place")
	_check(light.mode != 0, title + ": the light is still on outside")
	await _shot(title + "_8_outside")
	_player.held_phone.put_away(true)
	world.free()
	await process_frame


func _build_world() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	for part: Array in [[Vector3(80, 1, 80), Vector3(0, -0.5, 0)], [Vector3(12, 4, 0.3), Vector3(0, 2, 7)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.mesh.size = part[0]
		mesh.material_override = StandardMaterial3D.new()
		mesh.material_override.albedo_color = Color(0.4, 0.36, 0.3)
		body.add_child(shape)
		body.add_child(mesh)
		body.position = part[1]
		world.add_child(body)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.03, 0.04, 0.06)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.45, 0.55, 0.75)
	sky.environment.ambient_light_energy = 0.25
	world.add_child(sky)
	return world


func _key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _mouse(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_player._input(event)


func _seconds(time: float) -> void:
	await create_timer(time).timeout


func _shot(title: String) -> void:
	if _directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_directory.path_join(title + ".png"))


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
