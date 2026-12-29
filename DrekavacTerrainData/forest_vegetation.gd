extends Node3D
## Forest floor vegetation across the whole Drekavac forest: the same weeds, nettles, ferns,
## moss and shrubs that dress the campsite (Polyhaven CC0, palace/camp assets), scattered in
## natural patches and streamed around the player in 24 m chunks, like the short grass.
##
## - Deterministic: every chunk is seeded by its coordinates, so plants are always in the same place.
## - Ferns and moss gather around fir trunks; weeds and nettles prefer open forest floor.
## - Stays off trails, rock faces, water, the campsite (already dressed), houses and the palace.
## - Built a few rows per frame (BUILD_BUDGET_USEC), each species one MultiMesh per chunk, so
##   frustum culling and the plants' own mesh LODs work per chunk. No collision, no shadows.
## - Density and distance follow Settings > Graphics > Grass quality and "Small detail distance".

const WorldBounds := preload("res://Models/DrekavacCamp/worldbounds/scripts/world_bounds.gd")
const TerrainHeight := preload("res://DrekavacTerrainData/terrain_height.gd")
const CHUNK_SIZE := 24.0
const CELL := 1.35
const BUILD_BUDGET_USEC := 1500
const TRAIL_LAYER := 5
const FLOOR_IDS := [0, 3, 4, 7]
const TRUNK_CLEARANCE := 0.85
const SHADE_RADIUS := 4.5
const SEED := 90611

## Off, Low, Medium, High, Ultra
const LEVEL_DENSITY := [0.0, 0.45, 0.7, 1.0, 1.2]
const LEVEL_DISTANCE := [0.0, 28.0, 36.0, 45.0, 60.0]

const MESHES := "res://Models/DrekavacCamp/drekavacoldbigruin/models/meshes/"
# path, weight in the open, weight in fir shade, scale min, scale max, follow ground slope
const SPECIES := [
	[MESHES + "ph_weed_plant_02_a_lod0.res", 3.0, 0.5, 2.4, 4.4, false],
	[MESHES + "ph_weed_plant_02_b_lod0.res", 3.0, 0.5, 3.0, 4.4, false],
	[MESHES + "ph_weed_plant_02_c_lod0.res", 2.2, 0.5, 2.0, 4.4, false],
	[MESHES + "ph_weed_plant_02_d_lod0.res", 1.5, 0.4, 2.0, 3.0, false],
	[MESHES + "ph_nettle_plant_small_a_lod0.res", 1.0, 0.3, 2.0, 3.0, false],
	[MESHES + "ph_nettle_plant_medium_a_lod0.res", 1.2, 0.3, 3.0, 4.0, false],
	[MESHES + "ph_nettle_plant_tall_a_lod0.res", 0.7, 0.2, 3.0, 4.2, false],
	[MESHES + "ph_nettle_plant_tall_b_lod0.res", 0.4, 0.1, 3.0, 4.2, false],
	[MESHES + "ph_fern_02_a.res", 0.8, 2.6, 1.0, 1.5, false],
	[MESHES + "ph_fern_02_b.res", 0.6, 2.4, 1.1, 1.6, false],
	[MESHES + "ph_fern_02_c.res", 0.6, 2.2, 1.1, 1.6, false],
	[MESHES + "ph_mosspatch.res", 0.5, 2.4, 1.4, 3.0, true],
	["res://Models/polyhaven/shrub_02/shrub_b.res", 0.22, 0.32, 0.8, 1.3, false],
	["res://Models/polyhaven/shrub_02/shrub_d.res", 0.22, 0.32, 0.8, 1.3, false],
]
## Dec 28, one entry per species: radius of the part that stands on the ground (metres at scale 1) and how far
## the plant leans with the slope (0 upright, 1 flat on it). Before, every plant was set by its centre point
## only, so wide rosettes and ferns hung in the air on the downhill side.
const FOOT := [0.19, 0.12, 0.10, 0.09, 0.02, 0.04, 0.04, 0.01, 0.15, 0.20, 0.22, 0.25, 0.26, 0.30]
const LEAN := [0.9, 0.9, 0.9, 0.9, 0.35, 0.35, 0.35, 0.35, 0.65, 0.65, 0.65, 1.0, 0.35, 0.35]
## Roots go this deep, because the ground texture is displaced a few centimetres down as well as up.
const SINK := 0.025
## A plant that would have to go down further than this hangs over an edge and is left out.
const MAX_DROP := 0.4
## Plants per square metre at High where the patch noise is fully on.
const BASE_DENSITY := 0.8

