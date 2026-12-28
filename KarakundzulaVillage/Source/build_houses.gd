extends SceneTree
## Makes the houses you can enter: shell, door, fire and furniture, one scene each in KarakundzulaVillage/Houses.
## godot --headless --path . -s res://KarakundzulaVillage/Source/build_houses.gd
## Run build_village_models.py and import first. build_village.gd puts the scenes in the village.
## Places are in the house's own metres: x right, z towards the front door, y up from the floor.

const HOME := "res://KarakundzulaVillage/"
const PH := "res://Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/"
const BOUGHT := {  # models the game already had
	"cabinet": "res://Models/DrekavacCamp/painted_wooden_cabinet_1k.glb",
	"shelf": PH + "wooden_bookshelf_worn/wooden_bookshelf_worn_1k.gltf",
	"chair": PH + "painted_wooden_chair_02/painted_wooden_chair_02_1k.gltf",
	"stool": PH + "wooden_stool_01/wooden_stool_01_1k.gltf",
	"bowl": PH + "wooden_bowl_02/wooden_bowl_02_1k.gltf",
	"pot": PH + "ceramic_pot/ceramic_pot_1k.gltf",
	"can": PH + "metal_jug/metal_jug_1k.gltf",
	"basket": PH + "wicker_basket_02/wicker_basket_02_1k.gltf",
	"chest": PH + "wooden_crate_01/wooden_crate_01_1k.gltf",
	"barrel": "res://Models/polyhaven/wine_barrel_01/wine_barrel_01_1k.gltf",
	"bucket": "res://Models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf",
	"rakija": "res://Models/QuestItems/RakijaBottle.glb",
	"rocker": "res://Models/BabaRoga/Props/RockingChair.glb",
	"herbs": "res://Models/BabaRoga/Props/DriedHerbs.glb",
	"candle": "res://Models/BabaRoga/Props/CandleHolder.glb",
}
const SOLID := ["cabinet", "shelf", "chair", "stool", "chest", "barrel", "rocker"]
const NO_SHADOW := ["bowl", "straw", "loaf", "plate_full", "plate_empty", "herbs", "candle", "photo", "basket", "rakija"]
const SEEN_FROM := 24.0  # through an open door or not at all
const TABLE := 0.76

## [thing, x, z, turn, height, scale]. Cabins are written for cabin_a; cabin_b is the same room mirrored.
const SUPPER := [["loaf", 0, 0], ["candle", -0.42, 0.08], ["rakija", 0.33, 0.06], ["pot", 0.62, -0.05, 20, 0, 0.5],
	["plate_full", -0.62, 0.27], ["plate_full", 0.0, 0.28], ["plate_full", 0.62, 0.28], ["plate_full", -0.6, -0.27], ["plate_full", 0.02, -0.28]]
