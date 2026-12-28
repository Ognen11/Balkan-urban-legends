extends Node3D

const CityGreenery = preload("res://Models/SerbianDancingLady/city_greenery.gd")
const TownAtmosphere = preload("res://Models/SerbianDancingLady/town_atmosphere.gd")
const LastDanceEnding = preload("res://UI/last_dance_ending.tscn")
const Apparition = preload("res://Models/SerbianDancingLady/lady_apparition.gd")
const ChapterOpening = preload("res://Models/SerbianDancingLady/chapter_opening.gd")
const CityOptimizer = preload("res://Models/SerbianDancingLady/city_optimizer.gd")
const ChapterCheckpoint = preload("res://Items/chapter_checkpoint.gd")
const TownRefuges = preload("res://Models/SerbianDancingLady/town_refuges.gd")
const TownNotes = preload("res://Models/SerbianDancingLady/town_notes.gd")
const HerSong = preload("res://Models/SerbianDancingLady/her_song.gd")
const BuildingFronts = preload("res://Models/SerbianDancingLady/building_fronts.gd")
const BuildingInteriors = preload("res://Models/SerbianDancingLady/building_interiors.gd")
const GramophoneRooms = preload("res://Models/SerbianDancingLady/gramophone_rooms.gd")
const GramophoneClues = preload("res://Models/SerbianDancingLady/gramophone_clues.gd")
const TownSidewalks = preload("res://Models/SerbianDancingLady/town_sidewalks.gd")
const PlotGround = preload("res://Models/SerbianDancingLady/plot_ground.gd")
const LandmarkBuildings = preload("res://CityAssets/Landmarks/landmark_buildings.gd")
const PhoneClips = preload("res://Models/Phone/phone_clips.gd")
## Body positions a retry can start from, after the chapter's own entry road: the restaurant and
## the motel lobby.
const RESTAURANT_ANCHOR := Transform3D(Basis(Vector3.UP, PI), Vector3(-26.3, 1.12, 48.6))
const MOTEL_ANCHOR := Transform3D(Basis.IDENTITY, Vector3(19.4, 1.12, 12.6))
const RESUME_GRACE := 15.0
## Cars at the curb of the longest empty streets. Each one is a place to hide.
const CURB_CARS := [
	["CurbSedan1", preload("res://CityAssets/Props/sedan.tscn"), Vector3(-4.3, 0, -30), 0.0],
	["CurbTruck2", preload("res://CityAssets/Props/truck.tscn"), Vector3(-30, 0, 4.4), PI / 2.0],
	["CurbSedan3", preload("res://CityAssets/Props/sedan.tscn"), Vector3(31, 0, -4.5), -PI / 2.0],
	["CurbHatchback4", preload("res://CityAssets/Props/hatchback.tscn"), Vector3(40.2, 0, -32), 0.0],
	["CurbSedan5", preload("res://CityAssets/Props/sedan.tscn"), Vector3(46.2, 0, 16), PI],
	["CurbTruck6", preload("res://CityAssets/Props/truck.tscn"), Vector3(63, 0, 36.3), PI / 2.0],
	["CurbHatchback7", preload("res://CityAssets/Props/hatchback.tscn"), Vector3(-31, 0, -61.9), -PI / 2.0],
	["CurbHatchback8", preload("res://CityAssets/Props/hatchback.tscn"), Vector3(83.4, 0, 44), PI],
]
## Six gramophones for one player and two more for each friend. The order decides which ones a
## smaller party gets: the first six ring the starting streets, the last ones are the longest walks.
const SOLO_GRAMOPHONES := 6
const GRAMOPHONES_PER_FRIEND := 2
const GRAMOPHONES: Array[NodePath] = [
	^"Apartments3Story/EmptyInterior/Level_02/Apartment_04/GramophoneTable",
	^"Apartments5Story2/EmptyInterior/Level_02/Apartment_03/GramophoneTable",
	^"Apartments5Story/EmptyInterior/Level_02/Apartment_03/GramophoneTable",
	^"Apartments3Story2/EmptyInterior/Level_02/Apartment_04/GramophoneTable",
	^"2_Story_Double2/EnterableApartment/GramophoneTable",
	^"Apartments5Story5/EmptyInterior/Level_02/Apartment_03/GramophoneTable",
	^"3_Story/EnterableApartment/GramophoneTable",
	^"Apartments3Story3/EmptyInterior/Level_02/Apartment_04/GramophoneTable",
	^"2_Story_Double/EnterableApartment/GramophoneTable",
	^"Apartments5Story4/EmptyInterior/Level_02/Apartment_03/GramophoneTable",
	^"CornerApartments/EmptyInterior/Level_02/Apartment_04/GramophoneTable",
	^"Apartments5Story3/EmptyInterior/Level_02/Apartment_03/GramophoneTable",
	^"2_Story/EnterableApartment/GramophoneTable",
	^"4_Story/EnterableApartment/GramophoneTable",
]
## One for each of her stages.
const HER_HINTS := [
	"Hint: Every gramophone plays her song. If the song bends out of tune, it is her.",
	"Hint: She dances faster now. If the song bends out of tune, it is her.",
	"Hint: She has stopped dancing. She watches you from the corners.",
	"Hint: The music has stopped. When the streetlights stutter, she is near.",
]
const BUILDING_BARRIER := 1 << 17
const GLOW_LEVELS: Array[float] = [0.0, 0.3, 0.6, 0.6, 0.5, 0.25, 0.0]
const CITY_INTERIOR_LAYER := 1 << 17
const HOSPITAL_INTERIOR_LAYER := 1 << 18
const HOSPITAL_EXTERIOR_LAYER := 1 << 12
const HALL_APPARITION_LAYER := 1 << 13
const MIRROR_GLASS_LAYER := 1 << 14
const HALL_EXIT := AABB(Vector3(-10.8, 3.45, -7.9), Vector3(8.5, 1.5, 1.38))
const HALL_APPARITION_POINT := Vector3(4.7, 3.04, -7.05)
## How close beside her the wall is when she stands at a corner.
const CORNER_REACH := 1.8
const NO_STREET_CELL := Vector2i(10000, 10000)

