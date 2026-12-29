extends SceneTree
## The graveyard: four graves for every house, a quarter of them dug out and deep enough to fall into, with a way in.
## Every house with a fire has smoke over a chimney that stands above its roof, and the mist round the lamps is on from Medium up.

const DEEP := 1.4

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://test_karakundzula_graveyard"
	var level: Node3D = load("res://Karakundzula.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	for i in 60:  # the paths take a moment to be there
		await physics_frame
	var village: Node3D = get_first_node_in_group(&"graveyard").owner.get_parent()
	var ground: Terrain3DData = village.get_node("Terrain3D").data
	var graves := get_nodes_in_group(&"open_grave")
	_check(graves.size() == 12, "12 open graves, not %d" % graves.size())
	var space := level.get_world_3d().direct_space_state
	var map := level.get_world_3d().navigation_map
	var start: Vector3 = village.road[60]
	for grave: Marker3D in graves:
		var size: Vector2 = grave.get_meta(&"size")
		_check(grave.has_node("Heap/Mesh"), "%s has no heap of earth" % grave.name)
		for spot in [Vector2.ZERO, Vector2(0.25, 0.3), Vector2(-0.25, -0.3)]:
			var over := grave.global_transform * Vector3(spot.x * size.x, 1.0, spot.y * size.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 5.0))
			_check(not hit.is_empty() and hit.position.y < grave.global_position.y - DEEP and hit.position.y > grave.global_position.y - 2.2, "%s has no floor where it should be: %s" % [grave.name, hit.get("position")])
		var middle := grave.global_position
		var close := NavigationServer3D.map_get_closest_point(map, middle)
		_check(Vector2(close.x - middle.x, close.z - middle.z).length() > 0.35, "the Karakundzula would walk into %s" % grave.name)
		var foot := grave.global_transform * Vector3(0, 0, 2.4)
		var way := NavigationServer3D.map_get_path(map, start, foot, true)
		_check(not way.is_empty() and way[-1].distance_to(foot) < 1.5, "%s cannot be reached from the road" % grave.name)
	# A body falls in and stays in.
	var fallen := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.35
	shape.shape.height = 1.7
	fallen.add_child(shape)
	level.add_child(fallen)
	fallen.global_position = graves[0].global_position + Vector3.UP * 1.5
	for i in 120:
		fallen.velocity = Vector3.DOWN * 6.0
		fallen.move_and_slide()
		await physics_frame
	_check(fallen.global_position.y < graves[0].global_position.y - 0.4, "a body does not fall into the grave: %.2f" % (fallen.global_position.y - graves[0].global_position.y))

	var stones := village.get_node("Graveyard/Stones").get_children()
	_check(stones.size() == 48 - 4, "44 headstones and crosses, because four open graves have none yet, not %d" % stones.size())
	for stone: Node3D in stones:
		_check(absf(stone.global_position.y - ground.get_surface_height(stone.global_position)) < 0.1, "%s does not stand on the ground" % stone.name)

	var smokes := village.get_node("Lights").get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Smoke"))
	var fires := 0
	for house: Node3D in village.get_node("Houses").get_children():
		if not house.has_node("Room/Fire"):
			continue
		fires += 1
		var hearth: Vector3 = house.get_node("Room/Fire").global_position
		var top: float = (house.global_transform * house.get_node("Mesh").get_aabb()).end.y
		_check(smokes.any(func(s: Node3D) -> bool: return Vector2(s.global_position.x - hearth.x, s.global_position.z - hearth.z).length() < 0.6 and absf(s.global_position.y - top) < 0.6), "%s has a fire but no smoke over it" % house.name)
	_check(fires == 6 and smokes.size() == fires, "%d fires and %d smoking chimneys" % [fires, smokes.size()])

	var settings: CanvasLayer = level.get_node("Player/SettingsMenu")
	var night: Environment = level.get_node("WorldEnvironment").environment
	for preset in 4:  # _apply() does not save
		settings._apply(settings.defaults.merged(settings.QUALITY_PRESETS[preset], true).merged({"quality_preset": preset}, true), false)
		_check(night.volumetric_fog_enabled == (preset > 1), "mist round the lamps on preset %d" % preset)
	print("GRAVEYARD %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	level.free()
	quit(mini(_failures, 1))


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		push_error(what)
