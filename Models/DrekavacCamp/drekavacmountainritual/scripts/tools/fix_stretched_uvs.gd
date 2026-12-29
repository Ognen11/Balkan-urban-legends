extends SceneTree
## Fixes stretched UVs (see uv_stretch_fix.gd) in existing mesh resources and scenes.
## Usage: godot --headless --path . --script res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/fix_stretched_uvs.gd -- [--dry] <res path> ...
## Accepts .res/.tres meshes and .tscn/.scn scenes (meshes embedded in the scene are fixed and the
## scene is re-saved). An untouched copy of every file it changes is written to
## Models/DrekavacCamp/drekavacmountainritual/backup/uv_fix_orig/<original path> first.
const Fix := preload("res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/uv_stretch_fix.gd")
const BACKUP := "res://Models/DrekavacCamp/drekavacmountainritual/backup/uv_fix_orig/"

func _initialize() -> void:
	_run.call_deferred()

func _backup(path: String) -> void:
	var dst := BACKUP + path.trim_prefix("res://")
	if FileAccess.file_exists(dst): return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst.get_base_dir()))
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(dst))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dry := args.has("--dry")
	for path in args:
		if path.begins_with("--"): continue
		var res = load(path)
		if res is ArrayMesh:
			var m: ArrayMesh = (res as ArrayMesh) if not dry else (res as ArrayMesh).duplicate(true)
			Fix.last_cell = 0; Fix.last_tiled = 0; Fix.last_tiled_ratio = 0.0
			var st: Dictionary = Fix.fix_mesh(m)
			print("UVFIX %s surfaces=%d islands=%d cell=%d tiled=%d max_tiled_ratio=%.2f" % [path, st.surfaces, st.islands, Fix.last_cell, Fix.last_tiled, Fix.last_tiled_ratio])
			if st.islands > 0 and not dry:
				_backup(path)
				ResourceSaver.save(m, path, ResourceSaver.FLAG_COMPRESS if path.ends_with(".res") else 0)
		elif res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			var total := 0
			var seen := {}
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				var mesh := (mi as MeshInstance3D).mesh as ArrayMesh
				if mesh == null or seen.has(mesh): continue
				seen[mesh] = true
				# only meshes embedded in this scene (external ones are fixed via their own file)
				if mesh.resource_path != "" and not mesh.resource_path.begins_with(path + "::"): continue
				var st: Dictionary = Fix.fix_mesh(mesh if not dry else mesh.duplicate(true))
				total += st.islands
				if st.islands > 0: print("UVFIX   %s :: %s islands=%d" % [path, mi.name, st.islands])
			print("UVFIX %s scene islands=%d" % [path, total])
			if total > 0 and not dry:
				_backup(path)
				var ps := PackedScene.new()
				ps.pack(inst)
				ResourceSaver.save(ps, path)
			inst.free()
		else:
			print("UVFIX skip (not a mesh/scene) ", path)
	print("UVFIX DONE")
	quit()
