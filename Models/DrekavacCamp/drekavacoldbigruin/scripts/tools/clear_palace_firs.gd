extends SceneTree
## One-off tool: removes the firs that stand inside the palace footprint or on its overgrown
## path, keeping each grove's trunk collision faces in sync (36 faces per tree), the same way
## the campsite clearing was made. Reads a backup copy of fir_forest.scn, writes the project file.
## Usage: godot --path <project> --script res://.../clear_palace_firs.gd -- <backup.scn>

const FOREST := "res://DrekavacTerrainData/fir_forest.scn"
const ORIGIN := Vector3(410.0, 0.0, -375.0)
const YAW_DEG := -30.0
const RECT_MIN := Vector2(-37.5, -35.5)
const RECT_MAX := Vector2(37.5, 29.5)
const PATH_CLEARANCE := 2.6
const PATH := [Vector2(0.0, 25.6), Vector2(0.4, 31.0), Vector2(-0.8, 37.0), Vector2(-2.4, 43.5), Vector2(-3.2, 50.0),
	Vector2(-2.2, 57.0), Vector2(0.2, 64.0), Vector2(1.8, 71.0), Vector2(1.2, 78.0), Vector2(0.0, 84.0)]

var inverse := Basis(Vector3.UP, deg_to_rad(YAW_DEG)).inverse()


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var source := args[0] if args.size() > 0 else FOREST
	var forest := (load(source) as PackedScene).instantiate() as Node3D
	var previous_visibility := forest.visible
	forest.hide()
	root.add_child(forest)
	await process_frame
	var before := count(forest)
	var removed := clear(forest)
	await process_frame
	forest.visible = previous_visibility
	var after := count(forest)
	assert(before - after == removed)
	if "--dry-run" not in args:
		var packed := PackedScene.new()
		assert(packed.pack(forest) == OK)
		assert(ResourceSaver.save(packed, FOREST, ResourceSaver.FLAG_COMPRESS) == OK)
	print("PALACE FIRS removed=%d before=%d after=%d" % [removed, before, after])
	forest.free()
	quit()


func local_xz(p: Vector3) -> Vector2:
	var l := inverse * (p - ORIGIN)
	return Vector2(l.x, l.z)


func is_target(p: Vector3) -> bool:
	var l := local_xz(p)
	if l.x >= RECT_MIN.x and l.x <= RECT_MAX.x and l.y >= RECT_MIN.y and l.y <= RECT_MAX.y:
		return true
	for i in PATH.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(l, PATH[i], PATH[i + 1])
		if closest.distance_to(l) < PATH_CLEARANCE:
			return true
	return false


func count(forest: Node3D) -> int:
	var total := 0
	for grove in forest.get_children():
		for node in grove.get_children():
			if node is MultiMeshInstance3D and String(node.name).begins_with("Firs"):
				total += node.multimesh.instance_count
	return total


func clear(forest: Node3D) -> int:
	var removed := 0
	for grove: Node3D in forest.get_children():
		var collider := grove.get_node_or_null("Trunks") as CollisionShape3D
		if not collider:
			continue
		var original: PackedVector3Array = collider.shape.get_faces()
		var faces := PackedVector3Array()
		var cursor := 0
		var grove_changed := false
		for near_node in grove.get_children():
			if not near_node is MultiMeshInstance3D or not near_node.name.begins_with("Firs"):
				continue
			var far_node := grove.get_node("Distant" + String(near_node.name)) as MultiMeshInstance3D
			var near: MultiMesh = near_node.multimesh
			var distant := far_node.multimesh
			assert(near.instance_count == distant.instance_count)
			var kept := PackedInt32Array()
			var bounds := AABB()
			for i in near.instance_count:
				var pose := near.get_instance_transform(i)
				var position: Vector3 = near_node.to_global(pose.origin)
				var start := cursor
				cursor += 36
				if is_target(position):
					removed += 1
					continue
				var box := (pose * near.mesh.get_aabb()).merge(pose * distant.mesh.get_aabb())
				bounds = box if kept.is_empty() else bounds.merge(box)
				kept.append(i)
				for vertex in range(start, cursor):
					faces.append(original[vertex])
			if kept.size() == near.instance_count:
				continue
			grove_changed = true
			for node in [near_node, far_node]:
				var src: MultiMesh = node.multimesh
				var replacement := src.duplicate() as MultiMesh
				replacement.instance_count = kept.size()
				replacement.visible_instance_count = -1
				for i in kept.size():
					var index := kept[i]
					replacement.set_instance_transform(i, src.get_instance_transform(index))
					if src.use_colors:
						replacement.set_instance_color(i, src.get_instance_color(index))
					if src.use_custom_data:
						replacement.set_instance_custom_data(i, src.get_instance_custom_data(index))
				replacement.custom_aabb = AABB() if kept.is_empty() else bounds.grow(1.0)
				node.multimesh = replacement
		assert(cursor == original.size())
		if grove_changed:
			if faces.is_empty():
				grove.free()
			else:
				var shape := collider.shape.duplicate() as ConcavePolygonShape3D
				shape.set_faces(faces)
				collider.shape = shape
	return removed
