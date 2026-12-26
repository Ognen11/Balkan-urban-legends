extends SceneTree
## Furnishes the twelve gramophone rooms and their halls, one scene for each building, in the building's
## own space. The level puts them in with gramophone_rooms.gd.
## Run: godot --headless --script res://CityAssets/Interiors/BlenderSource/bake_gramophone_rooms.gd

const OUT := "res://CityAssets/Interiors/GramophoneRooms/"
const T := "res://Textures/"
const H := "res://Models/House/"
const A := "res://Models/Buildings/ApartmentProps/"
const D := "res://Models/DrekavacCamp/"
const P := "res://Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/"
const B := "res://Models/BabaRoga/Props/"
const C := "res://Models/CityProps/"
const BOOKS := OUT + "books.glb"
## Anything at least this big stops the player.
const SOLID := 0.4
const ROUGH := "walls/white_rough_plaster_%s_1k.jpg"
const PLASTER := "walls/damaged_plaster_%s_2k.jpg"
const PLANKS := "wood/distressed_painted_planks_%s_2k.jpg"
const BOARDS := "wood/raw_wooden_floor_01_%s_1k.jpg"
const OLD := "wood/old_planks_02_%s_1k.jpg"
const L4 := Vector3(-11.3, 2.9, -6.0); const H4 := Vector3(-6.35, 6.1, 0.1)
const L3 := Vector3(-7.3, 2.9, -6.0); const H3 := Vector3(-1.55, 6.1, 0.1)
const CHAIR := P + "painted_wooden_chair_02/painted_wooden_chair_02_1k.gltf"
const BUCKET := "res://Models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf"
const BARREL := "res://Models/polyhaven/wine_barrel_01/wine_barrel_01_1k.gltf"
const RAKIJA := "res://Models/QuestItems/RakijaBottle.glb"
const MIRROR := D + "ornate_mirror_01_1k.glb"
const BED := D + "old_bed_frame_1k.glb"
const TV := A + "television_01.glb"
const BOX := C + "CardboardBox.glb"
const FLOWER := C + "PlasticFlower.glb"

var rng := RandomNumberGenerator.new()
## The floor that things are put on, and the top of the last thing put there.
var floor_y := 3.0
var top := 0.0
var room: Node3D
var look := {}
var solids: StaticBody3D
var wood: StandardMaterial3D


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	rng.seed = 4
	wood = _matt(load(T + "wood/weathered_planks_diff_1k.jpg"))
	wood.albedo_color = Color(0.6, 0.55, 0.5)
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3.ONE * 0.6
	for furnish: Callable in [feast, dance, lookout, concert, child, barricade, repairman, library, still, bride, mover, healer]:
		furnish.call()
		room.set_meta(&"surface", look)
		var scene := PackedScene.new()
		scene.pack(room)
		var error := ResourceSaver.save(scene, OUT + room.name + ".tscn")
		print(room.name, " ", room.get_child_count(), " things, ", solids.get_child_count(), " solid", "" if error == OK else " NOT SAVED")
		room.free()
	quit()


func ph(n: String) -> String:
	return P + "%s/%s_1k.gltf" % [n, n]


func start(title: String, low: Vector3, high: Vector3, gramophone: Vector3, yaw: float, wall: String, wall_size: float, wall_tint: Color, wall_amount: float, ground: String, ground_size: float, ground_tint: Color) -> void:
	floor_y = 3.0
	room = Node3D.new()
	room.name = title
	root.add_child(room)
	solids = StaticBody3D.new()
	_keep(solids, "Solid")
	room.set_meta(&"room", AABB(low, high - low))
	room.set_meta(&"gramophone", Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), gramophone))
	look = {"own_low": low, "own_high": high, "own_wall_size": wall_size, "own_wall_tint": wall_tint, "own_wall_amount": wall_amount,
		"own_floor_size": ground_size, "own_floor_tint": ground_tint}
	scan("own_wall", wall)
	scan("own_floor", ground)


