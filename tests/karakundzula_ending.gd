extends SceneTree
## The end of the Karakundzula: it takes its seat when nobody looks, leaves when the candles go out, lets go of a rider
## to sit down again, burns itself after the bell, and the night ends at the church.
## godot --headless --fixed-fps 60 --script res://tests/karakundzula_ending.gd

const Level := preload("res://tests/karakundzula_level.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://karakundzula_ending_%d" % OS.get_process_id()
	change_scene_to_file("res://Karakundzula.tscn")
	await scene_changed
	var level: Node3D = current_scene
	var player: CharacterBody3D = level.get_node("Player")
	var monster: CharacterBody3D = level.get_node("KarakundzulaMonster")
	var tracker: Node = player.get_node("HealthHUD/ObjectiveTracker")
	var table: Node3D = get_first_node_in_group(&"christmas_table")
	var church: Vector3 = level.get_node("ChurchExit").global_position
	await _seconds(1.0)
	var ground: float = level.get_node("Village/Terrain3D").data.get_surface_height(church)
	_check(absf(ground - church.y) < 0.4, "the way out is on the ground (%.2f m off)" % (church.y - ground))
	player.global_position = church + Vector3.UP * 1.2
	await _seconds(1.0)
	_check(current_scene == level, "the church does not end the night while the monster lives")

	var seat: Marker3D = table.seat
	player.set_physics_process(false)
	player.global_position = seat.to_global(Vector3(0, 0.55, -2.2))
	player.rotation.y = seat.global_rotation.y + PI
	_light(table)
	await _seconds(5.0)
	_check(monster.state != monster.State.SIT, "it does not appear while somebody looks at the chair")
	player.rotation.y += PI
	_check(await _until(func() -> bool: return monster.state == monster.State.SIT, 1.0), "it sits down once they look away")
	_check(monster.global_position.distance_to(seat.global_position + Vector3.DOWN * monster.SEAT_HEIGHT) < 0.3, "on the fourth chair")
	await _seconds(2.0)
	_check(monster.animation_player.current_animation == "Sit" and player.rider == null, "and stays there, harmless")

	table.lit = [false, false, false]
	await _seconds(1.0)
	_check(monster.state != monster.State.SIT and not monster.body_shape.disabled, "it gets up when the candles are out")
	_check(monster.global_position.distance_to(seat.global_position) > 5.0 and monster.is_on_floor(), "and hunts again from outside")

	player.set_physics_process(true)
	monster.global_position = Level.NEAR
	player.global_position = Level.ROAD
	_check(await _until(func() -> bool: return player.rider == monster, 20.0), "it still catches people")
	_light(table)
	await _seconds(0.2)
	_check(player.rider == null, "it lets go of its carrier when the table is ready again")
	_check(await _until(func() -> bool: return monster.state == monster.State.SIT, 14.0), "and goes to its chair, even if watched")

	table._enter(table.Stage.BELL)
	player.set_physics_process(false)
	player.global_position = seat.to_global(Vector3(0, 0.55, -2.2))
	await _seconds(16.0)
	_check(monster.at_table.fire.playing and monster.state == monster.State.BURN, "after the bell it sets itself on fire")
	_check(await _until(func() -> bool: return table.stage == table.Stage.DONE, 10.0) and monster.state == monster.State.DEAD, "and dies")
	await _seconds(1.0)
	_check(monster.model.visible, "the body stays while someone is near")
	_check(tracker.text == "Go to the church", "the phone sends the player to the church")
	player.set_physics_process(true)
	player.global_position = Level.ROAD
	await _seconds(0.5)
	_check(not monster.model.visible, "and the chair is empty after they have gone")
	_check(current_scene == level, "the night goes on until they reach the church")
	player.global_position = church + Vector3(0, 1.8, -13)  # inside, by the bell
	await scene_changed
	_check(current_scene.scene_file_path == "res://SerbianDancingLady.tscn", "where it ends, and the town comes next")
	print("Karakundzula ending: %d failures" % failures)
	quit(1 if failures else 0)


func _light(table: Node3D) -> void:
	table.placed = [true, true, true]
	table.lit = [true, true, true]
	table._enter(table.Stage.READY)


func _until(condition: Callable, limit: float) -> bool:
	for frame in int(limit * 60.0):
		if condition.call():
			return true
		await physics_frame
	return false


func _seconds(time: float) -> void:
	for frame in int(time * 60.0):
		await physics_frame


func _check(passed: bool, title: String) -> void:
	print("ok   " if passed else "FAIL ", title)
	if not passed:
		failures += 1
