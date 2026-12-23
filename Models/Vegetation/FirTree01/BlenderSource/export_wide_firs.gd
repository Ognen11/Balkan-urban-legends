extends SceneTree
func _initialize() -> void:
	for k in ["a","b","c"]:
		var m: Mesh = load("res://Models/Vegetation/FirTree01/fir_%s_wide.res" % k)
		var am := ArrayMesh.new()
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var mat := StandardMaterial3D.new()
			mat.resource_name = m.surface_get_material(s).resource_name
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			am.surface_set_material(s, mat)
			var r := 0.0; var n := 0
			for v in a[Mesh.ARRAY_VERTEX]:
				if absf(v.y - 1.2) < .15: r += Vector2(v.x, v.z).length(); n += 1
			print(k, " ", mat.resource_name, " verts ", a[0].size(), " r@1.2 ", r / maxi(n, 1), " n ", n, " mat ", m.surface_get_material(s).get("albedo_texture").resource_path, " trans ", m.surface_get_material(s).transparency, " cull ", m.surface_get_material(s).cull_mode, " alb ", m.surface_get_material(s).albedo_color, " tri ", m.surface_get_material(s).uv1_triplanar)
		var root3 := Node3D.new(); var mi := MeshInstance3D.new(); mi.mesh = am; mi.name = "Fir_" + k
		root3.add_child(mi); mi.owner = root3
		var d := GLTFDocument.new(); var st := GLTFState.new()
		d.append_from_scene(root3, st); d.write_to_filesystem(st, OS.get_cmdline_user_args()[0] + "/wide_%s.glb" % k)
	for k in ["a","b","c"]:
		var i: Image = load("res://Models/Vegetation/FirTree01/fir_%s_distant.png" % k).get_image()
		print(k, " distant ", i.get_size(), " used ", i.get_used_rect())
	quit()