@export var quality_level := 3:
	set(value):
		quality_level = clampi(value, 0, 4)
		if is_node_ready():
			_reset()

var terrain: Node
var grass: Node
var forest: Node
var meshes: Array[Mesh] = []
var weights_open := PackedFloat32Array()
var weights_shade := PackedFloat32Array()
var patch_noise := FastNoiseLite.new()
var species_noise := FastNoiseLite.new()
var chunks: Dictionary[Vector2i, Node3D] = {}
var pending: Array[Vector2i] = []
var last_center := Vector2.INF
var draw_distance := 45.0
var _detail_scale := 1.0
var _build: Dictionary = {}

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group(&"detail_distance_listener")
	terrain = get_node_or_null("../Terrain3D")
	grass = get_node_or_null("../ShortGrass")
	forest = get_node_or_null("../FirForest")
	for s in SPECIES:
		meshes.append(load(s[0]))
		weights_open.append(s[1])
		weights_shade.append(s[2])
	patch_noise.seed = SEED
	patch_noise.frequency = 0.045
	patch_noise.fractal_octaves = 3
	species_noise.seed = SEED + 7
	species_noise.frequency = 0.11
	_reset()

func set_quality_level(level: int) -> void:
	quality_level = level

## Settings > Graphics > "Small detail distance".
func set_detail_scale(scale: float) -> void:
	_detail_scale = scale
	_reset()

func _reset() -> void:
	for node in chunks.values():
		if is_instance_valid(node):
			node.queue_free()
	chunks.clear()
	pending.clear()
	_build = {}
	last_center = Vector2.INF
	draw_distance = LEVEL_DISTANCE[quality_level] * clampf(_detail_scale, 0.65, 1.6)
	set_process(quality_level > 0 and not Engine.is_editor_hint())

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or terrain == null or terrain.data == null:
		return
	var center := Vector2(camera.global_position.x, camera.global_position.z)
	if center.distance_squared_to(last_center) >= 16.0:
		_update_chunks(center)
	if _build.is_empty() and not pending.is_empty():
		_build = _begin_chunk(pending.pop_back())
	if not _build.is_empty():
		if _continue_chunk(_build, Time.get_ticks_usec() + BUILD_BUDGET_USEC):
			chunks[_build.key] = _finish_chunk(_build)
			_build = {}

func _chunk_center(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(0.5, 0.5)) * CHUNK_SIZE

func _update_chunks(center: Vector2) -> void:
	last_center = center
	var radius := draw_distance + CHUNK_SIZE
	for key: Vector2i in chunks.keys():
		if _chunk_center(key).distance_squared_to(center) > (radius + 8.0) * (radius + 8.0):
			var node := chunks[key]
			if is_instance_valid(node):
				node.queue_free()
			chunks.erase(key)
	pending.clear()
	if not _build.is_empty() and _chunk_center(_build.key).distance_squared_to(center) > radius * radius:
		_build = {}
	var first := Vector2i(((center - Vector2.ONE * radius) / CHUNK_SIZE).floor())
	var last := Vector2i(((center + Vector2.ONE * radius) / CHUNK_SIZE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if chunks.has(key) or (not _build.is_empty() and _build.key == key):
				continue
			if _chunk_center(key).distance_squared_to(center) <= radius * radius \
					and WorldBounds.keeps_area(_chunk_center(key), CHUNK_SIZE * 0.5, WorldBounds.KEEP_SMALL_DETAIL):
				pending.append(key)
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_center(a).distance_squared_to(center) > _chunk_center(b).distance_squared_to(center))

func _begin_chunk(key: Vector2i) -> Dictionary:
	var origin := Vector3(key.x * CHUNK_SIZE, 0.0, key.y * CHUNK_SIZE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, SEED))
	var trunks := PackedVector2Array()
	if forest and forest.has_method("nearby_tree_trunks"):
		var c := origin + Vector3(CHUNK_SIZE * 0.5, 0.0, CHUNK_SIZE * 0.5)
		for t: Transform3D in forest.nearby_tree_trunks(c, CHUNK_SIZE * 0.75 + SHADE_RADIUS):
			trunks.append(Vector2(t.origin.x, t.origin.z))
	var lists := []
	for i in SPECIES.size():
		lists.append([] as Array[Transform3D])
	return {"key": key, "origin": origin, "rng": rng, "row": 0, "trunks": trunks, "lists": lists,
		"cells": int(CHUNK_SIZE / CELL)}