const ROOMS := {
	# Supper is served and nobody has touched it.
	"house_1": ["cabin_a", [-2.35, -1.0, 90], SUPPER, [
		["bench", -3.02, -1.0, 90], ["bench", -1.66, -1.0, 90], ["straw", -2.3, -0.9, 80], ["cabinet", -3.1, 2.5, 180], ["basket", -3.25, 2.45, 200, 1.18],
		["chest", -1.1, -2.6, 0], ["bucket", -0.45, -2.5, 30], ["can", -3.5, 1.3, 0, 0, 1.5], ["herbs", -1.2, -2.72, 0, 2.2, 1.6],
		["bed", 3.15, -1.8, 0], ["cot", 3.33, 0.9, 0], ["chest", 2.0, -2.62, 0], ["candle", 2.0, -2.62, 30, 0.36], ["stool", 2.1, 2.5, 20]]],
	# One big table for the whole family, and beds upstairs.
	"house_2": ["stone_open", [0.75, -1.35, 0], SUPPER, [
		["bench", 0.75, -2.02, 0], ["bench", 0.8, -0.66, 0], ["straw", 0.7, -1.3, 5], ["shelf", -1.3, -2.52, 0], ["pot", -1.55, -2.5, 30, 1.02, 0.5], ["bowl", -1.0, -2.5, 0, 1.02, 1.5], ["bowl", -1.05, -2.5, 60, 0.68, 1.4],
		["barrel", 3.15, 2.3, 0], ["barrel", 3.15, 1.45, 70], ["bucket", 2.3, 2.45, 0], ["rocker", -1.9, 0.9, -130], ["chest", -3.2, 1.9, 90], ["basket", -3.2, 1.9, 40, 0.36], ["herbs", -3.0, 2.72, 180, 1.9, 1.6]]],
	# They got up in the middle of it.
	"house_3": ["cabin_a", [-2.35, -1.0, 84], [["loaf", 0.1, 0.05], ["candle", -0.5, 0.1], ["plate_full", -0.55, -0.25], ["plate_empty", 0.5, 0.26], ["bowl", 0.65, -0.2, 40, 0, 1.5], ["pot", 0.2, -0.22, 0, 0, 0.5]], [
		["bench", -3.05, -1.0, 90], ["bench", -1.5, -0.75, 108, 0.17, 1.0, 90], ["plate_full", -1.25, 0.55, 0], ["straw", -2.1, -0.6, 70], ["cabinet", -3.1, 2.5, 180], ["rakija", -2.9, 2.5, 0, 1.18],
		["chair", -0.6, 0.55, 150], ["chest", -1.1, -2.6, 4], ["bucket", -0.4, -2.45, 0], ["herbs", -1.2, -2.72, 0, 2.2, 1.6],
		["bed_messy", 3.15, -1.8, 0], ["bed_messy", 3.12, 1.35, 0], ["chest", 2.0, -2.62, 0], ["candle", 1.8, -2.62, 0, 0.36]]],
	# An old couple's house: two places at the table.
	"house_4": ["cabin_a", [-2.7, -1.9, 0], [["loaf", 0, 0.05], ["candle", -0.3, -0.1], ["plate_full", -0.55, 0.2], ["plate_full", 0.5, 0.2], ["rakija", 0.2, -0.15], ["bowl", 0.7, -0.15, 0, 0, 1.6]], [
		["chair", -3.1, -1.05, 175], ["chair", -2.15, -1.05, 190], ["straw", -2.4, -1.3, 0], ["rocker", -1.75, 0.55, 120], ["cabinet", -3.45, 0.9, 90], ["pot", -3.45, 0.9, 80, 1.18, 0.6],
		["barrel", -3.3, 2.4, 0], ["bucket", -0.5, -2.5, 0], ["can", -2.65, 2.5, 0, 0, 1.5], ["herbs", -2.6, -2.72, 0, 2.2, 1.6],
		["bed", 3.15, -1.8, 0], ["shelf", 3.4, 1.6, -90], ["basket", 3.4, 1.4, 0, 0.68], ["chest", 2.0, -2.62, 0], ["candle", 1.8, -2.62, 0, 0.36]]],
	# The Christmas table, see _christmas_table(). Nothing that burns stands near the fourth chair.
	"house_5": ["stone_open", [0.5, -0.45, 90], [["loaf", 0, 0]], [
		["chair", -0.32, -0.45, 90], ["chair", 1.32, -0.85, -90], ["chair", 1.32, 0.05, -90], ["photo", 0.5, -2.79, 0, 1.86, 1.3],
		["wall_shelf", -0.42, -2.79, 0, 1.55], ["candle", -0.42, -2.69, 0, 1.58], ["wall_shelf", 1.42, -2.79, 0, 1.55], ["candle", 1.42, -2.69, 90, 1.58],
		["plate_empty", 0.5, -1.02, 0, 0.76], ["plate_empty", 0.24, -0.45, 0, 0.76], ["plate_empty", 0.76, -0.75, 0, 0.76], ["plate_empty", 0.76, 0.05, 0, 0.76],
		["shelf", 3.28, 1.5, -90], ["basket", 3.28, 1.3, 0, 0.68], ["can", 3.28, 1.75, 0, 0.34], ["barrel", -3.15, 2.3, 0], ["bucket", -2.5, 2.45, 0], ["chest", -3.2, 1.35, 90]]],
	# The cradle is empty.
	"house_6": ["cabin_b", [-2.35, -1.0, 92], SUPPER, [
		["bench", -3.02, -1.0, 90], ["bench", -1.62, -1.05, 93], ["straw", -2.3, -0.9, 80], ["cabinet", -3.1, 2.5, 180], ["can", -3.4, 2.5, 0, 1.18, 1.2], ["rocker", -2.4, 1.1, 150],
		["chest", -1.1, -2.6, 0], ["bucket", -0.45, -2.5, 30], ["herbs", -1.2, -2.72, 0, 2.2, 1.6],
		["bed_messy", 3.15, -1.8, 0], ["cot", 3.33, 0.6, 0], ["stool", 2.95, 2.3, 0], ["chest", 2.0, -2.62, 0], ["candle", 1.8, -2.62, 0, 0.36]]],
}

