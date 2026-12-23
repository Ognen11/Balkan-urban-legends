extends SceneTree

const HALL := Vector3(12.8, 0.85, 1.3)
const BEDROOM := Vector3(10.9, 4.85, 2.4)

var _failures := 0
var _house: Node3D
var _witch: CharacterBody3D
var _player: CharacterBody3D
var _summit_spawn: Vector3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://bedroom_stairs_%d" % OS.get_process_id()
	change_scene_to_file("res://baba_roga.tscn")
	await scene_changed
	_house = current_scene.get_node("BabaRogasHouse")
	_witch = _house.get_node("BabaRoga")
	_player = current_scene.get_node("CharacterBody3D")
	_summit_spawn = _player.global_position
	_witch.activity_timer.stop()
	_witch.set_physics_process(false)
	_player.set_physics_process(false)
	for frame in range(12):
		await physics_frame
	await _chase(HALL, BEDROOM, "chases upstairs into the bedroom")
	await _chase(BEDROOM, HALL, "chases down to the ground-floor hall")
	await _patrol_leaves_house()
	print("Baba Roga stair regressions: %d failures" % _failures)
	quit(_failures)


func _chase(start: Vector3, destination: Vector3, scenario: String) -> void:
	_place_witch(start)
	var goal := _house.to_global(destination)
	_player.global_position = goal + Vector3.UP
	_player.collision_layer = 0
	_witch.target = _player
	_witch.last_known_position = goal
	_witch.since_seen = 0.0
	_witch._enter_state(_witch.State.CHASE)
	for frame in range(480):
		await physics_frame
		_witch._chase(1.0 / 60.0, false)
		if _witch.global_position.distance_to(goal) < 0.72:
			_check(true, scenario)
			return
	_check(false, "%s (stopped at %s)" % [scenario, _house.to_local(_witch.global_position)])


func _patrol_leaves_house() -> void:
	_player.global_position = _summit_spawn
	paused = false
	_place_witch(BEDROOM)
	_witch._start_patrol()
	_witch.roam_stage = 0
	_witch.navigation_ready = false
	for frame in range(1250):
		await physics_frame
		_witch._patrol(1.0 / 60.0)
		var position := _house.to_local(_witch.global_position)
		if position.z > 8.8 and position.y < 1.7 and _witch.roam_stage == 2:
			_check(true, "patrol descends from the bedroom and exits to the woods")
			return
	_check(false, "patrol stopped at %s" % _house.to_local(_witch.global_position))


func _place_witch(point: Vector3) -> void:
	_witch.global_position = _house.to_global(point + Vector3.UP * 0.12)
	_witch.velocity = Vector3.ZERO
	_witch._stair_direction = 0


func _check(passed: bool, scenario: String) -> void:
	if passed:
		print("PASS ", scenario)
	else:
		_failures += 1
		push_error(scenario)