var _buildings: Dictionary[Node3D, AABB] = {}
@onready var _player: CharacterBody3D = $CharacterBody3D2
var _streets := AStarGrid2D.new()
var _gramophone_total := 0
var _gramophones_broken := 0
var _hall_scare_pending := false
@onready var _scare_building: Node3D = $Apartments3Story
var dance_photo: Texture2D
var level_finished := false
var _optimizer: CityOptimizer
var _checkpoint: ChapterCheckpoint
var _refuges: TownRefuges


func _enter_tree() -> void:
	if _optimizer:
		return
	_remove_spare_gramophones()
	LandmarkBuildings.build(self)
	_optimizer = CityOptimizer.new()
	_optimizer.name = "CityOptimizer"
	add_child(_optimizer)
	_optimizer.batch_scenery(self, [$CharacterBody3D, $CharacterBody3D2])


## Runs before the scenery is batched, so nothing of a spare gramophone is left behind.
func _remove_spare_gramophones() -> void:
	var friends := maxi(Party.chapter_player_count - 1, 0)
	var count := SOLO_GRAMOPHONES + GRAMOPHONES_PER_FRIEND * friends
	for path in GRAMOPHONES.slice(count):
		var spare := get_node(path)
		spare.get_parent().remove_child(spare)
		spare.queue_free()


