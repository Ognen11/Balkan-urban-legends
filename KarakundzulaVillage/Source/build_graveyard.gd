extends SceneTree
## Lays the graveyard out on its flat ground, saved as graveyard.tscn. Overwrites that and Graveyard/*.res.
## godot --headless --path . -s res://KarakundzulaVillage/Source/build_graveyard.gd -- <folder with height.bin and layout.json>
## Run village_layout.py and build_graves.py first, and build_village.gd after it.
## The burial finds a grave by the group `open_grave`: size and depth are metas, -Z points to the head, and its child
## `Heap` is the earth dug out of it.

const HOME := "res://KarakundzulaVillage/"
const YARD := Rect2(-107.5, 39.5, 29, 33)
const HEAP := Vector3(1.32, 0, 0.08)  # as in build_graves.py
const STONES: Array[String] = ["slab_shoulder", "wood_cross", "stone_cross", "slab_round", "slab_tall_b", "wood_cross", "slab_shoulder_b", "broken_slab", "stone_cross", "slab_tall", "wood_cross", "slab_round_b"]

var yard: Node3D
var heights: PackedFloat32Array
var models := {}
var shapes := {}
var dice := RandomNumberGenerator.new()


func _initialize() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from + "/layout.json"))
	heights = FileAccess.get_file_as_bytes(from + "/height.bin").to_float32_array()
	dice.seed = 48
	yard = Node3D.new()
	yard.name = "Graveyard"
	_load_models()
	var middle := Marker3D.new()
	middle.position = Vector3(-93, 3.64, 56)
	_add(yard, middle, "Middle")
	middle.add_to_group(&"graveyard", true)
	_graves(layout.graves)
	_walls()
	_dressing()
	var scene := PackedScene.new()
	scene.pack(yard)
	print("GRAVES %d, open %d, SAVED %s" % [layout.graves.size(), layout.graves.filter(func(g: Dictionary) -> bool: return g.open).size(), error_string(ResourceSaver.save(scene, HOME + "graveyard.tscn"))])
	yard.free()
	quit()


func _add(parent: Node, child: Node, label: String) -> Node:
	child.name = label
	parent.add_child(child, true)
	child.owner = yard
	return child


func _load_models() -> void:
	var soil := StandardMaterial3D.new()
	var path := "res://Textures/ground/excavated_soil_wall_%s_1k.jpg"
	soil.resource_name = "Soil"
	soil.albedo_texture = load(path % "diff")
	soil.albedo_color = Color(1.25, 1.36, 1.66)  # darker is plain black at night
	soil.vertex_color_use_as_albedo = true
	soil.normal_enabled = true
	soil.normal_scale = 1.4
	soil.normal_texture = load(path % "nor_gl")
	soil.roughness_texture = load(path % "arm")
	soil.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	soil.metallic_specular = 0.25
	soil.uv1_triplanar = true
	soil.uv1_world_triplanar = true
	soil.uv1_scale = Vector3.ONE * 0.6
	ResourceSaver.save(soil, HOME + "Materials/soil.tres")
	soil.take_over_path(HOME + "Materials/soil.tres")
	var own := {"Soil": soil, "Snow": load(HOME + "Materials/snow.tres")}
	var heap := ShaderMaterial.new()
	heap.shader = load(HOME + "snowed.gdshader")
	heap.set_shader_parameter("albedo_map", soil.albedo_texture)
	heap.set_shader_parameter("normal_map", soil.normal_texture)
	heap.set_shader_parameter("snow_map", own.Snow.albedo_texture)
	heap.set_shader_parameter("tint", soil.albedo_color)
	heap.set_shader_parameter("deep", 0.12)
	heap.set_shader_parameter("from_above", true)
	ResourceSaver.save(heap, HOME + "Materials/soil_heap.tres")
	heap.take_over_path(HOME + "Materials/soil_heap.tres")
	for file in DirAccess.get_files_at(HOME + "Graveyard"):
		if not file.ends_with(".glb"):
			continue
		var name := file.get_basename()
		var scene: Node = load(HOME + "Graveyard/" + file).instantiate()
		models[name] = []
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh: ArrayMesh = part.mesh.duplicate()
			for i in mesh.get_surface_count():
				var label := mesh.surface_get_material(i).resource_name.get_slice(".", 0)
				if own.has(label):
					mesh.surface_set_material(i, heap if name.begins_with("earth_heap") else own[label])
			var kept := HOME + "Graveyard/%s_%d.res" % [name, models[name].size()]
			ResourceSaver.save(mesh, kept, ResourceSaver.FLAG_COMPRESS)
			mesh.take_over_path(kept)
			models[name].append(mesh)
		scene.free()


func _ground(x: float, z: float) -> float:
	var i := floori(x)
	var j := floori(z)
	var at := func(a: int, b: int) -> float: return heights[(b + 256) * 512 + a + 256]
	return lerpf(lerpf(at.call(i, j), at.call(i + 1, j), x - i), lerpf(at.call(i, j + 1), at.call(i + 1, j + 1), x - i), z - j)


