extends SceneTree
## The Karakundzula catches, rides and lets go of a player who fights their way to each kind of refuge.
## Needs a window, because it captures the mouse:
## godot --windowed --resolution 640x360 --fixed-fps 60 --script res://tests/karakundzula_ride.gd

var _failures := 0
var _world: Node3D
var _player: CharacterBody3D
var _monster: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Controller").using_gamepad = false
	await _start()
	await _test_catch()
	await _test_reach(Vector3(0, 0, -24), "church")
	await _test_respite()
	await _start()
	await _test_dodge()
	await _start()
	await _test_catch()
	await _test_idle_carrier()
	await _test_reach(Vector3(21, 0, 0), "hearth")
	await _start()
	await _test_safe_inside()
	print("Karakundzula ride: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _start() -> void:
	seed(7)
	if _world:
		_world.free()
	_world = load("res://tests/karakundzula_yard.tscn").instantiate()
	root.add_child(_world)
	current_scene = _world
	_player = _world.player
	_monster = _world.monster
	_player.mental_health = 50.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _seconds(0.5)


func _test_catch() -> void:
	_check(await _until(func() -> bool: return _monster.state == _monster.State.HUNT, 5.0), "it notices the player")
	_check(await _until(func() -> bool: return _monster.state == _monster.State.RIDE, 12.0), "it catches a player who stands still")
	_check(_player.health == 100, "being caught does not hurt")
	_check(_player.rider == _monster and _player.is_gameplay_input_available(), "the carrier keeps control")
	_check(_monster.model.get_parent() == _player.camera, "it sits on the carrier's view")
	await _seconds(0.8)
	_check(_monster.animation_player.current_animation == "Ride", "it settles into the ride")
	_check(not _player.enter_hiding_spot(null, null), "the carrier cannot hide")
	_check(not _player.begin_riding(_monster), "it cannot climb on twice")


func _test_idle_carrier() -> void:
	var refuge := Vector3(21, 0, 0)
	_player.global_position = Vector3(12, 1, 0)
	_player.rotation.y = -PI * 0.4
	await _seconds(0.2)
	var before := _player.global_position.distance_to(refuge)
	var sanity: float = _player.mental_health
	await _seconds(6.0)
	_check(_player.global_position.distance_to(refuge) > before + 1.5, "a carrier who does nothing is dragged away from safety")
	_check((-_player.global_basis.z).dot((refuge - _player.global_position).normalized()) < 0.0, "and turned away from it")
	_check(absf(sanity - _player.mental_health - 12.0) < 0.1, "every second of the ride costs 2 sanity")
	_player.mental_health = 1.0
	await _seconds(3.0)
	_check(_player.mental_health == 0.0 and _player.health < 100, "with no sanity left it starts to hurt")
	_check(_player._drunk > 0.95 and _player.mental_health_fx.visible, "and the picture is dim and drunk")
	_player.health = _player.MAX_HEALTH
	_player.mental_health = 100.0
	await _seconds(2.0)
	_check(_player._drunk == 0.0 and not _player.mental_health_fx.visible, "a full mind sees clearly again")


## Walks like a player does: keeps turning back to the refuge at a human pace and holds W and sprint.
func _test_reach(refuge: Vector3, title: String) -> void:
	_player.global_position = refuge + (Vector3(0, 1, 18) if title == "church" else Vector3(-16, 1, 0))
	var time := 0.0
	var fastest := 0.0
	while _monster.state == _monster.State.RIDE and time < 60.0:
		var offset := refuge - _player.global_position
		var turn := angle_difference(_player.rotation.y, atan2(-offset.x, -offset.z))
		_player._apply_look(Vector2(-clampf(turn, -1.6 / 60.0, 1.6 / 60.0), 0.0), false)
		# every frame, because Godot lets go of the keys when the window loses focus
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await physics_frame
		time += 1.0 / 60.0
		fastest = maxf(fastest, _player.velocity.slide(Vector3.UP).length())
	Input.action_release("move_forward")
	Input.action_release("sprint")
	print("  %s: 14 m in %.1f s, fastest %.1f m/s" % [title, time, fastest])
	_check(time > 5.0 and time < 25.0, title + ": reachable, but slow")
	_check(fastest < 4.0, title + ": the carrier cannot sprint")
	_check(_player.rider == null and _monster.model.get_parent() == _monster, title + ": the refuge throws it off")
	_check(_monster.global_position.distance_to(_player.global_position) > 1.5, title + ": it lands clear of the player")


func _test_respite() -> void:
	await _seconds(9.0)
	_check(_monster.global_position.distance_to(_player.global_position) > 12.0, "it runs away after being thrown off")
	_player.global_position = _monster.global_position + Vector3(0, 1, -5)
	await _seconds(3.0)
	_check(_monster.state == _monster.State.ROAM, "and leaves the player alone for a while")


func _test_dodge() -> void:
	await _until(func() -> bool: return _monster.state == _monster.State.LEAP, 15.0)
	await _seconds(0.36)
	_player.rotation.y = PI * 0.5
	_player.velocity = Vector3(-7, 0, 0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _until(func() -> bool: return _monster.state != _monster.State.LEAP, 2.0)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(_monster.state == _monster.State.MISSED and _player.rider == null, "sprinting aside dodges the jump")


func _test_safe_inside() -> void:
	_player.global_position = Vector3(0, 1, -24)
	_monster.global_position = Vector3(0, 0.05, -14)
	await _seconds(6.0)
	_check(_monster.state == _monster.State.ROAM and _player.rider == null, "it does not hunt a player inside a refuge")
	for refuge: Marker3D in get_nodes_in_group("karakundzula_refuge"):
		refuge.hide()
	_check(await _until(func() -> bool: return _monster.state == _monster.State.HUNT, 12.0), "but a refuge that has gone out is no help")


func _until(condition: Callable, limit: float) -> bool:
	var left := limit
	while left > 0.0:
		if condition.call():
			return true
		await physics_frame
		left -= 1.0 / 60.0
	return false


func _seconds(time: float) -> void:
	for frame in int(time * 60.0):
		await physics_frame


func _check(passed: bool, title: String) -> void:
	print("  %s  %s" % ["ok" if passed else "FAIL", title])
	if not passed:
		_failures += 1
