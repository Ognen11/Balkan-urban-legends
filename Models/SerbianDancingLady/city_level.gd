extends Node3D

const CityGreenery = preload("res://Models/SerbianDancingLady/city_greenery.gd")
const WardSurface = preload("res://Models/Buildings/Hospital/ward_surface.gdshader")
const LastDanceEnding = preload("res://UI/last_dance_ending.tscn")
const BUILDING_BARRIER := 1 << 17
const HOSPITAL_INTERIOR_LAYER := 1 << 18
const HospitalFern := preload("res://Models/polyhaven/fern_02/fern_02_1k.gltf")
const PlanterStone := preload("res://materials/weathered_wall_stone.tres")

var _buildings: Dictionary[Node3D, AABB] = {}
@onready var _player: CharacterBody3D = $CharacterBody3D2
var _streets := AStarGrid2D.new()
var _gramophone_total := 0
var _gramophones_broken := 0
var dance_photo: Texture2D
var level_finished := false


func _enter_tree() -> void:
	# The autoload already carries the run inventory through scene changes.
	if OS.is_debug_build():
		if AdventureInventory.find(&"cigarette_box") < 0:
			AdventureInventory.take(&"cigarette_box", "Cigarettes")
		if not AdventureInventory.has_flashlight:
			AdventureInventory.take(&"flashlight", "Flashlight")


func _ready() -> void:
	var night: Environment = $WorldEnvironment.environment
	night.adjustment_saturation = 0.92
	night.adjustment_contrast = 1.03
	_dress_hospital_entry()
	_streets.region = Rect2i(-99, -99, 199, 199)
	_streets.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_streets.update()
	# Block the Lady at the footprint even when a physical door is open.
	var barriers := StaticBody3D.new()
	barriers.name = "LadyBuildingBarriers"
	barriers.collision_layer = BUILDING_BARRIER
	barriers.collision_mask = 0
	for child in get_children():
		var building := child as Node3D
		if not building:
			continue
		var exterior := building.get_node_or_null("Exterior")
		if not exterior or not building.has_node("Collisions"):
			continue
		var bounds := AABB()
		for mesh: MeshInstance3D in exterior.find_children("*", "MeshInstance3D", true, false):
			var part := mesh.global_transform * mesh.get_aabb()
			bounds = bounds.merge(part) if bounds.has_volume() else part
		if bounds.has_volume():
			var interior := bounds.grow(-0.12)
			_buildings[building] = interior
			var volume := BoxShape3D.new()
			volume.size = interior.size
			var block := CollisionShape3D.new()
			block.shape = volume
			block.position = to_local(interior.get_center())
			barriers.add_child(block)
			_block_street(bounds.grow(0.42))
	add_child(barriers)
	$CharacterBody3D.collision_mask |= BUILDING_BARRIER
	for vehicle: StaticBody3D in $ParkedVehicles.get_children():
		var body: CollisionShape3D = vehicle.get_node("BodyCollision")
		var size: Vector3 = body.shape.size
		_block_street((body.global_transform * AABB(-size * 0.5, size)).grow(0.39))
	for pole: Node3D in $Streetlights.get_children():
		var point := Vector2(pole.global_position.x, pole.global_position.z)
		var cell := Vector2i(point.round())
		if _streets.region.has_point(cell):
			_streets.set_point_solid(cell)

	var lady: CharacterBody3D = $CharacterBody3D
	var player_center := Vector2(_player.global_position.x, _player.global_position.z)
	var spawn_direction := Vector2(lady.global_position.x, lady.global_position.z) - player_center
	var lady_start := nearby_street_point(player_center, spawn_direction.normalized(), lady.global_position.y)
	if lady_start != Vector3.INF:
		lady.global_position = lady_start
		lady.reset_physics_interpolation()

	var greenery := CityGreenery.new()
	greenery.name = "StreetGreenery"
	add_child(greenery)
	greenery.populate(self)
	_prepare_hospital()
	for gramophone in get_tree().get_nodes_in_group("gramophone"):
		if is_ancestor_of(gramophone):
			_gramophone_total += 1
			_gramophones_broken += int(gramophone.broken)
			gramophone.instrument_broken.connect(_on_gramophone_broken)
	if _gramophone_total > 0:
		AdventureInventory.item_added.connect(_on_objective_item_added)
		_update_objective()


func _on_objective_item_added(item_id: StringName) -> void:
	if item_id in [&"sledgehammer", &"patient_list"]:
		_update_objective()


