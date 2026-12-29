extends SceneTree
## Re-seats the firs that stand on the redesigned mountain onto the new terrain and thins them
## where the mountain is now rock, path, ruins or the sanctuary plateau. Trunk collision faces
## (36 per tree) are moved/removed in sync, the same way clear_palace_firs.gd does it.
## Inputs: world-sized float32 maps (1024x1024, origin -750,-1125, 1.4648 m): removal probability
## and terrain height change. Trees outside the edited area are not touched.
## Usage: godot --headless --path . --script res://.../reseat_mountain_firs.gd -- <input_dir> <source.scn>
const FOREST := "res://DrekavacTerrainData/fir_forest.scn"
const N := 1024
const ORIGIN := Vector2(-750.0, -1125.0)
const SPACING := 1.4648438
var remove_map: PackedFloat32Array
var dh_map: PackedFloat32Array

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	remove_map = FileAccess.get_file_as_bytes(args[0].path_join("fir_remove.f32")).to_float32_array()
	dh_map = FileAccess.get_file_as_bytes(args[0].path_join("fir_dh.f32")).to_float32_array()
	var source := args[1] if args.size() > 1 else FOREST
	var forest := (load(source) as PackedScene).instantiate() as Node3D
	forest.hide()
	root.add_child(forest)
	await process_frame
	var stats := process(forest)
	await process_frame
	forest.show()
	var packed := PackedScene.new()
	assert(packed.pack(forest) == OK)
	assert(ResourceSaver.save(packed, FOREST, ResourceSaver.FLAG_COMPRESS) == OK)
	print("MOUNTAIN FIRS moved=%d removed=%d untouched=%d" % stats)
	forest.free()
	quit()

func lookup(map: PackedFloat32Array, p: Vector3) -> float:
	var fx := (p.x - ORIGIN.x) / SPACING
	var fz := (p.z - ORIGIN.y) / SPACING
	var x0 := clampi(int(floor(fx)), 0, N - 2)
	var z0 := clampi(int(floor(fz)), 0, N - 2)
	var tx := clampf(fx - x0, 0.0, 1.0)
	var tz := clampf(fz - z0, 0.0, 1.0)
	var a := map[z0 * N + x0]; var b := map[z0 * N + x0 + 1]
	var c := map[(z0 + 1) * N + x0]; var d := map[(z0 + 1) * N + x0 + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)

func roll(p: Vector3) -> float:
	var h := hash(Vector2i(roundi(p.x * 10.0), roundi(p.z * 10.0)))
	return float(h % 10007) / 10007.0

static func read_pose(buf: PackedFloat32Array, i: int) -> Transform3D:
	var o := i * 12
	return Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
		Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))

func grove_touches_edit(grove: Node3D) -> bool:
	# coarse test on the grove's trunk collision bounds against the edit maps
	var collider := grove.get_node_or_null("Trunks") as CollisionShape3D
	if not collider: return false
	var faces: PackedVector3Array = collider.shape.get_faces()
	if faces.is_empty(): return false
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	var gt := grove.transform
	for k in range(0, faces.size(), 36):
		var p: Vector3 = gt * faces[k]
		lo = lo.min(Vector2(p.x, p.z)); hi = hi.max(Vector2(p.x, p.z))
	var step := 4.0
	var x := lo.x
	while x <= hi.x + step:
		var z := lo.y
		while z <= hi.y + step:
			var q := Vector3(minf(x, hi.x), 0, minf(z, hi.y))
			if lookup(remove_map, q) > 0.0 or absf(lookup(dh_map, q)) > 0.001: return true
			z += step
		x += step
	return false

func process(forest: Node3D) -> Array:
	var moved := 0; var removed := 0; var untouched := 0
	for grove: Node3D in forest.get_children():
		var collider := grove.get_node_or_null("Trunks") as CollisionShape3D
		if not collider or not grove_touches_edit(grove):
			continue
		var original: PackedVector3Array = collider.shape.get_faces()
		var faces := PackedVector3Array()
		var cursor := 0
		var grove_changed := false
		for near_node in grove.get_children():
			if not near_node is MultiMeshInstance3D or not String(near_node.name).begins_with("Firs"):
				continue
			var far_node := grove.get_node("Distant" + String(near_node.name)) as MultiMeshInstance3D
			var near: MultiMesh = near_node.multimesh
			var distant: MultiMesh = far_node.multimesh
			assert(near.transform_format == MultiMesh.TRANSFORM_3D and not near.use_colors and not near.use_custom_data)
			var nb := near.buffer
			var db := distant.buffer
			var node_xf: Transform3D = grove.transform * (near_node as Node3D).transform
			var kept := PackedInt32Array()
			var offsets := PackedFloat32Array()
			for i in near.instance_count:
				var pose := read_pose(nb, i)
				var world: Vector3 = node_xf * pose.origin
				var start := cursor
				cursor += 36
				var p_remove := lookup(remove_map, world)
				var dy := lookup(dh_map, world)
				if p_remove > 0.0 and roll(world) < p_remove:
					removed += 1
					continue
				kept.append(i)
				offsets.append(dy)
				if absf(dy) > 0.001: moved += 1
				else: untouched += 1
				for v in range(start, cursor):
					faces.append(original[v] + Vector3(0, dy, 0))
			var changed := kept.size() != near.instance_count
			if not changed:
				for o in offsets:
					if absf(o) > 0.001:
						changed = true
						break
			if not changed:
				continue
			grove_changed = true
			for pair in [[near_node, nb], [far_node, db]]:
				var node: MultiMeshInstance3D = pair[0]
				var src_buf: PackedFloat32Array = pair[1]
				var src: MultiMesh = node.multimesh
				var rep := src.duplicate() as MultiMesh
				rep.instance_count = kept.size()
				rep.visible_instance_count = -1
				var nbuf := PackedFloat32Array()
				nbuf.resize(kept.size() * 12)
				var bounds := AABB()
				for k in kept.size():
					var o := kept[k] * 12
					for c in 12:
						nbuf[k * 12 + c] = src_buf[o + c]
					nbuf[k * 12 + 7] += offsets[k]
					var tr := read_pose(nbuf, k)
					var box := (tr * near.mesh.get_aabb()).merge(tr * distant.mesh.get_aabb())
					bounds = box if k == 0 else bounds.merge(box)
				if kept.size() > 0:
					rep.buffer = nbuf
				rep.custom_aabb = AABB() if kept.is_empty() else bounds.grow(1.0)
				node.multimesh = rep
		assert(cursor == original.size())
		if grove_changed:
			if faces.is_empty():
				collider.shape = ConcavePolygonShape3D.new()
			else:
				var shape := collider.shape.duplicate() as ConcavePolygonShape3D
				shape.set_faces(faces)
				collider.shape = shape
	return [moved, removed, untouched]
