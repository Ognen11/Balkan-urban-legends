extends SceneTree
## Joins the Blender parts with the firs' own materials and saves one scene per fir,
## named the way Terrain3D finds detail levels. The last level is two crossed pictures.

const DIR := "res://Models/Vegetation/FirTree01/"
const SINK := 0.45


func _initialize() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(OS.get_cmdline_user_args()[0] + "/fir_lods.glb", state)
	var parts := doc.generate_scene(state)
	for k in ["a", "b", "c"]:
		var wide: Mesh = load(DIR + "fir_%s_wide.res" % k)
		var look := {}
		for s in wide.get_surface_count():
			look[wide.surface_get_material(s).resource_name] = wide.surface_get_material(s)
		var tree := Node3D.new()
		tree.name = "Fir%s" % k.to_upper()
		for lod in 2:
			var mesh := ArrayMesh.new()
			for piece: Array in [["trunk", "Fir Trunk Bark"], ["branch", "Fir_bark"], ["twig", "Fir_twig"]]:
				var source := parts.find_child("%s%d_%s" % [k, lod, piece[0]], true, false)
				var arrays: Array = (source.mesh as ImporterMesh).get_surface_arrays(0) if source.mesh is ImporterMesh else source.mesh.surface_get_arrays(0)
				if piece[0] == "trunk":
					arrays[Mesh.ARRAY_TEX_UV] = null
					arrays[Mesh.ARRAY_TANGENT] = null
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				mesh.surface_set_material(mesh.get_surface_count() - 1, look[piece[1]])
			_add(tree, mesh, lod)
		_add(tree, _distant(k, wide.get_aabb()), 2)
		var packed := PackedScene.new()
		packed.pack(tree)
		print(k, " save ", ResourceSaver.save(packed, DIR + "fir_%s_lods.scn" % k, ResourceSaver.FLAG_COMPRESS))
		tree.free()
	parts.free()
	quit()


func _add(tree: Node3D, mesh: Mesh, lod: int) -> void:
	var node := MeshInstance3D.new()
	node.name = "%sLOD%d" % [tree.name, lod]
	node.mesh = mesh
	tree.add_child(node)
	node.owner = tree


## The picture is fitted so the tree in it is exactly as tall as the real one.
func _distant(k: String, box: AABB) -> ArrayMesh:
	var texture: Texture2D = load(DIR + "fir_%s_distant.png" % k)
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	var top := -1
	var bottom := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bottom = y
				break
	var metre := box.size.y / (bottom - top + 1)
	var low := box.position.y - (image.get_height() - 1 - bottom) * metre - SINK
	var high := low + image.get_height() * metre
	var half := image.get_width() * metre * 0.5
	var material := StandardMaterial3D.new()
	material.resource_name = "Fir distant"
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.4
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	material.metallic_specular = 0.05
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for corner: Vector2 in [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]:
			tool.set_uv(corner)
			# leaning the normals up and out keeps the flat cards from lighting like walls
			tool.set_normal((side * (corner.x - 0.5) + Vector3.UP * 0.6).normalized())
			tool.add_vertex(side * (corner.x - 0.5) * 2.0 * half + Vector3.UP * lerpf(high, low, corner.y))
	tool.index()
	return tool.commit()
