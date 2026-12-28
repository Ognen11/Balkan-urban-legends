extends SceneTree
## The Karakundzula drags its carrier to an open grave, harder the less sanity they have, and buries them alive in it.
## Needs a window, because it captures the mouse:
## godot --windowed --resolution 640x360 --fixed-fps 60 --script res://tests/karakundzula_burial.gd [-- <folder for pictures>]

const SIZE := Vector2(1.1, 2.3)
const DEPTH := 1.6

var _failures := 0
var _world: Node3D
var _player: CharacterBody3D
var _monster: CharacterBody3D
var _grave: Marker3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://karakundzula_burial_%d" % OS.get_process_id()
	root.get_node("Controller").using_gamepad = false
	var sane := await _dragged(100.0)
	var mad := await _dragged(0.0)
	print("  dragged %.1f m with all sanity, %.1f m with none, in 6 s" % [sane, mad])
	_check(sane > 1.0, "it drags a carrier who does nothing towards the grave")
	_check(mad > sane * 1.8, "and much harder once their sanity is gone")
	sane = await _resisted(100.0)
	mad = await _resisted(0.0)
	print("  got %.1f m away with all sanity, %.1f m with none, in 6 s" % [sane, mad])
	_check(mad > 0.5, "a carrier who fights it can still get away")
	_check(mad < sane * 0.75, "but not as well without sanity")
	await _test_buried()
	print("Karakundzula burial: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


## A yard with one hole in it, and the player `away` metres from it with the monster on their back.
func _start(away: float, sanity: float) -> void:
	seed(7)
	if _world:
		_world.free()
	_world = Node3D.new()
	root.add_child(_world)
	current_scene = _world
	for side in [-1.0, 1.0]:
		_box(Vector3(side * (20.0 + SIZE.x * 0.5), -1.0, 0.0), Vector3(40.0, 2.0, 80.0))
		_box(Vector3(0.0, -1.0, side * (20.0 + SIZE.y * 0.5)), Vector3(SIZE.x, 2.0, 40.0))
	_box(Vector3(0.0, -DEPTH - 0.5, 0.0), Vector3(3.0, 1.0, 4.0))
	_grave = Marker3D.new()
	_grave.set_meta(&"size", SIZE)
	_grave.set_meta(&"depth", DEPTH)
	_grave.add_to_group(&"open_grave")
	_world.add_child(_grave)
	_monster = load("res://Models/Karakundzula/karakundzula_monster.tscn").instantiate()
	_world.add_child(_monster)
	_player = load("res://player.tscn").instantiate()
	_player.position = Vector3(0.0, 1.0, away)
	_world.add_child(_player)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _seconds(0.3)
	_player.mental_health = sanity
	_check(_player.begin_riding(_monster), "it climbs on")
	_monster._mount(_player)


func _dragged(sanity: float) -> float:
	await _start(20.0, sanity)
	_player.rotation.y = PI * 0.5
	for frame in 360:
		_player.health = _player.MAX_HEALTH
		await physics_frame
	return 20.0 - _player.global_position.z


## Turns away from the grave at a human pace and holds W.
func _resisted(sanity: float) -> float:
	await _start(8.0, sanity)
	for frame in 360:
		_player.health = _player.MAX_HEALTH
		var turn := angle_difference(_player.rotation.y, PI)
		_player._apply_look(Vector2(-clampf(turn, -1.6 / 60.0, 1.6 / 60.0), 0.0), false)
		Input.action_press("move_forward")
		await physics_frame
	Input.action_release("move_forward")
	return _player.global_position.z - 8.0


func _test_buried() -> void:
	await _start(7.0, 30.0)
	var time := 0.0
	while _monster.state == _monster.State.RIDE and time < 20.0:
		Input.action_press("move_forward")
		_player.health = _player.MAX_HEALTH
		await physics_frame
		time += 1.0 / 60.0
	Input.action_release("move_forward")
	_check(_monster.state == _monster.State.BURY, "whoever walks where it leads ends in the grave (%.1f s)" % time)
	if _monster.state != _monster.State.BURY:
		return
	var burial: Node3D = _monster.burial
	_check(_player.captor == _monster and not _player.rider, "there is no way out any more")
	await _seconds(1.5)
	_check(_monster.model.get_parent() == _player.camera and _monster.animation_player.current_animation == "Dangle", "it hangs upside down in front of their eyes")
	await _shot("scare")
	await _seconds(2.5)
	_check(burial._camera.current and not _player.visible, "then the camera leaves them")
	await _shot("fall")
	await _seconds(2.0)
	var limp: Node3D = burial._limp
	_check(limp.joint(&"head").y < -DEPTH * 0.5 and limp.joint(&"hip_l").y < -DEPTH * 0.5, "the body lies in the grave")
	var whole := true
	for side: String in ["l", "r"]:
		var elbow: Vector3 = limp.joint(StringName("elbow_" + side))
		var knee: Vector3 = limp.joint(StringName("knee_" + side))
		whole = whole and absf(elbow.distance_to(limp.joint(StringName("arm_" + side))) - limp._rest[StringName("arm_" + side)].distance_to(limp._rest[StringName("elbow_" + side)])) < 0.03
		whole = whole and (knee - limp.joint(StringName("hip_" + side))).dot(limp._torso(&"hip_l", &"hip_r").z) > -0.25
		var finger: int = limp.skeleton.find_bone("finger3-3." + side.to_upper())
		whole = whole and (limp.global_transform.affine_inverse() * limp.skeleton.global_transform * limp.skeleton.get_bone_global_pose(finger)).origin.y > -DEPTH
	_check(whole, "no limb is stretched, bent backwards or through the floor")
	var pile: int = burial._heap.multimesh.instance_count
	var before: Vector3 = limp.joint(&"hand_l")
	await _seconds(0.5)
	_check(limp.joint(&"hand_l").distance_to(before) > 0.005, "and still moves")
	await _seconds(4.0)
	await _shot("half")
	print("  %d lumps thrown in, pile %d of %d, %.1f s" % [burial._landed, burial._heap.multimesh.visible_instance_count, pile, burial.elapsed])
	_check(burial._landed > 20 and burial._heap.multimesh.visible_instance_count < pile, "the earth moves from the pile into the grave")
	_check(_player.health > 0, "they live until it is over")
	await _seconds(5.0)
	var covered := true
	for joint: StringName in limp.JOINTS:
		var at: Vector3 = limp.joint(joint)
		covered = covered and burial.height(at) - DEPTH > at.y
	_check(covered, "every part of them is under the earth")
	await _until(func() -> bool: return _player.health == 0, 4.0)
	_check(_player.health == 0 and paused, "and that is the end")
	_check(_player.death_screen.visible and _player.death_subtitle.text.contains("buried"), "the try again screen says what happened")
	await _shot("again")
	paused = false


func _box(at: Vector3, size: Vector3) -> void:
	var box := StaticBody3D.new()
	box.position = at
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	box.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	box.add_child(shape)
	_world.add_child(box)


func _until(condition: Callable, limit: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	return false


func _seconds(time: float) -> void:
	for frame in int(time * 60.0):
		await physics_frame


func _shot(title: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(title + ".png"))


func _check(passed: bool, title: String) -> void:
	print("  %s  %s" % ["ok" if passed else "FAIL", title])
	if not passed:
		_failures += 1
