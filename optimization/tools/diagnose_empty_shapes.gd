@tool
extends EditorScript
## Diagnostic (read-only): lists every CollisionShape3D in the open scene whose shape would give
## the editor an empty debug mesh (the "array_len == 0" / mesh.cpp errors in the Output panel).

func _degenerate(points: PackedVector3Array) -> bool:
	if points.size() < 4:
		return true
	var a := points[0]
	var b := Vector3.ZERO
	for p in points:
		if p.distance_to(a) > 0.0001:
			b = p
			break
	if b == Vector3.ZERO and a == Vector3.ZERO:
		return true
	var n := Vector3.ZERO
	for p in points:
		var c := (b - a).cross(p - a)
		if c.length() > 0.000001:
			n = c.normalized()
			break
	if n == Vector3.ZERO:
		return true
	for p in points:
		if absf((p - a).dot(n)) > 0.0001:
			return false
	return true

func _run() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var found := 0
	for node in root.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		var s := cs.shape
		var why := ""
		if s == null:
			continue
		if s is ConcavePolygonShape3D and (s as ConcavePolygonShape3D).get_faces().is_empty():
			why = "concave, 0 faces"
		elif s is ConvexPolygonShape3D and _degenerate((s as ConvexPolygonShape3D).points):
			why = "convex, %d points (flat/degenerate)" % (s as ConvexPolygonShape3D).points.size()
		elif s is HeightMapShape3D and ((s as HeightMapShape3D).map_width < 2 or (s as HeightMapShape3D).map_depth < 2):
			why = "heightmap too small"
		if why != "":
			found += 1
			print("[shape] %s | %s | %s | owner=%s" % [root.get_path_to(cs), why, s.resource_path, cs.owner.scene_file_path if cs.owner else "?"])
	print("[shape] done, %d problem shapes" % found)
