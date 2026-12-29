extends SceneTree
## Finds surfaces whose texture is visibly stretched: UV mapping with strong anisotropy
## (one texture axis covering far more world distance than the other) or collapsed UVs
## (triangles with real area but almost no UV area). Area-weighted per surface.
## Usage: godot --headless --path . --script res://optimization/tools/uv_stretch_audit.gd -- res://Drekavac.tscn out.json

var seen := {}
var results := []

func _surface_stats(mesh: Mesh, s: int, scale: Vector3) -> Dictionary:
	var arr := mesh.surface_get_arrays(s)
	if arr.is_empty() or arr[Mesh.ARRAY_TEX_UV] == null:
		return {"no_uv": true}
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var n := idx.size() if idx.size() > 0 else v.size()
	var total := 0.0
	var bad := 0.0
	var collapsed := 0.0
	var dens := []
	var i := 0
	while i + 2 < n:
		var a := idx[i] if idx.size() > 0 else i
		var b := idx[i + 1] if idx.size() > 0 else i + 1
		var c := idx[i + 2] if idx.size() > 0 else i + 2
		i += 3
		var e1 := (v[b] - v[a]) * scale
		var e2 := (v[c] - v[a]) * scale
		var area := e1.cross(e2).length() * 0.5
		if area < 1e-8:
			continue
		var d1 := uv[b] - uv[a]
		var d2 := uv[c] - uv[a]
		var det := d1.x * d2.y - d1.y * d2.x
		total += area
		var uv_area := absf(det) * 0.5
		if uv_area < 1e-10 or uv_area / area < 1e-6:
			collapsed += area
			continue
		var t := (e1 * d2.y - e2 * d1.y) / det
		var bt := (e2 * d1.x - e1 * d2.x) / det
		var lt := t.length()
		var lb := bt.length()
		var aniso := maxf(lt, lb) / maxf(minf(lt, lb), 1e-9)
		if aniso > 3.0:
			bad += area
		dens.append(sqrt(area / uv_area))
	if total <= 0.0:
		return {}
	dens.sort()
	var med: float = dens[dens.size() / 2] if dens.size() > 0 else 0.0
	return {"area": total, "stretched": bad / total, "collapsed": collapsed / total, "m_per_uv": med}

func _mat_name(m: Material) -> String:
	if m == null: return "<none>"
	var t := ""
	if m is BaseMaterial3D:
		t = " triplanar" if (m as BaseMaterial3D).uv1_triplanar else ""
		if (m as BaseMaterial3D).albedo_texture: t += " " + (m as BaseMaterial3D).albedo_texture.resource_path.get_file()
	elif m is ShaderMaterial and (m as ShaderMaterial).shader:
		t = " shader=" + (m as ShaderMaterial).shader.resource_path.get_file()
	return (m.resource_path if m.resource_path != "" else m.resource_name) + t

func _check(node: GeometryInstance3D, mesh: Mesh, path: String) -> void:
	if mesh == null or not mesh is ArrayMesh:
		return
	var scale := node.global_transform.basis.get_scale() if node.is_inside_tree() else node.transform.basis.get_scale()
	for s in mesh.get_surface_count():
		var key := "%s|%d|%s" % [mesh.get_rid(), s, scale.snapped(Vector3.ONE * 0.01)]
		if seen.has(key):
			seen[key].users.append(path)
			continue
		var st := _surface_stats(mesh, s, scale)
		var mat: Material = null
		if node.material_override: mat = node.material_override
		elif node is CSGShape3D: mat = mesh.surface_get_material(s)
		elif node is MeshInstance3D and (node as MeshInstance3D).get_surface_override_material(s): mat = (node as MeshInstance3D).get_surface_override_material(s)
		else: mat = mesh.surface_get_material(s)
		var rec := {"path": path, "mesh": mesh.resource_path if mesh.resource_path != "" else mesh.resource_name, "surface": s,
			"material": _mat_name(mat), "users": [path], "scale": var_to_str(scale)}
		rec.merge(st)
		seen[key] = rec
		results.append(rec)

func _walk(n: Node, root: Node) -> void:
	if n is MeshInstance3D:
		_check(n, (n as MeshInstance3D).mesh, str(root.get_path_to(n)))
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
		_check(n, (n as MultiMeshInstance3D).multimesh.mesh, str(root.get_path_to(n)))
	elif n is CSGShape3D and (n as CSGShape3D).is_root_shape():
		var m: Array = (n as CSGShape3D).get_meshes()
		if m.size() >= 2 and m[1] is Mesh:
			_check(n, m[1], str(root.get_path_to(n)) + " [CSG]")
	for c in n.get_children():
		_walk(c, root)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var scene: Node = load(args[0]).instantiate()
	root.add_child.call_deferred(scene)
	await process_frame
	await process_frame
	_walk(scene, scene)
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	print("UVAUDIT ", results.size())
	quit()
