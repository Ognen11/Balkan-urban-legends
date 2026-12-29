extends RefCounted
## Removes texture stretching from mesh UVs without touching geometry.
##
## A UV island (triangles that share UV-continuous vertices) is stretched when one UV unit covers
## more metres along U than along V (or the other way round). For each planar-ish island whose
## U and V scales disagree by more than MIN_RATIO this rescales the island's UVs so both
## directions get the same texel density:
## - Cell islands (the whole island maps into one small cell of a texture atlas / trim sheet,
##   e.g. one carved stone per block face) are shrunk along the over-dense direction and placed
##   at a random offset inside the original cell, so they never leave the cell.
## - Tiled islands are rescaled about their centre to the geometric mean density.
## Surfaces whose material samples by world position (triplanar) and surfaces whose material
## name marks an intentionally non-square image (signs, notes, symbols, labels, decals) are skipped.
## Tangent directions are unchanged by axis scaling, LOD index buffers are carried over.

const MIN_RATIO := 1.22
const CELL_MAX := 0.2
const TILED_MAX_RATIO := 3.0  # larger ratios on tiled islands are wrap-around (cylinder) mappings: left alone
const SKIP_WORDS := ["sign", "note", "paper", "journal", "sym", "label", "text", "decal", "glass", "liquid", "card", "map", "portrait", "icon", "leaf", "leaves", "foliage", "fern", "grass"]

static func material_ok(m: Material) -> bool:
	if m == null:
		return true
	var name := (m.resource_name + " " + m.resource_path.get_file()).to_lower()
	for w in SKIP_WORDS:
		if name.contains(w):
			return false
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			return false
		var code := sh.code
		if code.contains("tri(") or code.contains("triplanar"):
			return false
		return code.contains("UV")
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		if bm.uv1_triplanar:
			return false
		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bm.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
			return false # cut-out foliage / cards use atlases on purpose
	return true


## Fixes every eligible surface of `mesh` in place. Returns {"surfaces": n, "islands": n}.
static var last_cell := 0
static var last_tiled := 0
static var last_tiled_ratio := 0.0

static func fix_mesh(mesh: ArrayMesh, extra_skip: Callable = Callable()) -> Dictionary:
	var stats := {"surfaces": 0, "islands": 0}
	if mesh == null:
		return stats
	var count := mesh.get_surface_count()
	var surfaces := []
	var changed := false
	for s in count:
		var mat := mesh.surface_get_material(s)
		var arrays := mesh.surface_get_arrays(s)
		var lods := _lods(mesh, s)
		var fixed := 0
		if mesh.surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES and material_ok(mat) and (not extra_skip.is_valid() or not extra_skip.call(mat)):
			fixed = _fix_arrays(arrays)
		if fixed > 0:
			changed = true
			stats.surfaces += 1
			stats.islands += fixed
		surfaces.append([arrays, lods, mat, mesh.surface_get_name(s), mesh.surface_get_format(s)])
	if not changed:
		return stats
	var aabb := mesh.custom_aabb
	mesh.clear_surfaces()
	for s in surfaces.size():
		var e: Array = surfaces[s]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[0], [], e[1])
		mesh.surface_set_material(s, e[2])
		mesh.surface_set_name(s, e[3])
	mesh.custom_aabb = aabb
	return stats


