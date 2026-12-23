extends SceneTree
## Rebuilds the map Baba Roga walks by inside her house, from what is solid in the level right now,
## and cuts the spots that something solid now fills out of her map of the woods.
## Run it after moving or replacing furniture, stairs, rails or walls:
## Godot --headless --path . --script res://tests/bake_baba_house_navigation.gd [-- check]
## With `check` it only reports and does not save.

const OUTPUT := "res://Models/BabaRoga/house_navigation.tres"
const WOODS := "res://Models/BabaRoga/woods_navigation.res"
const HALL := Vector3(12.8, 0.85, 1.3)
const OUTDOORS := ["Terrain3D", "TrailPatrol", "Campsite"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://bake_house_%d" % OS.get_process_id()
	change_scene_to_file("res://baba_roga.tscn")
	await scene_changed
	for frame in 30:
		await physics_frame
	var level := current_scene
	var house := level.get_node("BabaRogasHouse") as Node3D
	# She opens doors as she walks, so a closed one is not a wall.
	for door in get_nodes_in_group(&"interactable_door"):
		for leaf: CollisionObject3D in door.find_children("*", "CollisionObject3D", true, false):
			leaf.collision_layer = 0
	for child in level.get_children():
		if child is Node3D and child.name not in OUTDOORS:
			child.add_to_group(&"baba_house_bake")

	var mesh: NavigationMesh = (house.get_node("HouseNavigation") as NavigationRegion3D).navigation_mesh.duplicate()
	# A higher climb lets the map mount the stairs from the side, and a lower ceiling leads her under
	# the flights where her head hits them.
	mesh.agent_max_climb = 0.2
	mesh.agent_height = 2.2
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = &"baba_house_bake"
	mesh.geometry_collision_mask = 1
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, house)
	var bounds := mesh.filter_baking_aabb
	var ground: PackedVector3Array = level.get_node("Terrain3D").generate_nav_mesh_source_geometry(house.global_transform * bounds, false)
	if not ground.is_empty():
		source.add_faces(ground, house.global_transform.affine_inverse())
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var baked := mesh.get_polygon_count()
	_keep_reachable(mesh, HALL)
	print("BAKE %d areas, %d of them reachable" % [baked, mesh.get_polygon_count()])
	var failed := mesh.get_polygon_count() < 200
	if failed:
		push_error("The new map is too small to be right. Nothing was saved.")
	elif "check" not in OS.get_cmdline_user_args():
		mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_BOTH
		mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
		mesh.geometry_source_group_name = &"navigation_mesh_source_group"
		mesh.geometry_collision_mask = 0xFFFFFFFF
		failed = not _save(mesh, OUTPUT)
		print("BAKE saved ", OUTPUT)
	if not failed:
		failed = not _trim_woods(level)
	quit(1 if failed else 0)


## Keeps the file's id, which the level uses to find it.
func _save(mesh: NavigationMesh, path: String) -> bool:
	var id := ResourceLoader.get_resource_uid(path)
	return ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) == OK and ResourceSaver.set_uid(path, id) == OK