func scan(key: String, file: String) -> void:
	look[key] = load(T + file % "diff")
	look[key + "_normal"] = load(T + file % "nor_gl")


## The hall's walls, from this height up.
func hall(file: String, size: float, tint: Color, from: float) -> void:
	scan("hall_scan", file)
	look.merge({"hall_scan_size": size, "hall_scan_tint": tint, "hall_scan_amount": 1.0, "hall_scan_from": from})


func _keep(node: Node, title: String, parent: Node = room) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = room


## x and z are the middle of the thing, y is what it stands on, tilt leans it about its own x and z.
func put(file: String, x: float, z: float, yaw := 0.0, y := 0.0, size := 1.0, tilt := Vector2.ZERO) -> void:
	var thing: Node3D = load(file).instantiate()
	_keep(thing, file.get_file().get_basename().trim_suffix("_1k").to_pascal_case())
	thing.basis = Basis(Vector3.UP, deg_to_rad(yaw)) * Basis.from_euler(Vector3(deg_to_rad(tilt.x), 0, deg_to_rad(tilt.y))) * Basis.from_scale(Vector3.ONE * size)
	var low := Vector3.INF
	var high := -Vector3.INF
	for part: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		for point in part.mesh.get_faces():
			low = low.min(part.global_transform * point)
			high = high.max(part.global_transform * point)
	var middle := (low + high) / 2.0
	var box := high - low
	thing.position = Vector3(x - middle.x, floor_y + y - low.y, z - middle.z)
	if y == 0.0:
		top = box.y
	if y < 1.8 and box.y >= SOLID and maxf(box.x, box.z) >= SOLID:
		var shape := BoxShape3D.new()
		shape.size = box
		var collision := CollisionShape3D.new()
		collision.shape = shape
		_keep(collision, thing.name, solids)
		collision.position = Vector3(x, floor_y + y + box.y / 2.0, z)


func on(file: String, x: float, z: float, yaw := 0.0, size := 1.0, tilt := Vector2.ZERO) -> void:
	put(file, x, z, yaw, top + 0.001, size, tilt)