func _ready() -> void:
	_checkpoint = ChapterCheckpoint.new()
	_checkpoint.name = "ChapterCheckpoint"
	add_child(_checkpoint)
	_checkpoint.setup(_player, "serbian_dancing_lady", [_player.global_transform, RESTAURANT_ANCHOR, MOTEL_ANCHOR])
	if Party.in_game():
		# The ground is normally only solid around the camera. A friend's call can send her far from it.
		($Terrain3D as Terrain3D).collision.mode = Terrain3DCollision.FULL_GAME
	_close_cabinet_doors()
	var night: Environment = $WorldEnvironment.environment
	night.adjustment_saturation = 0.92
	night.adjustment_contrast = 1.03
	night.glow_enabled = true
	night.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	night.glow_intensity = 1.6
	night.glow_bloom = 0.0
	# Any lower and the Lady's white dress glows in the flashlight.
	night.glow_hdr_threshold = 1.2
	for level in GLOW_LEVELS.size():
		night.set_glow_level(level, GLOW_LEVELS[level])
	# The settings menu keeps the fog around the lamps on from Medium up.
	night.set_meta(&"lamp_fog", true)
	var fence := $CityFencePerimeter
	var northwest := Vector2i(ceili(fence.get_node("West").position.x), ceili(fence.get_node("North").position.z))
	var southeast := Vector2i(floori(fence.get_node("East").position.x), floori(fence.get_node("South").position.z))
	_streets.region = Rect2i(northwest, southeast - northwest + Vector2i.ONE)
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
	for entry: Array in CURB_CARS:
		var car: Node3D = entry[1].instantiate()
		car.name = entry[0]
		car.position = $ParkedVehicles.to_local(entry[2])
		car.rotation.y = entry[3]
		$ParkedVehicles.add_child(car)
	for vehicle: StaticBody3D in $ParkedVehicles.get_children() + get_tree().get_nodes_in_group(&"ambulance"):
		if not is_ancestor_of(vehicle):
			continue
		var body: CollisionShape3D = vehicle.get_node("BodyCollision")
		var size: Vector3 = body.shape.size
		_block_street((body.global_transform * AABB(-size * 0.5, size)).grow(0.39))
	for pole: Node3D in $Streetlights.get_children():
		var point := Vector2(pole.global_position.x, pole.global_position.z)
		var cell := Vector2i(point.round())
		if _streets.region.has_point(cell):
			_streets.set_point_solid(cell)

	var greenery := CityGreenery.new()
	greenery.name = "StreetGreenery"
	add_child(greenery)
	greenery.populate(self)

	# Landmark lots are baked scenes placed in the level; keep the Lady out of their buildings.
	for lot: Node3D in get_tree().get_nodes_in_group(&"town_landmark"):
		if not is_ancestor_of(lot) or not lot.has_meta(&"footprint"):
			continue
		var rect: Rect2 = lot.get_meta(&"footprint")
		var footprint := AABB(lot.to_global(Vector3(rect.position.x, 0.0, rect.position.y)), Vector3.ZERO)
		footprint = footprint.expand(lot.to_global(Vector3(rect.end.x, 6.0, rect.end.y)))
		var volume := BoxShape3D.new()
		volume.size = footprint.size
		var block := CollisionShape3D.new()
		block.shape = volume
		block.position = to_local(footprint.get_center())
		barriers.add_child(block)
		_block_street(footprint.grow(0.42))
	# Street props baked into StreetDetail (bins, poles, dumped furniture): keep them off the Lady's route grid.
	for body: StaticBody3D in get_tree().get_nodes_in_group(&"street_obstacle"):
		if not is_ancestor_of(body):
			continue
		for shape: CollisionShape3D in body.get_children():
			var size := Vector3.ONE * 0.6
			if shape.shape is BoxShape3D:
				size = (shape.shape as BoxShape3D).size
			elif shape.shape is CylinderShape3D:
				var cylinder := shape.shape as CylinderShape3D
				size = Vector3(cylinder.radius * 2.0, cylinder.height, cylinder.radius * 2.0)
			_block_street((shape.global_transform * AABB(-size * 0.5, size)).grow(0.3))
	_block_street_props()
	var atmosphere := TownAtmosphere.new()
	atmosphere.name = "TownAtmosphere"
	add_child(atmosphere)
	atmosphere.populate(self, _player)

	var lady: CharacterBody3D = $CharacterBody3D
	var player_center := Vector2(_player.global_position.x, _player.global_position.z)
	var spawn_direction := Vector2(lady.global_position.x, lady.global_position.z) - player_center
	var lady_start := nearby_street_point(player_center, spawn_direction.normalized(), lady.global_position.y)
	if lady_start != Vector3.INF:
		lady.global_position = lady_start
		lady.reset_physics_interpolation()

	_prepare_building_lighting()
	if Party.in_game():
		_add_party_pickups($Restaurant/SledgehammerPickup, Vector3(0, 0, -0.7))
		_add_party_pickups($Restaurant/EmptyInterior/DiningRoom/HeadlampPickup, Vector3(0.46, 0, 0))
	for gramophone in get_tree().get_nodes_in_group("gramophone"):
		if is_ancestor_of(gramophone):
			_gramophone_total += 1
			if _checkpoint.marked(_gramophone_mark(gramophone)):
				gramophone.break_apart(false)
			_gramophones_broken += int(gramophone.broken)
			gramophone.instrument_broken.connect(_on_gramophone_broken.bind(gramophone))
	_change_her()
	var scare_gramophone := _scare_building.get_node(^"EmptyInterior/Level_02/Apartment_04/GramophoneTable")
	if not scare_gramophone.broken:
		scare_gramophone.instrument_broken.connect(_arm_hall_scare)
	if _gramophone_total > 0:
		AdventureInventory.item_added.connect(_on_objective_item_added)
		_update_objective()
	var opening := ChapterOpening.new()
	opening.name = "ChapterOpening"
	add_child(opening)
	opening.setup(self, _player)
	if _checkpoint.resumed and not lady.scripted:
		lady.release_to_patrol(RESUME_GRACE)
	var song := HerSong.new()
	song.name = "HerSong"
	lady.add_child(song)
	song.setup(lady, _player)
	_refuges = TownRefuges.new()
	_refuges.name = "TownRefuges"
	add_child(_refuges)
	_refuges.setup(self, _player, [$Restaurant, $Motel])
	var notes := TownNotes.new()
	notes.name = "TownNotes"
	add_child(notes)
	notes.populate(self)
	var clips := PhoneClips.new()
	clips.name = "PhoneClips"
	add_child(clips)
	clips.setup(self, _player, _checkpoint)
	var rooms := GramophoneRooms.new()
	rooms.clear(self)
	_optimizer.trim_distant_detail(self, [_player, lady, opening], CITY_INTERIOR_LAYER | HOSPITAL_INTERIOR_LAYER)
	LandmarkBuildings.clear_walls(self, $Restaurant, AABB(Vector3(-7.6, 0, -12), Vector3(15.2, 6, 13)))
	LandmarkBuildings.clear_walls(self, $Motel, AABB(Vector3(-15, 0, -15), Vector3(26, 10, 16)))
	# After the optimizer, which needs the walls' own materials.
	BuildingFronts.new().build(self)
	var interiors := BuildingInteriors.new()
	interiors.build(self)
	rooms.build(self, interiors.paint)
	var clues := GramophoneClues.new()
	clues.name = "GramophoneClues"
	add_child(clues)
	clues.populate(self)
	TownSidewalks.new().build(self)
	var plots := PlotGround.new()
	plots.name = "PlotGround"
	add_child(plots)
	plots.build(self)


