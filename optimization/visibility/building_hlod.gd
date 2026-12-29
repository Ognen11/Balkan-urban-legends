extends MeshInstance3D
## Hierarchical LOD proxy for a large static structure (palace ruins, village houses).
##
## At load it merges the static, opaque architecture meshes listed in `source_paths` into one mesh
## per material, using for every surface the coarsest mesh LOD that Godot itself would select at
## `hlod_distance` (1 px error at 1080p), so the proxy looks the same as the originals would
## from that far away. The originals keep rendering up close; Godot's visibility-parent system
## (HLOD) swaps to this proxy as one unit beyond `hlod_distance`, which turns hundreds of draw
## calls into a few. Nothing is deleted or modified on disk.
##
## Excluded automatically: anything with a script or under a scripted node (doors, puzzles,
## pickups), physics bodies that move, transparent materials, meshes that already have their own
## distance cut-off (props, plants, decals) and meshes that have visual children.

@export var source_paths: Array[NodePath] = []
@export_range(40.0, 1000.0, 5.0, "suffix:m") var hlod_distance := 120.0
@export var error_pixels := 1.0
@export var reference_height := 1080.0
@export var reference_fov := 75.0

var source_count := 0
var merged_triangles := 0

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_build.call_deferred()

func _excluded(node: Node, stop: Node) -> bool:
	var n := node
	while n and n != stop:
		if n.get_script() != null and n != self and n.get_parent() != stop:
			return true
		if n is AnimatableBody3D or n is RigidBody3D or n is CharacterBody3D or n is Area3D:
			return true
		n = n.get_parent()
	return false

func _material_ok(m: Material) -> bool:
	if m == null:
		return true
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED or b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		var code := (m as ShaderMaterial).shader.code
		return not ("ALPHA =" in code or "ALPHA=" in code) or "ALPHA_SCISSOR" in code
	return false

func _build() -> void:
	var t0 := Time.get_ticks_usec()
	var max_error := hlod_distance * 2.0 * tan(deg_to_rad(reference_fov) * 0.5) * error_pixels / reference_height
	var groups := {}  # material -> {verts, normals, tangents, uvs, uv2, indices}
	var inv := global_transform.affine_inverse()
	var sources: Array[MeshInstance3D] = []
	for path in source_paths:
		var root := get_node_or_null(path)
		if root == null:
			continue
		var candidates: Array[Node] = []
		if root is MeshInstance3D:
			candidates.append(root)
		candidates.append_array(root.find_children("*", "MeshInstance3D", true, false))
		for c in candidates:
			var mi := c as MeshInstance3D
			if mi == null or mi == self or mi.mesh == null or not mi.is_visible_in_tree():
				continue
			if mi.visibility_range_end > 0.0 or mi.visibility_range_begin > 0.0 or mi.transparency > 0.0:
				continue
			if not (mi.mesh is ArrayMesh) or _excluded(mi, root.get_parent()):
				continue
			if not mi.find_children("*", "GeometryInstance3D", true, false).is_empty():
				continue
			var ok := mi.material_override == null or _material_ok(mi.material_override)
			for s in mi.mesh.get_surface_count():
				ok = ok and _material_ok(_surface_material(mi, s))
			if ok:
				sources.append(mi)
	for mi in sources:
		var mesh := mi.mesh as ArrayMesh
		var xf := inv * mi.global_transform
		var nb := xf.basis.inverse().transposed()
		for s in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays := mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var indices := _coarse_indices(mesh, s, arrays, max_error)
			var mat := _surface_material(mi, s)
			var g: Dictionary = groups.get_or_add(mat, {"v": PackedVector3Array(), "n": PackedVector3Array(),
				"t": PackedFloat32Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "i": PackedInt32Array()})
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
			# Copy only the vertices the chosen LOD still uses.
			var remap := {}
			var gv: PackedVector3Array = g.v
			var gn: PackedVector3Array = g.n
			var gt: PackedFloat32Array = g.t
			var guv: PackedVector2Array = g.uv
			var guv2: PackedVector2Array = g.uv2
			var gi: PackedInt32Array = g.i
			for idx in indices:
				var mapped: int = remap.get(idx, -1)
				if mapped < 0:
					mapped = gv.size()
					remap[idx] = mapped
					gv.append(xf * verts[idx])
					gn.append((nb * normals[idx]).normalized() if idx < normals.size() else Vector3.UP)
					if idx * 4 + 3 < tangents.size():
						var tv := (xf.basis * Vector3(tangents[idx * 4], tangents[idx * 4 + 1], tangents[idx * 4 + 2])).normalized()
						gt.append_array([tv.x, tv.y, tv.z, tangents[idx * 4 + 3]])
					else:
						gt.append_array([1.0, 0.0, 0.0, 1.0])
					guv.append(uvs[idx] if idx < uvs.size() else Vector2.ZERO)
					guv2.append(uv2s[idx] if idx < uv2s.size() else Vector2.ZERO)
				gi.append(mapped)
			g.v = gv; g.n = gn; g.t = gt; g.uv = guv; g.uv2 = guv2; g.i = gi
	if groups.is_empty():
		return
	var out := ArrayMesh.new()
	for mat in groups:
		var g: Dictionary = groups[mat]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		arr[Mesh.ARRAY_TANGENT] = g.t
		arr[Mesh.ARRAY_TEX_UV] = g.uv
		arr[Mesh.ARRAY_TEX_UV2] = g.uv2
		arr[Mesh.ARRAY_INDEX] = g.i
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, mat)
		merged_triangles += (g.i as PackedInt32Array).size() / 3
	mesh = out
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	visibility_range_begin = hlod_distance
	visibility_range_begin_margin = 6.0
	visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	var my_path := get_path()
	for mi in sources:
		mi.visibility_parent = mi.get_path_to(self)
	source_count = sources.size()
	print_verbose("HLOD %s: %d meshes -> %d surfaces, %d triangles, %.1f ms" % [get_path(), source_count, out.get_surface_count(), merged_triangles, (Time.get_ticks_usec() - t0) / 1000.0])

func _surface_material(mi: MeshInstance3D, s: int) -> Material:
	if mi.material_override:
		return mi.material_override
	var m := mi.get_surface_override_material(s)
	return m if m else mi.mesh.surface_get_material(s)

func _coarse_indices(mesh: ArrayMesh, surface: int, arrays: Array, max_error: float) -> PackedInt32Array:
	var base: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if base.is_empty():
		base.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		for i in base.size():
			base[i] = i
	var info: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var best: PackedByteArray = PackedByteArray()
	for lod in info.get("lods", []):
		if float(lod.edge_length) <= max_error:
			best = lod.index_data
	if best.is_empty():
		return base
	var stride := 4 if int(info.get("vertex_count", 0)) > 65535 else 2
	var out := PackedInt32Array()
	out.resize(best.size() / stride)
	for i in out.size():
		out[i] = best.decode_u32(i * 4) if stride == 4 else best.decode_u16(i * 2)
	return out