func _matt(picture: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = picture
	material.roughness = 0.7
	return material


func flat(material: Material, at: Vector3, yaw: float, size: Vector2, roll := 0.0) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	var sheet := MeshInstance3D.new()
	sheet.mesh = quad
	_keep(sheet, "Picture")
	sheet.position = at
	sheet.rotation = Vector3(0, deg_to_rad(yaw), deg_to_rad(roll))


func board(x: float, y: float, z: float, long: float, yaw: float, roll: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(long, 0.17, 0.028)
	box.material = wood
	var plank := MeshInstance3D.new()
	plank.mesh = box
	_keep(plank, "Board")
	plank.position = Vector3(x, 3 + y, z)
	plank.rotation = Vector3(0, deg_to_rad(yaw), deg_to_rad(roll))




## A table laid for guests who left in the middle of the meal.
func feast() -> void:
	start("Apartments3Story", L4, H4, Vector3(-8.3, 3, -0.7), 180, ROUGH, 2.3, Color(0.50, 0.25, 0.20), 1.0, BOARDS, 2.0, Color(0.72, 0.62, 0.52))
	put(ph("WoodenTable_01"), -8.3, -2.9, 90, 0, 1.4)
	for i in 4:
		for s: float in [-1.0, 1.0]:
			var z := -3.85 + i * 0.64
			var gone: bool = [i, s] in [[1, 1.0], [2, -1.0]]
			on(B + "PlaceSetting.glb", -8.3 + s * 0.25, z, 90 * s + rng.randf_range(-12, 12))
			if not gone: put(CHAIR, -8.3 + s * rng.randf_range(0.68, 0.80), z, -90 * s + rng.randf_range(-20, 20), 0.001, 0.82)
	put(CHAIR, -10.75, -5.4, 70, 0.001, 0.82, Vector2(-90, 0))
	put(CHAIR, -6.85, -0.7, 200, 0.001, 0.82, Vector2(-90, 0))
	on(RAKIJA, -8.28, -3.5, 30)
	on(RAKIJA, -8.12, -2.35, 100, 1.0, Vector2(90, 0))
	on(D + "brass_candleholders_1k.glb", -8.3, -2.8, 90, 0.8)
	on(ph("ceramic_pot"), -8.3, -3.7, 20, 0.6)
	on(ph("wooden_bowl_02"), -8.25, -2.0)
	put(D + "painted_wooden_cabinet_1k.glb", -10.85, -0.8, 90)
	on(ph("ceramic_vase_01"), -10.85, -1.0)
	put(D + "painted_wooden_sofa_1k.glb", -6.8, -3.4, -90)
	hall(ROUGH, 2.4, Color(0.66, 0.58, 0.44), 1.42)
	for i in 4: put(CHAIR, -10.8 + i * 0.6, -7.65, 180 + rng.randf_range(-9, 9), 0, 0.8)
	floor_y = 0.066
	put(D + "painted_wooden_cabinet_1k.glb", 1.15, -5.3, -90)
	on(ph("metal_jug"), 1.15, -5.4)

## Everything pushed to the walls, a ring danced into the boards, mirrors so she can watch herself.
func dance() -> void:
	start("Apartments5Story2", L3, H3, Vector3(-4.4, 3, -2.7), 200, PLASTER, 2.6, Color(0.95, 1.0, 0.92), 1.0, OLD, 2.2, Color(1.25, 1.12, 0.98))
	look["ring"] = Vector3(-4.4, -2.7, 1.45)
	look["ring_color"] = Vector3(0.62, 0.50, 0.36)
	put(H + "sofa_03.glb", -6.6, -1.5, 90, 0, 0.85)
	put(CHAIR, -6.55, -1.9, 160, 0.42, 0.8, Vector2(180, 8))
	put(ph("wooden_stool_01"), -6.6, -0.9, 0, 0.45, 1.0, Vector2(180, 0))
	put(B + "ClothingCabinet.glb", -6.75, -3.9, 90)
	put(BED, -2.0, -1.2, 0, 0, 0.9, Vector2(0, 78))
	put(ph("WoodenTable_03"), -2.0, -3.4, -90)
	on(ph("wooden_crate_01"), -2.0, -3.6, 80, 0.8)
	on(TV, -2.0, -3.0, -70)
	put(H + "gallinera_chair.glb", -2.1, -4.6, -60)
	for i in 3: put(MIRROR, -5.7 + i * 1.3, -0.4, 170 + i * 10, 0, 2.4, Vector2(-7, 0))
	hall(PLASTER, 2.6, Color(0.72, 0.70, 0.62), 0.0)
	put(H + "steel_frame_shelves_03.glb", -6.0, -7.68, 0, 0, 0.8)
	put(H + "industrial_storage_cart.glb", -6.6, -6.7, 90, 0, 0.8)
	floor_y = 0.066
	put(ph("wooden_bookshelf_worn"), 1.2, -5.2, -90)

## Someone who never stopped watching the street.
func lookout() -> void:
	start("3_Story", Vector3(-1.6, 2.9, -6.15), Vector3(1.6, 6.1, 0.1), Vector3(0.95, 3, -5.0), -90, PLANKS, 2.0, Color(0.62, 0.66, 0.60), 1.0, BOARDS, 1.8, Color(0.55, 0.50, 0.44))
	put(B + "RockingChair.glb", -0.15, -1.1, 0)
	put(ph("wooden_stool_01"), 0.8, -0.8)
	on(ph("vintage_oil_lamp"), 0.8, -0.8, 0, 0.6)
	put(BED, 0.95, -2.9, 0, 0, 0.85)
	put(ph("wooden_crate_01"), -1.1, -4.3, 90, 0, 0.8)
	on(ph("ceramic_pot"), -1.1, -4.15, 0, 0.6)
	on(B + "PlaceSetting.glb", -1.05, -4.5, 80)
	put(BUCKET, -1.15, -0.5)
	var photos: Array[Material] = []
	for i in 8:
		photos.append(_matt(load(OUT + "photo%d.jpg" % i)))
	for i in 34:
		var side: float = 1.0 if i % 2 else -1.0
		flat(photos[i % 8], Vector3(side * (1.36 - 0.002 * (i % 5)), 3 + rng.randf_range(1.15, 2.15), [-3.05, -2.75, -2.62, -3.3][i % 4] + rng.randf_range(-0.22, 0.22)), -90.0 * side, Vector2(0.24, 0.171), rng.randf_range(-14, 14))
	hall(PLANKS, 2.0, Color(0.55, 0.60, 0.55), -1.0)
	floor_y = 0.066
	put(C + "Tyre.glb", 1.0, -5.6)
	put(BUCKET, 1.1, -4.6)
	put(ph("wooden_crate_01"), 1.1, -3.6, 85)
	on(ph("wooden_crate_01"), 1.1, -3.65, 95, 0.85)

## Rows of seats, none alike, all turned to the gramophone. A flower on every one.
func concert() -> void:
	start("Apartments3Story2", L4, H4, Vector3(-10.6, 3, -2.4), 90, ROUGH, 2.2, Color(0.44, 0.49, 0.53), 1.0, OLD, 2.4, Color(1.0, 0.85, 0.7))
	var seats := [[CHAIR, 0.82, 0.44], [H + "gallinera_chair.glb", 1.0, 0.45], [ph("wooden_stool_01"), 1.0, 0.45], [CHAIR, 0.82, 0.44], [B + "RockingChair.glb", 1.0, 0.45]]
	for r in 3:
		for i in 4:
			var s: Array = seats[(r * 3 + i * 2) % 5]
			var x := -9.0 + r * 0.98
			var z := -0.75 - i * 0.98
			if r == 1 and i == 2:
				put(CHAIR, x, z, 40, 0, 0.82, Vector2(-90, 0))
				continue
			put(s[0], x, z, -90 + rng.randf_range(-7, 7), 0, s[1])
			put(FLOWER, x - 0.05, z, rng.randf_range(0, 360), s[2] + 0.02, 0.8, Vector2(90, 0))
	hall(ROUGH, 2.2, Color(0.50, 0.55, 0.58), 0.0)
	put(D + "painted_wooden_sofa_1k.glb", -10.75, -7.0, 90, 0, 0.75)
	put(ph("ceramic_vase_01"), -10.9, -6.2)
	floor_y = 0.066
	put(H + "gallinera_chair.glb", 1.1, -4.4, -90)
	put(H + "gallinera_chair.glb", 1.1, -3.6, -90)
	put(FLOWER, 1.0, -4.0, 20, 0.0, 1.0, Vector2(90, 0))

## A child's room. The ducks have come up the stairs and are going to the music.
func child() -> void:
	start("Apartments5Story", L3, H3, Vector3(-2.3, 3, -1.6), -90, ROUGH, 2.2, Color(1, 1, 1), 0.0, BOARDS, 2.0, Color(0.95, 0.85, 0.72))
	put(BED, -6.65, -1.3, 0, 0, 0.75)
	put(TV, -4.9, -0.5, 180)
	put(ph("wooden_crate_01"), -5.3, -2.9, 20, 0, 1.0)
	on(B + "PlaceSetting.glb", -5.45, -2.9, 90, 0.7)
	on(B + "PlaceSetting.glb", -5.1, -2.85, -80, 0.7)
	put(ph("wooden_stool_01"), -5.9, -3.3, 0, 0, 0.7)
	on(A + "rubber_duck_toy.glb", -5.9, -3.3, 60, 1.2)
	put(ph("wooden_stool_01"), -4.7, -2.5, 0, 0, 0.7)
	put(BOX, -6.65, -4.6, 6, 0, 0.75)
	on(BOX, -6.65, -4.6, 21, 0.55)
	put(BOX, -6.7, -3.8, -8, 0, 0.6)
	put(BOX, -5.9, -5.0, 30, 0, 0.5)
	for i in 9:
		var t := i / 8.0
		put(A + "rubber_duck_toy.glb", lerpf(-4.0, -2.75, t) + sin(t * 5.0) * 0.12, lerpf(-5.4, -2.2, t), 25, 0.0, 0.62)
	hall(ROUGH, 2.2, Color(0.68, 0.60, 0.43), 1.42)
	for i in 6: put(A + "rubber_duck_toy.glb", -1.6 - i * 0.42, -6.5 + sin(i * 1.4) * 0.07, -90, 0.0, 0.62)
	put(BOX, -6.6, -7.3, 10, 0, 0.8)
	on(BOX, -6.6, -7.3, 32, 0.5)
	put(BOX, -5.8, -7.55, 40, 0, 0.5)
	floor_y = 0.066
	put(BOX, 1.1, -5.2, 12, 0, 0.6)
	put(A + "rubber_duck_toy.glb", 0.95, -2.2, 160, 0.0, 0.62)
	put(A + "rubber_duck_toy.glb", 0.9, -3.4, 170, 0.0, 0.62)

## Someone shut in: windows boarded over, furniture dragged against the door.
func barricade() -> void:
	start("2_Story_Double2", Vector3(-3.05, 2.9, -6.15), Vector3(0.05, 6.1, 0.1), Vector3(-0.55, 3, -0.75), 180, PLASTER, 2.3, Color(0.75, 0.66, 0.52), 1.0, OLD, 2.0, Color(0.95, 0.85, 0.75))
	for i in 5: board(-1.5, 0.75 + i * 0.36, -0.26, 2.5, 0, rng.randf_range(-7, 7))
	put(ph("wooden_bookshelf_worn"), -2.68, -5.0, 90)
	put(ph("WoodenTable_03"), -0.45, -4.9, 90, 0, 1.0, Vector2(-90, 0))
	put(D + "painted_wooden_cabinet_1k.glb", -0.4, -3.6, -90)
	on(CHAIR, -0.4, -3.6, 30, 0.8, Vector2(180, 0))
	put(BED, -2.45, -2.1, 0, 0, 0.85)
	put(BUCKET, -2.6, -0.5)
	put(ph("metal_jug"), -2.2, -0.45)
	put(ph("metal_jug"), -1.95, -0.6, 40)
	put(ph("wooden_crate_01"), -2.65, -3.6, 90, 0, 0.85)
	on(B + "PlaceSetting.glb", -2.65, -3.6, 70)
	hall(ROUGH, 2.3, Color(0.55, 0.57, 0.54), 1.42)
	floor_y = 0.066
	put(ph("wooden_bookshelf_worn"), -2.5, -3.2, 90, 0, 1.0)
	put(D + "painted_wooden_cabinet_1k.glb", -2.5, -4.6, 80)
	on(CHAIR, -2.5, -4.6, 0, 0.8, Vector2(180, 0))
	put(ph("WoodenTable_03"), -2.4, -1.9, 60, 0, 1.0, Vector2(-90, 0))

## He mended televisions. They all face one chair.
func repairman() -> void:
	start("Apartments5Story5", L3, H3, Vector3(-4.4, 3, -0.7), 180, PLANKS, 2.0, Color(0.72, 0.58, 0.42), 1.0, OLD, 2.2, Color(0.8, 0.75, 0.7))
	for r in 4:
		for i in (3 if r > 2 else 6): put(TV, -6.8 + rng.randf_range(-0.05, 0.05), -4.6 + i * 0.68 + (r % 2) * 0.06, 90 + rng.randf_range(-7, 7), r * 0.462)
	put(A + "mid_century_lounge_chair.glb", -4.9, -2.9, -90)
	put(ph("WoodenTable_03"), -2.0, -1.9, -90, 0, 1.1)
	on(TV, -2.0, -2.2, -60)
	on(ph("vintage_oil_lamp"), -2.0, -1.5, 0, 0.6)
	put(ph("wooden_stool_01"), -2.8, -1.8)
	put(H + "steel_frame_shelves_03.glb", -1.95, -3.95, -90, 0, 0.75)
	put(TV, -2.0, -3.6, -90, 0.36, 0.8)
	put(BOX, -2.1, -5.2, 10, 0, 0.5)
	hall(PLANKS, 2.0, Color(0.72, 0.62, 0.50), -1.0)
	for i in 5: put(TV, -6.8 + (i % 3) * 0.66, -7.65, rng.randf_range(-12, 12), (i / 3) * 0.462)
	floor_y = 0.066
	put(H + "industrial_storage_cart.glb", 1.05, -4.9, 90, 0, 0.8)
	put(TV, 1.1, -3.4, -80)
	put(TV, 1.1, -2.7, -100)

## Shelves to the ceiling. You find the gramophone at the end of an aisle.
func library() -> void:
	start("Apartments3Story3", L4, H4, Vector3(-9.95, 3, -0.65), 180, PLASTER, 2.4, Color(0.58, 0.62, 0.52), 1.0, BOARDS, 2.0, Color(0.50, 0.40, 0.32))
	for i in 3: put(ph("wooden_bookshelf_worn"), -10.9, -1.0 - i * 1.42, 90)
	for i in 2: put(ph("wooden_bookshelf_worn"), -8.75, -1.0 - i * 1.42, -90)
	for i in 2: put(ph("wooden_bookshelf_worn"), -6.68, -1.7 - i * 1.42, -90)
	for c: Array in [[-10.86, -1.0, 90], [-10.86, -2.42, 90], [-10.86, -3.84, 90], [-8.79, -1.0, -90], [-8.79, -2.42, -90], [-6.72, -1.7, -90], [-6.72, -3.12, -90]]:
		for k in 5:
			for h: float in [-0.29, 0.29]:
				if rng.randf() < 0.42: put(BOOKS, c[0], c[1] + h, c[2] + rng.randf_range(-4, 4), 0.13 + k * 0.317)
	put(H + "gallinera_chair.glb", -7.5, -0.6, 200)
	put(ph("wooden_stool_01"), -6.8, -0.6)
	on(ph("vintage_oil_lamp"), -6.8, -0.6, 0, 0.6)
	put(BOOKS, -7.2, -4.7, 40)
	hall(PLASTER, 2.4, Color(0.50, 0.42, 0.34), 1.42)
	put(ph("wooden_bookshelf_worn"), -10.4, -7.62, 180)
	put(ph("wooden_bookshelf_worn"), -5.0, -7.65, 180, 0, 0.98)
	floor_y = 0.066
	put(ph("wooden_bookshelf_worn"), 1.15, -4.8, -90)
	put(ph("wooden_bookshelf_worn"), 1.15, -3.3, -90)

## Rakija was made here, and drunk here.
func still() -> void:
	start("2_Story_Double", Vector3(-3.05, 2.9, -6.15), Vector3(0.05, 6.1, 0.1), Vector3(-2.3, 3, -0.8), 180, "walls/coral_fort_wall_02_%s_1k.jpg", 2.2, Color(0.70, 0.62, 0.50), 1.0, OLD, 2.0, Color(0.7, 0.6, 0.5))
	for i in 3: put(BARREL, -0.5, -0.7 - i * 0.92, i * 50)
	on(BARREL, -0.5, -1.15, 0, 0.8)
	put(ph("WoodenTable_03"), -2.6, -3.3, 90)
	for i in 8: on(RAKIJA, -2.72 + (i % 2) * 0.2, -3.8 + i * 0.13, i * 40)
	put(ph("ceramic_pot"), -2.6, -4.6, 30, 0, 1.2)
	put(BUCKET, -0.45, -3.7)
	put(BUCKET, -0.5, -4.2, 0, 0, 0.9, Vector2(88, 0))
	put(ph("wooden_stool_01"), -2.05, -4.0)
	put(RAKIJA, -1.7, -2.5, 60, 0.0, 1.0, Vector2(90, 0))
	put(RAKIJA, -1.1, -4.9, 10, 0.0, 1.0, Vector2(90, 0))
	hall("walls/coral_fort_wall_02_%s_1k.jpg", 2.2, Color(0.75, 0.66, 0.54), 0.0)
	floor_y = 0.066
	put(BARREL, -2.4, -2.0)
	put(BARREL, -2.4, -3.0, 40)
	put(BARREL, -2.45, -4.0, 80)
	put(ph("wooden_crate_01"), -2.5, -5.0, 90)
	on(RAKIJA, -2.5, -4.9)
	on(RAKIJA, -2.45, -5.1, 50)

## She was to be married from this room.
func bride() -> void:
	start("Apartments5Story4", L3, H3, Vector3(-2.4, 3, -0.8), 180, ROUGH, 2.4, Color(0.62, 0.49, 0.47), 1.0, BOARDS, 2.2, Color(0.62, 0.50, 0.42))
	put(H + "GothicBed_01.glb", -6.1, -2.5, 90)
	put(MIRROR, -4.6, -0.4, 180, 0, 2.6, Vector2(-7, 0))
	put(H + "gallinera_chair.glb", -4.6, -1.5, 0)
	put(B + "ClothingCabinet.glb", -2.05, -3.3, -90)
	put(ph("wooden_stool_01"), -6.8, -0.9)
	on(D + "brass_candleholders_1k.glb", -6.8, -0.9, 0, 0.4)
	put(ph("wooden_stool_01"), -6.8, -4.2)
	on(ph("ceramic_vase_01"), -6.8, -4.2)
	for i in 5: put(FLOWER, -6.8 + rng.randf_range(-0.04, 0.04), -4.2 + rng.randf_range(-0.04, 0.04), i * 70, 0.68, 0.9, Vector2(8, 6))
	for i in 16: put(FLOWER, lerpf(-4.3, -5.4, i / 15.0) + rng.randf_range(-0.25, 0.25), lerpf(-5.5, -3.8, i / 15.0), rng.randf_range(0, 360), 0.0, 0.9, Vector2(90, 0))
	hall(ROUGH, 2.4, Color(0.62, 0.53, 0.50), 0.0)
	for i in 14: put(FLOWER, -1.4 - i * 0.22, -7.0 + rng.randf_range(-0.3, 0.3), rng.randf_range(0, 360), 0.0, 0.9, Vector2(90, 0))
	put(H + "gothic_coffee_table.glb", -6.4, -7.1, 0, 0, 0.8)
	on(D + "brass_candleholders_1k.glb", -6.4, -7.1, 0, 0.8)
	floor_y = 0.066
	put(MIRROR, 1.25, -4.6, -90, 0, 2.4, Vector2(-7, 0))
	put(FLOWER, 0.9, -4.6, 20, 0.0, 1.0, Vector2(90, 0))

## Everything packed and gone but the gramophone, which nobody would carry.
func mover() -> void:
	start("CornerApartments", L4, H4, Vector3(-8.8, 3, -2.3), 180, ROUGH, 2.4, Color(0.62, 0.58, 0.47), 1.0, BOARDS, 2.2, Color(0.85, 0.75, 0.62))
	# Pale patches where the pictures hung.
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color(0.80, 0.75, 0.62, 0.14)
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for patch: Array in [[1.75, -1.6, 0.7, 0.9], [1.7, -2.7, 0.5, 0.65], [1.75, -4.1, 0.9, 0.6]]:
		flat(pale, Vector3(-6.41, 3 + patch[0], patch[1]), -90, Vector2(patch[2], patch[3]))
	put(BOX, -10.7, -4.9, 5, 0, 0.7)
	on(BOX, -10.7, -4.9, 20, 0.55)
	put(BOX, -10.0, -5.3, -12, 0, 0.55)
	put(BOX, -10.75, -4.1, 0, 0, 0.6)
	put(C + "PhotoFrame.glb", -7.0, -3.2, 30, 0.0, 1.0, Vector2(-80, 0))
	put(CHAIR, -10.8, -0.7, 130, 0, 0.82)
	hall(ROUGH, 2.4, Color(0.66, 0.62, 0.52), 1.42)
	put(H + "sofa_03.glb", -10.4, -7.45, 180, 0, 0.55, Vector2(0, 0))
	put(BOX, -5.9, -7.6, 7, 0, 0.6)
	on(BOX, -5.9, -7.6, 30, 0.5)
	put(BOX, -5.1, -7.6, -9, 0, 0.6)
	put(BED, -3.4, -7.8, 90, 0, 0.8, Vector2(0, 80))
	floor_y = 0.066
	put(BOX, 1.1, -5.2, 7, 0, 0.7)
	on(BOX, 1.1, -5.2, 30, 0.6)
	put(BOX, 1.1, -4.3, -9, 0, 0.6)
	put(ph("WoodenTable_03"), 1.2, -3.2, 90)

## Herbs, and a ring of salt round the gramophone. It did not hold.
func healer() -> void:
	start("Apartments5Story3", L3, H3, Vector3(-4.4, 3, -2.6), 160, PLASTER, 2.4, Color(0.66, 0.67, 0.54), 1.0, OLD, 2.2, Color(0.85, 0.75, 0.62))
	look["ring"] = Vector3(-4.4, -2.6, 1.15)
	look["ring_color"] = Vector3(0.62, 0.61, 0.58)
	put(B + "PotionShelf.glb", -6.9, -2.0, 90)
	put(ph("WoodenTable_03"), -2.0, -2.4, -90)
	on(ph("ceramic_pot"), -2.0, -2.7, 0, 0.7)
	on(B + "SaltJar.glb", -2.0, -2.1)
	on(ph("wooden_bowl_02"), -1.9, -1.9)
	put(ph("wicker_basket_02"), -6.7, -4.0, 40, 0, 1.4)
	put(ph("wicker_basket_02"), -6.6, -4.6, 100, 0, 1.2)
	for i in 4:
		put(B + "DriedHerbs.glb", -5.9 + i * 1.0, -4.3 + (i % 2) * 0.5, 8 * i, 2.33, 1.5)
		put(B + "DriedHerbs.glb", -5.6 + i * 0.9, -0.55, 4 * i, 2.35, 1.4)
	for i in 4: put(B + "SaltJar.glb", -4.4 + 1.6 * cos(i * PI / 2 + 0.8), -2.6 + 1.6 * sin(i * PI / 2 + 0.8), i * 40)
	hall(PLASTER, 2.4, Color(0.62, 0.64, 0.48), 1.42)
	for i in 5: put(B + "DriedHerbs.glb", -6.6 + i * 1.1, -7.0, 90, 2.38, 1.4)
	put(B + "SaltJar.glb", -3.4, -6.2)
	put(B + "SaltJar.glb", -5.4, -6.2)
	floor_y = 0.066
	put(BUCKET, 1.2, -5.4)
	put(ph("wicker_basket_02"), 1.2, -4.6, 20, 0, 1.5)
	put(ph("wicker_basket_02"), 1.2, -4.0, 80, 0, 1.3)
