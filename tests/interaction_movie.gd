extends SceneTree
## Plays the hands at work in Baba Roga's level, to be filmed or looked at. It checks nothing.
## godot --path . --windowed --resolution 960x540 --fixed-fps 30 --write-movie hands.avi --script res://tests/interaction_movie.gd -- [part ...]
## Parts: chest, door, drawer, floor, drink, hide, well, witch. Without any it plays them all. A part followed by a folder that
## exists ("shots=<folder>") saves ten pictures a second instead (then add --fixed-fps 60).
## MOVIE_LIGHT=1.2 in the environment adds light for a software renderer, which shows the night far too dark.

var _player: CharacterBody3D
var _house: Node3D
var _inventory: Node
var _shots := ""
var _shot := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_inventory = root.get_node("AdventureInventory")
	_inventory._checkpoint_store.directory = "user://interaction_movie_%d" % OS.get_process_id()
	var parts: Array[String] = []
	for word in OS.get_cmdline_user_args():
		if word.begins_with("shots="):
			_shots = word.trim_prefix("shots=")
		else:
			parts.append(word)
	RenderingServer.render_loop_enabled = _shots.is_empty()
	# Only the house and the things in reach, on a plain floor: the whole mountain takes minutes to draw in software.
	var level: Node3D = load("res://baba_roga.tscn").instantiate()
	level.set_script(null)
	for child in level.get_children():
		if not str(child.name) in ["CharacterBody3D", "BabaRogasHouse", "SummitChest", "Supplies", "WorldEnvironment"]:
			child.free()
	level.get_node("BabaRogasHouse/YardDressing").set_script(null)
	root.add_child(level)
	current_scene = level
	for spot in [Vector3(-38, 0.24, -52), Vector3(42.8, 32.38, 29.0)]:
		var ground := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(50, 1, 50) if spot.y < 1.0 else Vector3(10, 1, 10)
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.mesh.size = shape.shape.size
		ground.add_child(shape)
		ground.add_child(mesh)
		ground.position = spot - Vector3.UP * 0.5
		level.add_child(ground)
	_player = current_scene.get_node("CharacterBody3D")
	_house = current_scene.get_node("BabaRogasHouse")
	var witch: CharacterBody3D = _house.get_node("BabaRoga")
	witch.activity_timer.stop()
	witch.set_physics_process(false)
	witch.hide()
	# Noises would bring her here.
	witch.process_mode = Node.PROCESS_MODE_DISABLED
	# The lamp of the film crew: software renderers show the night far too dark.
	if OS.get_environment("MOVIE_LIGHT"):
		var bright := Environment.new()
		bright.background_mode = Environment.BG_COLOR
		bright.background_color = Color(0.3, 0.34, 0.4)
		bright.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		bright.ambient_light_color = Color(0.8, 0.85, 1.0)
		bright.ambient_light_energy = 0.7
		_player.camera.environment = bright
		level.get_node("WorldEnvironment").environment = bright
		var lamp := OmniLight3D.new()
		lamp.light_energy = OS.get_environment("MOVIE_LIGHT").to_float()
		lamp.omni_range = 9.0
		lamp.position = Vector3(0.5, 0.4, 0.6)
		_player.camera.add_child(lamp)
	await _wait(0.6)
	print("Level up after %d ms" % Time.get_ticks_msec())
	paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for part in ["chest", "door", "drawer", "floor", "drink", "hide", "well", "witch"]:
		if parts.is_empty() or part in parts:
			_shot = 0
			await call("_" + part, part)
	quit()


func _chest(part: String) -> void:
	var chest: Node3D = current_scene.get_node("SummitChest")
	_stand(chest.to_global(Vector3(0, 0, -1.35)), chest.global_position + Vector3.UP * 0.35)
	await _watch(part, 0.5)
	_press()
	await _watch(part, 2.4)


func _door(part: String) -> void:
	var door: Node3D = _house.get_node("Door")
	var handle: Vector3 = door.pivot.to_global(door.handle_position)
	_stand(door.to_global(Vector3(0.75, 0, 1.25)), handle + Vector3.UP * 0.15)
	await _watch(part, 0.5)
	_press()
	await _watch(part, 1.5)
	_player.add_inventory_item(&"house_key", "House key")
	_press()
	await _watch(part, 2.2)
	# And through it at a run, once it is shut again.
	door.interact(_player)
	await _wait(1.2)
	_stand(door.to_global(Vector3(0.65, 0, 4.2)), handle + Vector3.UP * 0.2)
	await _wait(0.2)
	for key in ["move_forward", "sprint"]:
		Input.action_press(key)
	while _player.global_position.distance_to(handle) > 1.9:
		await _watch(part, 0.03)
	_press()
	await _watch(part, 0.5)
	for key in ["move_forward", "sprint"]:
		Input.action_release(key)
	await _watch(part, 1.0)


