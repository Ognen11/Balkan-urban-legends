extends SceneTree
## The outside of Baba Roga's house: the finished models are in place, everything that was solid
## still is, the well rope still follows the key and the weeds are still drawn in one go.
## Run: godot --headless --script res://tests/house_outside.gd

const BABA := "res://baba_roga.tscn"
const PROPS := "res://Models/BabaRoga/Props/"
const YARD := "YardDressing/"
const MODELS := {
	"Roof": ["HouseRoof.glb", ["HouseRoof"]],
	"Exterior/PorchTiles": ["PorchRoof.glb", ["PorchRoof"]],
	"Exterior/Timbers": ["HouseTimber.glb", ["Frame", "Eaves", "BedroomCeiling", "Porch"]],
	YARD + "Masonry": ["HouseStone.glb", ["Chimney", "PlinthFront", "PlinthPorch", "PlinthBack", "PlinthLeft", "PlinthRight"]],
	YARD + "FrontDressing": ["HouseFront.glb", ["BoardedWindow", "HangingShutter", "ThresholdCloth", "DeadIvy"]],
	YARD + "PorchHerbs": ["DriedHerbs.glb", []],
	YARD + "StoneWell/Rope": ["WellRope.glb", []],
}
const REPLACED := ["Exterior/PorchCanopy", "Exterior/LeftPorchPost", "Exterior/FrontCornice", YARD + "LeaningChimney",
	YARD + "RoofMoss", YARD + "SplinteredPorchPost", YARD + "BoardedWindow", YARD + "HangingShutter",
	YARD + "StonePlinth", YARD + "FacadeRoots", YARD + "TornThresholdCloth", YARD + "PorchCross"]
## From, to, and what the ray has to run into, in the house's own space.
const SOLID := {
	"the porch roof from above": [Vector3(6.2, 6.0, 9.4), Vector3(6.2, 3.0, 9.4), 4.18],
	"the front of the main roof": [Vector3(10, 10.0, 12), Vector3(10, 10.0, 2), 5.41],
	"the left porch post": [Vector3(4.05, 1.6, 12), Vector3(4.05, 1.6, 9.5), 10.31],
	"the right porch post": [Vector3(8.31, 1.6, 12), Vector3(8.31, 1.6, 9.5), 10.31],
}

var _failures := 0
var _house: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://house_outside_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", BABA) == OK, "a campaign opens in the Baba Roga chapter")
	await scene_changed
	_house = current_scene.get_node("BabaRogasHouse")
	_house.get_node("BabaRoga").activity_timer.stop()
	for frame in range(12):
		await physics_frame

	for path: String in MODELS:
		var node := _house.get_node_or_null(path)
		var file: String = MODELS[path][0]
		_check(node != null and node.scene_file_path == PROPS + file, "%s is %s" % [path, file])
		for part: String in MODELS[path][1]:
			var mesh := node.find_child(part) as MeshInstance3D if node else null
			_check(mesh != null and mesh.is_visible_in_tree(), "%s has its %s" % [file, part])
	for path: String in REPLACED:
		_check(not _house.has_node(path), "the old %s is gone" % path)

	_check_solid()
	_check_masonry()
	_check_rope()
	_check_weeds()

	print("house outside: %d failure(s)" % _failures)
	quit(1 if _failures else 0)


func _check_solid() -> void:
	var space := _house.get_world_3d().direct_space_state
	for title: String in SOLID:
		var line: Array = SOLID[title]
		var query := PhysicsRayQueryParameters3D.create(_house.to_global(line[0]), _house.to_global(line[1]))
		var hit := space.intersect_ray(query)
		var along: Vector3 = (line[1] - line[0]).abs()
		var axis := along.max_axis_index()
		var at: float = _house.to_local(hit.position)[axis] if hit else INF
		_check(absf(at - line[2]) < 0.35, "you can't pass through %s (%.2f)" % [title, at])


## Stones in the doorway would trip her up; the floor slab ends at 0.45 and has to stay hidden.
func _check_masonry() -> void:
	var stone := _house.get_node_or_null(YARD + "Masonry")
	if stone == null:
		_check(false, "the masonry is there")
		return
	var left := _box(stone.get_node("PlinthPorch"))
	var right := _box(stone.get_node("PlinthFront"))
	_check(left.end.x < 5.36 and right.position.x > 6.55, "the doorway is clear between the stones (%.2f to %.2f)" % [left.end.x, right.position.x])
	for side: String in ["PlinthFront", "PlinthPorch", "PlinthBack", "PlinthLeft", "PlinthRight"]:
		var box := _box(stone.get_node(side))
		_check(box.position.y < 0.45 and box.end.y > 1.1, "%s hides the edge of the floor slab" % side)
	var chimney := _box(stone.get_node("Chimney"))
	_check(chimney.end.y > 11.5 and chimney.position.y < 10.5, "the chimney starts under the tiles (%.2f to %.2f)" % [chimney.position.y, chimney.end.y])


func _check_rope() -> void:
	var well: Node3D = _house.get_node(YARD + "StoneWell")
	var long := _rope_matches(well, "hangs from the axle down to the key")
	for step in range(20):
		well.hold_interact(0.07)
	var short := _rope_matches(well, "still ends at the key halfway up")
	_check(short < long - 0.2, "the rope gets shorter as the key comes up")


func _rope_matches(well: Node3D, title: String) -> float:
	var box := _box(well.rope)
	var top := _house.to_local(well.anchor.global_position).y
	var end := _house.to_local(well.key.global_position).y + 0.11
	_check(absf(box.end.y - top) < 0.03 and absf(box.position.y - end) < 0.03 and box.size.x < 0.1, "the rope %s" % title)
	return box.size.y


func _check_weeds() -> void:
	var weeds := _house.get_node(YARD + "WindblownWeeds")
	var drawn := 0
	var right := true
	for batch: MultiMeshInstance3D in weeds.find_children("*", "MultiMeshInstance3D", true, false):
		drawn += batch.multimesh.instance_count
		right = right and batch.multimesh.mesh.resource_path == PROPS + "WeedTuft.res" and batch.material_override is ShaderMaterial
	_check(drawn == 115, "all the weeds are drawn together (%d)" % drawn)
	_check(right, "they are the new tufts and move in the wind")


func _box(node: Node3D) -> AABB:
	var found := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		found.append(node)
	var box := AABB()
	var into := _house.global_transform.affine_inverse()
	for mesh: MeshInstance3D in found:
		var part := into * mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