func _trim_woods(level: Node) -> bool:
	var region := level.get_node("WoodsNavigation") as NavigationRegion3D
	var mesh: NavigationMesh = region.navigation_mesh.duplicate()
	var points := mesh.get_vertices()
	var witch := level.get_node("BabaRogasHouse/BabaRoga") as CharacterBody3D
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.exclude = [witch.get_rid(), level.get_node("CharacterBody3D").get_rid(), level.get_node("Terrain3D").collision.get_rid()]
	var space := (level.get_node("BabaRogasHouse") as Node3D).get_world_3d().direct_space_state
	var kept := []
	var cuts: Array[Vector3] = []
	var dropped := {}
	for index in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(index)
		var center := Vector3.ZERO
		for vertex in polygon:
			center += points[vertex]
		center /= polygon.size()
		var blocked := 0
		var spots: Array[Vector3] = [center]
		for vertex in polygon:
			spots.append(center.lerp(points[vertex], 0.6))
		var by := ""
		for spot in spots:
			query.transform = Transform3D(Basis(), region.to_global(spot) + Vector3.UP * 1.25)
			var hits := space.intersect_shape(query, 1)
			if not hits.is_empty():
				blocked += 1
				by = String(level.get_path_to(hits[0].collider))
		if blocked * 2 > spots.size():
			dropped[by] = dropped.get(by, 0) + 1
			cuts.append(center)
		else:
			kept.append(index)
	print("BAKE woods: cut %s out of %d areas" % [dropped, mesh.get_polygon_count()])
	if dropped.is_empty() or "check" in OS.get_cmdline_user_args():
		return true
	_keep_only(mesh, kept)
	# A cut can leave a scrap behind that she could be sent to but never reach.
	kept.clear()
	for part in _parts(mesh):
		var scrap: bool = part.size() < 40 and cuts.any(func(cut: Vector3) -> bool: return cut.distance_to(_center(mesh, part[0])) < 8.0)
		if scrap:
			print("BAKE woods: dropped a scrap of %d areas" % part.size())
		else:
			kept.append_array(part)
	_keep_only(mesh, kept)
	return _save(mesh, WOODS)


## Table tops, the bed and the roof look like floor to the baker. Nobody can walk to them, and a goal
## placed there would leave her pushing at the furniture, so only what joins up with the hall stays.
func _keep_reachable(mesh: NavigationMesh, start: Vector3) -> void:
	var points := mesh.get_vertices()
	var closest := -1
	var best := INF
	for index in mesh.get_polygon_count():
		var distance := _center(mesh, index).distance_to(start)
		if distance < best:
			best = distance
			closest = index
	var kept: Array = []
	for part in _parts(mesh):
		var here: bool = closest in part
		if here:
			kept = part
		if here or part.size() > 8:
			var box := AABB(points[mesh.get_polygon(part[0])[0]], Vector3.ZERO)
			for index: int in part:
				for vertex in mesh.get_polygon(index):
					box = box.expand(points[vertex])
			print("BAKE   %s %d areas, %s to %s" % ["kept" if here else "dropped", part.size(), box.position.snapped(Vector3.ONE * 0.1), box.end.snapped(Vector3.ONE * 0.1)])
	_keep_only(mesh, kept)


func _center(mesh: NavigationMesh, index: int) -> Vector3:
	var points := mesh.get_vertices()
	var polygon := mesh.get_polygon(index)
	var center := Vector3.ZERO
	for vertex in polygon:
		center += points[vertex]
	return center / polygon.size()


## Groups the areas she can walk between.
func _parts(mesh: NavigationMesh) -> Array[Array]:
	var edges := {}
	for index in mesh.get_polygon_count():
		for edge in _edges(mesh.get_polygon(index)):
			if not edges.has(edge):
				edges[edge] = []
			edges[edge].append(index)
	var seen := {}
	var parts: Array[Array] = []
	for first in mesh.get_polygon_count():
		if seen.has(first):
			continue
		seen[first] = true
		var part := [first]
		var next := 0
		while next < part.size():
			for edge in _edges(mesh.get_polygon(part[next])):
				for neighbour: int in edges[edge]:
					if not seen.has(neighbour):
						seen[neighbour] = true
						part.append(neighbour)
			next += 1
		parts.append(part)
	return parts


func _edges(polygon: PackedInt32Array) -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		edges.append(Vector2i(mini(a, b), maxi(a, b)))
	return edges


func _keep_only(mesh: NavigationMesh, kept: Array) -> void:
	var points := mesh.get_vertices()
	var used := {}
	var vertices := PackedVector3Array()
	var polygons: Array[PackedInt32Array] = []
	for index: int in kept:
		var polygon := PackedInt32Array()
		for vertex in mesh.get_polygon(index):
			if not used.has(vertex):
				used[vertex] = vertices.size()
				vertices.append(points[vertex])
			polygon.append(used[vertex])
		polygons.append(polygon)
	mesh.clear_polygons()
	mesh.set_vertices(vertices)
	for polygon in polygons:
		mesh.add_polygon(polygon)