## The outside of each house. A room fits any shell of its kind: cabin_a, cabin_b or stone.
const SHELLS := {"house_1": "cabin_a_open", "house_2": "stone_open", "house_3": "cabin_white_open", "house_4": "cabin_porch_open", "house_5": "stone_family_open", "house_6": "cabin_b_open"}

## What the family left in other houses, each by the candle in the bedroom: house, thing, x, z, turn, height.
const LEFT_BEHIND := {
	"house_4": [&"family_pipe", 2.24, -2.5, 25, 0.36],
	"house_6": [&"red_scarf", 2.16, -2.55, 12, 0.36],
	"house_3": [&"wooden_horse", 1.75, -2.05, 160, 0.0],
}
## thing: name for the player, model, size
const THINGS := {
	&"family_pipe": ["Pipe", "pipe", 1.0], &"red_scarf": ["Red scarf", "scarf", 1.0],
	&"wooden_horse": ["Wooden horse", "wooden_horse", 1.0], &"church_bell": ["Bell", "hand_bell", 1.0],
}

var house: StaticBody3D
var mats := {}
var meshes := {}


func _initialize() -> void:
	var boxes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "Source/collision.json"))
	for key in ["logs", "boards", "stone", "plaster", "blue", "green", "red", "shingles", "hay", "iron", "glass", "snow", "lit"]:
		mats[key] = load(HOME + "Materials/%s.tres" % key)
	_new_materials()
	DirAccess.make_dir_recursive_absolute(HOME + "Houses/Furniture")
	for kind in ["church", "cabin_a_open", "cabin_white_open", "cabin_porch_open", "cabin_b_open", "stone_open", "stone_family_open", "door_leaf", "table", "bench", "bed", "bed_messy", "cot", "loaf", "photo", "wall_shelf", "pipe", "scarf", "wooden_horse", "hand_bell", "plate_full", "plate_empty", "fire", "straw"]:
		var scene: Node = load(HOME + "Models/%s.glb" % kind).instantiate()
		var mesh: ArrayMesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh.duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, mats[mesh.surface_get_material(i).resource_name.get_slice(".", 0).to_lower()])
		ResourceSaver.save(mesh, HOME + "Models/%s.res" % kind)
		mesh.take_over_path(HOME + "Models/%s.res" % kind)
		meshes[kind] = mesh
		scene.free()
	for thing: StringName in THINGS:
		_thing_scene(thing)
	for title: String in ROOMS:
		_build(title, boxes)
	_church(boxes)
	quit()


func _new_materials() -> void:
	for row: Array in [["cloth", "cloth/poly_wool_herringbone", Color(1.0, 0.92, 0.8)], ["scarf", "cloth/poly_wool_herringbone", Color(1.0, 0.07, 0.05)], ["linen", "cloth/rough_linen", Color(0.95, 0.9, 0.8)], ["bread", "walls/white_rough_plaster", Color(0.80, 0.60, 0.36)], ["toy", "wood/old_planks_02", Color(1.5, 1.05, 0.62)]]:
		var m := StandardMaterial3D.new()
		m.resource_name = row[0].capitalize()
		m.albedo_texture = load("res://Textures/%s_diff_1k.jpg" % row[1])
		m.albedo_color = row[2]
		m.vertex_color_use_as_albedo = true
		m.normal_enabled = true
		m.normal_texture = load("res://Textures/%s_nor_gl_1k.jpg" % row[1])
		m.roughness_texture = load("res://Textures/%s_arm_1k.jpg" % row[1])
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic_specular = 0.2
		_keep(row[0], m)
	var lime: StandardMaterial3D = mats.plaster.duplicate()  # the plaster outside, but whole: people whitewash their hearth every autumn
	lime.albedo_texture = null
	lime.albedo_color = Color(0.86, 0.82, 0.74)
	lime.resource_name = "Limewash"
	_keep("limewash", lime)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.52, 0.24)
	brass.metallic = 1.0
	brass.roughness = 0.34
	brass.vertex_color_use_as_albedo = true
	_keep("brass", brass)
	var coals := ShaderMaterial.new()
	coals.shader = load(HOME + "embers.gdshader")
	_keep("embers", coals)
	var burning := ShaderMaterial.new()
	burning.shader = load(HOME + "hearth_flames.gdshader")
	burning.set_shader_parameter(&"frames", load(HOME + "hearth_flames.png"))
	_keep("hearth_flames", burning)


