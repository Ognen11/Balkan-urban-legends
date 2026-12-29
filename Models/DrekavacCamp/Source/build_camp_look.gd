extends SceneTree
## Builds what the night look of the Drekavac level needs: packed ground textures, the soft noise, the wall and
## skin materials, the flashlight's beam pattern, and the plants and dead wood along the trail and the camp.
## godot --path . --windowed --resolution 320x180 -s res://Models/DrekavacCamp/Source/build_camp_look.gd
## Overwrites the generated files. The beam and the noise are images: open the editor or run --import after.

const G := "res://Textures/ground/"
const CAMP := Vector2(209, -37)
## The way from the start to the camp, where the player spends the time.
const TRAIL: Array[Vector2] = [Vector2(72, 6), Vector2(125, -2), Vector2(170, -20), CAMP]
const CELL := 24.0

var terrain: Terrain3D
var level: Node3D
var rng := RandomNumberGenerator.new()
var forest: Node3D
var solid: Array[Rect2] = []
var out: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	rng.seed = 7
	_pack("forest_leaves_02", "1k")
	_pack("brown_mud_02", "2k")
	_noise()
	_beam()
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://camp_look_%d" % OS.get_process_id()
	level = load("res://Drekavac.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	await process_frame
	terrain = level.get_node("Terrain3D")
	_dress()
	print("DONE")
	quit()


## Normal in RGB, shortened where the scan has hollows (Terrain3D reads that as occlusion), roughness in A.
func _pack(scan: String, size: String) -> void:
	var normal := Image.load_from_file(ProjectSettings.globalize_path(G + scan + "_nor_gl_%s.jpg" % size))
	var arm := Image.load_from_file(ProjectSettings.globalize_path(G + scan + "_arm_%s.jpg" % size))
	normal.convert(Image.FORMAT_RGBA8)
	for image: Image in [normal, arm]:
		if image.get_width() != 1024:
			image.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	for y in 1024:
		for x in 1024:
			var n := normal.get_pixel(x, y)
			var a := arm.get_pixel(x, y)
			var v := Vector3(n.r, n.g, n.b) * 2.0 - Vector3.ONE
			v = v.normalized() * (0.5 + 0.5 * a.r)
			normal.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5, a.g))
	normal.generate_mipmaps()
	normal.compress(Image.COMPRESS_S3TC)
	assert(normal.get_format() == Image.FORMAT_DXT5)
	ResourceSaver.save(ImageTexture.create_from_image(normal), G + scan + "_normal_roughness.res", ResourceSaver.FLAG_COMPRESS)


func _noise() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	noise.get_seamless_image(512, 512).save_png("res://Textures/soft_noise.png")


## A real torch: a bright middle, an uneven ring round it, and a soft edge.
func _beam() -> void:
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var dirt := FastNoiseLite.new()
	dirt.frequency = 0.02
	for y in 256:
		for x in 256:
			var d := Vector2(x - 127.5, y - 127.5).length() / 127.5
			var v := 0.22 * smoothstep(1.0, 0.72, d) + 0.20 * smoothstep(0.62, 0.50, d) + 0.58 * exp(-d * d * 14.0)
			v += 0.06 * exp(-pow((d - 0.56) * 22.0, 2.0))
			v *= 1.0 + dirt.get_noise_2d(x, y) * 0.28
			image.set_pixel(x, y, Color(v, v * lerpf(0.97, 0.90, d), v * lerpf(0.92, 0.76, d)))
	image.save_png("res://Models/Flashlight/beam_pattern.png")


