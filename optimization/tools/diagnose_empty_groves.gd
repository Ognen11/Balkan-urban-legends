@tool
extends EditorScript
## Diagnostic (read-only): for each fir grove whose trunk collision is empty, lists its children
## and how many trees each MultiMesh still holds.

func _run() -> void:
	var forest := EditorInterface.get_edited_scene_root().get_node("FirForest")
	for grove in forest.get_children():
		var trunks := grove.get_node_or_null("Trunks") as CollisionShape3D
		if trunks == null or not (trunks.shape is ConcavePolygonShape3D) or not trunks.shape.get_faces().is_empty():
			continue
		var parts := []
		for c in grove.get_children():
			if c is MultiMeshInstance3D and c.multimesh:
				parts.append("%s(MMI %d)" % [c.name, c.multimesh.instance_count])
			else:
				parts.append("%s(%s)" % [c.name, c.get_class()])
		print("[grove] %s %s parent=%s | %s" % [grove.name, grove.get_class(), trunks.get_parent().get_class(), ", ".join(parts)])
	var sample := forest.get_child(0)
	var sp := []
	for c in sample.get_children():
		sp.append("%s(%s)" % [c.name, c.get_class()])
	print("[grove] sample %s %s | %s" % [sample.name, sample.get_class(), ", ".join(sp)])
	print("[grove] done")
