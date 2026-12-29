extends SceneTree
## The snowed-in village: the road is clear from the forest to the church, and walking leaves prints
## that the Karakundzula can follow.

const VILLAGE := "res://KarakundzulaVillage/village_preview.tscn"

var failed := false


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://test_karakundzula_village"
	var level: Node3D = load(VILLAGE).instantiate()
	root.add_child(level)
	current_scene = level
	var player: CharacterBody3D = level.get_node("CharacterBody3D")
	var village: Node3D = level.get_node("Village")
	var snow: SnowFootprints = get_first_node_in_group(&"snow_footprints")
	var ground: Terrain3DData = village.get_node("Terrain3D").data
	for i in 120:
		await physics_frame
	_check(player.is_on_floor(), "The player does not land on the ground")

	var road: PackedVector3Array = village.road
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = CapsuleShape3D.new()
	body.shape.radius = 0.35
	body.shape.height = 1.7
	body.collision_mask = 1
	body.exclude = [player.get_rid()]
	var space := level.get_world_3d().direct_space_state
	for i in range(30, road.size()):
		body.transform.origin = Vector3(road[i].x, ground.get_surface_height(road[i]) + 1.45, road[i].z)
		for hit in space.intersect_shape(body, 4):
			_check(hit.collider is Terrain3D, "%s blocks the road at %s" % [hit.collider.name, road[i]])
		var before := road[i - 3]  # three points back, because neighbours can be a hand apart
		var run := Vector2(road[i].x - before.x, road[i].z - before.z).length()
		if run > 1.0:
			_check(absf(rad_to_deg(atan2(ground.get_surface_height(road[i]) - ground.get_surface_height(before), run))) < 32.0, "The road is too steep at %s" % road[i])

	# Everything that stands in the village reaches down to the ground on every side.
	for thing in village.get_node("Houses").get_children() + village.get_node("Props").get_children() + [village.get_node("Fences")]:
		var lowest := INF
		var feet := []
		for shape: CollisionShape3D in thing.find_children("*", "CollisionShape3D", false, false):
			var low: Vector3 = shape.global_transform * Vector3(0, -shape.shape.size.y / 2, 0)
			lowest = minf(lowest, low.y)
			feet.append([shape, low.y])
		for foot: Array in feet:
			if thing.name != &"Fences" and foot[1] > lowest + 0.05:
				continue
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var size: Vector3 = foot[0].shape.size / 2
				var at: Vector3 = foot[0].global_transform * Vector3(corner.x * size.x, -size.y, corner.y * size.z)
				_check(ground.get_surface_height(at) > at.y - (0.45 if thing.name == &"Fences" else 0.0), "%s floats at %s" % [thing.name, at])

	# The way from the road to the door of every open house is free, up to the door itself.
	for house in village.get_node("Houses").get_children():
		if house.has_node("Door"):
			var door: Vector3 = house.global_transform * (house.get_node("Door").transform * Vector3(0.645, 0, 0) + Vector3(0, 0, 1.6))
			var from := road[0]
			for p in road:
				if p.distance_squared_to(door) < from.distance_squared_to(door):
					from = p
			for k in 21:
				var at := from.lerp(door, k / 20.0)
				body.transform.origin = Vector3(at.x, ground.get_surface_height(at) + 1.75, at.z)
				for hit in space.intersect_shape(body, 4):
					_check(hit.collider is Terrain3D, "%s stands in the way to %s" % [hit.collider.name, house.name])

	var start := player.global_position
	for i in 240:
		Input.action_press("move_forward")  # each frame, because losing the window's focus lets go of it
		await physics_frame
	Input.action_release("move_forward")
	var moved := player.global_position.distance_to(start)
	var trail := snow.trail(player)
	_check(moved > 5.0, "The player walked only %.1f m" % moved)
	_check(absf(trail.size() - moved / SnowFootprints.STRIDE) < 3.0, "%d prints for %.1f m" % [trail.size(), moved])
	_check(snow.newest_near(player.global_position, 3.0) == trail[-1], "The newest print is not the last step")
	_check(snow.newest_near(Vector3(0, 500, 0), 3.0).is_empty(), "A print was found where nobody walked")
	snow.set_weight(player, 1.8)
	for i in 90:
		Input.action_press("move_forward")
		await physics_frame
	Input.action_release("move_forward")
	_check(is_equal_approx(snow.trail(player)[-1].weight, 1.8), "A heavier player does not leave deeper prints")

	# In co-op a friend is a figure without physics that is moved to where their own game says they are.
	var friend: CharacterBody3D = load("res://player.tscn").instantiate()
	friend.online_replica = true
	friend.position = player.global_position + Vector3(1.0, 0, 0)
	level.add_child(friend)
	for i in 60:
		var along := road[60 + i]
		friend.global_position = Vector3(along.x, ground.get_surface_height(along) + player.global_position.y - ground.get_surface_height(player.global_position), along.z)
		await physics_frame
	_check(snow.trail(friend).size() > 5, "A friend in co-op left only %d prints" % snow.trail(friend).size())
	var before_jump := snow.trail(friend).size()
	for i in 10:
		friend.global_position += Vector3(0.8, 3.0 if i == 0 else 0.0, 0)
		await physics_frame
	_check(snow.trail(friend).size() == before_jump, "A friend in the air left prints")

	var kinds := get_nodes_in_group(&"karakundzula_refuge").map(func(n: Node) -> String: return n.get_meta(&"kind"))
	_check(kinds.count("church") == 1 and kinds.count("hearth") >= 3, "Refuges are missing: %s" % [kinds])
	print("FAILED" if failed else "Karakundzula village: OK (%.1f m walked, %d prints)" % [moved, trail.size()])
	level.free()
	quit(1 if failed else 0)


func _check(ok: bool, problem: String) -> void:
	if not ok:
		failed = true
		push_error(problem)
