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
	await _check_roof_throw(city)
	print("BUILDING FRONTS %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(mini(_failures, 1))


## She throws the player off the hospital roof: nothing may stand where they, or the cameras, pass.
func _check_roof_throw(city: Node3D) -> void:
	# Not preloaded: it needs the autoloads, which are not there yet when a test script is read.
	var roof_throw: GDScript = load("res://Models/SerbianDancingLady/roof_throw_cutscene.gd")
	var forward: Vector3 = city.roof_throw_direction()
	var stand := Transform3D(Basis(Vector3.UP.cross(forward), Vector3.UP, forward), city.roof_throw_origin())
	var parts: MeshInstance3D = city.get_node("Hospital/FrontParts")
	var to_parts := parts.global_transform.affine_inverse()
	# Online the throw is first person, from further back: over the parapet in a lane as wide as she is.
	var spots := {"her way to the parapet": to_parts * stand * AABB(Vector3(-0.6, 0.1, -0.5), Vector3(1.2, 2.4, 2.6))}
	var stage := roof_throw.STAGE.instantiate() as Node3D
	city.add_child(stage)
	stage.global_transform = stand.translated_local(roof_throw.STAGE_OFFSET)
	var animation := stage.get_node("AnimationPlayer") as AnimationPlayer
	animation.play(animation.get_animation_list()[0])
	for tick in int(roof_throw.IMPACT * 10.0):
		animation.seek(tick * 0.1, true)
		await process_frame
		for camera: Camera3D in stage.find_children("*", "Camera3D", true, false):
			spots["%s at %.1f s" % [camera.name, tick * 0.1]] = to_parts * AABB(camera.global_position - Vector3.ONE * 0.1, Vector3.ONE * 0.2)
		for body: Skeleton3D in stage.find_children("*", "Skeleton3D", true, false):
			for bone in body.get_bone_count():
				var point := body.global_transform * body.get_bone_global_pose(bone).origin
				spots["%s %s at %.1f s" % [body.get_parent().name, body.get_bone_name(bone), tick * 0.1]] = to_parts * AABB(point - Vector3.ONE * 0.05, Vector3.ONE * 0.1)
	stage.queue_free()
	_check(spots.size() > 1000, "the throw was followed")
	_check_pieces(&"Hospital", parts, spots)


func _check_clear(building: Node3D, parts: MeshInstance3D, hung: Array[Vector3]) -> void:
	var to_parts := parts.global_transform.affine_inverse()
	var spots := {}
	for point in hung:
		spots["the notice at %.1v" % point] = to_parts * AABB(point - Vector3.ONE * 0.08, Vector3.ONE * 0.16)
	var doors := building.get_node_or_null(^"Doors")
	if doors:
		for part: MeshInstance3D in doors.find_children("*", "MeshInstance3D", true, false):
			if part.mesh:
				spots["the door part %s" % building.get_path_to(part)] = to_parts * part.global_transform * part.get_aabb().grow(-0.02)
	_check_pieces(building.name, parts, spots)


func _check_pieces(title: StringName, parts: MeshInstance3D, spots: Dictionary) -> void:
	var faces := parts.mesh.get_faces()
	var pieces: Array[AABB] = []
	for corner in range(0, faces.size(), 3):
		pieces.append(AABB(faces[corner], Vector3.ZERO).expand(faces[corner + 1]).expand(faces[corner + 2]))
	var whole := parts.mesh.get_aabb()
	for spot: String in spots:
		var box: AABB = spots[spot]
		if not whole.intersects(box):
			continue
		for piece in pieces:
			if piece.intersects(box):
				_check(false, "%s keeps clear of %s at %s (%.2v, %.2v)" % [title, spot, box, piece.position, piece.end])
				break


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
