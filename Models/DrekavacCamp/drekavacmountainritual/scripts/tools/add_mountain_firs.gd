extends SceneTree
## Adds young firs on the mountain's upper meadows to the shared FirForest, so they use the same
## near/distant LOD swapping, wind and trunk collision as every other fir in the level.
## Each new tree copies the pose relations of an existing tree of the same variant in the chosen
## grove: its distant billboard transform and its 36 trunk-collision faces (kept in the same
## per-variant order as the existing faces, which the reseat / clear tools rely on).
## Input: terrain/new_firs.json = [[x, z, y, yaw_deg, scale_factor], ...] (from placements.py).
## Usage: godot --headless --path . --script res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/add_mountain_firs.gd
## Running it twice adds the trees twice: run it on the forest saved before the previous run.
const FOREST := "res://DrekavacTerrainData/fir_forest.scn"
const INPUT := "res://Models/DrekavacCamp/drekavacmountainritual/terrain/new_firs.json"

func _init() -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(INPUT))
	var forest := (load(FOREST) as PackedScene).instantiate() as Node3D
	forest.hide()
	root.add_child(forest)
	await process_frame
	var added := add_trees(forest, list)
	await process_frame
	forest.show()
	var packed := PackedScene.new()
	assert(packed.pack(forest) == OK)
	assert(ResourceSaver.save(packed, FOREST, ResourceSaver.FLAG_COMPRESS) == OK)
	print("ADD FIRS added=%d of %d" % [added, list.size()])
	forest.free()
	quit()

static func read_pose(buf: PackedFloat32Array, i: int) -> Transform3D:
	var o := i * 12
	return Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
		Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))

static func write_pose(buf: PackedFloat32Array, i: int, t: Transform3D) -> void:
	var o := i * 12
	var b := t.basis
	buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = t.origin.x
	buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = t.origin.y
	buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = t.origin.z

func add_trees(forest: Node3D, list: Array) -> int:
	# grove centres from trunk-face bounds
	var groves: Array = []
	for grove: Node3D in forest.get_children():
		var col := grove.get_node_or_null("Trunks") as CollisionShape3D
		if col == null or not col.shape is ConcavePolygonShape3D: continue
		var faces: PackedVector3Array = col.shape.get_faces()
		if faces.is_empty(): continue
		var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
		for k in range(0, faces.size(), 36):
			var p: Vector3 = grove.transform * faces[k]
			lo = lo.min(Vector2(p.x, p.z)); hi = hi.max(Vector2(p.x, p.z))
		groves.append([grove, (lo + hi) * 0.5])
	# assign each new tree to the nearest grove and a variant that grove has
	var per_grove := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 51177
	for e in list:
		var p := Vector2(e[0], e[1])
		var best = null
		var bd := INF
		for g in groves:
			var d: float = (g[1] as Vector2).distance_to(p)
			if d < bd: bd = d; best = g[0]
		if best == null: continue
		if not per_grove.has(best): per_grove[best] = []
		per_grove[best].append(e)
	var added := 0
	for grove: Node3D in per_grove:
		var col := grove.get_node("Trunks") as CollisionShape3D
		var original: PackedVector3Array = col.shape.get_faces()
		var variants: Array = []
		for c in grove.get_children():
			if c is MultiMeshInstance3D and String(c.name).begins_with("Firs") and (c as MultiMeshInstance3D).multimesh.instance_count > 0:
				variants.append(c)
		if variants.is_empty(): continue
		# split the existing trunk faces into per-variant blocks (child order, 36 faces per tree)
		var blocks := {}
		var cursor := 0
		for c in grove.get_children():
			if c is MultiMeshInstance3D and String(c.name).begins_with("Firs"):
				var n: int = (c as MultiMeshInstance3D).multimesh.instance_count * 36
				blocks[c] = original.slice(cursor, cursor + n)
				cursor += n
		assert(cursor == original.size())
		var additions := {}
		for e in per_grove[grove]:
			var near_node: MultiMeshInstance3D = variants[rng.randi() % variants.size()]
			if not additions.has(near_node): additions[near_node] = []
			additions[near_node].append(e)
		for near_node: MultiMeshInstance3D in additions:
			var far_node := grove.get_node("Distant" + String(near_node.name)) as MultiMeshInstance3D
			var near: MultiMesh = near_node.multimesh
			var distant: MultiMesh = far_node.multimesh
			var nb := near.buffer
			var db := distant.buffer
			var near_xf := grove.transform * near_node.transform
			var far_xf := grove.transform * far_node.transform
			var count := near.instance_count
			var new_list: Array = additions[near_node]
			var nbuf := nb.duplicate(); nbuf.resize((count + new_list.size()) * 12)
			var dbuf := db.duplicate(); dbuf.resize((count + new_list.size()) * 12)
			var faces: PackedVector3Array = blocks[near_node]
			var bounds_n := near.custom_aabb if near.custom_aabb.size != Vector3.ZERO else near.get_aabb()
			var bounds_d := distant.custom_aabb if distant.custom_aabb.size != Vector3.ZERO else distant.get_aabb()
			for k in new_list.size():
				var e: Array = new_list[k]
				var ref := rng.randi() % count
				var ref_world := near_xf * read_pose(nb, ref)
				var ref_far := far_xf * read_pose(db, ref)
				var ref_scale := ref_world.basis.get_scale().y
				var basis := Basis(Vector3.UP, deg_to_rad(float(e[3]))).scaled(Vector3.ONE * ref_scale * float(e[4]))
				var world := Transform3D(basis, Vector3(e[0], e[2], e[1]))
				write_pose(nbuf, count + k, near_xf.affine_inverse() * world)
				var far_world := world * (ref_world.affine_inverse() * ref_far)
				write_pose(dbuf, count + k, far_xf.affine_inverse() * far_world)
				# trunk faces: the reference tree's 36 faces moved onto the new pose
				var to_new := grove.transform.affine_inverse() * world * ref_world.affine_inverse() * grove.transform
				for v in range(ref * 36, ref * 36 + 36):
					faces.append(to_new * faces[v])
				var local_n := near_xf.affine_inverse() * world
				bounds_n = bounds_n.merge(local_n * near.mesh.get_aabb())
				bounds_d = bounds_d.merge((far_xf.affine_inverse() * far_world) * distant.mesh.get_aabb())
				added += 1
			for pair in [[near_node, nbuf, bounds_n], [far_node, dbuf, bounds_d]]:
				var node: MultiMeshInstance3D = pair[0]
				var rep := node.multimesh.duplicate() as MultiMesh
				rep.instance_count = count + new_list.size()
				rep.visible_instance_count = -1
				rep.buffer = pair[1]
				rep.custom_aabb = (pair[2] as AABB).grow(1.0)
				node.multimesh = rep
			blocks[near_node] = faces
		var all := PackedVector3Array()
		for c in grove.get_children():
			if blocks.has(c): all.append_array(blocks[c])
		var shape := col.shape.duplicate() as ConcavePolygonShape3D
		shape.set_faces(all)
		col.shape = shape
	return added