func _close_cabinet_doors() -> void:
	# The cabinet model ships with both doors swung 16 degrees open, so they cut through each other.
	for door: Node3D in find_children("modern_wooden_cabinet_door_*", "Node3D", true, false):
		door.basis = Basis.IDENTITY


func building_bounds() -> Array[AABB]:
	var bounds: Array[AABB] = []
	for building in _buildings:
		bounds.append(_buildings[building].grow(0.12))
	return bounds


func _add_party_pickups(original: Area3D, spacing: Vector3) -> void:
	for index in range(1, Party.chapter_player_count):
		var pickup := original.duplicate() as Area3D
		pickup.name = "%s%d" % [original.name, index + 1]
		pickup.position = original.position + spacing * index
		original.get_parent().add_child(pickup)


func _on_objective_item_added(item_id: StringName) -> void:
	if item_id == &"patient_list":
		_player.show_interaction_message("Patient list: %d of %d pieces." % [AdventureInventory.patient_list_pieces(), AdventureInventory.PATIENT_LIST_PIECES])
	if item_id in [&"headlamp", &"sledgehammer", &"patient_list"]:
		_update_objective()
		_checkpoint.request()


func _gramophone_mark(gramophone: Node) -> String:
	return "gramophone/%s" % get_path_to(gramophone)


