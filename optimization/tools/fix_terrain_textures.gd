@tool
extends EditorScript
## Terrain texture check / repair for the open scene's Terrain3D, plus a render-cost report of
## the mountain (DrekavacMountainRitual). Terrain3D needs every albedo (and every normal) texture
## in the same format and size; if one of them reads back as the engine's 16x16 placeholder,
## Terrain3D refuses to build its texture array and the ground shows grey squares. This reloads
## such textures from their imported data and rebuilds the terrain textures.

func _img_desc(t: Texture2D) -> String:
	if t == null:
		return "none"
	var img := t.get_image()
	if img == null:
		return "%s no image" % t.get_class()
	return "fmt %d %dx%d" % [img.get_format(), img.get_width(), img.get_height()]

func _is_placeholder(t: Texture2D) -> bool:
	if t == null:
		return false
	var img := t.get_image()
	return img == null or img.get_width() <= 16

func _reload(t: Texture2D) -> void:
	if t is CompressedTexture2D and (t as CompressedTexture2D).load_path != "":
		(t as CompressedTexture2D).load((t as CompressedTexture2D).load_path)
	elif t and t.resource_path != "" and not t.resource_path.contains("::"):
		ResourceLoader.load(t.resource_path, "", ResourceLoader.CACHE_MODE_REPLACE)

func _run() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var terrain := root.find_child("Terrain3D", false, false)
	if terrain:
		var assets = terrain.get("assets")
		var fixed := 0
		for i in assets.get_texture_count() if assets.has_method("get_texture_count") else assets.texture_list.size():
			var ta = assets.texture_list[i]
			if ta == null:
				continue
			var before := "%s / %s" % [_img_desc(ta.albedo_texture), _img_desc(ta.normal_texture)]
			for t in [ta.albedo_texture, ta.normal_texture]:
				if _is_placeholder(t):
					_reload(t)
					fixed += 1
			print("[tex] slot %d %s: %s -> %s / %s" % [i, ta.name, before, _img_desc(ta.albedo_texture), _img_desc(ta.normal_texture)])
		for m in ["update_texture_list", "_update_texture_files"]:
			if assets.has_method(m):
				assets.call(m)
				print("[tex] called ", m)
				break
		print("[tex] reloaded %d textures" % fixed)

	var mountain := root.find_child("DrekavacMountainRitual", false, false)
	if mountain == null:
		return
	var groups := {}
	var mesh_info := {}
	for n in mountain.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var rel := String(mountain.get_path_to(gi.get_parent())).split("/")
		var key := "/".join(rel.slice(0, 2))
		var mesh: Mesh = null
		var count := 1
		if gi is MultiMeshInstance3D and gi.multimesh:
			mesh = gi.multimesh.mesh
			count = gi.multimesh.instance_count
		elif gi is MeshInstance3D:
			mesh = gi.mesh
		var tris := 0
		var lods := 0
		if mesh:
			if not mesh_info.has(mesh):
				var mt := 0
				var ml := 99
				for s in mesh.get_surface_count():
					var info: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
					var ic := int(info.get("index_count", 0))
					mt += (ic if ic > 0 else int(info.get("vertex_count", 0))) / 3
					ml = mini(ml, (info.get("lods", []) as Array).size())
				mesh_info[mesh] = [mt, 0 if ml == 99 else ml, mesh.resource_path.get_file()]
			tris = mesh_info[mesh][0]
			lods = mesh_info[mesh][1]
		var g: Dictionary = groups.get_or_add(key, {"nodes": 0, "inst": 0, "tris": 0, "shadow": 0, "range": {}, "lods": {}})
		g.nodes += 1
		g.inst += count
		g.tris += tris * count
		if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			g.shadow += 1
		g.range[gi.visibility_range_end] = true
		if mesh:
			g.lods["%s:%dt/%dlod" % [mesh_info[mesh][2], mesh_info[mesh][0], lods]] = true
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a].tris > groups[b].tris)
	for k in keys:
		var g: Dictionary = groups[k]
		print("[mtn] %s nodes=%d inst=%d tris=%.2fM shadow=%d ranges=%s meshes=%s" % [k, g.nodes, g.inst, g.tris / 1e6, g.shadow, g.range.keys(), g.lods.keys()])
	print("[mtn] done")