func _keep(key: String, m: Material) -> void:
	ResourceSaver.save(m, HOME + "Materials/%s.tres" % key)
	m.take_over_path(HOME + "Materials/%s.tres" % key)
	mats[key] = m


func _add(parent: Node, child: Node, label: String) -> Node:
	child.name = label
	parent.add_child(child, true)
	child.owner = house
	return child


func _shapes(parent: Node, boxes: Array, where := Transform3D.IDENTITY) -> void:
	for b: Array in boxes:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(b[3], b[4], b[5])
		shape.shape = box
		shape.transform = where * Transform3D(Basis.IDENTITY, Vector3(b[0], b[1], b[2]))
		_add(parent, shape, "Shape")


func _build(title: String, boxes: Dictionary) -> void:
	var plan: Array = ROOMS[title]
	var kind: String = plan[0].trim_suffix("_open")
	var cabin := kind != "stone"
	var flip := kind == "cabin_b"
	var floor_y := 0.765 if cabin else 0.122
	house = StaticBody3D.new()
	house.name = title.to_pascal_case()
	root.add_child(house)
	var shell := MeshInstance3D.new()
	shell.mesh = meshes[SHELLS[title]]
	for i in shell.mesh.get_surface_count():
		if shell.mesh.surface_get_material(i) == mats.glass:
			shell.set_surface_override_material(i, mats.lit)
	_add(house, shell, "Mesh")
	_shapes(house, boxes[SHELLS[title]])
	_door(Vector3((1.0 if flip else -1.0) if cabin else 0.5, 0.76 if cabin else 0.12, 3.0 if cabin else 3.12), flip)

	var room := _add(house, Node3D.new(), "Room")
	var t: Array = plan[1]
	var place := func(x: float, z: float, turn: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, deg_to_rad(-turn if flip else turn)), Vector3(-x if flip else x, floor_y, z))
	var table: Transform3D = place.call(t[0], t[1], t[2])
	_thing(room, "table", table, boxes)
	for item: Array in plan[2]:
		var spin := deg_to_rad(item[3]) if item.size() > 3 else 0.0
		_thing(room, item[0], table * Transform3D(Basis(Vector3.UP, spin), Vector3(item[1], TABLE, item[2])), boxes, item[5] if item.size() > 5 else 1.0)
	for item: Array in plan[3]:
		var where: Transform3D = place.call(item[1], item[2], item[3])
		where.origin.y += item[4] if item.size() > 4 else 0.0
		if item.size() > 6:
			where.basis *= Basis(Vector3.RIGHT, deg_to_rad(item[6]))
		_thing(room, item[0], where, boxes, item[5] if item.size() > 5 else 1.0)

	# The fire, just inside the hearth's opening.
	var hearth: Transform3D
	if cabin:
		hearth = Transform3D(Basis(Vector3.UP, PI / 2 if flip else -PI / 2), Vector3(-0.24 if flip else 0.24, 0.75, -1.0))
	else:
		hearth = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-3.18, 0.12, -0.5))
	_thing(room, "fire", hearth.translated_local(Vector3(0, 0.26, 0.08)), boxes)
	var flames := MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(1.1, 1.4)
	card.center_offset = Vector3(0, 0.7, 0)
	card.material = mats.hearth_flames
	flames.mesh = card
	flames.position = hearth * Vector3(0, 0.3, 0.1)
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames.visibility_range_end = SEEN_FROM
	_add(room, flames, "Flames")
	var glow := OmniLight3D.new()
	glow.set_script(load(HOME + "hearth_light.gd"))
	glow.position = hearth * Vector3(0, 0.72, 0.8)
	glow.light_color = Color(1.0, 0.64, 0.36)
	glow.light_energy = 2.6
	glow.omni_range = 7.5
	glow.omni_attenuation = 1.1
	glow.light_size = 0.12
	glow.shadow_enabled = true
	glow.shadow_blur = 1.6
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 20.0
	glow.distance_fade_shadow = 18.0
	glow.distance_fade_length = 4.0
	_add(room, glow, "Firelight")
	var sound := AudioStreamPlayer3D.new()
	sound.stream = load(HOME + "Houses/hearth_fire.wav")
	sound.autoplay = true
	sound.bus = &"SFX"
	sound.unit_size = 2.0
	sound.max_distance = 14.0
	sound.volume_db = -6.0
	sound.position = flames.position
	_add(room, sound, "FireSound")
	var dry := GPUParticlesCollisionBox3D.new()  # no snow falls in here
	dry.size = Vector3(8.0, 3.2, 6.2) if cabin else Vector3(8.2, 2.8, 6.6)
	dry.position = Vector3(0, floor_y + dry.size.y / 2, 0)
	_add(room, dry, "NoSnow")
	if not cabin:
		var below := GPUParticlesCollisionBox3D.new()  # nor under the balcony
		below.size = Vector3(6.7, 2.7, 1.7)
		below.position = Vector3(0, 1.4, 4.1)
		_add(room, below, "NoSnow")

	if LEFT_BEHIND.has(title):
		var left: Array = LEFT_BEHIND[title]
		var where: Transform3D = place.call(left[1], left[2], left[3])
		where.origin.y += left[4]
		_pickup(room, left[0], where)
	if title == "house_5":
		_christmas_table(floor_y, boxes)

	var scene := PackedScene.new()
	scene.pack(house)
	print("HOUSE ", title, " ", error_string(ResourceSaver.save(scene, HOME + "Houses/%s.tscn" % title)))
	house.free()