## The restaurant and the motel are safe until the last dance begins.
func is_refuge(building: Node3D) -> bool:
	return building != null and _refuges != null and _refuges.shelters(building)


func _on_gramophone_broken(gramophone: Node) -> void:
	_gramophones_broken += 1
	_change_her()
	_checkpoint.mark(_gramophone_mark(gramophone))
	_checkpoint.request()
	if _gramophones_broken == _gramophone_total and _player.has_inventory_item(&"sledgehammer"):
		_show_gramophone_progress()
		await get_tree().create_timer(0.65, false).timeout
	_update_objective()


## Every broken gramophone brings her closer to her next stage. The last one plays no music.
func _change_her() -> void:
	var lady: CharacterBody3D = $CharacterBody3D
	lady.set_stage(_gramophones_broken, _gramophone_total)
	for gramophone in get_tree().get_nodes_in_group("gramophone"):
		if is_ancestor_of(gramophone):
			gramophone.silenced = lady.stage == lady.Stage.SILENCE


func _show_gramophone_progress() -> void:
	var progress := float(_gramophones_broken) / _gramophone_total
	_player.set_objective_text("Gramophones Broken: %d/%d" % [_gramophones_broken, _gramophone_total], progress, HER_HINTS[$CharacterBody3D.stage])


func _update_objective() -> void:
	if not _player.has_inventory_item(&"headlamp"):
		_player.set_objective_text("Find the headlamp", -1.0, "Hint: Restaurant, next to the sledgehammer")
	elif not _player.has_inventory_item(&"sledgehammer"):
		_player.set_objective_text("Find a sledgehammer", -1.0, "Hint: Restaurant")
	elif _gramophones_broken < _gramophone_total:
		_show_gramophone_progress()
	elif not AdventureInventory.quest_complete(&"patient_list"):
		var found: int = AdventureInventory.patient_list_pieces()
		var lowest: Area3D  # the hint is for the missing piece nearest the ground
		for piece: Area3D in get_tree().get_nodes_in_group(&"patient_piece"):
			if is_ancestor_of(piece) and not AdventureInventory.collected.has(AdventureInventory.source_key(piece)) and (not lowest or piece.global_position.y < lowest.global_position.y):
				lowest = piece
		_player.set_objective_text("Patient List Pieces: %d/%d" % [found, AdventureInventory.PATIENT_LIST_PIECES],
			float(found) / AdventureInventory.PATIENT_LIST_PIECES, lowest.hint if lowest else "")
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


## A friend photographed her.
func receive_dance_photo(photo: Texture2D) -> void:
	if not dance_photo:
		dance_photo = photo
		_update_objective()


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
	if _hall_scare_pending:
		_try_hall_scare()


func _arm_hall_scare() -> void:
	_hall_scare_pending = true


