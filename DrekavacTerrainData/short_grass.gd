@tool
extends Node3D

enum Quality { OFF, LOW, HIGH }

@export var quality: Quality = Quality.LOW:
	set(value):
		if quality == value:
			return
		quality = value
		if is_node_ready():
			_reset()

@export var preview_in_editor := true:
	set(value):
		preview_in_editor = value
		if Engine.is_editor_hint() and is_node_ready():
			_reset()
@export_tool_button("Refresh Grass Preview") var refresh_preview: Callable = _reset

## Settings-menu grass levels (Off, Low, Medium, High, Ultra). High matches the level's
## authored look (HIGH density, 42 m); the others only change density and distance.
const LEVEL_CELLS := [0, 19, 19, 25, 25]
const LEVEL_DISTANCE := [0.0, 26.0, 32.0, 42.0, 50.0]
var quality_level := -1
## Main-thread time a chunk build may use per frame; the rest continues next frame.
const BUILD_BUDGET_USEC := 1500
## Blades beyond FAR_BLADES are fully faded out by the shader at this distance (see the shader's
## smoothstep(12, 17)), so a chunk whose nearest point is further away can use the far mesh
## without any visible change.
const FAR_SWITCH_DISTANCE := 17.0
var _build: Dictionary = {}

func set_quality_level(level: int) -> void:
	level = clampi(level, 0, 4)
	if level == quality_level:
		return
	quality_level = level
	if level == 0:
		quality = Quality.OFF
	else:
		var wanted := Quality.HIGH if LEVEL_CELLS[level] >= 25 else Quality.LOW
		if quality != wanted:
			quality = wanted  # setter resets
		else:
			_reset()

const WorldBounds := preload("res://Models/DrekavacCamp/worldbounds/scripts/world_bounds.gd")
const TerrainHeight := preload("res://DrekavacTerrainData/terrain_height.gd")
const CHUNK_SIZE := 8.0
const NEAR_CHUNK_RADIUS := 24.0
const FAR_BLADES := 18
# Editor-only preview limits (the game itself is unaffected).
const EDITOR_DRAW_DISTANCE := 20.0
const EDITOR_CELLS := 12
const TRAIL_LAYER := 5
# Includes the widest tuft at maximum scale, on a slope, at full wind bend.
const TUFT_CLEARANCE := 1.05
# Ground this much above the water surface (or lower) counts as river and stays grass-free.
const WATER_GRASS_MARGIN := 0.12
const GRASS_SHADER := preload("res://DrekavacTerrainData/short_grass.gdshader")
# Terrain texture ids that carry grass: mud forest, leaf gravel and the forest ground paint.
const GRASS_IDS := [0, 3, 7]
# Fallback floor colours, only used if a terrain albedo cannot be read back at runtime.
const FALLBACK_COLOR := Color(0.40, 0.37, 0.26)
# The blades are tinted with the measured floor colour, then lifted slightly so they read against it.
const GRASS_LIFT := 1.14
const GRASS_SATURATION := 1.12
# Dec 20: the floor colour alone made the forest grass rust-orange. Blend part of the way toward a
# natural dry-olive grass so blades still follow the ground but read as grass.
const GRASS_NATURAL := Color(0.34, 0.35, 0.19)
const GRASS_NATURAL_MIX := 0.4
# Terrain3D displaces the ground up to a few cm above its height; raise the roots so they are not buried.
const ROOT_LIFT := 0.05
# Dec 28: the blades reach this far below their tuft. Before, they ended ROOT_LIFT above smooth ground (the
# mountain meadow is only displaced by millimetres) and up to 25 cm above it on uneven slopes and ledges.
const ROOT_DEPTH := 0.17
# Village overhaul (Dec 2026): buildings are excluded with oriented boxes (their own local
# bounds) instead of world-axis rectangles, so rotated houses no longer leave bare corners.
const HOUSE_MARGIN := 0.3
# Inside the village only the trampled ground around the camp fire stays grass-free; the
# lanes are painted with the trail texture and keep their grass right up to the edges.
const CAMP_FIRE_CLEARING := 2.4
const VILLAGE_TRAIL_CLEARANCE := 0.3
# Dec 27: outside the village the grass is cleared only where the trail is really visible, and in
# circles. Clearing a square around every faint trail sample left hard-edged black patches.
const TRAIL_VISIBLE := 0.35
const TRAIL_CLEARANCE := 1.25
# The ground under these textures was brightened (it was nearly black without grass). The blades keep
# the colour they were tuned with.
const GRASS_TINTS := {3: Color(0.33183, 0.3623615, 0.2974853), 7: Color(0.36862746, 0.32941177, 0.29411766)}