func _continue_chunk(state: Dictionary, deadline: int) -> bool:
	var origin: Vector3 = state.origin
	var rng: RandomNumberGenerator = state.rng
	var cells: int = state.cells
	var trunks: PackedVector2Array = state.trunks
	var lists: Array = state.lists
	var density_scale: float = LEVEL_DENSITY[quality_level]
	var cell_size := CHUNK_SIZE / cells
	while state.row < cells:
		var z: int = state.row
		for x in cells:
			var point := origin + Vector3((x + rng.randf()) * cell_size, 0.0, (z + rng.randf()) * cell_size)
			var keep_roll := rng.randf()
			var pick_roll := rng.randf()
			var yaw := rng.randf() * TAU
			var scale_roll := rng.randf()
			var patch := smoothstep(-0.2, 0.3, patch_noise.get_noise_2d(point.x, point.z))
			var chance := BASE_DENSITY * cell_size * cell_size * density_scale * patch
			if keep_roll > chance:
				continue
			# Shade: distance to the nearest fir trunk.
			var nearest := INF
			var xz := Vector2(point.x, point.z)
			for t in trunks:
				nearest = minf(nearest, t.distance_squared_to(xz))
			nearest = sqrt(nearest)
			if nearest < TRUNK_CLEARANCE:
				continue
			point.y = TerrainHeight.at(terrain, point)
			if not is_finite(point.y):
				continue
			var ids: Vector3 = terrain.data.get_texture_id(point)
			if not ids.is_finite():
				continue
			var base_id := int(roundf(ids.x))
			var over_id := int(roundf(ids.y))
			var dominant := over_id if ids.z > 0.5 else base_id
			if not FLOOR_IDS.has(dominant) or base_id == TRAIL_LAYER or (over_id == TRAIL_LAYER and ids.z > 0.15):
				continue
			var up: Vector3 = terrain.data.get_normal(point)
			if not up.is_finite() or up.y < 0.8:
				continue
			if grass:
				if grass.has_method("_in_camp") and grass.get("camp") != null and grass._in_camp(point, 3.0):
					continue
				if grass.has_method("_in_house") and grass._in_house(point):
					continue
				if grass.has_method("_in_water") and grass.get("river") != null and grass._in_water(point):
					continue
			var shade := 1.0 - smoothstep(1.5, SHADE_RADIUS, nearest)
			var bias := species_noise.get_noise_2d(point.x, point.z) * 0.5 + 0.5
			var species := _pick(pick_roll, shade, bias)
			var spec: Array = SPECIES[species]
			var s := lerpf(spec[3], spec[4], scale_roll)
			var basis := Basis(Vector3.UP, yaw)
			var n := up if spec[5] else Vector3.UP.slerp(up, LEAN[species])
			var right := n.cross(basis.z).normalized()
			basis = Basis(right, n, right.cross(n)).orthonormalized().scaled(Vector3.ONE * s)
			var drop := _hang(point, basis, FOOT[species])
			if drop > MAX_DROP:
				continue
			point.y -= drop + (0.0 if spec[5] else SINK)
			(lists[species] as Array[Transform3D]).append(Transform3D(basis, point - origin))
		state.row = z + 1
		if Time.get_ticks_usec() >= deadline:
			break
	return state.row >= cells

## How far the edge of the plant's foot hangs above the ground when its centre stands on it.
func _hang(point: Vector3, basis: Basis, foot: float) -> float:
	var worst := 0.0
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var edge := point + basis * (direction * foot)
		var height: float = TerrainHeight.at(terrain, edge)
		if is_finite(height):
			worst = maxf(worst, edge.y - height)
	return worst

func _pick(roll: float, shade: float, bias: float) -> int:
	# Neighbouring plants share a species bias, so the floor forms patches instead of confetti.
	var total := 0.0
	var w := PackedFloat32Array()
	w.resize(SPECIES.size())
	for i in SPECIES.size():
		var group_boost := 1.0 + 0.8 * (bias if i % 2 == 0 else 1.0 - bias)
		w[i] = lerpf(weights_open[i], weights_shade[i], shade) * group_boost
		total += w[i]
	var target := roll * total
	for i in w.size():
		target -= w[i]
		if target <= 0.0:
			return i
	return w.size() - 1

func _finish_chunk(state: Dictionary) -> Node3D:
	var holder := Node3D.new()
	holder.position = state.origin
	holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var lists: Array = state.lists
	for i in lists.size():
		var list: Array[Transform3D] = lists[i]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[i]
		mm.instance_count = list.size()
		for j in list.size():
			mm.set_instance_transform(j, list[j])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.visibility_range_end = draw_distance
		node.visibility_range_end_margin = 6.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		holder.add_child(node)
	add_child(holder)
	return holder
