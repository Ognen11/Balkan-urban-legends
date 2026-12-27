extends SceneTree
## The Karakundzula chapter: the monster can walk to everywhere the road goes, follows footprints, catches a player in
## the village and is thrown off at a house with lit windows, and the way out stands where the church keeps them safe.
## godot --headless --fixed-fps 60 --script res://tests/karakundzula_level.gd [-- <folder for pictures, needs a window>]

## Beside the first house with lit windows, and on the road below it.
const HEARTH := Vector3(-2.6, 2.4, 134.0)
const ROAD := Vector3(17.2, 2.3, 123.8)
const NEAR := Vector3(24.0, 1.3, 118.5)

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://karakundzula_level_%d" % OS.get_process_id()
	change_scene_to_file("res://Karakundzula.tscn")
	await scene_changed
	var level: Node3D = current_scene
	var player: CharacterBody3D = level.get_node("Player")
	var monster: CharacterBody3D = level.get_node("KarakundzulaMonster")
	var tracker: Node = player.get_node("HealthHUD/ObjectiveTracker")
	await _seconds(1.0)
	_check(player.is_on_floor(), "the player starts on the ground")
	_check(monster.is_on_floor(), "so does the monster")
	_check(monster.state == monster.State.ROAM, "it does not notice a player at the start of the road")

	var road: PackedVector3Array = level.get_node("Village").road
	var map: RID = level.get_world_3d().navigation_map
	var deadline := Time.get_ticks_msec() + 10000  # it loads on another thread, in real time
	while NavigationServer3D.map_get_closest_point(map, road[0]) == Vector3.ZERO and Time.get_ticks_msec() < deadline:
		await process_frame
	var off_road := 0.0
	for spot: Vector3 in road:
		off_road = maxf(off_road, NavigationServer3D.map_get_closest_point(map, spot).slide(Vector3.UP).distance_to(spot.slide(Vector3.UP)))
	_check(off_road < 0.8, "its map covers the whole road (worst gap %.2f m)" % off_road)
	var joined := true
	for i in range(36, road.size() - 12, 12):  # in stretches as long as it ever plans
		var way := NavigationServer3D.map_get_path(map, road[i], road[i + 12], true)
		joined = joined and not way.is_empty() and way[-1].slide(Vector3.UP).distance_to(road[i + 12].slide(Vector3.UP)) < 1.0
	_check(joined, "and joins up from the forest to the church")
	var sign_post: Node3D = level.get_node("TownExit")
	_check(monster._nearest_refuge(sign_post.global_position).distance_to(sign_post.global_position) < 13.0, "the sign to the town is in the church's reach")
	var ground: float = level.get_node("Village/Terrain3D").data.get_height(sign_post.global_position)
	_check(absf(ground - sign_post.global_position.y) < 0.25, "and stands on the ground (%.2f m off)" % (sign_post.global_position.y - ground))

	await _test_footprints(player, monster, road)

	monster.global_position = NEAR
	player.global_position = ROAD
	player.look_at(Vector3(NEAR.x, ROAD.y, NEAR.z))
	_check(await _until(func() -> bool: return monster.state == monster.State.HUNT, 8.0), "it sees a player on the road")
	await _shot("hunt", 0.4)
	_check(await _until(func() -> bool: return player.rider == monster, 15.0), "and climbs on")
	_check(tracker.text == "Shake it off your back", "the phone says what to do")
	await _shot("ride", 1.5)
	var from: Vector3 = player.global_position
	await _seconds(2.0)
	_check(player.global_position.distance_to(from) > 0.5, "it drags the player over the hill")
	_check(get_first_node_in_group(&"snow_footprints").trail(player).any(func(p: Dictionary) -> bool: return p.weight > 1.5), "their footprints are deeper")
	player.global_position = HEARTH
	_check(await _until(func() -> bool: return player.rider == null, 3.0), "the house with lit windows throws it off")
	_check(tracker.text == "Follow the road up to the church", "and the phone goes back to the road")
	await _shot("shaken", 0.5)
	from = monster.global_position
	await _seconds(6.0)
	_check(monster.global_position.distance_to(from) > 10.0, "and it runs away through the village (%.1f m)" % monster.global_position.distance_to(from))
	player.global_position = Vector3(245, 60, 0)
	for frame in 90:
		player.velocity.x = 8.0
		await physics_frame
	_check(player.global_position.x < 250.5, "nobody can walk out of the valley")
	print("Karakundzula level: %d failures" % failures)
	quit(1 if failures else 0)


## Someone else makes the prints, so the trail is the same in every run.
func _test_footprints(player: CharacterBody3D, monster: CharacterBody3D, road: PackedVector3Array) -> void:
	var snow: SnowFootprints = get_first_node_in_group(&"snow_footprints")
	_leave_trail(snow, PackedVector3Array([NEAR, ROAD, HEARTH]))
	monster.global_position = NEAR
	_check(await _until(func() -> bool: return monster.state == monster.State.TRACK, 3.0), "it notices footprints")
	var went_in := false
	for frame in 900:
		await physics_frame
		went_in = went_in or monster._is_refuge(monster.global_position)
		if monster.state == monster.State.ROAM:
			break
	_check(monster.state == monster.State.ROAM and not went_in, "but does not follow them into a refuge")

	var from := 0
	while road[from].distance_to(player.global_position) < 45.0:
		from += 1
	var way := road.slice(0, from + 1)
	way.reverse()
	_leave_trail(snow, way)
	snow.clock += monster.trail_age + 1.0
	monster.global_position = road[from]
	await _seconds(2.0)
	_check(monster.state == monster.State.ROAM, "old footprints do not interest it")
	_leave_trail(snow, way)
	monster.global_position = road[from]
	_check(await _until(func() -> bool: return monster.state == monster.State.TRACK, 1.0), "fresh ones do")
	_check(await _until(func() -> bool: return monster.state != monster.State.TRACK, 40.0) and monster.state == monster.State.HUNT, "and lead it to the player")
	print("  it followed them for %.0f m" % monster.global_position.distance_to(road[from]))
	_check(monster.global_position.distance_to(road[from]) > 10.0, "from far out of sight")
	monster._enter(monster.State.ROAM)


func _leave_trail(snow: SnowFootprints, way: PackedVector3Array) -> void:
	var walker := Node3D.new()
	root.add_child(walker)
	var at := way[0]
	for corner: Vector3 in way.slice(1):
		while at.distance_to(corner) > SnowFootprints.STRIDE:
			var next := at.move_toward(corner, SnowFootprints.STRIDE)
			at = Vector3(next.x, snow.terrain.data.get_height(next), next.z)
			corner.y = at.y
			snow.clock += 0.2
			snow.press(walker, at, (corner - at).normalized() if at.distance_to(corner) > 0.01 else Vector3.FORWARD, false)


func _shot(title: String, wait: float) -> void:
	await _seconds(wait)
	if OS.get_cmdline_user_args().is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(title + ".png"))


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
