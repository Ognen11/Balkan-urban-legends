extends Node3D

const GRASS := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_short.glb")
const DRY_GRASS := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_dry.glb")
const GRASS_MATERIAL := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_grass_material.tres")
const TREE := preload("res://CityAssets/ParkTree.tscn")
const BENCH := preload("res://CityAssets/ParkBench.tscn")
const WOODLAND_FIRS: Array[PackedScene] = [
	preload("res://Models/Vegetation/FirTree01/fir_a_lods.scn"),
	preload("res://Models/Vegetation/FirTree01/fir_b_lods.scn"),
	preload("res://Models/Vegetation/FirTree01/fir_c_lods.scn"),
]
## Where each detail level of a grove takes over from the one before, from the grove's middle.
const FIR_RANGES: Array[float] = [0.0, 27.0, 55.0]

var _random := RandomNumberGenerator.new()
var _bush := SphereMesh.new()
var _litter := BoxMesh.new()
var _vehicle_bounds: Array[AABB] = []
var _paving_footprints: Array[Rect2] = []
## Street-level entrances: nothing is planted or set down within DOOR_CLEARANCE of one.
var _door_points: Array[Vector2] = []
const DOOR_CLEARANCE := 3.2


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
	for vehicle: Node3D in city.get_node("ParkedVehicles").get_children():
		_vehicle_bounds.append(_walk_bounds(vehicle.get_node("BodyCollision")))
	_collect_doors(city)
	for paving: CollisionShape3D in get_tree().get_nodes_in_group(&"paving_footprint"):
		if city.is_ancestor_of(paving):
			var bounds := _walk_bounds(paving)
			_paving_footprints.append(Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z))
	for plot: Node3D in city.get_node("CitySidewalkLayout").get_children():
		if not String(plot.name).begins_with("Block_") or plot.name in [&"Block_B3", &"Block_B4", &"Block_A2", &"Block_A3", &"Block_A4", &"Block_C4"]:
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
	_populate_woodland(city, terrain, straw)
	_dress_curbs(city)


