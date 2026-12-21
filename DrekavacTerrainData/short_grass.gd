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
const GRASS_SHADER := "res://DrekavacTerrainData/short_grass.gdshader"
const BLADE_TEXTURE := "res://DrekavacTerrainData/bermuda_blade_albedo.res"
# Terrain texture ids that carry grass: mud forest, leaf gravel and the forest ground paint.
const GRASS_IDS := [0, 3, 7]
# Fallback floor colours, only used if a terrain albedo cannot be read back at runtime.
const FALLBACK_COLOR := Color(0.40, 0.37, 0.26)
# The blades are tinted with the measured floor colour, then lifted slightly so they read against it.
const GRASS_LIFT := 1.14
const GRASS_SATURATION := 1.12
# Terrain3D displaces the ground up to a few cm above get_height(); raise the roots so they are not buried.
const ROOT_LIFT := 0.05
const HOUSE_MARGIN := 0.6

@onready var terrain: Terrain3D = $"../Terrain3D"
@onready var river = $"../River"
@onready var camp: CollisionShape3D = $"../Campside/CampBoundary/Shape"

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

func _ready() -> void:
	# Neither file has been added to the repository yet. Leave the ground bare until they are.
	if not ResourceLoader.exists(GRASS_SHADER) or not ResourceLoader.exists(BLADE_TEXTURE):
		push_warning("Short grass is off: its shader or blade texture is missing.")
		set_process(false)
		return
	material.shader = load(GRASS_SHADER)
	material.set_shader_parameter("blade_texture", load(BLADE_TEXTURE))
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
				color = Color(sum.x, sum.y, sum.z) * asset.albedo_color
				color.a = 1.0
	# Lift the brightness a touch and push the saturation so blades separate from the ground.
	var grey := (color.r + color.g + color.b) / 3.0
	color = Color(
		grey + (color.r - grey) * GRASS_SATURATION,
		grey + (color.g - grey) * GRASS_SATURATION,
		grey + (color.b - grey) * GRASS_SATURATION) * GRASS_LIFT
	color.a = 1.0
	floor_colors[id] = color
	return color

# Keeps tufts out of the houses and the church (the camp boundary alone is not tight enough).
func _find_houses() -> void:
	house_rects.clear()
	var campside := get_node_or_null("../Campside")
	if campside == null:
		return
	for building in ["RuinedChurch", "WestHouseRuin", "EastHouseRuin"]:
		var node := campside.get_node_or_null(building)
		if node == null:
			continue
		var box := AABB()
		var first := true
		for child in node.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := child as MeshInstance3D
			if mesh_node.mesh == null:
				continue
			var world_box := mesh_node.global_transform * mesh_node.get_aabb()
			box = world_box if first else box.merge(world_box)
			first = false
		if not first:
			house_rects.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(HOUSE_MARGIN))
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
	return _in_exclusion(point)

func _grass_weight(ids: Vector3, id: int) -> float:
	return (1.0 - ids.z if int(roundf(ids.x)) == id else 0.0) + (ids.z if int(roundf(ids.y)) == id else 0.0)

func _reset() -> void:
	if material.shader == null:
		return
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
	if not pending.is_empty():
		var key: Vector2i = pending.pop_back()
		chunks[key] = _build_chunk(key, center)

func _preview_camera() -> Camera3D:
	var viewport := EditorInterface.get_editor_viewport_3d()
	return viewport.get_camera_3d() if viewport != null else null

func _chunk_center(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(0.5, 0.5)) * CHUNK_SIZE

func _mesh_for(key: Vector2i, center: Vector2) -> ArrayMesh:
	if Engine.is_editor_hint():
		return far_mesh
	return near_mesh if _chunk_center(key).distance_squared_to(center) < NEAR_CHUNK_RADIUS * NEAR_CHUNK_RADIUS else far_mesh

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
	var first := Vector2i(((center - Vector2.ONE * radius) / CHUNK_SIZE).floor())
	var last := Vector2i(((center + Vector2.ONE * radius) / CHUNK_SIZE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if not chunks.has(key) and _chunk_center(key).distance_squared_to(center) <= radius * radius:
				pending.append(key)
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_center(a).distance_squared_to(center) > _chunk_center(b).distance_squared_to(center))

func _trail_exclusions(origin: Vector3) -> Array[Rect2]:
	# Terrain3D blends four neighbouring paint samples. Include each sample's
	# entire area of influence plus the reach of the blades outside their tuft.
	var spacing := terrain.vertex_spacing
	var reach := Vector2.ONE * (spacing + TUFT_CLEARANCE)
	var corner := Vector2(origin.x, origin.z)
	var first := Vector2i(((corner - reach) / spacing).ceil())
	var last := Vector2i(((corner + Vector2.ONE * CHUNK_SIZE + reach) / spacing).floor())
	var exclusions: Array[Rect2] = []
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var pos := Vector2(x, z) * spacing
			var ids := terrain.data.get_texture_id(Vector3(pos.x, 0.0, pos.y))
			if (ids.x == TRAIL_LAYER and ids.z < 1.0) or (ids.y == TRAIL_LAYER and ids.z > 0.0):
				exclusions.append(Rect2(pos - reach, reach * 2.0))
	return exclusions

func _in_water(point: Vector3) -> bool:
	if not river.is_over_channel(point, 0.0):
		return false
	var row: Vector3 = river._row_at(river.to_local(point).z)
	return not row.is_finite() or point.y < row.z + WATER_GRASS_MARGIN

func _touches_trail(point: Vector2, exclusions: Array[Rect2]) -> bool:
	for rect in exclusions:
		if rect.has_point(point):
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
	var half_camp := (camp.shape as BoxShape3D).size * 0.5
	var id_colors := {}
	for id: int in GRASS_IDS:
		id_colors[id] = _floor_color(id)
	for z in cells:
		for x in cells:
			var point := origin + Vector3(x + rng.randf(), 0.0, z + rng.randf()) * (CHUNK_SIZE / cells)
			var local := camp.to_local(point)
			if absf(local.x) <= half_camp.x + TUFT_CLEARANCE and absf(local.z) <= half_camp.z + TUFT_CLEARANCE:
				continue
			if _touches_trail(Vector2(point.x, point.z), trail_exclusions) or _in_house(point):
				continue
			point.y = terrain.data.get_height(point)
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
