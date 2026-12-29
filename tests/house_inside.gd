extends SceneTree
## Stairs, railings and round windows of Baba Roga's house, and the ritual hollow on the mountain:
## the finished models are in place, the steps lie on the ramps the feet follow, and everything that
## was solid still is.
## Run: godot --headless --script res://tests/house_inside.gd

const BABA := "res://baba_roga.tscn"
const PROPS := "res://Models/BabaRoga/Props/"
const REPLACED := ["Stairs", "Basement/Stairs", "BasementStairRail", "FrontWall/VerticalBar1", "LeftWall/HorizontalBar2", "2nd Floor/UpperWall1/VerticalBar1"]
const WINDOWS := ["FrontWall/Window1", "FrontWall/Window2", "LeftWall/Window1", "LeftWall/Window2", "RightWall/Window1", "RightWall/Window2", "2nd Floor/UpperWall1/Window1"]
## From, to, and what the ray has to run into, in the house's own space.
const SOLID := {
	"the rail in front of the cellar stairs": [Vector3(8.5, 1.62, 1.0), Vector3(8.5, 1.62, -2.4), -1.65],
	"the rail behind the cellar stairs": [Vector3(8.5, 1.62, -2.6), Vector3(8.5, 1.62, -3.9), -3.29],
	"the end of the cellar rail": [Vector3(6.0, 1.62, -2.5), Vector3(8.0, 1.62, -2.5), 7.09],
	"the near railing of the stairs": [Vector3(10.4, 3.4, 2.0), Vector3(10.4, 3.4, -0.5), 0.489],
	"the far railing of the stairs": [Vector3(10.4, 3.4, -0.6), Vector3(10.4, 3.4, -2.6), -1.543],
	"the window glass": [Vector3(10.0, 2.75, 6.0), Vector3(10.0, 2.75, 9.0), 7.94],
}
## Straight down onto a flight: where the ramp under the feet is at that x.
const FLIGHTS := {
	"UpperStairs": [-0.55, Vector2(12.59, 0.748), Vector2(8.49, 4.75)],
	"CellarStairs": [-2.52, Vector2(7.49, -2.4), Vector2(12.22, 0.748)],
}

var _failures := 0
var _house: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://house_inside_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", BABA) == OK, "a campaign opens in the Baba Roga chapter")
	await scene_changed
	_house = current_scene.get_node("BabaRogasHouse")
	_house.get_node("BabaRoga").activity_timer.stop()
	for frame in range(12):
		await physics_frame

	for path: String in REPLACED:
		_check(not _house.has_node(path), "the old %s is gone" % path)
	_check_stairs()
	_check_windows()
	_check_solid()
	_check_hollow(current_scene.get_node("MountainEyeSocket"))
	await _check_moonlight()

	print("house inside: %d failure(s)" % _failures)
	quit(1 if _failures else 0)


## The moon is strong outside, but it must not light the rooms through the walls.
func _check_moonlight() -> void:
	var player := current_scene.get_node("CharacterBody3D") as Node3D
	var moonlight := _house.get_node("YardDressing/ColdMoonLight") as Light3D
	var outside := player.global_position
	var bright := moonlight.light_energy
	player.global_position = _house.to_global(Vector3(10, 1.8, 4))
	await process_frame
	await process_frame
	_check(moonlight.light_energy < bright * 0.5, "the moon is weaker inside the house")
	player.global_position = outside
	await process_frame
	await process_frame
	_check(is_equal_approx(moonlight.light_energy, bright), "the moon is back outside the house")