@onready var terrain: Terrain3D = $"../Terrain3D"
@onready var river = $"../River"
@onready var camp: CollisionShape3D = $"../Campside/CampBoundary/Shape"
@onready var camp_fire: Node3D = get_node_or_null("../Campside/stone_fire_pit_1k/stone_fire_pit")

var chunks: Dictionary[Vector2i, MultiMeshInstance3D] = {}
var pending: Array[Vector2i] = []
var last_center := Vector2.INF
var material := ShaderMaterial.new()
var near_mesh: ArrayMesh
var far_mesh: ArrayMesh
var draw_distance := 32.0
var patch_noise := FastNoiseLite.new()
var floor_colors := {}
var house_rects: Array[Rect2] = []
# Oriented building footprints: [inverse global transform, local AABB grown by HOUSE_MARGIN].
var house_boxes: Array = []

func _ready() -> void:
	material.shader = GRASS_SHADER
	material.set_shader_parameter("blade_texture", preload("res://DrekavacTerrainData/bermuda_blade_albedo.res"))
	patch_noise.seed = 3917
	patch_noise.frequency = 0.16
	patch_noise.fractal_octaves = 2
	_find_houses()
	_reset()

# Average colour of one terrain texture as it is shown on the ground (albedo x tint), in sRGB.
func _floor_color(id: int) -> Color:
	if floor_colors.has(id):
		return floor_colors[id]
	var color := FALLBACK_COLOR
	var list := terrain.assets.texture_list
	if id < list.size() and list[id] != null:
		var asset: Terrain3DTextureAsset = list[id]
		var texture := asset.albedo_texture
		if texture != null:
			var image := texture.get_image()
			if image != null:
				# Work on a copy: with the editor build get_image() returns the texture's shared cached image,
				# and shrinking that one turned the terrain into a grey checkerboard on the next rebuild.
				image = image.duplicate() as Image
				if image.is_compressed():
					image.decompress()
				image.convert(Image.FORMAT_RGBA8)
				image.resize(16, 16, Image.INTERPOLATE_LANCZOS)
				var sum := Vector3.ZERO
				for y in 16:
					for x in 16:
						var pixel := image.get_pixel(x, y)
						sum += Vector3(pixel.r, pixel.g, pixel.b)
				sum /= 256.0
				color = Color(sum.x, sum.y, sum.z) * (GRASS_TINTS[id] as Color if GRASS_TINTS.has(id) else asset.albedo_color)
				color.a = 1.0
	# Lift the brightness a touch and push the saturation so blades separate from the ground.
	var grey := (color.r + color.g + color.b) / 3.0
	color = Color(
		grey + (color.r - grey) * GRASS_SATURATION,
		grey + (color.g - grey) * GRASS_SATURATION,
		grey + (color.b - grey) * GRASS_SATURATION) * GRASS_LIFT
	color = color.lerp(GRASS_NATURAL, GRASS_NATURAL_MIX)
	color.a = 1.0
	floor_colors[id] = color
	return color

# Keeps tufts out of the houses and the church (the camp boundary alone is not tight enough).
func _find_houses() -> void:
	house_rects.clear()
	house_boxes.clear()
	var campside := get_node_or_null("../Campside")
	if campside == null:
		return
	for building in ["RuinedChurch", "WestHouseRuin", "EastHouseRuin"]:
		var node := campside.get_node_or_null(building) as Node3D
		if node == null:
			continue
		var to_local := node.global_transform.affine_inverse()
		var box := AABB()
		var first := true
		for child in node.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := child as MeshInstance3D
			if mesh_node.mesh == null:
				continue
			# Bounds in the building's own space, so the footprint follows its rotation.
			var local_box := (to_local * mesh_node.global_transform) * mesh_node.get_aabb()
			box = local_box if first else box.merge(local_box)
			first = false
		if not first:
			house_boxes.append([to_local, box.grow(HOUSE_MARGIN)])
	# The village shed is its own mesh; the woodshed and the other sheds' roofs are inside the boxes above.
	var shed := campside.get_node_or_null("VillageOverhaul/Outbuildings/Shed") as MeshInstance3D
	if shed != null and shed.mesh != null:
		house_boxes.append([shed.global_transform.affine_inverse(), shed.get_aabb()])
	_find_scatter_exclusions()

