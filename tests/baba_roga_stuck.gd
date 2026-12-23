extends SceneTree
## Walks Baba Roga through the places that used to stop her, then blocks her way with an invisible
## wall and checks that she turns around instead of pushing at it.
## Godot --headless --fixed-fps 60 --path . --script res://tests/baba_roga_stuck.gd

const CELLAR := Vector3(6.0, -2.3, 1.6)
const HALL := Vector3(12.8, 0.85, 1.3)
const BEHIND_STAIRS := Vector3(5.4, 0.85, -1.7)
const PARLOR := Vector3(6.2, 0.85, 6.8)
const KITCHEN := Vector3(15.2, 0.85, -2.7)
const BEDROOM := Vector3(10.9, 4.85, 2.4)
const YARD := Vector3(5.3, 0.1, 23.8)
const ROUTES := [
	[CELLAR, BEDROOM], [CELLAR, YARD], [Vector3(11.8, -2.3, -1.5), PARLOR], [BEHIND_STAIRS, BEDROOM],
	[BEHIND_STAIRS, CELLAR], [KITCHEN, YARD], [KITCHEN, BEHIND_STAIRS], [PARLOR, YARD], [YARD, CELLAR],
	[YARD, KITCHEN], [BEDROOM, CELLAR], [BEDROOM, KITCHEN], [HALL, BEDROOM],
]

var _failures := 0
var _house: Node3D
var _witch: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://baba_stuck_%d" % OS.get_process_id()
	change_scene_to_file("res://baba_roga.tscn")
	await scene_changed
	_house = current_scene.get_node("BabaRogasHouse")
	_witch = _house.get_node("BabaRoga")
	var player: CharacterBody3D = current_scene.get_node("CharacterBody3D")
	_witch.activity_timer.stop()
	_witch.set_physics_process(false)
	player.set_physics_process(false)
	player.collision_layer = 0
	for frame in 30:
		await physics_frame
	paused = false
	for route: Array in ROUTES:
		await _walk(route[0], route[1])
	await _trail()
	await _blocked_patrol()
	print("Baba Roga stuck checks: %d failures" % _failures)
	quit(_failures)


func _place(point: Vector3) -> void:
	_witch.global_position = point + Vector3.UP * 0.12
	_witch.velocity = Vector3.ZERO
	_witch._stair_direction = 0
	_witch._back_off_left = 0.0


func _reaches(goal: Vector3) -> String:
	_witch._enter_state(_witch.State.HUNT, 999.0)
	_witch.navigation.target_position = goal
	for frame in 60 * 120:
		await physics_frame
		_witch._travel_to(goal, 1.0 / 60.0)
		if _witch._back_off_left > 0.0:
			return "stopped at %s" % _house.to_local(_witch.global_position)
		if _witch.global_position.distance_to(goal) < 0.8:
			return ""
	return "never arrived, at %s" % _house.to_local(_witch.global_position)


func _walk(from: Vector3, to: Vector3) -> void:
	_place(_house.to_global(from))
	var problem := await _reaches(_house.to_global(to))
	_check(problem.is_empty(), "walks from %s to %s %s" % [from, to, problem])


func _trail() -> void:
	var map: RID = _witch.navigation.get_navigation_map()
	var markers: Array[Marker3D] = _witch.patrol_markers
	for index in markers.size():
		var from := NavigationServer3D.map_get_closest_point(map, markers[index].global_position)
		var next: Marker3D = markers[(index + 1) % markers.size()]
		_place(from)
		var problem := await _reaches(NavigationServer3D.map_get_closest_point(map, next.global_position))
		_check(problem.is_empty(), "walks the trail from %s to %s %s" % [markers[index].name, next.name, problem])


## The wall is not on her walking map, like furniture that was moved after the map was made.
func _blocked_patrol() -> void:
	var markers: Array[Marker3D] = _witch.patrol_markers
	var start := markers[0].global_position
	var way := (markers[1].global_position - start).slide(Vector3.UP).normalized()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30.0, 8.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	current_scene.add_child(wall)
	wall.global_position = start + way * 6.0
	wall.look_at(wall.global_position + way)
	_place(start + Vector3.UP * 0.1)
	_witch._start_patrol()
	_witch.roam_stage = 2
	_witch.leaving_cauldron = false
	_witch.patrol_marker_index = 1
	_witch.patrol_direction = 1
	var held := _witch.global_position
	var still := 0
	var longest := 0
	var turned := false
	var skipped := false
	for frame in 60 * 25:
		await physics_frame
		_witch._patrol(1.0 / 60.0)
		still += 1
		if _witch.global_position.distance_to(held) > 0.5 or _witch.listen_left > 0.0:
			held = _witch.global_position
			still = 0
		longest = maxi(longest, still)
		if _witch._back_off_left > 0.0 and _witch._back_off_left < 0.5 and _witch.global_basis.z.dot(way) < -0.7:
			turned = true
		if _witch.patrol_marker_index != 1:
			skipped = true
	wall.free()
	_check(turned, "turns around at a wall that blocks her way")
	_check(skipped, "heads somewhere else when the same wall stops her twice")
	_check(longest < 60 * 3, "never stays in one spot for 3 seconds (longest %.1f s)" % (longest / 60.0))


func _check(passed: bool, label: String) -> void:
	if passed:
		print("PASS ", label)
	else:
		_failures += 1
		print("FAIL ", label)
		push_error(label)