## The mesh as a file of its own, so six houses do not each hold a copy.
func _furniture(label: String, mesh: Mesh) -> Mesh:
	if not meshes.has(label):
		var path := HOME + "Houses/Furniture/%s.res" % label
		var copy := mesh.duplicate()
		ResourceSaver.save(copy, path, ResourceSaver.FLAG_COMPRESS)
		copy.take_over_path(path)
		meshes[label] = copy
	return meshes[label]


func _door(at: Vector3, flip: bool) -> void:
	var door := Node3D.new()
	door.set_script(load("res://door.gd"))
	door.position = at + Vector3(0.645 if flip else -0.645, 0, 0)
	door.rotation.y = PI if flip else 0.0  # hinged on the side away from the doorway to the bedroom
	door.opening_clip = load("res://SFX/BabaRogaSFX/door_open.wav")
	door.closing_clip = load("res://SFX/BabaRogaSFX/door_close.wav")
	door.handle_position = Vector3(1.17, 1.0, 0)
	_add(house, door, "Door")
	var sound := AudioStreamPlayer3D.new()
	sound.position = Vector3(0.65, 1, 0)
	_add(door, sound, "MovementSound")
	var pivot := _add(door, Node3D.new(), "Pivot")
	var shown := MeshInstance3D.new()
	shown.mesh = meshes.door_leaf
	_add(pivot, shown, "Leaf")
	var body := _add(pivot, StaticBody3D.new(), "StaticBody3D")
	_shapes(body, [[0.645, 1.05, 0, 1.27, 2.1, 0.1]])


## A thing alone, as it lies on the table and in the player's hand.
func _thing_scene(thing: StringName) -> void:
	var model := Node3D.new()
	model.name = String(thing).to_pascal_case()
	var shown := MeshInstance3D.new()
	shown.name = "Mesh"
	shown.mesh = meshes[THINGS[thing][1]]
	model.add_child(shown)
	shown.owner = model
	var scene := PackedScene.new()
	scene.pack(model)
	ResourceSaver.save(scene, HOME + "Items/%s.tscn" % thing)
	model.free()


func _pickup(parent: Node, thing: StringName, where: Transform3D) -> void:
	var pickup := Area3D.new()
	pickup.set_script(load("res://Items/pickup.gd"))
	pickup.transform = where
	pickup.collision_mask = 0
	pickup.monitoring = false
	pickup.item_id = thing
	pickup.display_name = THINGS[thing][0]
	pickup.add_to_group(&"pickup", true)
	_add(parent, pickup, String(thing).to_pascal_case())
	_add(pickup, load(HOME + "Items/%s.tscn" % thing).instantiate(), "Model")
	_shapes(pickup, [[0, 0.1, 0, 0.34, 0.26, 0.34]])