func _on_gramophone_broken() -> void:
	_gramophones_broken += 1
	if _gramophones_broken == _gramophone_total and _player.has_inventory_item(&"sledgehammer"):
		_show_gramophone_progress()
		await get_tree().create_timer(0.65, false).timeout
	_update_objective()


func _show_gramophone_progress() -> void:
	var progress := float(_gramophones_broken) / _gramophone_total
	_player.set_objective_text("Gramophones Broken: %d/%d" % [_gramophones_broken, _gramophone_total], progress, "Hint: Red silhouette")


func _update_objective() -> void:
	if not _player.has_inventory_item(&"sledgehammer"):
		_player.set_objective_text("Find a sledgehammer", -1.0, "Hint: Restaurant")
	elif _gramophones_broken < _gramophone_total:
		_show_gramophone_progress()
	elif not AdventureInventory.quest_complete(&"patient_list"):
		_player.set_objective_text("Find the hospital patient list", -1.0, "Hint: Bring a flashlight")
	elif not dance_photo:
		var camera_key: String = _player.control_key_label(&"camera_mode", "C")
		_player.set_objective_text("The Last Dance", -1.0, "Photograph her dancing from a window.\n%s opens the camera." % camera_key)
	else:
		_player.set_objective_text("The Last Dance", -1.0, "Take the photo to the computer in motel room 01.")


func can_take_dance_photo() -> bool:
	return _gramophone_total > 0 and _gramophones_broken == _gramophone_total and AdventureInventory.quest_complete(&"patient_list")


func store_dance_photo(photo: Texture2D) -> bool:
	if not photo or dance_photo or not can_take_dance_photo():
		return false
	dance_photo = photo
	_update_objective()
	return true


func finish_last_dance() -> void:
	if level_finished or not dance_photo:
		return
	level_finished = true
	_player.set_camcorder_active(false)
	_player.get_node("SettingsMenu").process_mode = Node.PROCESS_MODE_DISABLED
	process_mode = Node.PROCESS_MODE_DISABLED
	var ending := LastDanceEnding.instantiate()
	add_child(ending)
	ending.present(dance_photo)


func _physics_process(_delta: float) -> void:
	var in_hospital := building_at(_player.global_position - Vector3.UP) == $Hospital
	_player.set_location_blur(0.18 if in_hospital else 0.0)


func _prepare_hospital() -> void:
	for light: Light3D in find_children("*", "Light3D", true, false):
		if light.is_in_group("hospital_interior_light"):
			light.light_cull_mask = HOSPITAL_INTERIOR_LAYER
		elif light != _player.flashlight:
			light.light_cull_mask &= ~HOSPITAL_INTERIOR_LAYER
	_player.flashlight.light_cull_mask |= HOSPITAL_INTERIOR_LAYER
	var dark_materials: Dictionary[BaseMaterial3D, BaseMaterial3D] = {}
	for section: Node3D in [$Hospital/EmptyInterior, $Hospital/Hallway, $Hospital/Doors]:
		for geometry: GeometryInstance3D in section.find_children("*", "GeometryInstance3D", true, false):
			if $Hospital/Doors/FrontEntrance.is_ancestor_of(geometry):
				continue
			geometry.layers = HOSPITAL_INTERIOR_LAYER
			geometry.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if geometry.material_override:
				geometry.material_override = _hospital_material(geometry.material_override, dark_materials)
			elif geometry is MeshInstance3D and geometry.mesh:
				for surface in geometry.mesh.get_surface_count():
					var material: Material = geometry.get_active_material(surface)
					geometry.set_surface_override_material(surface, _hospital_material(material, dark_materials))
	_isolate_hospital_facade_interior()


func _hospital_material(material: Material, dark_materials: Dictionary[BaseMaterial3D, BaseMaterial3D]) -> Material:
	var base := material as BaseMaterial3D
	if not base:
		return material
	if not dark_materials.has(base):
		var dark := base.duplicate() as BaseMaterial3D
		dark.disable_ambient_light = true
		dark.disable_fog = true
		dark_materials[base] = dark
	return dark_materials[base]