func _drawer(part: String) -> void:
	var drawer: Node3D = _house.get_node("Furniture/Shelves/steel_frame_shelves_03_drawer_01_interaction")
	var front: Vector3 = drawer.to_global(drawer.handle)
	_stand(Vector3(front.x - 1.5, 4.75, front.z), front)
	await _watch(part, 0.4)
	_press()
	await _watch(part, 1.2)
	_press()
	await _watch(part, 1.0)


## Something by the feet, and the same again from as far as it can be picked up.
func _floor(part: String) -> void:
	var packs: Array = [current_scene.get_node("Supplies/BedsidePack"), current_scene.get_node("Supplies/RakijaCakeTable")]
	for i in 2:
		packs[i].global_position = _house.to_global(Vector3(7.0, 0.78, 5.0))
		_stand(packs[i].global_position + Vector3(0.0, -0.03, 0.55 + i * 1.1), packs[i].global_position + Vector3.UP * (0.03 + 0.1 * i))
		await _watch(part, 0.4)
		_press()
		await _watch(part, 1.5)


func _drink(part: String) -> void:
	var bottle: Node3D = current_scene.get_node("Supplies/RakijaCakeTable")
	_stand(Vector3(bottle.global_position.x + 0.3, 4.75, bottle.global_position.z - 1.0), bottle.global_position + Vector3.UP * 0.15)
	await _watch(part, 0.4)
	_press()
	await _watch(part, 1.1)
	_player.health = 40
	_player.use_inventory_slot(_inventory.find(&"rakija"))
	await _watch(part, 0.8)
	_player.use_held_item()
	await _watch(part, 2.8)


func _hide(part: String) -> void:
	var cabinet: Node3D = _house.get_node("Furniture/ClothingCabinet")
	_stand(cabinet.to_global(Vector3(0, 0, 1.3)), cabinet.global_position + Vector3.UP * 1.2)
	await _watch(part, 0.4)
	_press()
	await _watch(part, 1.7)
	_press()
	await _watch(part, 1.5)


func _well(part: String) -> void:
	var well: Node3D = _house.get_node("YardDressing/StoneWell")
	_stand(well.to_global(Vector3(0.0, 0, 1.3)), well.to_global(Vector3(0.0, 1.3, 0.06)))
	await _watch(part, 0.4)
	_press(false)
	Input.action_press("interact")
	await _watch(part, 3.1)
	Input.action_release("interact")
	_press()
	await _watch(part, 1.2)


## She is sent across the yard and back again, to see her turn.
func _witch(part: String) -> void:
	var witch: CharacterBody3D = _house.get_node("BabaRoga")
	witch.process_mode = Node.PROCESS_MODE_INHERIT
	witch.show()
	var from := _house.to_global(Vector3(12.0, 0.8, 1.2))
	var ends := [_house.to_global(Vector3(7.0, 0.8, 5.5)), from]
	witch.global_position = from
	witch._enter_state(witch.State.PATROL)
	_stand(_house.to_global(Vector3(12.8, 0.75, 6.6)), _house.to_global(Vector3(9.0, 1.6, 3.5)))
	for leg in 3:
		for i in 90:
			await physics_frame
			witch._travel_to(ends[leg % 2], 1.0 / Engine.physics_ticks_per_second)
			if i % 6 == 0:
				await _picture(part)
	witch.hide()
	witch.process_mode = Node.PROCESS_MODE_DISABLED


func _stand(feet: Vector3, look: Vector3) -> void:
	_player.global_position = feet + Vector3.UP * 1.02
	_player.velocity = Vector3.ZERO
	_player.head.position = _player.standing_head_position
	# The eyes sit in front of the neck, so turning moves them: a few rounds settle it.
	for round in 6:
		var way: Vector3 = _player.camera.global_position.direction_to(look)
		_player.rotation.y = atan2(-way.x, -way.z)
		_player.head.rotation = Vector3(asin(way.y), 0.0, 0.0)
	_player._reset_view_smoothing()


func _press(release := true) -> void:
	for down in [true, false]:
		if down or release:
			var event := InputEventKey.new()
			event.physical_keycode = KEY_E
			event.pressed = down
			Input.parse_input_event(event)


func _watch(part: String, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await _wait(minf(left, 0.1))
		await _picture(part)
		left -= 0.1


func _picture(part: String) -> void:
	if _shots.is_empty():
		return
	# Only the saved pictures are drawn, so it needs --fixed-fps to keep time.
	for i in 2:
		RenderingServer.force_draw(false)
	root.get_texture().get_image().save_jpg("%s/%s_%03d.jpg" % [_shots, part, _shot])
	_shot += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
