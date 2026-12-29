extends SceneTree
## Bakes the generator's glb into the two meshes the scene uses (with LODs and shared materials).
func _init():
	var root := "res://Models/DrekavacCamp/wheelbarrow/"
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	print("read ", doc.append_from_file(ProjectSettings.globalize_path(root + "source/wheelbarrow.glb"), st))
	var scene := doc.generate_scene(st)
	for node in scene.find_children("*", "", true, false):
		var im: ImporterMesh = null; var src: Mesh = null
		if node is ImporterMeshInstance3D: im = node.mesh
		elif node is MeshInstance3D: src = node.mesh
		if not im and not src: continue
		var out := ImporterMesh.new()
		var n := im.get_surface_count() if im else src.get_surface_count()
		for i in n:
			var arr: Array = im.get_surface_arrays(i) if im else src.surface_get_arrays(i)
			var m: Material = im.get_surface_material(i) if im else src.surface_get_material(i)
			var label := m.resource_name.to_lower()
			var stl := SurfaceTool.new(); stl.create_from_arrays(arr); stl.generate_tangents()
			out.add_surface(Mesh.PRIMITIVE_TRIANGLES, stl.commit_to_arrays(), [], {}, load(root + "wb_%s.tres" % label), label)
		out.generate_lods(60.0, 25.0, [])
		var mesh := out.get_mesh(); mesh.resource_name = "wheelbarrow_" + String(node.name).to_lower()
		var path := root + "wheelbarrow_%s.res" % String(node.name).to_lower()
		print(node.name, " ", mesh.get_aabb(), " surfaces ", mesh.get_surface_count(), " save ", ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS))
	quit()