func _isolate_hospital_facade_interior() -> void:
	# The window modules share a mesh with separate inside and outside surfaces.
	var inner_meshes: Dictionary[Mesh, ArrayMesh] = {}
	var outer_meshes: Dictionary[Mesh, ArrayMesh] = {}
	for facade: MeshInstance3D in $Hospital/Exterior.find_children("*", "MeshInstance3D", true, false):
		var source := facade.mesh
		if not source or source.get_surface_count() < 2:
			continue
		var paint := facade.get_active_material(0) as ShaderMaterial
		if not paint or paint.shader != WardSurface:
			continue
		if not inner_meshes.has(source):
			var inner := ArrayMesh.new()
			var outer := ArrayMesh.new()
			inner.add_surface_from_arrays(source.surface_get_primitive_type(0), source.surface_get_arrays(0))
			for surface in range(1, source.get_surface_count()):
				outer.add_surface_from_arrays(source.surface_get_primitive_type(surface), source.surface_get_arrays(surface))
			inner_meshes[source] = inner
			outer_meshes[source] = outer
		var materials: Array[Material] = []
		for surface in range(1, source.get_surface_count()):
			materials.append(facade.get_active_material(surface))
		var interior := MeshInstance3D.new()
		interior.name = "InteriorWall"
		interior.mesh = inner_meshes[source]
		interior.material_override = paint
		interior.layers = HOSPITAL_INTERIOR_LAYER
		interior.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		facade.add_child(interior)
		facade.mesh = outer_meshes[source]
		for surface in materials.size():
			facade.set_surface_override_material(surface, materials[surface])


func building_at(feet: Vector3) -> Node3D:
	for building in _buildings:
		if _buildings[building].has_point(feet + Vector3.UP * 0.72):
			return building
	return null


func nearby_street_point(center: Vector2, direction: Vector2, height: float) -> Vector3:
	for angle in [0.0, -PI / 4.0, PI / 4.0, -PI / 2.0, PI / 2.0, -3.0 * PI / 4.0, 3.0 * PI / 4.0, PI]:
		var bearing := direction.rotated(angle)
		for radius in [18.0, 24.0, 12.0]:
			var cell := _nearest_street(center + bearing * float(radius))
			if _streets.region.has_point(cell):
				return Vector3(cell.x, height, cell.y)
	return Vector3.INF


func street_step(from: Vector3, to: Vector3, excluded: Array[RID]) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.73, to + Vector3.UP * 0.73, 1 | BUILDING_BARRIER, excluded)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return to
	var source := _nearest_street(Vector2(from.x, from.z))
	var goal := _nearest_street(Vector2(to.x, to.z))
	if source == Vector2i(-100, -100) or goal == Vector2i(-100, -100):
		return from
	var path := _streets.get_point_path(source, goal)
	for point in path:
		var waypoint := Vector3(point.x, from.y, point.y)
		if from.distance_squared_to(waypoint) > 0.52 * 0.52:
			return waypoint
	return from


func roof_throw_origin() -> Vector3:
	return $Hospital.to_global(Vector3(0, 30.27, -1.25))


func roof_throw_direction() -> Vector3:
	return $Hospital.global_basis.z.normalized()


func _nearest_street(point: Vector2) -> Vector2i:
	var center := Vector2i(point.round())
	var closest := Vector2i(-100, -100)
	var distance := INF
	for y in range(center.y - 2, center.y + 3):
		for x in range(center.x - 2, center.x + 3):
			var cell := Vector2i(x, y)
			if not _streets.region.has_point(cell) or _streets.is_point_solid(cell):
				continue
			var length_squared := Vector2(cell).distance_squared_to(point)
			if length_squared < distance:
				closest = cell
				distance = length_squared
	return closest


func _dress_hospital_entry() -> void:
	var hospital := $Hospital as Node3D
	var stone := BoxMesh.new()
	stone.size = Vector3(1.25, 0.43, 0.58)
	stone.material = PlanterStone
	for side: float in [-1.0, 1.0]:
		var planter := MeshInstance3D.new()
		planter.name = "WestPlanter" if side < 0.0 else "EastPlanter"
		planter.mesh = stone
		planter.position = Vector3(side * 2.66, 0.215, 1.1)
		planter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		planter.visibility_range_end = 65.0
		hospital.add_child(planter)
		var leaves := HospitalFern.instantiate() as Node3D
		leaves.position = Vector3(0.0, 0.19, 0.0)
		leaves.scale = Vector3.ONE * 0.68
		leaves.rotation.y = side * 0.7
		planter.add_child(leaves)
		for mesh: MeshInstance3D in leaves.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.visibility_range_end = 65.0


func _block_street(bounds: AABB) -> void:
	var first := Vector2i(ceilf(bounds.position.x), ceilf(bounds.position.z))
	var last := Vector2i(floorf(bounds.end.x), floorf(bounds.end.z))
	var tiles := Rect2i(first, last - first + Vector2i.ONE).intersection(_streets.region)
	if tiles.has_area():
		_streets.fill_solid_region(tiles)
