extends RefCounted
## Makes a lighter copy of a dense static mesh at run time with Godot's own mesh simplifier
## (the one the importer uses for LODs), and gives the copy its own LODs.
## Results are cached per source mesh, so shared meshes are only simplified once.

static var _cache: Dictionary = {}


## Returns a copy of `mesh` with about `target_triangles` triangles (never more than the source),
## with LODs for distance. Meshes already at or under the target are returned with LODs added.
static func slim(mesh: Mesh, target_triangles: int) -> Mesh:
	if mesh == null or not (mesh is ArrayMesh):
		return mesh
	var key := [mesh, target_triangles]
	if _cache.has(key):
		return _cache[key]
	var source := ImporterMesh.new()
	var total := 0
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return mesh
		var arrays := mesh.surface_get_arrays(s)
		if arrays[Mesh.ARRAY_INDEX] == null:
			return mesh
		total += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		source.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_material(s), mesh.surface_get_name(s))
	source.generate_lods(25.0, 60.0, [])
	var ratio := clampf(float(target_triangles) / maxf(total, 1.0), 0.0, 1.0)
	var lighter := ImporterMesh.new()
	for s in source.get_surface_count():
		var arrays := source.get_surface_arrays(s)
		var want := int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() * ratio)
		var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for lod in source.get_surface_lod_count(s):
			var indices := source.get_surface_lod_indices(s, lod)
			if indices.size() >= 3 and (best.size() > want):
				best = indices
		arrays[Mesh.ARRAY_INDEX] = best
		arrays = _drop_unused_vertices(arrays)
		lighter.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, source.get_surface_material(s), source.get_surface_name(s))
	lighter.generate_lods(25.0, 60.0, [])
	var result := lighter.get_mesh()
	result.resource_name = mesh.resource_name
	_cache[key] = result
	return result


## Keeps only the vertices the simplified triangles still use (static meshes only).
static func _drop_unused_vertices(arrays: Array) -> Array:
	if arrays[Mesh.ARRAY_BONES] != null or arrays[Mesh.ARRAY_CUSTOM0] != null:
		return arrays
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := PackedInt32Array()
	remap.resize(count)
	remap.fill(-1)
	var order := PackedInt32Array()
	for i in indices.size():
		var v := indices[i]
		if remap[v] < 0:
			remap[v] = order.size()
			order.append(v)
		indices[i] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_INDEX] = indices
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var data = arrays[channel]
		if data == null:
			continue
		var stride: int = data.size() / count
		var packed = data.duplicate()
		packed.resize(order.size() * stride)
		for n in order.size():
			for k in stride:
				packed[n * stride + k] = data[order[n] * stride + k]
		out[channel] = packed
	return out


static func triangles(mesh: Mesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var ind = arrays[Mesh.ARRAY_INDEX]
		t += ((ind as PackedInt32Array).size() if ind != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t
