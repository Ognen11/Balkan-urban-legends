extends SceneTree
## Walks the real player over a flat floor: starting and stopping take time, backwards is slower,
## the head is low on every footstep, and a landing presses it down. Needs a window, it captures the mouse.

var _failures := 0
var _player: CharacterBody3D
var _audio: Node
var _low := 0.0
var _heights: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://movement_feel_%d" % OS.get_process_id()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(400, 1, 400)
	ground.add_child(shape)
	ground.position.y = -0.5
	world.add_child(ground)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	world.add_child(sky)
	_player = load("res://player.tscn").instantiate()
	_player.position.y = 1.2
	world.add_child(_player)
	for i in 90:
		await physics_frame
	_audio = get_first_node_in_group("world_audio")
	await _go("walk", ["move_forward"], 4.0, 0.15, 0.4)
	_check(_heights.size() >= 4 and _heights.max() < -0.004, "the head is low on every footstep %s" % str(_heights))
	await _go("stop", [], 0.0, 0.12, 0.4)
	await _go("sprint", ["move_forward", "sprint"], 7.0, 0.3, 0.7)
	await _go("stop from a sprint", [], 0.0, 0.2, 0.6)
	await _go("backwards", ["move_back"], 2.6, 0.08, 0.4)
	await _go("sideways", ["move_left"], 3.4, 0.1, 0.5)
	await _go("stop", [], 0.0, 0.08, 0.4)
	Input.action_press("jump")
	for i in 3:
		await physics_frame
	Input.action_release("jump")
	_low = 0.0
	for i in 80:
		await physics_frame
		if _player.is_on_floor():
			_low = minf(_low, _player.camera.position.y - _player.camera_rest.y)
	_check(_low < -0.025 and _low > -0.12, "a landing dips the head by %.3f m" % -_low)
	print("Movement feel: %d failures" % _failures)
	quit(_failures)


func _go(label: String, keys: Array[String], speed: float, soonest: float, latest: float) -> void:
	for key in ["move_forward", "move_back", "move_left", "sprint"]:
		if key in keys:
			Input.action_press(key)
		else:
			Input.action_release(key)
	_heights.clear()
	var reached := INF
	var step: int = _audio.last_step
	for i in 90:
		await physics_frame
		var now := _player.velocity.slide(Vector3.UP).length()
		if reached == INF and absf(now - speed) < 0.08:
			reached = (i + 1) / 60.0
		if _audio.last_step != step:
			step = _audio.last_step
			_heights.append(_player.camera.position.y - _player.camera_rest.y)
	_check(reached >= soonest and reached <= latest, "%s: %.1f m/s after %.2f s" % [label, speed, reached])


func _check(passed: bool, what: String) -> void:
	print(("  ok   " if passed else "  FAIL ") + what)
	_failures += int(not passed)
