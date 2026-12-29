extends SceneTree
## Nothing in the Karakundzula level floats: every separate part of every model touches the ground, or something that does.
## godot --windowed --resolution 320x180 --script res://tests/karakundzula_floating.gd   (headless, Godot forgets where MultiMeshes stand)

const TOUCH := 0.03  # metres of air that still count as touching

var ground: Terrain3DData
var parts := []  # {name, box, points, faces, tree}
var bad := {}


func _initialize() -> void:
	await process_frame
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://test_karakundzula_floating"
	var level: Node3D = load("res://Karakundzula.tscn").instantiate()
	for label in ["Player", "KarakundzulaMonster"]:
		level.get_node(label).free()
	level.set_script(null)
	root.add_child(level)
	await process_frame
	var terrain: Terrain3D = level.get_node("Village/Terrain3D")
	ground = terrain.data

	var loose := 0
	var cut := {}
	for shown: GeometryInstance3D in level.find_children("*", "GeometryInstance3D", true, false):
		var title := str(level.get_path_to(shown))
		if terrain.is_ancestor_of(shown) or "Smoke" in title or not shown.is_visible_in_tree():
			continue
		var mesh: Mesh
		var places: Array[Transform3D] = []
		if shown is MeshInstance3D:
			mesh = shown.mesh
			places = [shown.global_transform]
		elif shown is MultiMeshInstance3D and shown.multimesh:
			mesh = shown.multimesh.mesh
			for i in shown.multimesh.instance_count:
				places.append(shown.global_transform * shown.multimesh.get_instance_transform(i))
		if not mesh:
			continue
		if not cut.has(mesh):
			cut[mesh] = _cut(mesh) if not "ForestFloor" in title else _undersides(mesh)
		for at in places:
			if "ForestFloor" in title:
				loose += 1
				_check_loose(title, at, cut[mesh], "DryGrass" in title)
				continue
			for faces: PackedVector3Array in cut[mesh]:
				var points := at * faces
				var box := AABB(points[0], Vector3.ZERO)
				for p in points:
					box = box.expand(p)
				parts.append({"name": title, "box": box.grow(TOUCH), "faces": points, "tree": null})
	_check_parts()

	var trees := 0
	for region: Terrain3DRegion in ground.get_regions_active():
		var corner := Vector3(region.location.x, 0, region.location.y) * region.region_size * terrain.vertex_spacing
		for kind: int in region.instances:
			for cell: Vector2i in region.instances[kind]:
				for at: Transform3D in region.instances[kind][cell][0]:
					trees += 1
					var foot := corner + at * Vector3(0, -0.53, 0)  # the end of the trunk
					if foot.y > ground.get_surface_height(foot):
						bad["Tree at %.1v" % foot] = "%.2f m in the air" % (foot.y - ground.get_surface_height(foot))
	for title: String in bad:
		push_error("%s floats: %s" % [title, bad[title]])
	print("Karakundzula floating: %d failures (%d parts, %d loose things, %d trees)" % [bad.size(), parts.size(), loose, trees])
	level.free()
	quit(1 if bad or parts.size() < 1000 or loose < 1000 or trees < 1000 else 0)


## The triangles of each separate part of a mesh.
func _cut(mesh: Mesh) -> Array:
	var faces := mesh.get_faces()
	var ids := {}
	var parent := PackedInt32Array()
	var of := PackedInt32Array()
	for p in faces:
		var key := Vector3i((p * 500).round())
		if not ids.has(key):
			ids[key] = parent.size()
			parent.append(parent.size())
		of.append(ids[key])
	for t in range(0, faces.size(), 3):
		var a := _first(parent, of[t])
		for k in [1, 2]:
			parent[_first(parent, of[t + k])] = a
	var groups := {}
	for t in range(0, faces.size(), 3):
		var list: Array = groups.get_or_add(_first(parent, of[t]), [])
		for k in 3:
			list.append(faces[t + k])
	return groups.values().map(func(list: Array) -> PackedVector3Array: return PackedVector3Array(list))


