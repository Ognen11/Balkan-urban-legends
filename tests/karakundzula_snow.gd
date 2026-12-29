extends SceneTree
## No snow in the Karakundzula level floats: the open edge of every snow piece touches the ground, a roof or a wall.
## godot --windowed --resolution 320x180 --script res://tests/karakundzula_snow.gd [-- all]   (all: lists every loose edge)
## Headless, Godot forgets where MultiMeshes stand.

const ON_GROUND := 0.03  # metres of air allowed under an edge
const ON_THINGS := 0.2  # snow hangs over eaves and round logs a little
const REACH := 3.0

var ground: Terrain3DData


func _initialize() -> void:
	await process_frame
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://test_karakundzula_snow"
	var level: Node3D = load("res://Karakundzula.tscn").instantiate()
	var village: Node3D = level.get_node("Village")
	level.remove_child(village)
	level.free()
	root.add_child(village)
	await process_frame
	ground = village.get_node("Terrain3D").data

	var pieces := []  # [name, mesh, place], and what may carry them
	for shown: MeshInstance3D in village.find_children("*", "MeshInstance3D", true, false):
		var beside := shown.get_parent().get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n != shown)
		pieces.append([str(village.get_path_to(shown)), shown.mesh, shown.global_transform, beside if str(village.get_path_to(shown)).begins_with("Graveyard/") else []])  # the stones there and their snow are two meshes
	for shown: MultiMeshInstance3D in village.find_children("*", "MultiMeshInstance3D", true, false):
		if shown.multimesh and shown.multimesh.mesh and not village.get_node("Terrain3D").is_ancestor_of(shown):
			for i in shown.multimesh.instance_count:
				pieces.append(["%s/%d" % [village.get_path_to(shown), i], shown.multimesh.mesh, shown.global_transform * shown.multimesh.get_instance_transform(i), []])
	var checked := 0
	var edges := 0
	var bad := {}
	for piece: Array in pieces:
		var hard := PackedVector3Array()
		var snow := []
		for i in piece[1].get_surface_count():
			var m: Material = piece[1].surface_get_material(i)
			var arrays: Array = piece[1].surface_get_arrays(i)
			var points: PackedVector3Array = piece[2] * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
			if m and m.resource_name == "Snow":
				snow.append([points, index])
			else:
				for k in index:
					hard.append(points[k])
		if snow.is_empty():
			continue
		for stone: MeshInstance3D in piece[3]:
			hard.append_array(stone.global_transform * stone.mesh.get_faces())
		checked += 1
		var carrier := TriangleMesh.new()
		if hard.size():
			carrier.create_from_faces(hard)
		for one: Array in snow:
			for p: Vector3 in _rim(one[0], one[1]):
				edges += 1
				var gap := _gap(p, carrier, hard)
				if gap > 0.0:
					bad.get_or_add(piece[0], []).append([gap, piece[2].affine_inverse() * p, p])
	for title: String in bad:
		var list: Array = bad[title]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		push_error("%s: %d loose snow edges, the worst %.2f m in the air at %s (%s in the model)" % [title, list.size(), list[0][0], list[0][2], list[0][1]])
		if "all" in OS.get_cmdline_user_args():
			for row: Array in list.slice(0, 40): print("    %.2f  %s" % [row[0], row[1]])
	print("Karakundzula snow: %d failures (%d pieces, %d edges)" % [bad.size(), checked, edges])
	village.free()
	quit(1 if bad or not checked else 0)


## The middles of all edges that belong to only one triangle.
func _rim(points: PackedVector3Array, index: PackedInt32Array) -> Array:
	var seen := {}
	for t in range(0, index.size(), 3):
		for k in 3:
			var a := points[index[t + k]]
			var b := points[index[t + (k + 1) % 3]]
			var ka := Vector3i((a * 500).round())
			var kb := Vector3i((b * 500).round())
			if ka == kb:
				continue
			var key := [ka, kb] if ka < kb else [kb, ka]
			seen[key] = null if seen.has(key) else (a + b) / 2
	return seen.values().filter(func(p: Variant) -> bool: return p != null)


## How far an edge is from anything that could carry it, or 0 when it lies on something.
func _gap(p: Vector3, carrier: TriangleMesh, hard: PackedVector3Array) -> float:
	var under := ground.get_surface_height(p)
	var best := p.y - (under if is_finite(under) else ground.get_height(p))  # over an open grave: where the ground was
	if best <= ON_GROUND:
		return 0.0
	if hard.is_empty():
		return best
	var backs := 0
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if not (x or y or z):
					continue
				var way := Vector3(x, y, z).normalized()
				var hit := carrier.intersect_segment(p, p + way * REACH)
				if not hit:
					continue
				best = minf(best, p.distance_to(hit.position))
				if best <= ON_THINGS:
					return 0.0
				var f: int = hit.face_index * 3
				if way.dot((hard[f + 2] - hard[f]).cross(hard[f + 1] - hard[f])) > 0.0:
					backs += 1
	return 0.0 if backs > 13 else best  # most ways out lead through the back of a face: it is hidden inside a wall
