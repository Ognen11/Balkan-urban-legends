extends SceneTree
## The painted fronts, balconies, shops and roofs of the Dancing Lady's town: every building has them,
## and they keep clear of doors, plaques, wall notices and real windows.
## Run: godot --windowed --script res://tests/building_fronts.gd   (headless loses the notices' positions)

const LADY := "res://SerbianDancingLady.tscn"
const Fronts := preload("res://Models/SerbianDancingLady/building_fronts.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://building_fronts_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	await scene_changed
	for frame in 12:
		await physics_frame
	var city := current_scene
	var hung: Array[Vector3] = []
	for kind in ["WallNotices0", "WallNotices1"]:
		var batch: MultiMeshInstance3D = city.get_node("StreetDetail/" + kind)
		for index in batch.multimesh.instance_count:
			hung.append(batch.global_transform * batch.multimesh.get_instance_transform(index).origin)
	_check(hung.any(func(point: Vector3) -> bool: return point.length() > 1.0), "the notices have positions")
	for title: StringName in Fronts.STYLES:
		var building := city.get_node_or_null(NodePath(title)) as Node3D
		var parts := building.get_node_or_null(^"FrontParts") as MeshInstance3D if building else null
		_check(parts != null, "%s has its front" % title)
		if parts:
			_check_clear(building, parts, hung)
	for lamp: Light3D in city.find_children("FrontLamp*", "Light3D", true, false):
		_check(lamp.light_cull_mask & (city.CITY_INTERIOR_LAYER | city.HOSPITAL_INTERIOR_LAYER) == 0, "%s stays out of the rooms" % lamp.get_path())
	print("BUILDING FRONTS %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(mini(_failures, 1))


func _check_clear(building: Node3D, parts: MeshInstance3D, hung: Array[Vector3]) -> void:
	var faces := parts.mesh.get_faces()
	var pieces: Array[AABB] = []
	for corner in range(0, faces.size(), 3):
		pieces.append(AABB(faces[corner], Vector3.ZERO).expand(faces[corner + 1]).expand(faces[corner + 2]))
	var whole := parts.mesh.get_aabb()
	var to_parts := parts.global_transform.affine_inverse()
	var spots := {}
	for point in hung:
		spots["the notice at %.1v" % point] = to_parts * AABB(point - Vector3.ONE * 0.08, Vector3.ONE * 0.16)
	var doors := building.get_node_or_null(^"Doors")
	if doors:
		for part: MeshInstance3D in doors.find_children("*", "MeshInstance3D", true, false):
			if part.mesh:
				spots["the door part %s" % building.get_path_to(part)] = to_parts * part.global_transform * part.get_aabb().grow(-0.02)
	for spot: String in spots:
		var box: AABB = spots[spot]
		if not whole.intersects(box):
			continue
		for piece in pieces:
			if piece.intersects(box):
				_check(false, "%s keeps clear of %s at %s (%.2v, %.2v)" % [building.name, spot, box, piece.position, piece.end])
				break


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
