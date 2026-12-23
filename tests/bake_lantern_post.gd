extends SceneTree
## Turns the lantern post built by Models/BabaRoga/Props/BlenderSource/scripts/build_lantern_post.py
## into the mesh the Baba Roga level uses, with the game's own textures.
## godot --headless --path . --script res://tests/bake_lantern_post.gd -- <lantern_post.glb>

const OUT := "res://Models/BabaRoga/Props/LanternPost.res"
const WOOD := "res://Textures/wood/weathered_planks_%s_1k.jpg"
const BRASS := "res://Models/polyhaven/Lantern_01/textures/Lantern_01_brass_%s_1k.jpg"


func _initialize() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_file(OS.get_cmdline_user_args()[0], state)
	var made := document.generate_scene(state)
	var source: Mesh = (made.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.2, 0.18, 0.17)
	iron.metallic = 0.7
	iron.roughness = 0.7
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.45, 0.3, 0.14)
	glass.roughness = 0.35
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.62, 0.25)
	glass.emission_energy_multiplier = 2.2
	var materials := {"Timber": _textured(WOOD), "Iron": iron,
		"Lantern_01_brass": _textured(BRASS), "Lantern_01_glass": glass}
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var title: String = source.surface_get_material(surface).resource_name
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(surface))
		mesh.surface_set_name(surface, title)
		mesh.surface_set_material(surface, materials[title])
	var error := ResourceSaver.save(mesh, OUT, ResourceSaver.FLAG_COMPRESS)
	print("Saved %s: %s, %d surfaces" % [OUT, error_string(error), mesh.get_surface_count()])
	made.free()
	quit(error)


func _textured(path: String) -> ORMMaterial3D:
	var material := ORMMaterial3D.new()
	material.albedo_texture = load(path % "diff")
	material.orm_texture = load(path % "arm")
	material.normal_enabled = true
	material.normal_texture = load(path % "nor_gl")
	return material
