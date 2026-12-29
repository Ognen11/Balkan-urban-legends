extends SceneTree
## Rebuilds the map the Karakundzula walks by, from the ground and everything solid in the village.
## Run it after build_village.gd: godot --headless --path . -s res://KarakundzulaVillage/Source/bake_paths.gd

const OUTPUT := "res://KarakundzulaVillage/paths.res"


func _initialize() -> void:
	var village: Node3D = load("res://KarakundzulaVillage/village.tscn").instantiate()
	root.add_child(village)
	for frame in 5:
		await physics_frame
	var ground: Terrain3D = village.get_node("Terrain3D")
	var mesh := NavigationMesh.new()
	mesh.cell_height = 0.1  # the coarser default breaks the map where the road is steep
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.4
	mesh.agent_max_slope = 40.0
	mesh.region_min_size = 40.0
	mesh.filter_baking_aabb = AABB(Vector3(-125, -20, -100), Vector3(235, 100, 345))
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, village)
	source.add_faces(ground.generate_nav_mesh_source_geometry(mesh.filter_baking_aabb, false), Transform3D.IDENTITY)
	for foot: Vector3 in village.trunks:  # they are not nodes, so the parser misses them
		var around := PackedVector3Array()
		for corner in 6:
			around.append(foot + Vector3.RIGHT.rotated(Vector3.UP, -corner * TAU / 6.0) * 0.75)
		source.add_projected_obstruction(around, foot.y - 1.0, 4.0, true)
	for home: Node3D in village.get_node("Houses").get_children():  # it does not come in, only up to the wall
		if home.has_node("Room"):
			var half := Vector2(3.7, 6.7) if home.name == &"Church" else Vector2(4.5, 3.9)
			var walls := PackedVector3Array()
			for corner: Vector3 in [Vector3(-half.x, 0, -half.y), Vector3(-half.x, 0, half.y), Vector3(half.x, 0, half.y), Vector3(half.x, 0, -half.y)]:
				walls.append(home.transform * corner)
			source.add_projected_obstruction(walls, home.position.y - 1.0, 5.0, true)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)

	# Roofs and woodpiles look like floor to the baker.
	var points := mesh.get_vertices()
	var kept: Array[PackedInt32Array] = []
	for index in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(index)
		var center := Vector3.ZERO
		for vertex in polygon:
			center += points[vertex] / polygon.size()
		if absf(center.y - ground.data.get_surface_height(center)) < 0.8:
			kept.append(polygon)
	print("BAKE %d areas, %d on the ground" % [mesh.get_polygon_count(), kept.size()])
	mesh.clear_polygons()
	for polygon in kept:
		mesh.add_polygon(polygon)
	var failed := kept.size() < 200 or ResourceSaver.save(mesh, OUTPUT, ResourceSaver.FLAG_COMPRESS) != OK
	village.free()
	quit(1 if failed else 0)