func _dress() -> void:
	forest = level.get_node("FirForest")
	for mesh: MeshInstance3D in level.get_node("Campside").find_children("*", "MeshInstance3D", true, false):
		var box := mesh.global_transform * mesh.get_aabb()
		solid.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.25))
	out = Node3D.new()
	out.name = "ForestFloor"
	var weed: Mesh = load("res://Models/BabaRoga/Props/WeedTuft.res").duplicate()
	var dry: BaseMaterial3D = weed.surface_get_material(0).duplicate()
	dry.albedo_color = Color(0.30, 0.27, 0.20)
	weed.surface_set_material(0, dry)
	_scatter("Weeds", weed, 0.20, Vector2(0.35, 0.8), 0.03, 0.0, 35.0)
	var branches: Array[Mesh] = _meshes("res://Models/polyhaven/dry_branches_medium_01/dry_branches_medium_01_1k.gltf")
	for i in 3:
		_scatter("Branches%d" % i, branches[i], 0.012, Vector2(0.7, 1.5), -0.01, -1.0, 45.0)
	_scatter("Ferns", _meshes("res://Models/polyhaven/fern_02/fern_02_1k.gltf")[0], 0.045, Vector2(0.7, 1.3), 0.02, 0.05, 45.0)
	for kind in ["b", "d"]:
		var shrub: Mesh = load("res://Models/polyhaven/shrub_02/shrub_%s.res" % kind).duplicate()
		shrub.surface_set_material(0, load("res://Models/polyhaven/shrub_02/shrub_material.tres"))
		_scatter("Shrubs" + kind.to_upper(), shrub, 0.010, Vector2(0.7, 1.2), 0.05, 0.05, 60.0)
	for node in out.find_children("*", "", true, false):
		node.owner = out
	var scene := PackedScene.new()
	scene.pack(out)
	print("SAVED ", ResourceSaver.save(scene, "res://DrekavacTerrainData/forest_floor.scn", ResourceSaver.FLAG_COMPRESS))


func _meshes(path: String) -> Array[Mesh]:
	var found: Array[Mesh] = []
	var scene: Node = load(path).instantiate()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = part.mesh.duplicate()
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, part.get_active_material(surface))
		found.append(mesh)
	scene.free()
	return found


## `share` is pieces per square metre, `clump` how strongly they keep together (-1: not at all).
func _scatter(label: String, mesh: Mesh, share: float, size: Vector2, sink: float, clump: float, seen: float) -> void:
	var clumps := FastNoiseLite.new()
	clumps.frequency = 0.13
	clumps.seed = hash(label)
	var cells := {}
	var total := 0
	for x in range(48, 236, 1):
		for z in range(-66, 32, 1):
			if rng.randf() > share * (2.0 if clump > -1.0 else 1.0):
				continue
			var spot := Vector2(x + rng.randf(), z + rng.randf())
			if clump > -1.0 and clumps.get_noise_2dv(spot) < clump or not _free(spot):
				continue
			var ground: float = terrain.data.get_height(Vector3(spot.x, 0, spot.y))
			var up: Vector3 = terrain.data.get_normal(Vector3(spot.x, 0, spot.y))
			if not is_finite(ground) or not up.is_finite() or up.y < 0.85:
				continue
			var tilt := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			var key := Vector2i((spot / CELL).floor())
			cells.get_or_add(key, []).append(Transform3D(tilt.scaled(Vector3.ONE * rng.randf_range(size.x, size.y)), Vector3(spot.x, ground, spot.y) - up * sink))
			total += 1
	for key: Vector2i in cells:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = cells[key].size()
		var middle := Vector3((key.x + 0.5) * CELL, 0, (key.y + 0.5) * CELL)
		for i in cells[key].size():
			batch.set_instance_transform(i, cells[key][i].translated(-middle))
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%d_%d" % [label, key.x, key.y]
		node.multimesh = batch
		node.position = middle
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = seen + CELL * 0.5
		out.add_child(node)
	print(label, " ", total, " in ", cells.size())


## Near the trail or the camp, off the path itself, out of the river and the houses.
func _free(spot: Vector2) -> bool:
	var away := INF
	for i in TRAIL.size() - 1:
		away = minf(away, Geometry2D.get_closest_point_to_segment(spot, TRAIL[i], TRAIL[i + 1]).distance_to(spot))
	if away > 26.0:
		return false
	for box in solid:
		if box.has_point(spot):
			return false
	var paint: Vector3 = terrain.data.get_texture_id(Vector3(spot.x, 0, spot.y))
	if not paint.is_finite():
		return false
	var top := int(paint.y if paint.z > 0.5 else paint.x)
	if top in [1, 2, 4, 6]:
		return false
	return top != 5 or rng.randf() < 0.12
