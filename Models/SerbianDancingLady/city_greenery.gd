extends Node3D

const GRASS := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_short.glb")
const DRY_GRASS := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_dry.glb")
const GRASS_MATERIAL := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_grass_material.tres")
const TREE := preload("res://CityAssets/ParkTree.tscn")
const BENCH := preload("res://CityAssets/ParkBench.tscn")

var _random := RandomNumberGenerator.new()
var _bush := SphereMesh.new()
var _litter := BoxMesh.new()


func populate(city: Node3D) -> void:
	_random.seed = 143782
	_bush.radial_segments = 9
	_bush.rings = 5
	_bush.material = _colored_material(Color(0.31, 0.43, 0.22))
	_litter.size = Vector3(0.20, 0.058, 0.14)
	_litter.material = _colored_material(Color(0.48, 0.43, 0.34))
	var grass := _mesh_from(GRASS)
	var straw := _mesh_from(DRY_GRASS)
	var terrain: Terrain3D = city.get_node("Terrain3D")
	for plot: Node3D in city.get_node("CitySidewalkLayout").get_children():
		if not String(plot.name).begins_with("Block_") or plot.name in [&"Block_B3", &"Block_B4"]:
			continue
		var sides := _plantable_rect(plot)
		if not sides.has_area():
			continue
		var planting := Node3D.new()
		planting.name = "%sPlanting" % plot.name
		add_child(planting)
		var grass_points: Array[Vector3] = []
		var straw_points: Array[Vector3] = []
		var shrubs: Array[Vector3] = []
		var litter: Array[Vector3] = []
		for index in clampi(int(sides.get_area() / 15.0), 10, 55):
			var center := _points(sides)
			for clump in _random.randi_range(4, 9):
				var point := center + Vector2(_random.randfn(0.0, 0.66), _random.randfn(0.0, 0.67))
				if not sides.has_point(point):
					continue
				var ground := _grounded(point, terrain)
				if _available(ground, city, 0.42):
					if _random.randf() < 0.23:
						straw_points.append(ground)
					else:
						grass_points.append(ground)
		for index in clampi(int(sides.get_area() / 75.0), 3, 12):
			var p := _grounded(_points(sides.grow(-0.8)), terrain)
			if _available(p, city, 1.2):
				shrubs.append(p)
		for index in clampi(int(sides.get_area() / 145.0), 2, 6):
			var p := _grounded(_points(sides.grow(-1.0)), terrain)
			if not _available(p, city, 2.1):
				continue
			if index == 0 and _random.randf() < 0.50:
				var bench: Node3D = BENCH.instantiate()
				planting.add_child(bench)
				bench.global_position = p
				bench.rotation.y = _random.randf_range(-PI, PI)
			else:
				_plant_tree(planting, p, city)
		for index in _random.randi_range(4, 8):
			var p := _grounded(_points(sides), terrain)
			if _available(p, city, 0.3):
				litter.append(p + Vector3.UP * 0.024)
		_batch(planting, "Grass", grass, grass_points, Vector3(1.33, 2.3, 1.33), 0.73, 1.27, 39.0, GRASS_MATERIAL)
		_batch(planting, "DryGrass", straw, straw_points, Vector3(1.25, 2.75, 1.25), 0.67, 1.16, 35.0, GRASS_MATERIAL)
		_batch(planting, "Shrubs", _bush, shrubs, Vector3(1.0, 0.61, 0.94), 0.75, 1.55, 55.0)
		_batch(planting, "Litter", _litter, litter, Vector3.ONE, 0.7, 1.1, 27.0)


func _plantable_rect(plot: Node3D) -> Rect2:
	var walks := plot.get_node_or_null("WalkableSurfaces")
	if not walks:
		return Rect2()
	var west := _walk_bounds(walks.get_node("WestWalk"))
	var east := _walk_bounds(walks.get_node("EastWalk"))
	var north := _walk_bounds(walks.get_node("NorthWalk"))
	var south := _walk_bounds(walks.get_node("SouthWalk"))
	var begin := Vector2(west.end.x, north.end.z)
	var end := Vector2(east.position.x, south.position.z)
	return Rect2(begin, end - begin).grow(-0.28)


func _walk_bounds(node: CollisionShape3D) -> AABB:
	var size: Vector3 = node.shape.size
	return node.global_transform * AABB(-size * 0.5, size)


func _points(rect: Rect2) -> Vector2:
	return Vector2(_random.randf_range(rect.position.x, rect.end.x), _random.randf_range(rect.position.y, rect.end.y))


func _grounded(point: Vector2, terrain: Terrain3D) -> Vector3:
	var ground := Vector3(point.x, 0.0, point.y)
	ground.y = terrain.data.get_height(ground)
	return ground


func _available(point: Vector3, city: Node3D, border: float) -> bool:
	if not is_finite(point.y):
		return false
	var ground := point + Vector3.UP * 0.50
	for bounds: AABB in city._buildings.values():
		if bounds.grow(border).has_point(ground):
			return false
	for vehicle: Node3D in city.get_node("ParkedVehicles").get_children():
		var local := vehicle.to_local(ground)
		var body: CollisionShape3D = vehicle.get_node("BodyCollision")
		var size: Vector3 = body.shape.size
		if absf(local.x) < size.x / 2 + border and absf(local.z) < size.z / 2 + border:
			return false
	return true


func _plant_tree(parent: Node3D, ground: Vector3, city: Node3D) -> void:
	var height_scale := _random.randf_range(0.43, 0.84)
	var tree: Node3D = TREE.instantiate()
	parent.add_child(tree)
	tree.global_position = ground
	tree.scale = Vector3.ONE * height_scale
	tree.rotation.y = _random.randf_range(-PI, PI)
	for mesh: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 67.0
		mesh.visibility_range_end_margin = 9.0
	var trunk := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.20 * height_scale
	shape.height = 2.6
	collider.shape = shape
	trunk.add_child(collider)
	parent.add_child(trunk)
	trunk.global_position = ground + Vector3.UP * 1.30
	city._block_street(AABB(ground - Vector3(0.7, 0.05, 0.7), Vector3(1.4, 2.7, 1.4)))


func _mesh_from(scene: PackedScene) -> Mesh:
	var model := scene.instantiate()
	var child := model.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
	var mesh := child.mesh
	model.free()
	return mesh


func _colored_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.93
	return material


func _batch(parent: Node3D, title: String, mesh: Mesh, points: Array[Vector3], dimensions: Vector3,
		minimum_scale: float, maximum_scale: float, reach: float, override: Material = null) -> void:
	if points.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = points.size()
	for i in points.size():
		var size := dimensions * _random.randf_range(minimum_scale, maximum_scale)
		var basis := Basis(Vector3.UP, _random.randf_range(-PI, PI)).scaled(size)
		batch.set_instance_transform(i, Transform3D(basis, points[i]))
		batch.set_instance_color(i, Color(0.55, 0.66, 0.50).lerp(Color.WHITE, _random.randf()))
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = batch
	node.material_override = override
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = reach
	node.visibility_range_end_margin = 7.0
	parent.add_child(node)