## The puzzle. Its own forward (-z) is the way to the front door, and so is the forward of the fourth seat.
func _christmas_table(floor_y: float, boxes: Dictionary) -> void:
	var table := Node3D.new()
	table.set_script(load(HOME + "christmas_table.gd"))
	table.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.5, floor_y, -0.45))
	_add(house, table, "ChristmasTable")
	table.door = house.get_node("Door")
	# plate, candle, thing, turn of the thing: father, mother, child, and the fourth
	var places := [[Vector2(0.26, 0), Vector2(0.24, 0.3), Vector3(0.26, 0.785, 0), 100], [Vector2(-0.26, 0.3), Vector2(-0.2, 0.03), Vector3(-0.26, 0.785, 0.3), 80],
		[Vector2(-0.26, -0.5), Vector2(-0.2, -0.78), Vector3(-0.12, TABLE, -0.5), 200], [Vector2(0, 0.57), Vector2(-0.27, 0.75), Vector3(0.27, TABLE, 0.75), 0]]
	for i in 4:
		var p: Array = places[i]
		var area := Area3D.new()
		area.set_script(load(HOME + "table_place.gd"))
		area.collision_layer = 128
		area.collision_mask = 0
		area.monitoring = false
		area.position = Vector3(p[0].x, TABLE, p[0].y)
		_add(table, area, "Place%d" % i)
		_shapes(area, [[0, 0.16, 0, 0.5, 0.42, 0.6]])
		var candle := _add(table, Node3D.new(), "Candle%d" % i)
		candle.position = Vector3(p[1].x, TABLE, p[1].y)
		_thing(candle, "cold_candle", Transform3D(Basis(Vector3.UP, i * 1.9), Vector3.ZERO), boxes)
		_flame(candle, Vector3(0.02, 0.185, 0).rotated(Vector3.UP, i * 1.9), "Flame")
		var thing: Node3D = load(HOME + "Items/%s.tscn" % THINGS.keys()[i]).instantiate()
		thing.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(p[3])), p[2])
		_add(table, thing, "Bell" if i == 3 else "Thing%d" % i)
	var chair := _add(table, AnimatableBody3D.new(), "FourthChair")
	chair.position = Vector3(0, 0, 0.95)
	chair.sync_to_physics = false
	table.chair = chair
	_thing(chair, "chair", Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), boxes, 1.0, chair)
	var seat := _add(table, Marker3D.new(), "Seat")
	seat.position = Vector3(0, 0.46, 1.25)
	var picture := MeshInstance3D.new()
	var paper := QuadMesh.new()
	paper.size = Vector2(1.04, 0.71)
	var print_ := StandardMaterial3D.new()
	print_.albedo_texture = load(HOME + "Photo/family_0.jpg")
	print_.albedo_color = Color(1.5, 1.45, 1.4)
	print_.emission_enabled = true  # a little of its own light, so the clue can be read by candlelight
	print_.emission_texture = print_.albedo_texture
	print_.emission_energy_multiplier = 0.12
	print_.roughness = 0.75
	print_.metallic_specular = 0.25
	paper.material = print_
	picture.mesh = paper
	picture.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.86, 2.34 - 0.024))
	picture.visibility_range_end = SEEN_FROM
	_add(table, picture, "Picture")


