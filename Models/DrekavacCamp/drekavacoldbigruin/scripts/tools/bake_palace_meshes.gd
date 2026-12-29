extends SceneTree
## Rebuild tool: converts the Blender-generated palace GLBs into mesh resources with the
## palace materials assigned. Run from the project folder:
##   Godot --headless --path . --script res://Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/bake_palace_meshes.gd

const ROOT := "res://Models/DrekavacCamp/drekavacoldbigruin/"
const MESH_DIR := ROOT + "models/meshes/"
const SOURCES := ["models/source/pr_architecture.glb", "models/source/pr_props.glb", "models/source/pr_rubble_chunks.glb"]
const MATERIALS := {
	"PR_FortWall": "pr_fort_wall", "PR_FortTrim": "pr_fort_trim", "PR_Plaster": "pr_plaster", "PR_Slates": "pr_slates",
	"PR_DungeonBrick": "pr_dungeon_brick", "PR_FloorStone": "pr_floor_stone", "PR_Paving": "pr_paving", "PR_Dirt": "pr_dirt",
	"PR_BrokenWall": "pr_broken_wall", "PR_Beam": "pr_beam", "PR_Planks": "pr_planks", "PR_DoorPlanks": "pr_door_planks",
	"PR_RustyIron": "pr_rusty_iron", "PR_MossRock": "pr_moss_rock", "PR_Ivy": "pr_ivy", "PR_SymEye": "pr_sym_eye",
	"PR_SymHand": "pr_sym_hand", "PR_SymHeart": "pr_sym_heart", "PR_Glass": "pr_glass", "PR_MurkyLiquid": "pr_murky_liquid",
	"PR_SpecimenFlesh": "pr_specimen_flesh", "PR_Leather": "pr_leather", "PR_PaperJournal": "pr_paper_journal",
	"PR_PaperA": "pr_paper_a", "PR_PaperB": "pr_paper_b", "PR_PaperC": "pr_paper_c",
}
## Re-fits stretched UV islands (stone blocks squeezed into square trim-sheet cells, 45 degree bevels).
const UVFix := preload("res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/uv_stretch_fix.gd")
const CHEMISTRY := ROOT + "quest_items/chemistry_set/chemistry_set_1k.gltf"
## Multi-object CC0 sets split into single meshes (for MultiMesh scattering and placement).
const SPLIT := {
	"ph_": [ROOT + "models/polyhaven/nettle_plant/nettle_plant_1k.gltf", ROOT + "models/polyhaven/weed_plant_02/weed_plant_02_1k.gltf",
		ROOT + "models/polyhaven/rock_moss_set_01/rock_moss_set_01_1k.gltf", ROOT + "models/polyhaven/rock_moss_set_02/rock_moss_set_02_1k.gltf",
		"res://Models/polyhaven/fern_02/fern_02_1k.gltf", "res://Models/polyhaven/moss_01/moss_patch.glb"],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	var report := []
	for source in SOURCES:
		var packed := load(ROOT + source) as PackedScene
		if not packed:
			push_error("missing " + source)
			continue
		var scene := packed.instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var mesh := mi.mesh as ArrayMesh
			if not mesh:
				continue
			for i in mesh.get_surface_count():
				var current := mesh.surface_get_material(i)
				var key := current.resource_name if current else mesh.surface_get_name(i)
				if MATERIALS.has(key):
					mesh.surface_set_material(i, load(ROOT + "materials/" + MATERIALS[key] + ".tres"))
				else:
					report.append("UNMAPPED material %s on %s" % [key, mi.name])
			mesh.resource_name = String(mi.name)
			UVFix.fix_mesh(mesh)
			var err := ResourceSaver.save(mesh, MESH_DIR + String(mi.name) + ".res", ResourceSaver.FLAG_COMPRESS)
			report.append("%s %s surfaces=%d err=%d" % [source.get_file(), mi.name, mesh.get_surface_count(), err])
		scene.free()
	# chemistry set pieces (original materials kept)
	var chem := load(CHEMISTRY) as PackedScene
	if chem:
		var scene := chem.instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var err := ResourceSaver.save(mi.mesh, MESH_DIR + "chem_" + String(mi.name).trim_prefix("chemistry_set_") + ".res", ResourceSaver.FLAG_COMPRESS)
			report.append("chem %s err=%d" % [mi.name, err])
		scene.free()
	else:
		report.append("CHEMISTRY SET NOT IMPORTED")
	for prefix in SPLIT:
		for path in SPLIT[prefix]:
			var packed := load(path) as PackedScene
			if not packed:
				report.append("MISSING " + path)
				continue
			var scene := packed.instantiate()
			for node in scene.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				# bake the node's own rotation/scale into a copy so the mesh stands upright at the origin
				var mesh := mi.mesh as ArrayMesh
				var mesh_name: String = str(prefix) + String(mi.name).to_lower()
				var err := ResourceSaver.save(mesh, MESH_DIR + mesh_name + ".res", ResourceSaver.FLAG_COMPRESS)
				report.append("split %s err=%d basis=%s" % [mesh_name, err, mi.transform.basis.get_scale()])
			scene.free()
	var f := FileAccess.open(ROOT + "models/bake_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(PackedStringArray(report)))
	f.close()
	print("BAKE DONE ", report.size())
	quit()