func _first(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _check_parts() -> void:
	var held := {}
	var front := []
	var cells := {}  # 2 m columns, so that only neighbours are compared
	for i in parts.size():
		var box: AABB = parts[i].box
		for cell in _cells(box):
			cells.get_or_add(cell, []).append(i)
		for p: Vector3 in parts[i].faces:
			if p.y - ground.get_surface_height(p) <= TOUCH:
				held[i] = true
				front.append(i)
				break
	while front:
		var i: int = front.pop_back()
		for cell in _cells(parts[i].box):
			for k: int in cells[cell]:
				if not held.has(k) and parts[i].box.intersects(parts[k].box) and (_reaches(k, i) or _reaches(i, k)):
					held[k] = true
					front.append(k)
	# What lies against something at an odd angle: measured point by point, which is slow but only a few are left.
	var more := true
	while more:
		more = false
		for i in parts.size():
			if held.has(i):
				continue
			for cell in _cells(parts[i].box):
				if not held.has(i) and cells[cell].any(func(k: int) -> bool: return held.has(k) and parts[i].box.intersects(parts[k].box) and (_near(i, k) or _near(k, i))):
					held[i] = true
					more = true
	for i in parts.size():
		if not held.has(i):
			bad[parts[i].name] = "a part of %.2v at %.2v" % [parts[i].box.size, parts[i].box.get_center()]


func _cells(box: AABB) -> Array[Vector2i]:
	var list: Array[Vector2i] = []
	for x in range(floori(box.position.x / 2), floori(box.end.x / 2) + 1):
		for z in range(floori(box.position.z / 2), floori(box.end.z / 2) + 1):
			list.append(Vector2i(x, z))
	return list


## Whether one part meets the other: along its edges, made a little longer, or right beside its corners.
func _reaches(i: int, k: int) -> bool:
	if not parts[k].tree:
		parts[k].tree = TriangleMesh.new()
		parts[k].tree.create_from_faces(parts[k].faces)
	var tree: TriangleMesh = parts[k].tree
	var box: AABB = parts[k].box
	var faces: PackedVector3Array = parts[i].faces
	for t in range(0, faces.size(), 3):
		var out := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).normalized() * TOUCH
		for n in 3:
			var a := faces[t + n]
			var b := faces[t + (n + 1) % 3]
			var more := (b - a).normalized() * TOUCH
			if box.intersects_segment(a - more, b + more) and tree.intersect_segment(a - more, b + more):
				return true
			if box.has_point(a):
				for way: Vector3 in [out, Vector3(TOUCH, 0, 0), Vector3(0, TOUCH, 0), Vector3(0, 0, TOUCH)]:
					if tree.intersect_segment(a - way, a + way):
						return true
	return false


## Whether an edge of one part is closer than TOUCH to a triangle of the other.
func _near(i: int, k: int) -> bool:
	var box: AABB = parts[k].box
	var other: AABB = parts[i].box
	var faces: PackedVector3Array = parts[k].faces
	var mine: PackedVector3Array = parts[i].faces
	var edges := {}
	for t in range(0, mine.size(), 3):
		for n in 3:
			var a := mine[t + n]
			var b := mine[t + (n + 1) % 3]
			if box.intersects_segment(a, b):
				edges[[a, b] if a < b else [b, a]] = true
	for t in range(0, faces.size(), 3):
		if not AABB(faces[t], Vector3.ZERO).expand(faces[t + 1]).expand(faces[t + 2]).grow(TOUCH).intersects(other):
			continue
		var out := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).normalized() * TOUCH
		for edge: Array in edges:
			for p: Vector3 in edge:
				if Geometry3D.segment_intersects_triangle(p - out, p + out, faces[t], faces[t + 1], faces[t + 2]) != null:
					return true
			for n in 3:
				var close := Geometry3D.get_closest_points_between_segments(edge[0], edge[1], faces[t + n], faces[t + (n + 1) % 3])
				if close[0].distance_to(close[1]) <= TOUCH:
					return true
	return false


## The lowest points of a thing that lies on the forest floor.
func _undersides(mesh: Mesh) -> PackedVector3Array:
	var low := {}
	for p in mesh.get_faces():
		var cell := Vector2i((Vector2(p.x, p.z) / 0.05).floor())
		if not low.has(cell) or p.y < low[cell].y:
			low[cell] = p
	return PackedVector3Array(low.values())


## Rocks and stumps may not hang on any side, and branches at neither end. Grass only has to stand in the ground.
func _check_loose(title: String, at: Transform3D, low: PackedVector3Array, grass: bool) -> void:
	if grass:
		var up := at.origin.y - ground.get_surface_height(at.origin)
		if not up < 0.0:
			bad["%s at %.1v" % [title, at.origin]] = "%.2f m in the air" % up
		return
	var box := AABB(low[0], Vector3.ZERO)
	for p in low:
		box = box.expand(p)
	var long := box.size.z > box.size.x * 3.0
	var sides := {}
	for p in low:
		var from := p - box.get_center()
		if long and absf(from.z) < box.size.z * 0.3:
			continue
		var side := int(from.z > 0) if long else int((atan2(from.z, from.x) + PI) / TAU * 7.999)
		var point := at * p
		sides[side] = minf(sides.get(side, INF), point.y - ground.get_surface_height(point))
	if sides.values().max() > 0.0:
		bad[title] = "one side hangs %.2f m in the air at %.1v" % [sides.values().max(), at.origin]
