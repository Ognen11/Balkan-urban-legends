extends Node
## Audit helper: loads the Dancing Lady level, lets its runtime dressing build,
## then reports every visible mesh (or MultiMesh instance) group that is not
## connected to the ground through touching geometry, i.e. floating props.
## Run: godot --path . res://tests/audit_floating.tscn  (writes user://floating_report.json)

const LAYER := 1 << 29
const TOUCH := 0.05
const SKIP_ROOTS := ["CharacterBody3D", "CharacterBody3D2"]

var _terrain: Node
var _pieces: Array = []      # {path, aabb, body}
var _parent: PackedInt32Array = []
var _rid_index := {}


func _ready() -> void:
	var scene_path: String = OS.get_environment("AUDIT_SCENE")
	if scene_path.is_empty():
		scene_path = "res://SerbianDancingLady.tscn"
	var level: Node3D = load(scene_path).instantiate()
	add_child(level)
	for i in 90:
		await get_tree().process_frame
	_terrain = level.get_node_or_null("Terrain3D")
	var space := level.get_world_3d().direct_space_state
	var holder := Node3D.new()
	holder.name = "AuditShapes"
	add_child(holder)
	var shape_cache := {}
	for gi: GeometryInstance3D in level.find_children("*", "GeometryInstance3D", true, false):
		if not gi.is_visible_in_tree() or _skipped(level, gi):
			continue
		if gi is MeshInstance3D:
			var mesh: Mesh = (gi as MeshInstance3D).mesh
			if mesh == null or (gi as MeshInstance3D).skin != null:
				continue
			_add_piece(holder, shape_cache, mesh, gi.global_transform, str(level.get_path_to(gi)))
		elif gi is MultiMeshInstance3D:
			var mm: MultiMesh = (gi as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null:
				continue
			var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			for i in count:
				_add_piece(holder, shape_cache, mm.mesh, gi.global_transform * mm.get_instance_transform(i), "%s#%d" % [level.get_path_to(gi), i])
		elif gi is CSGShape3D:
			var meshes: Array = (gi as CSGShape3D).get_meshes()
			if meshes.size() == 2 and (gi as CSGShape3D).is_root_shape():
				_add_piece(holder, shape_cache, meshes[1], gi.global_transform * (meshes[0] as Transform3D), str(level.get_path_to(gi)))
	for i in 3:
		await get_tree().physics_frame
	print("AUDIT pieces: ", _pieces.size())
	if OS.has_environment("AUDIT_RAYS"):
		# debug: [[fx,fy,fz,tx,ty,tz], ...] -> first visible surface hit along each segment
		for r in JSON.parse_string(OS.get_environment("AUDIT_RAYS")):
			var q := PhysicsRayQueryParameters3D.create(Vector3(r[0], r[1], r[2]), Vector3(r[3], r[4], r[5]), LAYER)
			q.hit_back_faces = true
			var hit := space.intersect_ray(q)
			print("RAY ", r, " -> ", (str(hit.position) + " " + _pieces[_rid_index[hit.rid]].path) if hit else "none")
		get_tree().quit()
		return
	_parent.resize(_pieces.size())
	for i in _pieces.size():
		_parent[i] = i
	var grounded := {}
	var box := BoxShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = LAYER
	query.shape = box
	for i in _pieces.size():
		var aabb: AABB = _pieces[i].aabb
		if _touches_terrain(aabb):
			grounded[i] = true
		box.size = (aabb.size + Vector3.ONE * TOUCH * 2.0).max(Vector3.ONE * 0.02)
		query.transform = Transform3D(Basis(), aabb.get_center())
		query.exclude = [_pieces[i].body]
		for hit in space.intersect_shape(query, 4096):
			var j: int = _rid_index.get(hit.rid, -1)
			if j >= 0:
				_union(i, j)
	if OS.has_environment("AUDIT_DEBUG"):
		var key := OS.get_environment("AUDIT_DEBUG")
		for i in _pieces.size():
			if key in _pieces[i].path:
				var aabb: AABB = _pieces[i].aabb
				box.size = aabb.size + Vector3.ONE * TOUCH * 2.0
				query.transform = Transform3D(Basis(), aabb.get_center())
				query.exclude = [_pieces[i].body]
				var hits := space.intersect_shape(query, 128)
				print("DEBUG ", _pieces[i].path, " ", aabb, " hits ", hits.size())
				for hit in hits:
					print("   ", _pieces[_rid_index.get(hit.rid, 0)].path)
	var root_grounded := {}
	for i in grounded:
		root_grounded[_find(i)] = true
	var groups := {}
	for i in _pieces.size():
		var r := _find(i)
		if root_grounded.has(r):
			continue
		if not groups.has(r):
			groups[r] = []
		groups[r].append(i)
	var report := []
	for r in groups:
		var members: Array = groups[r]
		var bounds: AABB = _pieces[members[0]].aabb
		var names := []
		for m in members:
			bounds = bounds.merge(_pieces[m].aabb)
			if names.size() < 6:
				names.append(_pieces[m].path)
		var below := _support_below(space, bounds, members)
		report.append({
			"members": members.size(),
			"paths": names,
			"bottom": [snappedf(bounds.position.x, 0.01), snappedf(bounds.position.y, 0.01), snappedf(bounds.position.z, 0.01)],
			"size": [snappedf(bounds.size.x, 0.01), snappedf(bounds.size.y, 0.01), snappedf(bounds.size.z, 0.01)],
			"gap": snappedf(below, 0.01),
		})
	report.sort_custom(func(a, b): return a.gap > b.gap)
	var f := FileAccess.open(OS.get_environment("AUDIT_OUT") if OS.has_environment("AUDIT_OUT") else "user://floating_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("AUDIT floating groups: ", report.size())
	get_tree().quit()


func _skipped(level: Node, gi: Node) -> bool:
	if gi is GPUParticles3D or gi is CPUParticles3D or gi is Label3D or gi is SpriteBase3D:
		return true
	var path := str(level.get_path_to(gi))
	for root in SKIP_ROOTS:
		if path == root or path.begins_with(root + "/"):
			return true
	return gi.get_class() == "Terrain3D" or path.begins_with("Terrain3D")


func _add_piece(holder: Node3D, cache: Dictionary, mesh: Mesh, xform: Transform3D, path: String) -> void:
	var aabb := xform * mesh.get_aabb()
	if not aabb.size.is_finite() or aabb.size.length() < 0.005:
		return
	if not cache.has(mesh):
		var faces := mesh.get_faces()
		if faces.is_empty():
			cache[mesh] = null
		else:
			var s := ConcavePolygonShape3D.new()
			s.backface_collision = true
			s.set_faces(faces)
			cache[mesh] = s
	if cache[mesh] == null:
		return
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = cache[mesh]
	body.add_child(cs)
	holder.add_child(body)
	body.global_transform = xform
	_rid_index[body.get_rid()] = _pieces.size()
	_pieces.append({"path": path, "aabb": aabb, "body": body.get_rid()})


func _height(x: float, z: float) -> float:
	if _terrain == null:
		return 0.0
	var h: float = _terrain.data.get_height(Vector3(x, 0.0, z))
	return h


func _touches_terrain(aabb: AABB) -> bool:
	for u in [0.0, 0.5, 1.0]:
		for v in [0.0, 0.5, 1.0]:
			var h := _height(aabb.position.x + aabb.size.x * u, aabb.position.z + aabb.size.z * v)
			if is_nan(h):
				continue
			if aabb.position.y <= h + TOUCH:
				return true
	return false


func _support_below(space: PhysicsDirectSpaceState3D, bounds: AABB, members: Array) -> float:
	var c := bounds.get_center()
	var best := INF
	var h := _height(c.x, c.z)
	if not is_nan(h):
		best = bounds.position.y - h
	var exclude := []
	for m in members:
		exclude.append(_pieces[m].body)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(c.x, bounds.position.y + 0.01, c.z), Vector3(c.x, bounds.position.y - 60.0, c.z), LAYER, exclude)
	ray.hit_back_faces = true
	var hit := space.intersect_ray(ray)
	if hit:
		best = minf(best, bounds.position.y - hit.position.y)
	return best


func _find(i: int) -> int:
	while _parent[i] != i:
		_parent[i] = _parent[_parent[i]]
		i = _parent[i]
	return i


func _union(a: int, b: int) -> void:
	var ra := _find(a)
	var rb := _find(b)
	if ra != rb:
		_parent[ra] = rb
