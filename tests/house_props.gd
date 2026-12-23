extends SceneTree
## The small Blender props in Baba Roga's house: they are the finished models, nothing hides them,
## and the door, the rocking chair and the batteries still work.
## Run: godot --headless --script res://tests/house_props.gd

const BABA := "res://baba_roga.tscn"
const PROPS := "res://Models/BabaRoga/Props/"
const PARLOR := "HouseDread/AbandonedParlor/"
const BEDROOM := "HouseDread/BedroomKeepsakes"
const MODELS := {
	"Door/Pivot/Model": "FrontDoor.glb",
	PARLOR + "PlaceSetting1": "PlaceSetting.glb",
	PARLOR + "PlaceSetting2": "PlaceSetting.glb",
	PARLOR + "PlaceSetting3": "PlaceSetting.glb",
	PARLOR + "ScuffedSaltLine": "SaltLine.glb",
	PARLOR + "WitheredHerbs": "DriedHerbs.glb",
	BEDROOM: "Keepsakes.glb",
	"HouseDread/RockingChair": "RockingChair.glb",
}
const PICTURES := ["FamilyPhoto1", "FamilyPhoto2", "HornedDrawing", "BrokenPainting"]

var _failures := 0
var _house: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://house_props_%d" % OS.get_process_id()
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
		_check(node != null and node.scene_file_path == PROPS + MODELS[path], "%s is %s" % [path, MODELS[path]])

	# Pictures and herbs hang on the wall, where the room can see them.
	for picture: String in PICTURES:
		_check_hangs(_house.get_node_or_null(BEDROOM + "/" + picture), Vector3.BACK, picture)
	_check_hangs(_house.get_node_or_null(PARLOR + "WitheredHerbs"), Vector3.FORWARD, "the herbs")

	await _check_door()
	_check_chair()
	_check_battery()

	print("house props: %d failure(s)" % _failures)
	quit(1 if _failures else 0)


## `out` points from the wall into the room, in the house's own directions.
func _check_hangs(thing: Node3D, out: Vector3, title: String) -> void:
	if thing == null:
		_check(false, "%s is in the house" % title)
		return
	var box := _bounds(thing)
	var centre := box.get_center()
	var into := (_house.global_basis * out).normalized()
	var half := absf(box.size.dot(into.abs())) * 0.5
	var front := centre + into * (half + 0.02)
	_check(_ray(front + into * 1.2, front).is_empty(), "nothing in the room hides %s" % title)
	var wall := _ray(front, centre - into * (half + 0.06))
	_check(not wall.is_empty(), "%s hangs on a wall" % title)
	if wall:
		var gap: float = (wall.position - (centre - into * half)).dot(into)
		_check(absf(gap) < 0.03, "%s touches the wall, neither inside it nor floating (%.3f m)" % [title, gap])


func _check_door() -> void:
	var door: Node3D = _house.get_node("Door")
	var model := door.get_node_or_null("Pivot/Model") as Node3D
	if model == null:
		_check(false, "the door has its model")
		return
	var closed := _house.global_transform.affine_inverse() * _bounds(model)
	# The hole in the wall is 1.34 wide and 2.4 high; the door has to fill it without leaving a gap.
	_check(closed.position.x > 5.25 and closed.end.x < 6.75 and closed.size.x > 1.28, "the door fits its opening (%.2f to %.2f)" % [closed.position.x, closed.end.x])
	_check(closed.position.y > 0.745 and closed.position.y < 0.77 and closed.end.y > 3.05, "the door reaches from the floor to the lintel (%.2f to %.2f)" % [closed.position.y, closed.end.y])
	door.locked = false
	door.toggle(false)
	await create_timer(door.open_time + 0.3).timeout
	var open := _house.global_transform.affine_inverse() * _bounds(model)
	_check(door.is_open and open.size.z > 1.1 and open.size.x < 0.4, "the door swings on its hinges")
	door.toggle(false)


func _check_chair() -> void:
	var dread: Node3D = _house.get_node("HouseDread")
	_check(dread.rocking == dread.get_node_or_null("RockingChair"), "the house rocks the new chair")
	var box := _house.global_transform.affine_inverse() * _bounds(dread.rocking)
	_check(absf(box.position.y - 0.75) < 0.05, "the chair stands on the floor (%.2f)" % box.position.y)
	var before: float = dread.rocking.rotation.x
	for step in range(6):
		dread.animate_dressing(0.09, true)
	_check(not is_equal_approx(before, dread.rocking.rotation.x), "the chair rocks")


func _check_battery() -> void:
	var battery: Node3D = load("res://Items/battery.tscn").instantiate()
	root.add_child(battery)
	var model := battery.get_node_or_null("Model")
	_check(model != null and model.scene_file_path == PROPS + "Battery.glb", "a battery to pick up is Battery.glb")
	var box := _bounds(battery)
	_check(absf(box.size.y - 0.096) < 0.004 and absf(box.position.y) < 0.004, "it is as tall as before and stands on its end")
	_check(battery.item_id == &"battery" and battery.is_in_group("pickup") and battery.collision_layer == 128, "it can still be picked up")
	battery.free()


func _bounds(node: Node3D) -> AABB:
	var found := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		found.append(node)
	var box := AABB()
	for mesh: MeshInstance3D in found:
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return current_scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