## Other structures (e.g. the palace ruins) mark their footprint with BoxShape3D collision
## shapes in the "terrain_scatter_exclusion" group; grass stays out of them.
var exclusion_boxes: Array[CollisionShape3D] = []
func _find_scatter_exclusions() -> void:
	exclusion_boxes.clear()
	for node in get_tree().get_nodes_in_group("terrain_scatter_exclusion"):
		if node is CollisionShape3D and node.shape is BoxShape3D:
			exclusion_boxes.append(node)

func _in_exclusion(point: Vector3) -> bool:
	for shape in exclusion_boxes:
		if not is_instance_valid(shape):
			continue
		var local := shape.to_local(point)
		var half: Vector3 = shape.shape.size * 0.5
		if absf(local.x) <= half.x and absf(local.z) <= half.z:
			return true
	return false

func _in_house(point: Vector3) -> bool:
	var xz := Vector2(point.x, point.z)
	for rect in house_rects:
		if rect.has_point(xz):
			return true
	for entry in house_boxes:
		var local: Vector3 = entry[0] * point
		var box: AABB = entry[1]
		if local.x >= box.position.x and local.x <= box.end.x and local.z >= box.position.z and local.z <= box.end.z:
			return true
	return _in_exclusion(point)

func _in_camp(point: Vector3, margin: float) -> bool:
	if camp == null:
		return false
	var local := camp.to_local(point)
	var half := (camp.shape as BoxShape3D).size * 0.5
	return absf(local.x) <= half.x + margin and absf(local.z) <= half.z + margin

func _grass_weight(ids: Vector3, id: int) -> float:
	return (1.0 - ids.z if int(roundf(ids.x)) == id else 0.0) + (ids.z if int(roundf(ids.y)) == id else 0.0)

func _reset() -> void:
	floor_colors.clear()
	if Engine.is_editor_hint() and is_instance_valid(river):
		river._rebuild_channel()
	for node in chunks.values():
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	chunks.clear()
	pending.clear()
	last_center = Vector2.INF
	if quality != Quality.OFF and near_mesh == null:
		near_mesh = _make_tuft(72, 3)
		far_mesh = _make_tuft(FAR_BLADES, 2)
	draw_distance = 42.0 if quality == Quality.HIGH else 32.0
	if quality_level > 0:
		draw_distance = LEVEL_DISTANCE[quality_level]
	_build = {}
	if Engine.is_editor_hint():
		# The editor preview only needs to show where grass grows. Full game density
		# (millions of triangles, rebuilt in GDScript while the camera moves) tanks editor FPS.
		draw_distance = EDITOR_DRAW_DISTANCE
	material.set_shader_parameter("draw_distance", draw_distance)
	set_process(quality != Quality.OFF and (not Engine.is_editor_hint() or preview_in_editor))

func _process(_delta: float) -> void:
	var camera := _preview_camera() if Engine.is_editor_hint() else get_viewport().get_camera_3d()
	if camera == null or terrain.data == null or terrain.assets == null or terrain.assets.texture_list.size() < 4:
		return
	var center := Vector2(camera.global_position.x, camera.global_position.z)
	if center.distance_squared_to(last_center) >= 9.0:
		_update_chunks(center)
	if _build.is_empty() and not pending.is_empty():
		var key: Vector2i = pending.pop_back()
		_build = _begin_chunk(key)
	if not _build.is_empty():
		var deadline := Time.get_ticks_usec() + BUILD_BUDGET_USEC
		if Engine.is_editor_hint():
			deadline = Time.get_ticks_usec() + 1000000
		if _continue_chunk(_build, deadline):
			var key: Vector2i = _build.key
			chunks[key] = _finish_chunk(_build, center)
			_build = {}

func _preview_camera() -> Camera3D:
	var viewport := EditorInterface.get_editor_viewport_3d()
	return viewport.get_camera_3d() if viewport != null else null

func _chunk_center(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(0.5, 0.5)) * CHUNK_SIZE

func _mesh_for(key: Vector2i, center: Vector2) -> ArrayMesh:
	if Engine.is_editor_hint():
		return far_mesh
	# Nearest point of the chunk to the camera: past FAR_SWITCH_DISTANCE every near-only blade is faded out.
	var corner := Vector2(key) * CHUNK_SIZE
	var nearest := center.clamp(corner, corner + Vector2.ONE * CHUNK_SIZE)
	return near_mesh if nearest.distance_to(center) < FAR_SWITCH_DISTANCE + 1.0 else far_mesh

