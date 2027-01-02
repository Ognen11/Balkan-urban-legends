extends SceneTree
## Writes the scene with the rakija and cigarettes of one level, and sets each one down on what is under it.
## Run it again when the furniture there has moved: godot --headless --path . -s res://Items/Supplies/place_supplies.gd -- baba_roga
##
## [name, how many players it takes for this one to be there, a point just above the surface, turn]
## Names starting with Rakija are bottles, the rest are cigarettes.

const LEVELS := {
	"baba_roga": ["res://baba_roga.tscn", [
		["CampTablePack", 1, Vector3(-31.9, 1.2, 22.2), 25],
		["BedsidePack", 1, Vector3(-35.93, 5.8, -55.66), 70],
		["BedroomShelfPack", 2, Vector3(-30.45, 6.6, -62.2), 100],
		["StumpPack", 3, Vector3(-42.1, 1.0, -47.9), 200],
		["YardBarrelPack", 4, Vector3(-42.0, 1.6, -53.35), 10],
		["RakijaCakeTable", 1, Vector3(-34.72, 5.75, -56.1), 0],
		["RakijaCamp", 2, Vector3(-31.2, 1.2, 23.4), 40],
		["RakijaParlor", 3, Vector3(-30.66, 1.8, -57.1), 0],
		["RakijaHangedMan", 4, Vector3(42.0, 40.0, -19.0), 0],
	]],
	"drekavac": ["res://Drekavac.tscn", [
		["GuardTablePack", 1, Vector3(442.2, 11.8, -381.95), 30],
		["CampCabinetPack", 2, Vector3(202.25, 4.8, -42.5), 60],
		["LabDeskPack", 3, Vector3(399.2, 12.0, -397.2), 110],
		["PalaceCabinetPack", 4, Vector3(425.75, 12.3, -384.5), 60],
		["RakijaCampfire", 1, Vector3(208.8, 4.5, -37.2), 0],
		["RakijaBanquet", 1, Vector3(413.5, 11.8, -387.4), 0],
		["RakijaStudyDesk", 3, Vector3(437.95, 12.0, -386.35), 0],
		["RakijaVault", 4, Vector3(404.11, 9.0, -401.14), 0],
	]],
	"dancing_lady": ["res://SerbianDancingLady.tscn", [
		["Hospital/ReceptionPack", 1, Vector3(-28.57, 1.6, -46.8), 80],
		["RepairmanPack", 2, Vector3(-76.16, 4.3, -16.2), 80],
		["WatcherPack", 3, Vector3(-34.3, 3.9, 24.97), 140],
		["MotelDeskPack", 1, Vector3(31.1, 1.2, 11.15), 15],
		["HoarderPack", 4, Vector3(-76.3, 1.3, -83.75), 50],
		["RakijaRestaurant", 1, Vector3(-31.2, 1.3, 46.6), 0],
		["RakijaDistillery", 2, Vector3(-87.51, 3.9, 50.81), 0],
		["RakijaBride", 3, Vector3(-81.35, 3.9, -41.0), 0],
		["RakijaLibrary", 4, Vector3(59.33, 3.9, 54.12), 0],
	]],
	"karakundzula": ["res://Karakundzula.tscn", [
		["FamilyBarrelPack", 1, Vector3(12.15, 31.6, 5.6), 100],
		["FirstHousePack", 1, Vector3(-10.78, 3.0, 135.65), 20],
		["BarnHousePack", 1, Vector3(-26.3, 29.8, 6.65), 70],
		["SecondHousePack", 2, Vector3(41.85, 6.3, 58.85), 10],
		["LastHousePack", 3, Vector3(42.0, 38.1, -38.05), 160],
		["ChurchPack", 4, Vector3(-2.75, 46.9, -64.0), 90],
		["RakijaFamily", 1, Vector3(12.05, 31.2, 4.73), 0],
		["RakijaHillHouse", 1, Vector3(-15.0, 12.7, 52.25), 0],
		["RakijaLastHouse", 2, Vector3(36.55, 37.5, -39.58), 0],
		["RakijaSecondHouse", 3, Vector3(41.85, 6.4, 59.76), 0],
		["RakijaBarnHouse", 4, Vector3(-25.72, 29.6, 8.42), 0],
	]],
}
## Loaded only when needed: this script compiles before the autoloads that pickups use exist.
const PACK := "res://Items/shelf_cigarettes.tscn"
const BOTTLE := "res://Items/Supplies/rakija.tscn"
## The pack lies on its back.
const LYING := Basis(Vector3.RIGHT, Vector3(0, 0, -1), Vector3.UP)
const PACK_LIFT := 0.0233


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var title: String = OS.get_cmdline_user_args()[0]
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://place_supplies"
	change_scene_to_file(LEVELS[title][0])
	for i in 40:
		await process_frame
	var path := "res://Items/Supplies/%s.tscn" % title
	var supplies: Node3D = load(path).instantiate(PackedScene.GEN_EDIT_STATE_MAIN) if ResourceLoader.exists(path) else Node3D.new()
	supplies.name = "Supplies"
	for place: Array in LEVELS[title][1]:
		var parent := supplies
		var pickup_name: String = place[0].get_file()
		if "/" in place[0]:
			parent = supplies.get_node_or_null(place[0].get_base_dir())
			if not parent:
				parent = Node3D.new()
				parent.name = place[0].get_base_dir()
				supplies.add_child(parent)
				parent.owner = supplies
		var bottle := pickup_name.begins_with("Rakija")
		var pickup: Node3D = parent.get_node_or_null(pickup_name)
		if not pickup:
			pickup = load(BOTTLE if bottle else PACK).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
			pickup.name = pickup_name
			parent.add_child(pickup)
			pickup.owner = supplies
		pickup.party_size = place[1]
		var turn := Basis(Vector3.UP, deg_to_rad(place[3]))
		var at := surface_under(current_scene, place[2])
		if at == Vector3.INF:
			printerr("Nothing under ", pickup_name)
			continue
		pickup.transform = Transform3D(turn if bottle else turn * LYING, at + (Vector3.ZERO if bottle else Vector3.UP * PACK_LIFT))
		print("%s stands at %.2v" % [pickup_name, at])
	var scene := PackedScene.new()
	scene.pack(supplies)
	ResourceSaver.save(scene, path)
	supplies.free()
	quit()


## The highest thing within 3 m below `from` that can be seen, or the ground.
static func surface_under(level: Node, from: Vector3) -> Vector3:
	var best := Vector3.INF
	var ground: Terrain3D = level.get_node_or_null("Terrain3D")
	if ground:
		var height: float = ground.data.get_height(from)
		if height <= from.y:
			best = Vector3(from.x, height, from.z)
	for part: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		if not part.mesh or not part.is_visible_in_tree() or in_pickup(part):
			continue
		var bounds := part.global_transform * part.get_aabb()
		if not bounds.grow(0.01).intersects_segment(from, from + Vector3.DOWN * 3.0):
			continue
		var into := part.global_transform.affine_inverse()
		var faces := part.mesh.generate_triangle_mesh()
		var hit: Dictionary = faces.intersect_segment(into * from, into * (from + Vector3.DOWN * 3.0)) if faces else {}
		if not hit.is_empty():
			var at: Vector3 = part.global_transform * hit.position
			if best == Vector3.INF or at.y > best.y:
				best = at
	return best


static func in_pickup(node: Node) -> bool:
	while node:
		if node.is_in_group(&"pickup"):
			return true
		node = node.get_parent()
	return false
