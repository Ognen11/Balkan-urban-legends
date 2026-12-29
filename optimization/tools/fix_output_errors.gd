@tool
extends EditorScript
## One-off fix (Dec 16 2026) for the errors in the editor Output panel. Originals are in
## C:/Games/Balkan_Urban_Legends/Backups/error_fixes_2026-12-16/.
## 1. fir_forest.scn: frees the fir groves that no longer hold any tree. Their "Trunks" collision
##    had 0 faces, so the editor's collision gizmo built an empty mesh for each one
##    ("array_len == 0" + mesh.cpp:1827). The palace tool already frees groves it empties.
## 2. Textures/ground/River/new_compressed_texture_2d.res: the file was truncated (no texture
##    path), giving "Failed loading resource". It is rewritten to point at the same imported
##    texture (packed_normal_roughness.png) that the matching slot in terrain_assets.tres uses.

const FOREST := "res://DrekavacTerrainData/fir_forest.scn"
const RIVER_TEX := "res://Textures/ground/River/new_compressed_texture_2d.res"
const RIVER_SRC := "res://Textures/ground/River/packed_normal_roughness.png"

func _tree_count(grove: Node) -> int:
	var n := 0
	for c in grove.get_children():
		if c is MultiMeshInstance3D and c.multimesh:
			n += c.multimesh.instance_count
	return n

func _run() -> void:
	var packed := ResourceLoader.load(FOREST, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var forest := packed.instantiate()
	var before := forest.get_child_count()
	var removed: Array[String] = []
	for grove in forest.get_children():
		var trunks := grove.get_node_or_null("Trunks") as CollisionShape3D
		if trunks == null or not (trunks.shape is ConcavePolygonShape3D):
			continue
		if (trunks.shape as ConcavePolygonShape3D).get_faces().is_empty() and _tree_count(grove) == 0:
			removed.append(String(grove.name))
			forest.remove_child(grove)
			grove.free()
	if removed.is_empty():
		print("[fix] fir_forest: nothing to remove")
	else:
		var out := PackedScene.new()
		var err := out.pack(forest)
		if err == OK:
			err = ResourceSaver.save(out, FOREST, ResourceSaver.FLAG_COMPRESS)
		print("[fix] fir_forest: removed %d empty groves %s (groves %d -> %d), save=%s" % [removed.size(), removed, before, forest.get_child_count(), error_string(err)])
	forest.free()

	var src := load(RIVER_SRC) as CompressedTexture2D
	if src and src.load_path != "":
		var tex := CompressedTexture2D.new()
		tex.load_path = src.load_path
		var err := ResourceSaver.save(tex, RIVER_TEX)
		print("[fix] river texture -> %s, save=%s" % [src.load_path, error_string(err)])
	else:
		print("[fix] river texture: source not found, left unchanged")
	EditorInterface.get_resource_filesystem().scan()
	print("[fix] done")