func _try_hall_scare() -> void:
	if not HALL_EXIT.has_point(_scare_building.to_local(_player.global_position)):
		return
	var camera: Camera3D = _player.camera
	var target := _scare_building.to_global(HALL_APPARITION_POINT + Vector3.UP * 1.43)
	if not camera.current or not camera.is_position_in_frustum(target):
		return
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target, 1, [_player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return
	_hall_scare_pending = false
	Apparition.appear(_scare_building, HALL_APPARITION_POINT, -PI * 0.5, HALL_APPARITION_LAYER)


func _prepare_building_lighting() -> void:
	var interior_layers := CITY_INTERIOR_LAYER | HOSPITAL_INTERIOR_LAYER
	for light: Light3D in find_children("*", "Light3D", true, false):
		if light.is_in_group("hospital_interior_light"):
			light.light_cull_mask = HOSPITAL_INTERIOR_LAYER
		elif light.is_in_group("hospital_facade_light"):
			light.light_cull_mask = HOSPITAL_EXTERIOR_LAYER
		elif light.is_in_group("restaurant_pickup_light"):
			light.light_cull_mask = CITY_INTERIOR_LAYER
		elif light != _player.flashlight and not light.is_in_group("remote_headlamp_beam"):
			light.light_cull_mask &= ~(interior_layers | HALL_APPARITION_LAYER)
	_player.flashlight.light_cull_mask |= interior_layers
	var dark_materials: Dictionary[BaseMaterial3D, BaseMaterial3D] = {}
	var split_facades: Dictionary[Mesh, Array] = {}
	for building: Node3D in _buildings:
		var layer := HOSPITAL_INTERIOR_LAYER if building == $Hospital else CITY_INTERIOR_LAYER
		var front_entrance := building.get_node_or_null(^"Doors/FrontEntrance")
		for path: NodePath in [^"EmptyInterior", ^"EnterableApartment", ^"Furnishings", ^"Hallway", ^"Doors", ^"SledgehammerPickup"]:
			var section := building.get_node_or_null(path)
			if not section:
				continue
			for geometry: GeometryInstance3D in section.find_children("*", "GeometryInstance3D", true, false):
				if front_entrance and front_entrance.is_ancestor_of(geometry):
					continue
				_darken_geometry(geometry, layer, dark_materials)
		if building.has_node(^"Landmark"):
			continue  # its old outer walls are not drawn
		for facade: MeshInstance3D in building.get_node(^"Exterior").find_children("*", "MeshInstance3D", true, false):
			if facade.name == &"InteriorPlaster":
				_darken_geometry(facade, layer, dark_materials)
			else:
				_isolate_facade_interior(facade, layer, split_facades, dark_materials)
				if building == $Hospital and facade.layers != HOSPITAL_INTERIOR_LAYER:
					facade.layers = HOSPITAL_EXTERIOR_LAYER
	# Every bottle and pack stands indoors.
	for geometry: GeometryInstance3D in $Supplies.find_children("*", "GeometryInstance3D", true, false):
		var in_hospital := $Supplies/Hospital.is_ancestor_of(geometry)
		_darken_geometry(geometry, HOSPITAL_INTERIOR_LAYER if in_hospital else CITY_INTERIOR_LAYER, dark_materials)


func _darken_geometry(geometry: GeometryInstance3D, layer: int, dark_materials: Dictionary[BaseMaterial3D, BaseMaterial3D]) -> void:
	if geometry.layers != MIRROR_GLASS_LAYER:
		geometry.layers = layer
	geometry.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if geometry.material_override:
		geometry.material_override = _interior_material(geometry.material_override, dark_materials)
	elif geometry is MeshInstance3D and geometry.mesh:
		for surface in geometry.mesh.get_surface_count():
			var material: Material = geometry.get_active_material(surface)
			geometry.set_surface_override_material(surface, _interior_material(material, dark_materials))


func _interior_material(material: Material, dark_materials: Dictionary[BaseMaterial3D, BaseMaterial3D]) -> Material:
	var base := material as BaseMaterial3D
	if not base:
		return material
	if not dark_materials.has(base):
		var dark := base.duplicate() as BaseMaterial3D
		dark.disable_ambient_light = true
		dark.disable_fog = true
		dark_materials[base] = dark
	return dark_materials[base]


func _isolate_facade_interior(facade: MeshInstance3D, layer: int, split_facades: Dictionary[Mesh, Array],
		dark_materials: Dictionary[BaseMaterial3D, BaseMaterial3D]) -> void:
	# Downtown wall modules combine interior plaster and exterior masonry in one mesh.
	var source := facade.mesh as ArrayMesh
	if not source:
		return
	if not split_facades.has(source):
		var inside: Array[int] = []
		var outside: Array[int] = []
		for surface in source.get_surface_count():
			var material := source.surface_get_material(surface)
			if material and material.resource_name.begins_with("MI_Interior"):
				inside.append(surface)
			else:
				outside.append(surface)
		if inside.is_empty() or outside.is_empty():
			split_facades[source] = [inside, outside]
		else:
			split_facades[source] = [inside, outside, _mesh_without_surfaces(source, outside), _mesh_without_surfaces(source, inside)]
	var parts := split_facades[source]
	var inside: Array[int] = parts[0]
	var outside: Array[int] = parts[1]
	if inside.is_empty():
		return
	if outside.is_empty():
		_darken_geometry(facade, layer, dark_materials)
		return
	var materials: Array[Material] = []
	for surface in source.get_surface_count():
		materials.append(facade.get_active_material(surface))
	var interior := MeshInstance3D.new()
	interior.name = "InteriorWall"
	interior.mesh = parts[2]
	interior.cast_shadow = facade.cast_shadow
	for index in inside.size():
		interior.set_surface_override_material(index, materials[inside[index]])
	_darken_geometry(interior, layer, dark_materials)
	facade.add_child(interior)
	facade.material_override = null
	facade.mesh = parts[3]
	for index in outside.size():
		facade.set_surface_override_material(index, materials[outside[index]])


func _mesh_without_surfaces(source: ArrayMesh, surfaces: Array[int]) -> ArrayMesh:
	var mesh := source.duplicate() as ArrayMesh
	mesh.shadow_mesh = null
	for index in range(surfaces.size() - 1, -1, -1):
		mesh.surface_remove(surfaces[index])
	return mesh


func building_at(feet: Vector3) -> Node3D:
	for building in _buildings:
		if _buildings[building].has_point(feet + Vector3.UP * 0.72):
			return building
	return null


func nearby_street_point(center: Vector2, direction: Vector2, height: float) -> Vector3:
	for angle in [0.0, -PI / 4.0, PI / 4.0, -PI / 2.0, PI / 2.0, -3.0 * PI / 4.0, 3.0 * PI / 4.0, PI]:
		var bearing := direction.rotated(angle)
		for radius in [31.0, 38.0, 24.0, 18.0]:
			var cell := _nearest_street(center + bearing * float(radius))
			if _streets.region.has_point(cell):
				return Vector3(cell.x, height, cell.y)
	return Vector3.INF


func can_watch(spot: Vector3, eye: Vector3, nearest: float, farthest: float, excluded: Array[RID]) -> bool:
	var distance := (eye - spot).slide(Vector3.UP).length()
	if distance < nearest or distance > farthest:
		return false
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.5, eye, 1 | BUILDING_BARRIER, excluded)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## A place on the street that sees the player from beside a building's corner, as near to `from` as
## there is. Nothing is a corner when a wall or roof is between the player and the whole street.
func watching_corner(eye: Vector3, from: Vector3, nearest: float, farthest: float, avoid: Vector3, excluded: Array[RID]) -> Vector3:
	var space := get_world_3d().direct_space_state
	var best := Vector3.INF
	for radius: float in [nearest + 1.0, (nearest + farthest) * 0.5, farthest - 1.0]:
		for step in 32:
			var cell := _nearest_street(Vector2(eye.x, eye.z) + Vector2.RIGHT.rotated(step * TAU / 32.0) * radius)
			if cell == NO_STREET_CELL:
				continue
			var spot := Vector3(cell.x, from.y, cell.y)
			if spot.distance_squared_to(avoid) < 36.0:
				continue
			if best.is_finite() and from.distance_squared_to(spot) >= from.distance_squared_to(best):
				continue
			if not can_watch(spot, eye, nearest, farthest, excluded):
				continue
			var head := spot + Vector3.UP * 1.5
			var gap := (eye - spot).slide(Vector3.UP)
			var side := gap.normalized().cross(Vector3.UP) * CORNER_REACH
			for offset: Vector3 in [side, -side]:
				var wall := PhysicsRayQueryParameters3D.create(head + offset, head + offset + gap * 0.3, BUILDING_BARRIER)
				wall.hit_from_inside = true
				if not space.intersect_ray(wall).is_empty():
					best = spot
					break
	return best