## `solid`: the size of its box, or zero to be exactly as solid as it looks, or infinite for soft snow.
func _put(parent: Node, model: String, where: Transform3D, label: String, solid := Vector3.INF) -> Node3D:
	var body: Node3D = Node3D.new() if solid == Vector3.INF else StaticBody3D.new()
	body.transform = where
	_add(parent, body, label)
	for mesh: Mesh in models[model]:
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		shown.visibility_range_end = 130.0
		_add(body, shown, "Mesh")
	if solid != Vector3.INF:
		var shape := CollisionShape3D.new()
		var key := model + str(solid)
		if not shapes.has(key):
			if solid == Vector3.ZERO:
				var exact: ConcavePolygonShape3D = models[model][0].create_trimesh_shape()
				exact.backface_collision = true
				shapes[key] = exact
			else:
				shapes[key] = BoxShape3D.new()
				shapes[key].size = solid
		shape.shape = shapes[key]
		if solid != Vector3.ZERO:
			shape.position.y = solid.y / 2.0 - 0.1
		_add(body, shape, "Shape")
	return body


func _graves(graves: Array) -> void:
	var dug := _add(yard, Node3D.new(), "Open")
	var stones := _add(yard, Node3D.new(), "Stones")
	for i in graves.size():
		var g: Dictionary = graves[i]
		var at := Vector3(g.x, g.y, g.z)
		var turn := Basis(Vector3.UP, deg_to_rad(90.0 + g.turn))  # the head lies to the west
		var head := at + turn * Vector3(0, 0, -1.88 if g.open else -1.42)
		if g.open:
			var kind := dug.get_child_count() % 3
			var mark := Marker3D.new()
			mark.transform = Transform3D(turn, at)
			mark.set_meta(&"size", Vector2(1.1, 2.3))
			mark.set_meta(&"depth", 1.6)
			_add(dug, mark, "Grave%d" % (dug.get_child_count() + 1))
			mark.add_to_group(&"open_grave", true)
			_put(mark, "open_grave_%d" % kind, Transform3D.IDENTITY, "Hole", Vector3.ZERO)
			_put(mark, "earth_heap_%d" % kind, Transform3D(Basis.IDENTITY, HEAP), "Heap", Vector3.ZERO)
			if kind == 2:
				continue  # nobody has put up a cross for this one yet
		head.y = _ground(head.x, head.z)
		var lean := Basis.from_euler(Vector3(deg_to_rad(dice.randf_range(-7, 5)), deg_to_rad(dice.randf_range(-5, 5)), deg_to_rad(dice.randf_range(-5, 5))))
		var model: String = "wood_cross" if g.open else STONES[(i * 5 + i / 6) % STONES.size()]
		_put(stones, model, Transform3D(turn * lean, head), model.to_pascal_case(), Vector3(0.62, 1.5, 0.3) if model != "broken_slab" else Vector3(0.62, 0.55, 0.3))


func _walls() -> void:
	var wall := _add(yard, Node3D.new(), "Wall")
	var a := YARD.position
	var b := YARD.end
	# Each side in pieces of about two metres. A dot is a gap, and < or > a piece that has fallen down towards it.
	for side: Array in [
		[Vector2(b.x, a.y), Vector2(b.x, b.y), "ooo>..<o>..<oo>.<"],  # to the road: the way in is in the middle
		[Vector2(b.x, b.y), Vector2(a.x, b.y), "o>...<oo>..<oo"],
		[Vector2(a.x, b.y), Vector2(a.x, a.y), "oo>..<ooo>...<ooo"],
		[Vector2(a.x, a.y), Vector2(b.x, a.y), "oo>..<o>...<oo"]]:
		var plan: String = side[2]
		for k in plan.length():
			if plan[k] == ".":
				continue
			var from: Vector2 = side[0].lerp(side[1], float(k) / plan.length())
			var to: Vector2 = side[0].lerp(side[1], float(k + 1) / plan.length())
			if plan[k] == "<":  # the fallen end of the model is its +x
				var swap := from
				from = to
				to = swap
			var p := Vector3(from.x, _ground(from.x, from.y), from.y)
			var q := Vector3(to.x, _ground(to.x, to.y), to.y)
			var run := q - p
			var model: String = "wall_b" if plan[k] != "o" else ["wall_a", "wall_c"][k % 2]
			var body := _put(wall, model, Transform3D(Basis(run / 2.0, Vector3.UP, run.cross(Vector3.UP).normalized()), (p + q) / 2.0), "Piece")  # sheared, so it stays upright
			var solid := StaticBody3D.new()
			solid.transform = Transform3D(Basis(Vector3.UP, -atan2(run.z, run.x)), (p + q) / 2.0)
			_add(wall, solid, "Solid")
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			var long := run.length() * (0.6 if model == "wall_b" else 1.0)
			box.size = Vector3(long, 1.3, 0.62)
			shape.shape = box
			shape.position = Vector3((long - run.length()) / 2.0, 0.2, 0)
			_add(solid, shape, "Shape")


func _dressing() -> void:
	var things := _add(yard, Node3D.new(), "Things")
	var at := func(x: float, z: float, lift := 0.0) -> Vector3: return Vector3(x, _ground(x, z) + lift, z)
	var spade: Node3D = load("res://Models/polyhaven/rusted_spade_01/rusted_spade_01_1k.gltf").instantiate()
	# Left standing in the earth of the first grave by the aisle.
	var near: Marker3D = yard.get_node("Open").get_children().filter(func(g: Node3D) -> bool: return absf(g.position.z - 56.0) < 4.0)[0]
	spade.transform = near.transform * Transform3D(Basis.from_euler(Vector3(0.2, 1.9, 0.12)), HEAP + Vector3(0.12, 0.86, 0.45))
	_add(things, spade, "Spade")
	var trunk: Node3D = load("res://Models/Vegetation/DeadTreeTrunk/dead_tree_trunk.tscn").instantiate()
	trunk.transform = Transform3D(Basis(Vector3.UP, 0.7), at.call(-105.0, 40.6, -0.12))
	_add(things, trunk, "FallenTrunk")
