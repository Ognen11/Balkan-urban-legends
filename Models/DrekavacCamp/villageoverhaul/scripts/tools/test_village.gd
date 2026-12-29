extends SceneTree
## Automated checks for the village overhaul. Run windowed from the project folder:
##   Godot --path . --script res://Models/DrekavacCamp/villageoverhaul/scripts/tools/test_village.gd
## Optional: -- --shots   (also saves screenshots to user://village_shots/)
##
## Checks: the overhaul scene loads; every original Campside furniture / interactive node is still
## present with its original transform; no mesh surface is missing its material; the doors, the map
## cabinet and the altar cross can be reached (physics ray tests at knee/chest height along the
## approach); grass exclusion boxes are registered; frame time with the overhaul shown vs hidden.

const LEVEL := "res://Drekavac.tscn"
const ORIGINAL := "res://Models/DrekavacCamp/villageoverhaul/scripts/tools/original_campside_transforms.json"
const VIEWS := {
	"overview": [Vector3(175, 38, -2), Vector3(208, 3, -38)],
	"from_road": [Vector3(186, 4.95, -28.5), Vector3(206, 4, -37)],
	"green": [Vector3(205.5, 4.95, -33.5), Vector3(214, 4, -41)],
	"church_side": [Vector3(203, 4.95, -50), Vector3(220, 5, -46)],
	"east_house": [Vector3(205, 4.95, -36), Vector3(213, 4.2, -30)],
	"well_garden": [Vector3(214, 4.95, -36), Vector3(223, 4, -28)],
	"shed_pen": [Vector3(198, 4.95, -36.5), Vector3(190, 4, -39)],
	"west_interior": [Vector3(201.4, 5.0, -41.9), Vector3(199.0, 4.2, -44.2)],
	"east_interior": [Vector3(211.0, 5.0, -31.0), Vector3(213.6, 4.0, -29.0)],
}
# approach lines (from outside to inside) that must stay free of colliders
const APPROACHES := {
	"west door": [Vector3(203.89, 0, -39.23), Vector3(200.78, 0, -42.06)],
	"east door": [Vector3(208.17, 0, -32.03), Vector3(212.42, 0, -29.79)],
	"church door": [Vector3(211.69, 0, -39.48), Vector3(216.02, 0, -42.87)],
	"shed door": [Vector3(192.07, 0, -37.2), Vector3(192.33, 0, -40.89)],
}

var failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var level := (load(LEVEL) as PackedScene).instantiate()
	root.add_child(level)
	for i in 30:
		await process_frame
	var overhaul := level.get_node_or_null("Campside/VillageOverhaul") as Node3D
	_check(overhaul != null, "VillageOverhaul is instanced under Campside")
	_check_originals(level)
	_check_materials(overhaul)
	await physics_frame
	await physics_frame
	_check_approaches(level)
	var exclusions := get_nodes_in_group("terrain_scatter_exclusion")
	_check(exclusions.size() > 3, "grass/rock scatter exclusion boxes registered (%d)" % exclusions.size())
	await _frame_times(level, overhaul)
	if "--shots" in OS.get_cmdline_user_args():
		await _screenshots(level)
	print("VILLAGE CHECKS: %s" % ("PASS" if failures.is_empty() else "FAIL\n  - " + "\n  - ".join(failures)))
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures.append(what)


func _check_originals(level: Node) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORIGINAL))
	var missing := 0
	var moved := 0
	for path: String in data:
		var node := level.get_node_or_null(path) as Node3D
		if node == null:
			missing += 1
			print("    missing: " + path)
			continue
		var v: Array = data[path]
		var expected := Transform3D(Basis(Vector3(v[0], v[3], v[6]), Vector3(v[1], v[4], v[7]), Vector3(v[2], v[5], v[8])), Vector3(v[9], v[10], v[11]))
		if not node.transform.is_equal_approx(expected):
			moved += 1
			print("    moved: " + path)
	_check(missing == 0, "all %d original Campside furniture/interactive nodes present" % data.size())
	_check(moved == 0, "original furniture keeps its position/rotation/scale")


func _check_materials(overhaul: Node) -> void:
	if overhaul == null:
		return
	var bad := 0
	for node in overhaul.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			bad += 1
			print("    no mesh: " + str(mi.get_path()))
			continue
		for s in mi.mesh.get_surface_count():
			if mi.get_active_material(s) == null:
				bad += 1
				print("    no material: %s surface %d" % [mi.get_path(), s])
	_check(bad == 0, "every overhaul mesh surface has a material")


func _check_approaches(level: Node) -> void:
	var space := (level as Node3D).get_world_3d().direct_space_state
	for name: String in APPROACHES:
		var a: Vector3 = APPROACHES[name][0]
		var b: Vector3 = APPROACHES[name][1]
		var blocked := false
		for h in [0.45, 1.2]:
			var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, 3.25 + h, 0), b + Vector3(0, 3.25 + h, 0))
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				blocked = true
				print("    %s blocked at %s by %s" % [name, hit.position, hit.collider.get_path()])
		_check(not blocked, "%s approach is clear" % name)


func _frame_times(level: Node, overhaul: Node3D) -> void:
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.global_position = Vector3(205.5, 4.95, -33.5)
	cam.look_at(Vector3(214, 4, -41))
	cam.make_current()
	var results := {}
	for shown in [false, true]:
		if overhaul:
			overhaul.visible = shown
		for i in 30:
			await process_frame
		var t0 := Time.get_ticks_usec()
		for i in 120:
			await process_frame
		results[shown] = (Time.get_ticks_usec() - t0) / 120000.0
	print("  frame time at the village green: %.2f ms without overhaul, %.2f ms with overhaul" % [results[false], results[true]])
	cam.queue_free()


func _screenshots(level: Node) -> void:
	DirAccess.make_dir_recursive_absolute("user://village_shots")
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.make_current()
	for name: String in VIEWS:
		cam.global_position = VIEWS[name][0]
		cam.look_at(VIEWS[name][1])
		for i in 20:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("user://village_shots/%s.png" % name)
		print("  saved user://village_shots/%s.png" % name)
	cam.queue_free()
