extends SceneTree
## The motel and the restaurant of the Dancing Lady: their models stand in place of the old rooms, the
## player can walk through every room and up the stairs, and the lights go out with the last dance.
## Run: godot --headless --fixed-fps 60 --script res://tests/landmark_buildings.gd

const LADY := "res://SerbianDancingLady.tscn"
## In building space, one point after another: from the street to the far end.
const WALKS := {
	"Restaurant": [Vector3(0, 0, 2.5), Vector3(0, 0, -1), Vector3(0, 0, -6), Vector3(0, 0, -8.6), Vector3(-2.2, 0, -9)],
	"Motel": [Vector3(0, 0, 2.5), Vector3(0, 0, -1), Vector3(0, 0, -7.05), Vector3(-6, 0, -7.0), Vector3(-12.1, 0, -7.05), Vector3(-12.1, 0, -4.8), Vector3(-12.1, 0, -3.2)],
	"Motel upstairs": [Vector3(0, 0, -2.0), Vector3(0.9, 0, -3.67), Vector3(4.9, 1.9, -3.67), Vector3(4.9, 3, -7.05), Vector3(-10, 3, -7.05), Vector3(8, 3, -7.05)],
	"Motel back hall": [Vector3(0, 0, -7.05), Vector3(0, 0, -12.5)],
}

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://landmark_buildings_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	await scene_changed
	for frame in 12:
		await physics_frame
	var city := current_scene
	for title in ["Restaurant", "Motel"]:
		var building: Node3D = city.get_node(title)
		_check(building.has_node(^"Landmark"), "%s has its model" % title)
		for part: GeometryInstance3D in building.get_node(^"Exterior").find_children("*", "GeometryInstance3D", true, false):
			_check(part.layers == 0, "%s is not drawn" % part.get_path())
	var shut := _walk(city, "Restaurant", WALKS["Restaurant"])
	_check(shut != "", "the restaurant's closed door stops the player")
	_check(_walk(city, "Motel", WALKS["Motel"]) != "", "the motel's closed door stops the player")
	for path in ["Restaurant/Doors/FrontEntrance", "Motel/Doors/FrontEntrance", "Motel/Doors/Room_01Door"]:
		var door := city.get_node(path)
		door.locked = false
		door.toggle(false)
	for frame in 60:
		await physics_frame
	for walk: String in WALKS:
		var stuck := _walk(city, walk.get_slice(" ", 0), WALKS[walk])
		_check(stuck == "", "%s: %s" % [walk, stuck])
	var motel: Node3D = city.get_node(^"Motel")
	var neon: Light3D = motel.get_node(^"Lamps/NeonGlow")
	var before := neon.light_energy
	city.get_node(^"TownRefuges")._go_dark()
	for frame in 120:
		await physics_frame
	_check(neon.light_energy < before * 0.2, "the neon goes out for the last dance")
	_check(motel.get_node(^"Lamps/RoomLamp").light_energy > 1.0, "the lamp by the computer stays on")
	print("LANDMARK BUILDINGS %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(mini(_failures, 1))


## Moves a body the size of the player along the points. Returns where it got stuck, or nothing.
func _walk(city: Node3D, title: String, points: Array) -> String:
	var building: Node3D = city.get_node(title)
	var player: CharacterBody3D = city.get_node(^"CharacterBody3D2")
	var shape: CollisionShape3D = player.find_children("*", "CollisionShape3D", false, false)[0]
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.floor_snap_length = 0.3
	body.floor_max_angle = player.floor_max_angle
	var copy := CollisionShape3D.new()
	copy.shape = shape.shape
	copy.transform = shape.transform
	body.add_child(copy)
	city.add_child(body)
	body.add_collision_exception_with(player)
	body.global_position = building.to_global(points[0]) + Vector3.UP * 1.12
	var stuck := ""
	for point: Vector3 in points.slice(1):
		var goal := building.to_global(point)
		var near := INF
		for tick in 600:
			var gap := (goal - body.global_position).slide(Vector3.UP)
			near = gap.length()
			if near < 0.12:
				break
			body.velocity = gap.normalized() * minf(3.0, near * 60.0) + Vector3.UP * (body.velocity.y - 0.16 if not body.is_on_floor() else 0.0)
			body.move_and_slide()
		if near >= 0.12:
			stuck = "stopped %s on the way to %s" % [building.to_local(body.global_position).snappedf(0.01), point]
			break
		if absf(building.to_local(body.global_position).y - 1.12 - point.y) > 0.5:
			stuck = "at height %.2f instead of %.2f at %s" % [building.to_local(body.global_position).y - 1.12, point.y, point]
			break
	body.free()
	return stuck


func _check(passed: bool, label: String) -> void:
	if not passed:
		_failures += 1
		printerr("FAIL: ", label)
