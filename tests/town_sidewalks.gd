extends SceneTree
## The Dancing Lady's town has its new paving and kerbs, and no plain concrete is left between them.
## Run: godot --headless --script res://tests/town_sidewalks.gd

const LADY := "res://SerbianDancingLady.tscn"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://town_sidewalks_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	await scene_changed
	for frame in 5:
		await physics_frame
	# Not preloaded: the level's scripts need the autoloads.
	var sidewalks: GDScript = load("res://Models/SerbianDancingLady/town_sidewalks.gd")
	var laid := {sidewalks.PAVING: 0, sidewalks.KERB: 0}
	for part: GeometryInstance3D in current_scene.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh
		if part is MultiMeshInstance3D and part.multimesh:
			mesh = part.multimesh.mesh
		elif part is MeshInstance3D:
			mesh = part.mesh
		if not mesh:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if laid.has(material):
				laid[material] += 1
			_check(not material or not sidewalks.FRESH.has(material.resource_name), "%s has new paving" % part.get_path())
	_check(laid[sidewalks.PAVING] > 0, "the sidewalks are paved")
	_check(laid[sidewalks.KERB] > 0, "the kerbs are laid")
	print("TOWN SIDEWALKS %s %s" % [laid.values(), "OK" if _failures == 0 else "%d FAILED" % _failures])
	quit(mini(_failures, 1))


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