## The point itself when it is on open street, or the nearest street to it.
func closest_street_point(point: Vector3) -> Vector3:
	var center := Vector2(point.x, point.z)
	for radius in range(0, 60, 2):
		var best := NO_STREET_CELL
		for step in (16 if radius > 0 else 1):
			var cell := _nearest_street(center + Vector2.RIGHT.rotated(step * TAU / 16.0) * radius)
			if cell != NO_STREET_CELL and (best == NO_STREET_CELL
					or center.distance_squared_to(cell) < center.distance_squared_to(best)):
				best = cell
		if best != NO_STREET_CELL:
			return Vector3(best.x, point.y, best.y)
	return Vector3.INF


## Whether she can walk straight there: clear at both shoulders as well as down the middle.
func _is_open_street(from: Vector3, to: Vector3, excluded: Array[RID]) -> bool:
	var shoulder := (to - from).slide(Vector3.UP).normalized().cross(Vector3.UP) * 0.3
	for side: Vector3 in [Vector3.ZERO, shoulder, -shoulder, shoulder * 0.5, -shoulder * 0.5]:
		var offset := side + Vector3.UP * 0.73
		var ray := PhysicsRayQueryParameters3D.create(from + offset, to + offset, 1 | BUILDING_BARRIER, excluded)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return false
	return true


