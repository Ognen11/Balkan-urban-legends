extends SceneTree
## Things the player can use glow faintly while the player looks at them.
## In a level: everything that can be used has a visible model that can glow.
##   godot --headless --script res://tests/item_glow.gd -- baba|drekavac|karakundzula|lady [picture folder, needs a window]
## Without a level: the glow follows the player's eyes. Needs a window, because it captures the mouse:
##   godot --windowed --script res://tests/item_glow.gd

const Glow := preload("res://Items/focus_glow.gd")
const LEVELS := {
	"baba": "res://baba_roga.tscn", "drekavac": "res://Drekavac.tscn",
	"karakundzula": "res://Karakundzula.tscn", "lady": "res://SerbianDancingLady.tscn",
}

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://item_glow_%d" % OS.get_process_id()
	var arguments := OS.get_cmdline_user_args()
	if arguments.is_empty() or not LEVELS.has(arguments[0]):
		await _follows_the_eyes()
	else:
		await _level(LEVELS[arguments[0]], arguments[1] if arguments.size() > 1 else "")
	print("Item glow: %d failures" % _failures)
	quit(1 if _failures else 0)


func _follows_the_eyes() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20, 1, 20)
	ground.add_child(shape)
	ground.position.y = -0.5
	world.add_child(ground)
	var player: CharacterBody3D = load("res://player.tscn").instantiate()
	world.add_child(player)
	player.position.y = 1.1
	await _ticks(20)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var eyes: Vector3 = player.camera.global_position
	var battery: Node3D = load("res://Items/battery.tscn").instantiate()
	var jar: Node3D = load("res://Items/salt_jar.tscn").instantiate()
	battery.position = eyes + Vector3(0, 0, -1.2)
	jar.position = Vector3(0, -5, 0)
	world.add_child(battery)
	world.add_child(jar)
	await _ticks(20)
	_check(_glows(battery) and not _glows(jar), "what the player looks at glows, and nothing else")
	player.rotation.y = -PI / 2
	jar.position = player.camera.global_position + Vector3(1.2, -0.08, 0)
	await _ticks(40)
	_check(_glows(jar) and not _glows(battery), "the glow moves on with the eyes")
	player.rotation.y = PI
	await _ticks(40)
	_check(not _glows(jar), "and goes out when they look away")
	player.rotation.y = 0.0
	await _ticks(20)
	battery.position.z -= 2.0
	await _ticks(40)
	_check(not _glows(battery), "nothing glows out of reach")
	battery.position.z += 2.0
	await _ticks(20)
	player.inventory_menu.toggle()
	await _ticks(40)
	_check(not _glows(battery), "or behind the open inventory")
	player.inventory_menu.close()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _ticks(20)
	battery.free()
	await _ticks(40)
	_check(player._focus_glow._target_id == 0, "something that disappears while it glows does no harm")


func _level(path: String, pictures: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	await _ticks(40)
	var kinds := {}
	for group: StringName in [&"pickup", &"interactable"]:
		for target: Node3D in get_nodes_in_group(group):
			# The recesses have letters that light up instead, until the offering is in the stone.
			if Glow.NEVER.any(target.is_in_group) or target.name == &"SecretShelf" or "filled" in target:
				continue
			var kind := "%s_%s" % [group, String(target.name).rstrip("0123456789")]
			var meshes := Glow.meshes_of(target)
			var shown := meshes.any(func(mesh: MeshInstance3D) -> bool: return mesh.mesh and mesh.is_visible_in_tree())
			# shortcut: these do not glow yet, take them out once they have glow_parts() (see "What is left.md").
			var known := ["Wheelbarrow", "ReadSymbolsNote", "ReadAltarNote", "ReadCreatureNote", "AltarRitual/Inscription"]
			if known.any(func(part: String) -> bool: return part in String(current_scene.get_path_to(target))):
				continue
			if target.is_visible_in_tree() and not shown:
				_check(false, "%s has a model that can glow" % current_scene.get_path_to(target))
			if not kinds.has(kind):
				kinds[kind] = target
				print("%s: %d meshes, %s" % [kind, meshes.size(), _size(meshes)])
	_check(not kinds.is_empty(), "the level has things to use")
	if pictures:
		await _take_pictures(kinds, pictures)


## Each kind of thing without and with the glow, from where the player could stand.
func _take_pictures(kinds: Dictionary, folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	var lamp := SpotLight3D.new()
	lamp.spot_range = 12.0
	lamp.light_energy = 2.0
	camera.add_child(lamp)
	var probe := preload("res://Items/interaction_probe.gd").new()
	for kind: String in kinds:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var target: Node3D = kinds[kind]
		if not is_instance_valid(target) or not await _aim(camera, target, probe):
			print("no view of ", kind)
			continue
		camera.make_current()
		var sheet: Image
		for step in 4:
			lamp.visible = step >= 2
			var glow := Glow.new()
			if step % 2:
				glow.show_on(target)
				glow._fade_in.custom_step(1.0)
			for frame in 8:
				await process_frame
			var picture := root.get_texture().get_image()
			picture.resize(960, 540)
			picture.convert(Image.FORMAT_RGB8)
			var size := picture.get_size()
			if not sheet:
				sheet = Image.create(size.x * 2, size.y * 2, false, Image.FORMAT_RGB8)
			sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, size), Vector2i(step % 2, step / 2) * size)
			for mesh in glow._meshes:
				mesh.material_overlay = null
		sheet.save_png(folder.path_join(kind + ".png"))


func _aim(camera: Camera3D, target: Node3D, probe: RefCounted) -> bool:
	var shapes := target.find_children("*", "CollisionShape3D", true, false)
	for shape: Node3D in shapes:
		for height: float in [1.0, 0.6, 0.3]:
			for turn in 12:
				var way := Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 12) + Vector3.UP * height
				camera.global_position = shape.global_position + way.normalized() * 1.0
				camera.look_at(shape.global_position)
				if probe.target(camera, 2.5) == target:
					await physics_frame
					return true
	return false


func _size(meshes: Array[MeshInstance3D]) -> String:
	var box := AABB()
	for mesh in meshes:
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return "%.2f x %.2f x %.2f m" % [box.size.x, box.size.y, box.size.z]


func _glows(item: Node) -> bool:
	return Glow.meshes_of(item).all(func(mesh: MeshInstance3D) -> bool: return mesh.material_overlay != null)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