func _check_stairs() -> void:
	var stairs := _house.get_node_or_null("StairsAndRailings") as Node3D
	_check(stairs != null and stairs.scene_file_path == PROPS + "HouseStairs.glb", "the stairs are HouseStairs.glb")
	if stairs == null:
		return
	for part: String in ["UpperStairs", "UpperRailing", "CellarStairs", "CellarRailing", "FloorEdges"]:
		var mesh := stairs.find_child(part) as MeshInstance3D
		_check(mesh != null and mesh.is_visible_in_tree(), "they have their %s" % part)
	for part: String in FLIGHTS:
		var line: Array = FLIGHTS[part]
		var mesh := stairs.find_child(part) as MeshInstance3D
		var low := INF
		var high := -INF
		for i in range(8, 96):  # the first tread starts a fourteenth of the way up
			var foot: Vector2 = line[1].lerp(line[2], i / 100.0)
			var gap := _height(mesh, _house.to_global(Vector3(foot.x, foot.y + 0.4, line[0]))) - _house.to_global(Vector3(foot.x, foot.y, line[0])).y
			low = minf(low, gap)
			high = maxf(high, gap)
		_check(low > -0.32 and high < 0.03, "feet stay on the treads of %s (%.2f to %.2f)" % [part, low, high])


func _check_windows() -> void:
	for path: String in WINDOWS:
		var frame := _house.get_node_or_null(path + "/Glass/Frame") as Node3D
		var right := frame != null and frame.scene_file_path == PROPS + "RoundWindow.glb"
		# upright, with its thin side through the wall
		right = right and frame.global_basis.y.normalized().dot(Vector3.UP) > 0.99
		_check(right, "%s has the round oak frame, the right way up" % path)


func _check_solid() -> void:
	var space := _house.get_world_3d().direct_space_state
	for title: String in SOLID:
		var line: Array = SOLID[title]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(_house.to_global(line[0]), _house.to_global(line[1])))
		var axis: int = (line[1] - line[0]).abs().max_axis_index()
		var at: float = _house.to_local(hit.position)[axis] if hit else INF
		_check(absf(at - line[2]) < 0.06, "you can't pass through %s (%.2f)" % [title, at])


func _check_hollow(socket: Node3D) -> void:
	var stone := socket.get_node_or_null("Stone") as Node3D
	_check(stone != null and stone.scene_file_path == PROPS + "RitualHollow.glb", "the hollow is RitualHollow.glb")
	_check(not socket.has_node("Pedestal") and not socket.has_node("RimStone1") and not socket.has_node("CarvedLip"), "the old stone shapes are gone")
	var space := socket.get_world_3d().direct_space_state
	for turn in range(8):
		var out := Vector3.RIGHT.rotated(Vector3.UP, turn * TAU / 8 + 0.1)
		var side := space.intersect_ray(PhysicsRayQueryParameters3D.create(socket.to_global(out * 1.8 + Vector3.UP * 0.5), socket.to_global(out * 0.9 + Vector3.UP * 0.5)))
		var at: float = (socket.to_local(side.position) * Vector3(1, 0, 1)).length() if side else INF
		_check(absf(at - 1.36) < 0.04, "its side is solid (%.2f)" % at)
	var middle := space.intersect_ray(PhysicsRayQueryParameters3D.create(socket.to_global(Vector3(0, 1, 0)), socket.to_global(Vector3(0, 0.2, 0))))
	_check(middle.is_empty(), "the middle is open")
	if stone == null:
		return
	var mesh := stone.find_child("RitualHollow") as MeshInstance3D
	for recess: Node3D in socket.get_node("Offerings").get_children():
		var label: Label3D = recess.get_node("Engraving")
		var top := socket.to_local(Vector3(0, _height(mesh, label.global_position + Vector3.UP), 0)).y
		_check(top > 0.50 and top < label.position.y, "the stone under the word %s lies just below it (%.3f)" % [label.text, top])
		var cut := socket.to_local(Vector3(0, _height(mesh, recess.global_position + Vector3.UP * 3.0), 0)).y
		_check(absf(cut - 0.415) < 0.012, "the hollow for the %s has its floor under it (%.3f)" % [recess.name, cut])


## Height of a mesh straight below a point.
func _height(mesh: MeshInstance3D, from: Vector3) -> float:
	var into := mesh.global_transform.affine_inverse()
	var triangles := mesh.mesh.generate_triangle_mesh()
	var hit := triangles.intersect_ray(into * from, (into.basis * Vector3.DOWN).normalized())
	return (mesh.global_transform * (hit.position as Vector3)).y if hit else -INF


func _check(passed: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
