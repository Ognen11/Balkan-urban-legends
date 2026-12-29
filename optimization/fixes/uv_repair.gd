extends SceneTree
## Repairs stretched texture mapping in generated mesh files, in place (originals are backed up
## first by the caller). Only triangles whose texture is stretched (one UV axis covering more
## than STRETCH_LIMIT times the world distance of the other) or collapsed get new UVs: a box
## projection on the triangle's dominant axis at the surface's own texel density, so the rest of
## the mesh and its look are untouched. Vertex colours (moss/damp/AO masks) are kept.
## Trim-sheet surfaces can hand their stretched triangles to a companion material (e.g. the wall
## stone next to them), because a box-projected trim sheet would show stacked moulding bands.
##
## Jobs file (JSON): [{"mesh": "res://...", "surfaces": [1], "swap_material": "res://...tres" or ""}]
## Run: godot --headless --path . --script res://optimization/fixes/uv_repair.gd -- jobs.json

const STRETCH_LIMIT := 3.0
const DEFAULT_METERS_PER_TILE := 2.0

func _tri_info(v: PackedVector3Array, uv: PackedVector2Array, a: int, b: int, c: int) -> Array:
	var e1 := v[b] - v[a]
	var e2 := v[c] - v[a]
	var area := e1.cross(e2).length() * 0.5
	var d1 := uv[b] - uv[a]
	var d2 := uv[c] - uv[a]
	var det := d1.x * d2.y - d1.y * d2.x
	var uv_area := absf(det) * 0.5
	if area < 1e-9:
		return [false, 0.0, 0.0]
	if uv_area < 1e-10 or uv_area / area < 1e-6:
		return [true, area, 0.0]
	var t := (e1 * d2.y - e2 * d1.y) / det
	var bt := (e2 * d1.x - e1 * d2.x) / det
	var aniso := maxf(t.length(), bt.length()) / maxf(minf(t.length(), bt.length()), 1e-9)
	return [aniso > STRETCH_LIMIT, area, sqrt(area / uv_area)]

func _density(v: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array) -> float:
	var d := []
	var i := 0
	while i + 2 < idx.size():
		var info := _tri_info(v, uv, idx[i], idx[i + 1], idx[i + 2])
		if not info[0] and info[2] > 0.0:
			d.append(info[2])
		i += 3
	if d.size() < 8:
		return DEFAULT_METERS_PER_TILE
	d.sort()
	return d[d.size() / 2]

func _project(p: Vector3, n: Vector3, density: float) -> Vector2:
	var an := n.abs()
	if an.y >= an.x and an.y >= an.z:
		return Vector2(p.x, p.z * signf(n.y if n.y != 0.0 else 1.0)) / density
	if an.x >= an.z:
		return Vector2(-p.z * signf(n.x), -p.y) / density
	return Vector2(p.x * signf(n.z), -p.y) / density

func _copy_vertex(arrays: Array, src: int) -> int:
	var dst := -1
	var vcount := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k in Mesh.ARRAY_MAX:
		if k == Mesh.ARRAY_INDEX or arrays[k] == null:
			continue
		var a = arrays[k]
		var per: int = maxi(1, a.size() / vcount)
		for j in per:
			a.append(a[src * per + j])
		arrays[k] = a
	dst = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() - 1
	return dst

func _roundtrip(arrays: Array) -> Array:
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	return st.commit_to_arrays()

func _with_tangents(arrays: Array) -> Array:
	if arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_TEX_UV] == null:
		return arrays
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	st.generate_tangents()
	return st.commit_to_arrays()

func repair(job: Dictionary) -> String:
	var path: String = job.mesh
	var src: ArrayMesh = load(path)
	var targets: Array[int] = []
	for t in job.surfaces:
		targets.append(int(t))
	var swap: Material = load(job.swap_material) if String(job.get("swap_material", "")) != "" else null
	var swap_density := float(job.get("swap_density", 0.0))
	if swap and swap_density <= 0.0:
		# Use the texel density the companion material already has on this mesh.
		for s2 in src.get_surface_count():
			if src.surface_get_material(s2) == swap:
				var a2 := src.surface_get_arrays(s2)
				if a2[Mesh.ARRAY_TEX_UV] != null:
					swap_density = _density(a2[Mesh.ARRAY_VERTEX], a2[Mesh.ARRAY_TEX_UV], a2[Mesh.ARRAY_INDEX])
	var had_lods := false
	var im := ImporterMesh.new()
	var report := ""
	var extra := []  # [arrays, material, name]
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var mat := src.surface_get_material(s)
		var info: Dictionary = RenderingServer.mesh_get_surface(src.get_rid(), s)
		had_lods = had_lods or not info.get("lods", []).is_empty()
		if not targets.has(s) or arrays[Mesh.ARRAY_TEX_UV] == null:
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _roundtrip(arrays), [], {}, mat, src.surface_get_name(s))
			continue
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var density := _density(v, uv, idx)
		var proj_density := swap_density if swap and swap_density > 0.0 else density
		var keep := PackedInt32Array()
		var moved := PackedInt32Array()
		var remap := {}
		var work := arrays.duplicate(true)
		var fixed_area := 0.0
		var total_area := 0.0
		var i := 0
		while i + 2 < idx.size():
			var a := idx[i]
			var b := idx[i + 1]
			var c := idx[i + 2]
			i += 3
			var t := _tri_info(v, uv, a, b, c)
			total_area += t[1]
			if not t[0]:
				keep.append_array([a, b, c])
				continue
			fixed_area += t[1]
			var n := (v[b] - v[a]).cross(v[c] - v[a]).normalized()
			var an := n.abs()
			var axis := 1 if (an.y >= an.x and an.y >= an.z) else (0 if an.x >= an.z else 2)
			var sign_key := int(signf(n[axis]))
			var tri := PackedInt32Array()
			for corner in [a, b, c]:
				var key := Vector3i(corner, axis, sign_key)
				if not remap.has(key):
					var nv := _copy_vertex(work, corner)
					var wuv: PackedVector2Array = work[Mesh.ARRAY_TEX_UV]
					wuv[nv] = _project(v[corner], n, proj_density)
					work[Mesh.ARRAY_TEX_UV] = wuv
					remap[key] = nv
				tri.append(remap[key])
			if swap:
				moved.append_array(tri)
			else:
				keep.append_array(tri)
		work[Mesh.ARRAY_INDEX] = keep
		work[Mesh.ARRAY_TANGENT] = null
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _with_tangents(work), [], {}, mat, src.surface_get_name(s))
		if swap and not moved.is_empty():
			var moved_arrays := work.duplicate(true)
			moved_arrays[Mesh.ARRAY_INDEX] = moved
			extra.append([_with_tangents(moved_arrays), swap, src.surface_get_name(s) + "_fixed"])
		report += " s%d: %.1f%% of %.0f m2 re-projected (%.2f m/tile)" % [s, 100.0 * fixed_area / maxf(total_area, 1e-6), total_area, proj_density]
	for e in extra:
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, e[0], [], {}, e[1], e[2])
	if had_lods:
		im.generate_lods(25.0, 60.0, [])
	# The old shadow/depth-prepass mesh would no longer match the new surfaces (that makes
	# surfaces vanish in Forward+), so the repaired mesh renders its own depth and shadows.
	var out := im.get_mesh()
	out.resource_name = src.resource_name
	out.custom_aabb = src.custom_aabb
	var err := ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS if path.ends_with(".res") else 0)
	return "%s err=%d%s" % [path, err, report]

func _init() -> void:
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for job in jobs:
		print("UVFIX ", repair(job))
	quit()