## The church: always open, with the bell on a stool straight ahead of the door.
func _church(boxes: Dictionary) -> void:
	house = StaticBody3D.new()
	house.name = "Church"
	root.add_child(house)
	var shell := MeshInstance3D.new()
	shell.mesh = meshes.church
	for i in shell.mesh.get_surface_count():
		if shell.mesh.surface_get_material(i) == mats.glass:
			shell.set_surface_override_material(i, mats.lit)
	_add(house, shell, "Mesh")
	_shapes(house, boxes.church)
	var room := _add(house, Node3D.new(), "Room")
	var at := Vector3(0, 0.72, -3.1)
	_thing(room, "stool", Transform3D(Basis.IDENTITY, at), boxes)
	_thing(room, "candle", Transform3D(Basis.IDENTITY, at + Vector3(-0.09, 0.44, 0.02)), boxes)
	_pickup(room, &"church_bell", Transform3D(Basis(Vector3.UP, 0.5), at + Vector3(0.07, 0.44, 0.0)))
	for side: float in [-1.45, 1.45]:
		for spot: Vector3 in [Vector3(-0.12, 1.06, 0.1), Vector3(0.13, 1.1, 0.02), Vector3(0.0, 1.08, -0.14)]:
			_flame(room, Vector3(side, 0.72, -3.55) + spot, "Flame", false)
	for spot: Vector3 in [Vector3(0, 2.7, -2.6), Vector3(0, 2.9, 2.6)]:
		var glow := OmniLight3D.new()
		glow.set_script(load(HOME + "hearth_light.gd"))
		glow.position = spot
		glow.light_color = Color(1.0, 0.64, 0.36)
		glow.light_energy = 1.8 if spot.z < 0.0 else 0.9
		glow.omni_range = 7.5
		glow.omni_attenuation = 1.1
		glow.shadow_enabled = spot.z < 0.0
		glow.shadow_blur = 1.6
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = 34.0
		glow.distance_fade_shadow = 24.0
		glow.distance_fade_length = 6.0
		_add(room, glow, "Candlelight")
	for part: Array in [[Vector3(5.9, 5.2, 15.4), Vector3(0, 3.3, -1.1)], [Vector3(4.6, 3.6, 2.7), Vector3(0, 2.5, 7.95)]]:
		var dry := GPUParticlesCollisionBox3D.new()  # inside, and under the porch
		dry.size = part[0]
		dry.position = part[1]
		_add(room, dry, "NoSnow")
	var scene := PackedScene.new()
	scene.pack(house)
	print("HOUSE church ", error_string(ResourceSaver.save(scene, HOME + "Houses/church.tscn")))
	house.free()


func _flame(parent: Node, at: Vector3, label: String, lights := true) -> void:
	var flame: Node3D = load("res://Models/DrekavacCamp/candle_flame.tscn").instantiate()
	flame.lights_surroundings = lights
	flame.position = at
	_add(parent, flame, label)
	house.set_editable_instance(flame, true)
	var light: OmniLight3D = flame.get_node("Candlelight")
	light.light_energy = 0.55
	light.omni_range = 5.0
	light.position.y = 0.12
	light.distance_fade_enabled = true
	light.distance_fade_begin = 20.0
	light.distance_fade_length = 4.0


func _thing(room: Node, kind: String, where: Transform3D, boxes: Dictionary, size := 1.0, body: Node = null) -> void:
	var lit := kind == "candle"
	kind = kind.trim_prefix("cold_")
	body = body if body else house
	where.basis = where.basis.scaled(Vector3.ONE * size)
	var shown: Array[MeshInstance3D] = []
	var bounds := AABB()
	if meshes.has(kind):
		var one := MeshInstance3D.new()
		one.mesh = meshes[kind]
		one.transform = where
		shown.append(one)
	else:
		var scene: Node = load(BOUGHT[kind]).instantiate()
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var place := part.transform
			var up := part.get_parent()
			while up is Node3D:
				place = up.transform * place
				up = up.get_parent()
			var copy := MeshInstance3D.new()
			copy.mesh = _furniture("%s_%d" % [kind, shown.size()], part.mesh)
			copy.transform = where * place
			for i in part.get_surface_override_material_count():
				copy.set_surface_override_material(i, part.get_surface_override_material(i))
			var box := place * part.mesh.get_aabb()
			bounds = box if shown.is_empty() else bounds.merge(box)
			shown.append(copy)
		scene.free()
	for one in shown:
		one.visibility_range_end = SEEN_FROM
		if kind in NO_SHADOW:
			one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(room, one, kind.to_pascal_case())
	if boxes.has(kind):
		_shapes(body, boxes[kind], where)
	elif kind in SOLID:
		var c := bounds.get_center() * size
		var s := bounds.size * size
		var solid := [[c.x, c.y, c.z, s.x, s.y, s.z]]
		if kind == "chair":  # seat and back, so you can reach the table over it
			solid = [[c.x, 0.24, c.z, s.x, 0.48, s.z], [c.x, 0.85, c.z - s.z / 2 + 0.07, s.x, 0.8, 0.12]]
		_shapes(body, solid, where.orthonormalized())
	if lit:
		_flame(room, where * Vector3(0.02, 0.185, 0), "CandleFlame")
