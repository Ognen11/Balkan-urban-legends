extends SceneTree
## Bakes LOD scenes for the dense Terrain3D instancer meshes of the Baba Roga level (Terrain3D
## uses each MeshInstance3D child of the scene as one LOD, in order).
##   godot --headless --path . --script res://tests/bake_baba_roga_terrain_lods.gd
const Slimmer := preload("res://Models/mesh_slimmer.gd")
const OUT := "res://Models/BabaRoga/TerrainLODs/"
const JOBS := [
	["res://Models/Vegetation/DeadTreeTrunk/dead_tree_trunk_1k.gltf", "dead_tree_trunk_lods", [12000, 4000, 1200, 400]],
	["res://Models/polyhaven/tree_stump_01/tree_stump_01_1k.gltf", "tree_stump_01_lods", [6000, 2000, 700, 250]],
]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for job in JOBS:
		var src := (load(job[0]) as PackedScene).instantiate()
		var source := src.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var root := Node3D.new()
		root.name = job[1]
		for lod in job[2].size():
			var mesh := Slimmer.slim(source.mesh, job[2][lod]) as ArrayMesh
			ResourceSaver.save(mesh, OUT + "%s_lod%d.res" % [job[1], lod])
			mesh = load(OUT + "%s_lod%d.res" % [job[1], lod])
			var mi := MeshInstance3D.new()
			mi.name = "LOD%d" % lod
			mi.mesh = mesh
			mi.transform = source.transform
			root.add_child(mi)
			mi.owner = root
			print("BAKE ", job[1], " LOD", lod, " ", Slimmer.triangles(mesh), " tris")
		var packed := PackedScene.new()
		packed.pack(root)
		ResourceSaver.save(packed, OUT + job[1] + ".tscn")
		root.free()
		src.free()
	quit()