func street_step(from: Vector3, to: Vector3, excluded: Array[RID]) -> Vector3:
	if _is_open_street(from, to, excluded):
		return to
	var source := _nearest_street(Vector2(from.x, from.z))
	var goal := _nearest_street(Vector2(to.x, to.z))
	if source == NO_STREET_CELL or goal == NO_STREET_CELL:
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
	var closest := NO_STREET_CELL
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


## Keeps the Lady's routes off everything solid that the lists above leave out, such as the kiosk, the
## burned-out car, the fountain and the park's fences, trees and benches.
func _block_street_props() -> void:
	# Bodies are only in the physics space after a physics frame.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var lady: CharacterBody3D = $CharacterBody3D
	var body := CapsuleShape3D.new()
	# Half a cell, so that a thin fence between two cells blocks them both.
	body.radius = 0.5
	body.height = 1.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = lady.collision_mask
	query.exclude = [lady.get_rid(), _player.get_rid()]
	var space := get_world_3d().direct_space_state
	for y in range(_streets.region.position.y, _streets.region.end.y):
		for x in range(_streets.region.position.x, _streets.region.end.x):
			var cell := Vector2i(x, y)
			if _streets.is_point_solid(cell):
				continue
			query.transform.origin = Vector3(x, 1.15, y)
			if not space.intersect_shape(query, 1).is_empty():
				_streets.set_point_solid(cell)


func _block_street(bounds: AABB) -> void:
	var first := Vector2i(ceilf(bounds.position.x), ceilf(bounds.position.z))
	var last := Vector2i(floorf(bounds.end.x), floorf(bounds.end.z))
	var tiles := Rect2i(first, last - first + Vector2i.ONE).intersection(_streets.region)
	if tiles.has_area():
		_streets.fill_solid_region(tiles)