func _dress_curbs(city: Node3D) -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.22, 0.19, 0.17)
	iron.roughness = 0.75
	iron.metallic = 0.67
	var frame := BoxMesh.new()
	frame.size = Vector3(0.56, 0.022, 0.31)
	frame.material = iron
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.035, 0.042, 0.035)
	dark.roughness = 0.95
	var slot := BoxMesh.new()
	slot.size = Vector3(0.022, 0.007, 0.22)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(iron)
	tool.append_from(frame, 0, Transform3D.IDENTITY)
	var grate := tool.commit()
	tool.clear()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(dark)
	for index in 9:
		tool.append_from(slot, 0, Transform3D(Basis.IDENTITY, Vector3((index - 4) * 0.047, 0.012, 0)))
	tool.commit(grate)
	var walks := city.get_node("CitySidewalkLayout/Perimeter/WalkableSurfaces")
	var terrain: Terrain3D = city.get_node("Terrain3D")
	var edges := {
		"WestWalk": Vector2.RIGHT, "EastWalk": Vector2.LEFT, "NorthWalk": Vector2.DOWN,
		"SouthwestWalk": Vector2.UP, "SoutheastWalk": Vector2.UP
	}
	for walk: String in edges:
		var bounds := _walk_bounds(walks.get_node(walk))
		var road: Vector2 = edges[walk]
		var along := road.orthogonal()
		var middle := Vector2(bounds.get_center().x, bounds.get_center().z)
		var width := Vector2(bounds.size.x, bounds.size.z)
		var curb := middle + road * (width.dot(road.abs()) * 0.5 + 0.32)
		var length := width.dot(along.abs())
		var poses: Array[Transform3D] = []
		for distance in range(6, floori(length) - 4, 18):
			var point := curb + along * (distance - length * 0.5)
			var ground := _grounded(point, terrain)
			if _available(ground, city, 0.4):
				var turn := PI * 0.5 if absf(road.x) > 0.5 else 0.0
				poses.append(Transform3D(Basis(Vector3.UP, turn), ground + Vector3.UP * 0.016))
		if not poses.is_empty():
			var batch := _make_batch(self, grate, poses, [])
			batch.name = "Drains_%s" % walk
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _populate_woodland(city: Node3D, terrain: Terrain3D, understory: Mesh) -> void:
	var sidewalk := city.get_node("CitySidewalkLayout/Perimeter/WalkableSurfaces")
	var west := _walk_bounds(sidewalk.get_node("WestWalk")).position.x
	var east := _walk_bounds(sidewalk.get_node("EastWalk")).end.x
	var north := _walk_bounds(sidewalk.get_node("NorthWalk")).position.z
	var south := _walk_bounds(sidewalk.get_node("SouthwestWalk")).end.z
	var gate_west := _walk_bounds(sidewalk.get_node("ExitWestWalk")).position.x - 2.4
	var gate_east := _walk_bounds(sidewalk.get_node("ExitEastWalk")).end.x + 2.4
	var fence := city.get_node("CityFencePerimeter")
	var minimum := Vector2(fence.get_node("West").position.x, fence.get_node("North").position.z) + Vector2.ONE * 2.7
	var maximum := Vector2(fence.get_node("East").position.x, fence.get_node("South").position.z) - Vector2.ONE * 2.7
	var firs: Array[Array] = []
	for scene in WOODLAND_FIRS:
		var model := scene.instantiate()
		firs.append(model.get_children().map(func(level: MeshInstance3D) -> Mesh: return level.mesh))
		model.free()
	var groves := {}
	var collision := StaticBody3D.new()
	collision.name = "WoodlandTrunks"
	collision.collision_mask = 0
	add_child(collision)
	var trunk := CylinderShape3D.new()
	trunk.height = 2.45
	trunk.radius = 0.33
	for z in range(ceili(minimum.y), floori(maximum.y), 6):
		for x in range(ceili(minimum.x), floori(maximum.x), 6):
			var point := Vector2(x + _random.randf_range(-1.3, 1.3), z + _random.randf_range(-1.3, 1.3)).clamp(minimum, maximum)
			var outer := point.x < west - 2.4 or point.x > east + 2.4 or point.y < north - 2.4 or point.y > south + 2.4
			var at_gate := point.y > south - 5.0 and point.x > gate_west and point.x < gate_east
			if not outer or at_gate or _random.randf() < 0.14:
				continue
			var ground := _grounded(point, terrain)
			if not _available(ground, city, 1.7):
				continue
			var cell := Vector2i(floori(point.x / 18.0), floori(point.y / 18.0))
			var size := _random.randf_range(0.68, 1.40)
			var crown := _random.randf_range(0.78, 1.16)
			var lean := Vector3(_random.randf_range(-0.045, 0.045), _random.randf_range(-PI, PI),
				_random.randf_range(-0.045, 0.045))
			var pose := Transform3D(Basis.from_euler(lean).scaled(Vector3(crown, 1.0, crown) * size), ground)
			if not groves.has(cell):
				groves[cell] = [] as Array[Transform3D]
			groves[cell].append(pose)
			var collider := CollisionShape3D.new()
			collider.shape = trunk
			collider.position = ground + Vector3.UP * (trunk.height * 0.49)
			collision.add_child(collider)
			city._block_street(AABB(ground - Vector3(0.63, 0.0, 0.63), Vector3(1.26, 2.7, 1.26)))
	for cell: Vector2i in groves:
		var grove := Node3D.new()
		grove.name = "Grove_%d_%d" % [cell.x, cell.y]
		add_child(grove)
		var ground_cover: Array[Vector3] = []
		var shade: Array[Color] = []
		for pose: Transform3D in groves[cell]:
			shade.append(Color(0.68, 0.77, 0.64).lerp(Color.WHITE, _random.randf_range(0.10, 1.0)))
			for cluster in 3:
				var point := Vector2(pose.origin.x, pose.origin.z) + Vector2.from_angle(_random.randf() * TAU) * _random.randf_range(0.7, 1.7)
				var ground := _grounded(point, terrain)
				if ground.is_finite():
					ground_cover.append(ground)
		# One kind of fir per grove, so three kinds cost no more to draw than one.
		var levels: Array = firs[posmod(hash(cell), firs.size())]
		for level in levels.size():
			var batch := _make_batch(grove, levels[level], groves[cell], shade)
			batch.visibility_range_begin = FIR_RANGES[level]
			# The last level stays open-ended: the settings menu gives it the tree distance.
			batch.visibility_range_end = FIR_RANGES[level + 1] if level + 1 < levels.size() else 0.0
		_batch(grove, "ForestFloor", understory, ground_cover, Vector3(1.5, 2.1, 1.5), 0.75, 1.42, 50.0, GRASS_MATERIAL)


func _make_batch(parent: Node3D, mesh: Mesh, poses: Array[Transform3D], colors: Array[Color]) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = not colors.is_empty()
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for index in poses.size():
		batch.set_instance_transform(index, poses[index])
		if batch.use_colors:
			batch.set_instance_color(index, colors[index])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	parent.add_child(instance)
	return instance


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
	for footprint in _paving_footprints:
		if footprint.grow(border).has_point(Vector2(point.x, point.z)):
			return false
	var ground := point + Vector3.UP * 0.50
	for bounds: AABB in city._buildings.values():
		if bounds.grow(border).has_point(ground):
			return false
	for bounds in _vehicle_bounds:
		if bounds.grow(border).has_point(ground):
			return false
	for door in _door_points:
		if door.distance_to(Vector2(point.x, point.z)) < DOOR_CLEARANCE + border * 0.5:
			return false
	return true


func _collect_doors(city: Node3D) -> void:
	for doors: Node in city.find_children("Doors", "", true, false):
		for door: Node in doors.get_children():
			if not door is Node3D:
				continue
			var bounds := AABB()
			var first := true
			for mesh: VisualInstance3D in door.find_children("*", "VisualInstance3D", true, false):
				var box := mesh.global_transform * mesh.get_aabb()
				bounds = box if first else bounds.merge(box)
				first = false
			var centre := bounds.get_center() if not first else (door as Node3D).global_position
			if centre.y < 2.5:
				_door_points.append(Vector2(centre.x, centre.z))


func _plant_tree(parent: Node3D, ground: Vector3, city: Node3D) -> void:
	var height_scale := _random.randf_range(0.43, 0.84)
	var tree: Node3D = TREE.instantiate()
	parent.add_child(tree)
	tree.global_position = ground
	tree.scale = Vector3.ONE * height_scale
	tree.rotation.y = _random.randf_range(-PI, PI)
	for mesh: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
		if mesh.visibility_range_end == 0.0:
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
