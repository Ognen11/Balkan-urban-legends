extends SceneTree
## Films one level for the main menu's background: its monster waits while the camera sways.
## See README.md in this folder. Args: baba, drekavac, karakundzula or lady.

const FPS := 30
## The camera is back where it began after LOOP seconds. The FADE after that is laid over the start.
const LOOP := 10.0
const FADE := 1.0
const SHOTS := {
	"baba": {"level": "res://baba_roga.tscn", "player": "CharacterBody3D", "monster": "BabaRogasHouse/BabaRoga",
		"at": Vector2(-36.1, -51.6), "facing": Vector2(-37.0, -47.0), "clip": "Idle", "looks_down_z": true,
		"eye": Vector3(-37.3, 1.42, -47.7), "aim": Vector3(-39.1, 2.0, -54.0),
		"lights": [[Vector3(-36.9, 2.6, -50.4), 7.0, 7.0, "ffa860"], [Vector3(-34.0, 2.6, -53.0), 7.0, 7.0, "86a4ff"], [Vector3(-38.4, 2.6, -52.4), 3.0, 5.0, "ffa050"]]},
	"drekavac": {"level": "res://Drekavac.tscn", "player": "CharacterBody3D", "monster": "DrekavacCreature",
		"at": Vector2(209.5, -37.2), "facing": Vector2(211.5, -33.0), "clip": "Idle",
		"eye": Vector3(211.0, 1.1, -32.6), "aim": Vector3(205.6, 1.95, -39.2),
		"lights": [[Vector3(210.9, 0.9, -34.9), 1.6, 6.0, "ffc080"], [Vector3(207.4, 3.4, -39.4), 9.0, 7.0, "9fb8ff"]]},
	"karakundzula": {"level": "res://Karakundzula.tscn", "player": "Player", "monster": "KarakundzulaMonster",
		"at": Vector2(7.4, -39.7), "facing": Vector2(6.4, -34.0), "clip": "Idle",
		"eye": Vector3(6.0, 1.45, -35.0), "aim": Vector3(2.4, 4.2, -60.0),
		"lights": [[Vector3(9.4, 2.8, -41.8), 2.0, 7.0, "a8c0ff"], [Vector3(6.6, 2.2, -37.9), 1.3, 3.0, "ffb070"]]},
	"lady": {"level": "res://SerbianDancingLady.tscn", "player": "CharacterBody3D2", "monster": "CharacterBody3D",
		"at": Vector2(-61.4, 34.2), "facing": Vector2(-61.0, 41.0), "clip": "Stare",
		"eye": Vector3(-61.2, 1.3, 38.9), "aim": Vector3(-64.2, 2.15, 30.0),
		"lights": [[Vector3(-59.6, 2.8, 32.2), 2.5, 6.0, "9fb8ff"]]},
}

var _level: Node3D


func _initialize() -> void:
	_film(SHOTS[OS.get_cmdline_user_args()[0]])


func _film(shot: Dictionary) -> void:
	await process_frame
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://menu_film_saves"
	_level = load(shot["level"]).instantiate()
	root.add_child(_level)
	current_scene = _level
	for frame in 60:
		await process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	_level.process_mode = Node.PROCESS_MODE_DISABLED
	_level.get_node(shot["player"]).hide()
	for effect in _level.find_children("*", "GPUParticles3D", true, false):
		effect.process_mode = Node.PROCESS_MODE_ALWAYS
	var camera := Camera3D.new()
	camera.near = 0.05
	camera.far = 400.0
	camera.fov = 50.0
	root.add_child(camera)
	camera.make_current()
	for terrain in _level.find_children("*", "Terrain3D", true, false):
		terrain.set_camera(camera)

	var monster: Node3D = _level.get_node(shot["monster"])
	monster.show()
	var at: Vector2 = shot["at"]
	var floor_height := _ground(at.x, at.y)
	monster.global_position = Vector3(at.x, floor_height, at.y)
	var ahead := Vector3(shot["facing"].x - at.x, 0.0, shot["facing"].y - at.y)
	monster.look_at(monster.global_position + (-ahead if shot.get("looks_down_z", false) else ahead), Vector3.UP)
	for tree: AnimationTree in monster.find_children("*", "AnimationTree", true, false):
		tree.active = false
	for player: AnimationPlayer in monster.find_children("*", "AnimationPlayer", true, false):
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		for clip in player.get_animation_list():
			if clip.ends_with(shot["clip"]):
				player.play(clip)
				break
	for lamp: Array in shot["lights"]:
		var light := OmniLight3D.new()
		light.light_energy = lamp[1]
		light.omni_range = lamp[2]
		light.light_color = Color(lamp[3])
		light.shadow_enabled = true
		root.add_child(light)
		light.global_position = lamp[0] + Vector3.UP * floor_height

	var eye: Vector3 = shot["eye"]
	eye.y += _ground(eye.x, eye.z)
	var aim: Vector3 = shot["aim"]
	aim.y += floor_height
	var back := (eye - aim).normalized()
	var side := back.cross(Vector3.UP).normalized()
	for frame in 20:
		await process_frame
	print("FIRST ", Engine.get_frames_drawn())
	for frame in roundi((LOOP + FADE) * FPS):
		var turn := TAU * frame / (LOOP * FPS)
		var sway := back * 0.16 * (1.0 + cos(turn)) + side * 0.07 * sin(turn) + Vector3.UP * 0.012 * sin(turn * 2.0)
		camera.look_at_from_position(eye + sway, aim)
		await process_frame
	print("LAST ", Engine.get_frames_drawn())
	quit()


func _ground(x: float, z: float) -> float:
	for terrain in _level.find_children("*", "Terrain3D", true, false):
		var height: float = terrain.data.get_height(Vector3(x, 0.0, z))
		if not is_nan(height):
			return height
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 90.0, z), Vector3(x, -60.0, z), 1)
	return _level.get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.ZERO).y
