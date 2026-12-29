extends OccluderInstance3D
## Builds an occluder at load time from a building's own solid wall meshes, so the renderer can
## skip furniture, props and terrain detail hidden behind them (Godot occlusion culling).
## The occluder is made from the real wall triangles (LOD with at most `max_error_m` deviation),
## so windows, doors, gaps and broken sections stay open and never hide visible objects.
## Glass and other transparent surfaces are never used.

@export var source_paths: Array[NodePath] = []
## Only meshes whose node name contains one of these words are used (walls, gables, fronts).
@export var name_filter: PackedStringArray = ["Wall", "Gable", "Front", "Tower", "Keep", "Chunk"]
@export var min_size := 2.0
@export var max_error_m := 0.02

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_build.call_deferred()

func _build() -> void:
	var inv := global_transform.affine_inverse()
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for path in source_paths:
		var root := get_node_or_null(path)
		if root == null:
			continue
		for c in root.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi.mesh == null or not (mi.mesh is ArrayMesh) or not mi.is_visible_in_tree():
				continue
			var wanted := false
			for word in name_filter:
				if word in String(mi.name):
					wanted = true
			if not wanted or "Glass" in String(mi.name) or "Window" in String(mi.name) and "Frame" in String(mi.name):
				continue
			if (mi.global_transform * mi.get_aabb()).size.length() < min_size:
				continue
			var mesh := mi.mesh as ArrayMesh
			var xf := inv * mi.global_transform
			for s in mesh.get_surface_count():
				var mat := mi.material_override if mi.material_override else (mi.get_surface_override_material(s) if mi.get_surface_override_material(s) else mesh.surface_get_material(s))
				if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					continue
				if mat is ShaderMaterial:
					continue
				var arrays := mesh.surface_get_arrays(s)
				var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var si := _indices(mesh, s, arrays)
				var base := verts.size()
				for v in sv:
					verts.append(xf * v)
				for i in si:
					indices.append(base + i)
	if indices.is_empty():
		return
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, indices)
	occluder = occ
	print_verbose("Occluder %s: %d triangles" % [get_path(), indices.size() / 3])

func _indices(mesh: ArrayMesh, surface: int, arrays: Array) -> PackedInt32Array:
	var base: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var info: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var best := PackedByteArray()
	for lod in info.get("lods", []):
		if float(lod.edge_length) <= max_error_m:
			best = lod.index_data
	if best.is_empty():
		return base
	var stride := 4 if int(info.get("vertex_count", 0)) > 65535 else 2
	var out := PackedInt32Array()
	out.resize(best.size() / stride)
	for i in out.size():
		out[i] = best.decode_u32(i * 4) if stride == 4 else best.decode_u16(i * 2)
	return out
