extends SceneTree
## Static scene audit: meshes, triangles, LODs, MultiMesh instances, materials, lights, textures.
## Usage: godot --headless --path . --script res://optimization/tools/scene_audit.gd -- res://Drekavac.tscn [out.json]

var stats := {}
var mesh_info := {}      # mesh path/id -> {tris, lods, surfaces}
var textures := {}       # path -> {w,h,format,mipmaps,users}
var materials := {}
var groups := {}         # top-level child -> {tris_instances...}

func _tris(mesh: Mesh) -> int:
	var t := 0
	if mesh is ArrayMesh or mesh is PrimitiveMesh:
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			if arr.is_empty(): continue
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx != null and idx.size() > 0: t += idx.size() / 3
			else: t += arr[Mesh.ARRAY_VERTEX].size() / 3
	return t

func _mesh_key(mesh: Mesh) -> String:
	return mesh.resource_path if mesh.resource_path != "" else "%s#%d" % [mesh.get_class(), mesh.get_instance_id()]

func _info(mesh: Mesh) -> Dictionary:
	var k := _mesh_key(mesh)
	if not mesh_info.has(k):
		var lodc := 0
		if mesh is ArrayMesh and mesh.get_surface_count() > 0:
			var rs_surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
			if rs_surface.has("lods"): lodc = rs_surface["lods"].size()
		mesh_info[k] = {"tris": _tris(mesh), "lods": lodc, "surfaces": mesh.get_surface_count(), "users": 0, "instances": 0}
		for s in mesh.get_surface_count():
			_material(mesh.surface_get_material(s))
	return mesh_info[k]

func _material(m: Material) -> void:
	if m == null: return
	var k := m.resource_path if m.resource_path != "" else "%s#%d" % [m.get_class(), m.get_instance_id()]
	if materials.has(k): return
	var d := {"class": m.get_class()}
	if m is BaseMaterial3D:
		d.transparency = m.transparency
		d.cull = m.cull_mode
		for p in ["albedo_texture","normal_texture","roughness_texture","metallic_texture","ao_texture","heightmap_texture","orm_texture","emission_texture"]:
			if m.get(p) is Texture2D: _tex(m.get(p))
		d.height = m.heightmap_enabled
	elif m is ShaderMaterial:
		d.shader = m.shader.resource_path if m.shader else ""
		if m.shader:
			for u in m.shader.get_shader_uniform_list():
				var v = m.get_shader_parameter(u.name)
				if v is Texture2D: _tex(v)
	materials[k] = d
	if m.next_pass: _material(m.next_pass)

func _tex(t: Texture2D) -> void:
	var k := t.resource_path if t.resource_path != "" else "%s#%d" % [t.get_class(), t.get_instance_id()]
	if textures.has(k):
		textures[k].users += 1
		return
	var d := {"w": t.get_width(), "h": t.get_height(), "users": 1, "class": t.get_class()}
	if t is CompressedTexture2D:
		d.format = t.get_format()
		d.mipmaps = t.has_mipmaps()
	elif t is ImageTexture:
		var img := t.get_image()
		if img: d.format = img.get_format(); d.mipmaps = img.has_mipmaps()
	textures[k] = d

func _walk(n: Node, top: String) -> void:
	var g: Dictionary = groups.get_or_add(top, {"nodes":0,"mesh_instances":0,"mm_instances":0,"tris":0,"shadow_tris":0,"lights":0,"shadow_lights":0,"collision_shapes":0,"no_lod_tris":0})
	g.nodes += 1
	if n is MeshInstance3D and n.mesh:
		var i := _info(n.mesh); i.instances += 1
		g.mesh_instances += 1; g.tris += i.tris
		if n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: g.shadow_tris += i.tris
		if i.lods == 0: g.no_lod_tris += i.tris
		if n.material_override: _material(n.material_override)
		for s in n.get_surface_override_material_count(): _material(n.get_surface_override_material(s))
	elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
		var mm: MultiMesh = n.multimesh
		var cnt := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		var i := _info(mm.mesh); i.instances += cnt
		g.mm_instances += cnt; g.tris += i.tris * cnt
		if n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: g.shadow_tris += i.tris * cnt
		if i.lods == 0: g.no_lod_tris += i.tris * cnt
		if n.material_override: _material(n.material_override)
	elif n is Light3D:
		g.lights += 1
		if n.shadow_enabled: g.shadow_lights += 1
	elif n is CollisionShape3D:
		g.collision_shapes += 1
	for c in n.get_children():
		_walk(c, top)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "res://Drekavac.tscn"
	var packed: PackedScene = load(path)
	var root := packed.instantiate()
	for c in root.get_children():
		var top := String(c.name)
		_walk(c, top)
	var out := {"scene": path, "groups": groups, "meshes": mesh_info, "textures": textures, "materials": materials}
	var outp: String = args[1] if args.size() > 1 else "user://audit.json"
	var f := FileAccess.open(outp, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print("AUDIT_DONE ", outp)
	root.free()
	quit()