func _update_chunks(center: Vector2) -> void:
	last_center = center
	var radius := draw_distance + CHUNK_SIZE
	for key: Vector2i in chunks.keys():
		var node := chunks[key]
		if _chunk_center(key).distance_squared_to(center) > radius * radius:
			if is_instance_valid(node):
				node.hide()
				node.queue_free()
			chunks.erase(key)
		elif is_instance_valid(node):
			var mesh := _mesh_for(key, center)
			if node.multimesh.mesh != mesh:
				node.multimesh.mesh = mesh
	pending.clear()
	if not _build.is_empty() and _chunk_center(_build.key).distance_squared_to(center) > radius * radius:
		_build = {}
	var first := Vector2i(((center - Vector2.ONE * radius) / CHUNK_SIZE).floor())
	var last := Vector2i(((center + Vector2.ONE * radius) / CHUNK_SIZE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if not chunks.has(key) and (_build.is_empty() or _build.key != key) and _chunk_center(key).distance_squared_to(center) <= radius * radius:
				# No grass beyond the playable area (WorldBounds); the forest there is a backdrop.
				if WorldBounds.keeps_area(_chunk_center(key), CHUNK_SIZE * 0.5, WorldBounds.KEEP_SMALL_DETAIL):
					pending.append(key)
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_center(a).distance_squared_to(center) > _chunk_center(b).distance_squared_to(center))

## Circles to keep free of grass: x, z = centre, y = squared radius.
func _trail_exclusions(origin: Vector3) -> Array[Vector3]:
	# Terrain3D blends four neighbouring paint samples. Include each sample's
	# entire area of influence plus the reach of the blades outside their tuft.
	var spacing := terrain.vertex_spacing
	var reach := Vector2.ONE * (spacing + TUFT_CLEARANCE)
	var corner := Vector2(origin.x, origin.z)
	var first := Vector2i(((corner - reach) / spacing).ceil())
	var last := Vector2i(((corner + Vector2.ONE * CHUNK_SIZE + reach) / spacing).floor())
	var exclusions: Array[Vector3] = []
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var pos := Vector2(x, z) * spacing
			var ids := terrain.data.get_texture_id(Vector3(pos.x, 0.0, pos.y))
			var village := _in_camp(Vector3(pos.x, 0.0, pos.y), 0.0)
			if _grass_weight(ids, TRAIL_LAYER) > (0.0 if village else TRAIL_VISIBLE):
				# Village lanes: the paint coverage test already thins the grass towards the lane,
				# so only keep tufts off the lane samples themselves and let the edges overgrow.
				var r := VILLAGE_TRAIL_CLEARANCE if village else TRAIL_CLEARANCE
				exclusions.append(Vector3(pos.x, r * r, pos.y))
	return exclusions

func _in_water(point: Vector3) -> bool:
	if not river.is_over_channel(point, 0.0):
		return false
	var row: Vector3 = river._row_at(river.to_local(point).z)
	return not row.is_finite() or point.y < row.z + WATER_GRASS_MARGIN

func _touches_trail(point: Vector2, exclusions: Array[Vector3]) -> bool:
	for circle in exclusions:
		if point.distance_squared_to(Vector2(circle.x, circle.z)) < circle.y:
			return true
	return false

func _build_chunk(key: Vector2i, center: Vector2) -> MultiMeshInstance3D:
	var origin := Vector3(key.x * CHUNK_SIZE, 0.0, key.y * CHUNK_SIZE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var cells := 25 if quality == Quality.HIGH else 19
	if Engine.is_editor_hint():
		cells = EDITOR_CELLS
	var trail_exclusions := _trail_exclusions(origin)
	var fire_xz := Vector2.INF
	if is_instance_valid(camp_fire):
		fire_xz = Vector2(camp_fire.global_position.x, camp_fire.global_position.z)
	var id_colors := {}
	for id: int in GRASS_IDS:
		id_colors[id] = _floor_color(id)
	for z in cells:
		for x in cells:
			var point := origin + Vector3(x + rng.randf(), 0.0, z + rng.randf()) * (CHUNK_SIZE / cells)
			if Vector2(point.x, point.z).distance_squared_to(fire_xz) <= CAMP_FIRE_CLEARING * CAMP_FIRE_CLEARING:
				continue
			if _touches_trail(Vector2(point.x, point.z), trail_exclusions) or _in_house(point):
				continue
			point.y = TerrainHeight.at(terrain, point)
			if not is_finite(point.y):
				continue
			# Only skip real water: the water mesh reaches several metres under the dry banks.
			if _in_water(point):
				continue
			var ids := terrain.data.get_texture_id(point)
			if not ids.is_finite():
				continue
			var coverage := 0.0
			var floor_color := Color(0, 0, 0, 0)
			for id: int in GRASS_IDS:
				var weight := _grass_weight(ids, id)
				coverage += weight
				floor_color += id_colors[id] * weight
			if coverage < 0.55:
				continue
			floor_color /= coverage
			var up := terrain.data.get_normal(point)
			if not up.is_finite() or up.y <= 0.42:
				continue
			# A horizontal sample grid covers more ground per cell on inclines.
			var density := minf(1.0, 0.85 / up.y) * smoothstep(0.42, 0.58, up.y)
			var patch := 0.91 + 0.09 * smoothstep(-0.62, 0.18, patch_noise.get_noise_2d(point.x, point.z))
			if rng.randf() > density * minf(coverage, 1.0) * patch:
				continue
			var right := up.cross(Vector3.BACK).normalized()
			var basis := Basis(right, up, right.cross(up)).rotated(up, rng.randf() * TAU)
			basis = basis.scaled_local(Vector3(rng.randf_range(0.8, 1.25), rng.randf_range(0.82, 1.15), rng.randf_range(0.8, 1.25)))
			transforms.append(Transform3D(basis, point - origin + up * ROOT_LIFT))
			var tint := floor_color.srgb_to_linear() * terrain.data.get_color(point)
			tint.a = rng.randf_range(0.72, 1.12)
			colors.append(tint)
	if transforms.is_empty():
		return null
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = _mesh_for(key, center)
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		batch.set_instance_custom_data(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.position = origin
	node.extra_cull_margin = 0.15
	node.visibility_range_end = draw_distance + CHUNK_SIZE
	# Internal, ownerless children are rendered in the editor without being saved.
	add_child(node, false, Node.INTERNAL_MODE_BACK if Engine.is_editor_hint() else Node.INTERNAL_MODE_DISABLED)
	return node

# Resumable version of _build_chunk: identical sampling and RNG order, but it can stop between
# rows so one chunk never costs more than BUILD_BUDGET_USEC of a frame.
func _begin_chunk(key: Vector2i) -> Dictionary:
	var origin := Vector3(key.x * CHUNK_SIZE, 0.0, key.y * CHUNK_SIZE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var cells: int = (LEVEL_CELLS[quality_level] if quality_level > 0 else (25 if quality == Quality.HIGH else 19))
	if Engine.is_editor_hint():
		cells = EDITOR_CELLS
	var fire_xz := Vector2.INF
	if is_instance_valid(camp_fire):
		fire_xz = Vector2(camp_fire.global_position.x, camp_fire.global_position.z)
	var id_colors := {}
	for id: int in GRASS_IDS:
		id_colors[id] = _floor_color(id)
	return {"key": key, "origin": origin, "rng": rng, "cells": cells, "z": 0, "fire_xz": fire_xz,
		"id_colors": id_colors, "trail": _trail_exclusions(origin),
		"transforms": [] as Array[Transform3D], "colors": [] as Array[Color]}

func _continue_chunk(state: Dictionary, deadline: int) -> bool:
	var origin: Vector3 = state.origin
	var rng: RandomNumberGenerator = state.rng
	var cells: int = state.cells
	var fire_xz: Vector2 = state.fire_xz
	var id_colors: Dictionary = state.id_colors
	var trail_exclusions: Array[Vector3] = state.trail
	var transforms: Array[Transform3D] = state.transforms
	var colors: Array[Color] = state.colors
	while state.z < cells:
		var z: int = state.z
		for x in cells:
			var point := origin + Vector3(x + rng.randf(), 0.0, z + rng.randf()) * (CHUNK_SIZE / cells)
			if Vector2(point.x, point.z).distance_squared_to(fire_xz) <= CAMP_FIRE_CLEARING * CAMP_FIRE_CLEARING:
				continue
			if _touches_trail(Vector2(point.x, point.z), trail_exclusions) or _in_house(point):
				continue
			point.y = TerrainHeight.at(terrain, point)
			if not is_finite(point.y):
				continue
			if _in_water(point):
				continue
			var ids := terrain.data.get_texture_id(point)
			if not ids.is_finite():
				continue
			var coverage := 0.0
			var floor_color := Color(0, 0, 0, 0)
			for id: int in GRASS_IDS:
				var weight := _grass_weight(ids, id)
				coverage += weight
				floor_color += id_colors[id] * weight
			if coverage < 0.55:
				continue
			floor_color /= coverage
			var up := terrain.data.get_normal(point)
			if not up.is_finite() or up.y <= 0.42:
				continue
			var density := minf(1.0, 0.85 / up.y) * smoothstep(0.42, 0.58, up.y)
			var patch := 0.91 + 0.09 * smoothstep(-0.62, 0.18, patch_noise.get_noise_2d(point.x, point.z))
			if rng.randf() > density * minf(coverage, 1.0) * patch:
				continue
			var right := up.cross(Vector3.BACK).normalized()
			var basis := Basis(right, up, right.cross(up)).rotated(up, rng.randf() * TAU)
			basis = basis.scaled_local(Vector3(rng.randf_range(0.8, 1.25), rng.randf_range(0.82, 1.15), rng.randf_range(0.8, 1.25)))
			transforms.append(Transform3D(basis, point - origin + up * ROOT_LIFT))
			var tint := floor_color.srgb_to_linear() * terrain.data.get_color(point)
			tint.a = rng.randf_range(0.72, 1.12)
			colors.append(tint)
		state.z = z + 1
		if Time.get_ticks_usec() >= deadline:
			break
	return state.z >= cells

func _finish_chunk(state: Dictionary, center: Vector2) -> MultiMeshInstance3D:
	var transforms: Array[Transform3D] = state.transforms
	var colors: Array[Color] = state.colors
	if transforms.is_empty():
		return null
	var key: Vector2i = state.key
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = _mesh_for(key, center)
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		batch.set_instance_custom_data(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.position = state.origin
	node.extra_cull_margin = 0.15
	node.visibility_range_end = draw_distance + CHUNK_SIZE
	add_child(node, false, Node.INTERNAL_MODE_BACK if Engine.is_editor_hint() else Node.INTERNAL_MODE_DISABLED)
	return node

func _make_tuft(count: int, segments: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 27131
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for blade in count:
		var angle := rng.randf() * TAU
		var right := Vector3(cos(angle), 0.0, sin(angle))
		var forward := right.cross(Vector3.UP)
		var azimuth := float(blade) * 2.3999632
		var radius := sqrt(fmod(0.33 + float(blade) * 0.41421356, 1.0)) * 0.34
		var root := Vector3(cos(azimuth), 0.0, sin(azimuth)) * radius
		var height := rng.randf_range(0.26, 0.44)
		var width := rng.randf_range(0.008, 0.017)
		var lean := rng.randf_range(0.045, 0.15)
		var twist := rng.randf_range(-0.65, 0.65)
		var pigment := rng.randf()
		var start := blade * (segments * 2 + 1)
		for row in range(segments + 1):
			var t := float(row) / segments
			var middle := root + Vector3.UP * height * (t - 0.20 * t * t * t) + forward * lean * t * t
			if row == 0:
				middle.y -= ROOT_DEPTH
			var across := right.rotated(Vector3.UP, twist * t)
			var half_width := width * (0.72 + 0.28 * smoothstep(0.0, 0.30, t)) * pow(1.0 - t, 0.70)
			for side in (1 if row == segments else 2):
				var u := 0.5 if row == segments else float(side)
				surface.set_uv(Vector2(u, t))
				surface.set_uv2(Vector2(pigment, 1.0 if blade >= FAR_BLADES else 0.0))
				surface.set_normal((across.cross(Vector3.UP) + across * (u - 0.5) * 0.95 + Vector3.UP * t * 0.45).normalized())
				surface.set_tangent(Plane(across, 1.0))
				surface.add_vertex(middle + across * (2.0 * u - 1.0) * half_width)
			if row < segments:
				var i := start + row * 2
				for index in [i, i + 1, i + 2]:
					surface.add_index(index)
				if row + 1 < segments:
					for index in [i + 1, i + 3, i + 2]:
						surface.add_index(index)
	return surface.commit()