static func _lods(mesh: ArrayMesh, s: int) -> Dictionary:
	var out := {}
	var surf: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
	var wide := int(surf.get("vertex_count", 0)) > 65535
	for lod in surf.get("lods", []):
		var bytes: PackedByteArray = lod.get("index_data", PackedByteArray())
		var idx := PackedInt32Array()
		if wide:
			idx = bytes.to_int32_array()
		else:
			idx.resize(bytes.size() / 2)
			for i in idx.size():
				idx[i] = bytes.decode_u16(i * 2)
		out[float(lod.get("edge_length", 0.0))] = idx
	return out


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _fix_arrays(arrays: Array) -> int:
	if arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_VERTEX] == null:
		return 0
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if uv.size() != v.size() or v.is_empty():
		return 0
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size(): idx[i] = i
	var parent := PackedInt32Array()
	parent.resize(v.size())
	for i in v.size(): parent[i] = i
	for t in range(0, idx.size(), 3):
		var a := _find(parent, idx[t]); var b := _find(parent, idx[t + 1]); var c := _find(parent, idx[t + 2])
		parent[b] = a
		parent[_find(parent, c)] = a
	# per-island accumulation
	var isl := {}
	for t in range(0, idx.size(), 3):
		var ia := idx[t]; var ib := idx[t + 1]; var ic := idx[t + 2]
		var e1 := v[ib] - v[ia]; var e2 := v[ic] - v[ia]
		var area := e1.cross(e2).length() * 0.5
		if area < 1e-9: continue
		var d1 := uv[ib] - uv[ia]; var d2 := uv[ic] - uv[ia]
		var det := d1.x * d2.y - d1.y * d2.x
		if absf(det) < 1e-14: continue
		var pu := (e1 * d2.y - e2 * d1.y) / det   # metres per U unit
		var pv := (e2 * d1.x - e1 * d2.x) / det   # metres per V unit
		var lu := pu.length(); var lv := pv.length()
		if lu < 1e-9 or lv < 1e-9: continue
		var orth := absf(pu.dot(pv)) / (lu * lv)
		var root := _find(parent, ia)
		if not isl.has(root):
			isl[root] = {"ratios": [], "area": 0.0, "skew": 0.0, "lu": 0.0, "lv": 0.0}
		var d: Dictionary = isl[root]
		d.ratios.append(Vector2(log(lv / lu), area))
		d.area += area
		d.skew += orth * area
		d.lu += lu * area
		d.lv += lv * area
	# island membership lists
	var members := {}
	for i in v.size():
		var r := _find(parent, i)
		if isl.has(r):
			if not members.has(r): members[r] = PackedInt32Array()
			members[r].append(i)
	var fixed := 0
	for r in isl:
		var d: Dictionary = isl[r]
		if d.area <= 0.0 or d.skew / d.area > 0.3: continue
		var lr := 0.0
		for e: Vector2 in d.ratios: lr += e.x * e.y
		lr /= d.area
		# consistency: most of the island must share the ratio (planar box/cell projection)
		var agree := 0.0
		for e: Vector2 in d.ratios:
			if absf(e.x - lr) < 0.18: agree += e.y
		if agree < 0.8 * d.area: continue
		if absf(lr) < log(MIN_RATIO): continue
		var lu: float = d.lu / d.area
		var lv: float = d.lv / d.area
		var mem: PackedInt32Array = members[r]
		var mn := Vector2(INF, INF); var mx := Vector2(-INF, -INF)
		for i in mem:
			mn = mn.min(uv[i]); mx = mx.max(uv[i])
		var size := mx - mn
		var cell := size.x <= CELL_MAX and size.y <= CELL_MAX and mn.x >= -0.01 and mn.y >= -0.01 and mx.x <= 1.01 and mx.y <= 1.01
		var seed := hash(Vector2i(int(mn.x * 9973.0), int(mn.y * 7919.0)) + Vector2i(mem.size(), r))
		var rnd := float(seed % 10007) / 10007.0
		if cell:
			var scale := Vector2.ONE
			if lv > lu: scale.x = lu / lv   # V over-stretched: compress U span to match
			else: scale.y = lv / lu
			var slack := size * (Vector2.ONE - scale)
			var off := Vector2(slack.x * rnd, slack.y * fposmod(rnd * 7.31, 1.0))
			for i in mem:
				uv[i] = mn + off + (uv[i] - mn) * scale
			last_cell += 1
		else:
			if absf(lr) > log(TILED_MAX_RATIO): continue
			last_tiled += 1
			last_tiled_ratio = maxf(last_tiled_ratio, exp(absf(lr)))
			var c := (mn + mx) * 0.5
			var su := sqrt(lu / lv)
			var sv := sqrt(lv / lu)
			for i in mem:
				uv[i] = c + (uv[i] - c) * Vector2(su, sv)
		fixed += 1
	if fixed > 0:
		arrays[Mesh.ARRAY_TEX_UV] = uv
	return fixed
