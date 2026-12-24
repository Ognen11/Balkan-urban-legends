extends Node3D
## Gives the ground around each building its own mix of grass, pebbles, paving and earth, with loose
## stones, tufts and garden things on it. All of it is thin, not solid, and keeps clear of the floors.

const SHADER := preload("res://CityAssets/Ground/plot_ground.gdshader")
const T := "res://Textures/"
const NOISE := preload("res://CityAssets/Streets/blotches.png")
const SLAB := preload("res://CityAssets/Textures/sidewalk_concrete_color.png")
const TUFT := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_short.glb")
const DRY_TUFT := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_dry.glb")
const TUFT_MATERIAL := preload("res://Models/polyhaven/grass_bermuda_01/bermuda_grass_material.tres")
const MOSS := T + "Ground037_1K-JPG_Color.jpg"
const DRY_LAWN := T + "grass_ground_diff_1k.jpg"
const CRUSHED := T + "gray_rocks_diff_1k.jpg"
const LEAF_GRAVEL := T + "leaf_scattered_gravel_diff_1k.jpg"
const RIVER := T + "ground/dry_river_pebbles_diff_1k.jpg"
const MUD := T + "ground/brown_mud_02_diff_2k.jpg"
const SOIL := T + "ground/farm_soil_diff_1k.jpg"
const LEAVES := T + "ground/forest_leaves_02_diff_1k.jpg"
const TRAIL := T + "ground/rocky_trail_02_diff_1k.jpg"
enum { SLABS, BRICKS, TRODDEN, STONES }

const HEIGHT := 0.014
const CELL := 0.4
const GREEN := Color(0.62, 0.66, 0.5)
## cover, patches, stones along the walls, earth; tints; how patchy; path; how wide the pebbles lie;
## tufts and loose stones per square metre; extras.
const PLOTS := {
	&"Block_A1": {cover = MOSS, patches = LEAF_GRAVEL, stones = LEAF_GRAVEL, earth = MUD, cover_tint = Color(0.5, 0.52, 0.42), stone_tint = Color(1.5, 1.4, 1.3), tiles = Vector4(0.42, 0.55, 0.75, 0.4), patchiness = 0.55, path = BRICKS, path_tint = Color(0.62, 0.3, 0.22), band = 1.0, tufts = 1.3, pebble = Color(0.34, 0.31, 0.29), extras = ["tyres"]},
	&"Block_B1": {cover = MOSS, patches = DRY_LAWN, stones = RIVER, earth = SOIL, cover_tint = GREEN, stone_tint = Color(0.85, 0.85, 0.88), tiles = Vector4(0.4, 0.35, 0.7, 0.4), patchiness = 0.45, path = TRODDEN, path_tint = Color(1.0, 0.95, 0.9), band = 0.9, tufts = 1.8, pebble = Color(0.62, 0.58, 0.5), extras = ["garden", "tyres"]},
	&"Block_B2": {cover = MOSS, patches = MOSS, stones = CRUSHED, earth = SOIL, cover_tint = Color(0.5, 0.6, 0.45), patch_tint = Color(0.62, 0.62, 0.5), stone_tint = Color(0.85, 0.87, 0.9), tiles = Vector4(0.45, 0.3, 0.8, 0.4), patchiness = 0.4, path = SLABS, path_tint = Color(0.8, 0.8, 0.8), band = 1.5, tufts = 1.0, pebble = Color(0.55, 0.56, 0.57), extras = ["edging"]},
	&"Block_C1": {cover = CRUSHED, patches = MUD, stones = CRUSHED, earth = MUD, cover_tint = Color(0.95, 0.93, 0.9), patch_tint = Color(1.3, 1.25, 1.15), stone_tint = Color(0.75, 0.73, 0.7), tiles = Vector4(0.75, 0.4, 0.9, 0.4), patchiness = 0.45, path = SLABS, path_tint = Color(0.6, 0.6, 0.58), band = 0.8, tufts = 0.6, pebble = Color(0.42, 0.41, 0.4), extras = []},
	&"Block_C2": {cover = TRAIL, patches = MOSS, stones = RIVER, earth = MUD, cover_tint = Color(0.7, 0.68, 0.66), patch_tint = GREEN, stone_tint = Color(0.6, 0.62, 0.66), tiles = Vector4(0.5, 0.45, 0.85, 0.4), patchiness = 0.5, path = SLABS, path_tint = Color(0.72, 0.7, 0.66), band = 1.3, paved = 1.0, tufts = 0.9, pebble = Color(0.42, 0.43, 0.46), extras = ["tyres"]},
	&"Block_C3": {cover = RIVER, patches = RIVER, stones = CRUSHED, earth = SOIL, cover_tint = Color(0.95, 0.9, 0.82), patch_tint = Color(0.72, 0.66, 0.6), stone_tint = Color(0.6, 0.36, 0.3), tiles = Vector4(0.8, 0.55, 1.0, 0.4), patchiness = 0.4, path = BRICKS, path_tint = Color(0.7, 0.36, 0.27), band = 0.7, tufts = 0.35, pebble = Color(0.68, 0.6, 0.48), extras = ["edging"]},
	&"Block_D1": {cover = MOSS, patches = LEAVES, stones = RIVER, earth = SOIL, cover_tint = Color(0.58, 0.62, 0.42), patch_tint = Color(0.6, 0.55, 0.45), stone_tint = Color(0.9, 0.86, 0.8), tiles = Vector4(0.4, 0.45, 0.8, 0.45), patchiness = 0.42, path = STONES, path_tint = Color.WHITE, band = 0.5, tufts = 2.0, pebble = Color(0.6, 0.54, 0.45), extras = ["garden", "edging"]},
	&"Block_D2": {cover = MOSS, patches = TRAIL, stones = RIVER, earth = SOIL, cover_tint = Color(0.55, 0.58, 0.45), patch_tint = Color(0.8, 0.75, 0.7), stone_tint = Color(0.75, 0.62, 0.52), tiles = Vector4(0.42, 0.5, 0.75, 0.4), patchiness = 0.48, path = BRICKS, path_tint = Color(0.55, 0.42, 0.34), band = 0.8, paved = 1.6, tufts = 1.6, pebble = Color(0.5, 0.42, 0.35), extras = ["tyres"]},
	&"Block_D3": {cover = DRY_LAWN, patches = LEAVES, stones = CRUSHED, earth = TRAIL, cover_tint = Color(1.15, 1.1, 0.95), patch_tint = Color(0.6, 0.62, 0.62), stone_tint = Color(0.75, 0.7, 0.62), tiles = Vector4(0.4, 0.42, 0.7, 0.45), patchiness = 0.55, path = TRODDEN, path_tint = Color(0.75, 0.7, 0.65), band = 0.9, tufts = 2.4, dry = 0.75, pebble = Color(0.5, 0.47, 0.42), extras = ["garden"]},
	&"Block_D4": {cover = LEAF_GRAVEL, patches = MOSS, stones = RIVER, earth = MUD, cover_tint = Color(1.3, 1.25, 1.2), patch_tint = Color(0.45, 0.52, 0.42), stone_tint = Color(0.42, 0.46, 0.52), tiles = Vector4(0.6, 0.42, 0.9, 0.4), patchiness = 0.55, path = SLABS, path_tint = Color(0.62, 0.65, 0.68), band = 1.2, tufts = 1.2, pebble = Color(0.3, 0.33, 0.37), extras = ["edging", "tyres"]},
}

var _random := RandomNumberGenerator.new()
var _city: Node3D
var _greenery: Node3D
var _houses: Array[Rect2] = []
var _tuft: Mesh
var _dry_tuft: Mesh
var _stone: Mesh
var _block: Mesh
var _tyre: Mesh
var _cabbage: Mesh


## Runs after city_greenery.gd, whose doors, plots and shrubs it uses.
func build(city: Node3D) -> void:
	_city = city
	_greenery = city.get_node("StreetGreenery")
	for building in city.get_children():
		if building.has_node(^"Exterior"):
			_houses.append(_footprint(building.get_node(^"Exterior")))
	_tuft = _greenery._mesh_from(TUFT)
	_dry_tuft = _greenery._mesh_from(DRY_TUFT)
	_stone = _pebble()
	_block = BoxMesh.new()
	_block.size = Vector3(0.38, 0.17, 0.1)
	_block.material = _plain(0.95)
	_tyre = TorusMesh.new()
	_tyre.inner_radius = 0.2
	_tyre.outer_radius = 0.36
	_tyre.rings = 20
	_tyre.ring_segments = 8
	_tyre.material = _plain(0.8)
	_cabbage = _cabbage_head()
	for title: StringName in PLOTS:
		_random.seed = hash(String(title))
		_lay(title, PLOTS[title])
	_replant_shrubs()


## The walls at street level, without the cornices that hang over them.
func _footprint(exterior: Node) -> Rect2:
	var box := AABB()
	for part: MeshInstance3D in exterior.find_children("*", "MeshInstance3D", true, false):
		if not part.mesh or not part.name.contains("Wall") and not part.name.contains("Window"):
			continue
		var piece := part.global_transform * part.get_aabb()
		if piece.position.y < 0.5:
			box = box.merge(piece) if box.has_volume() else piece
	if not box.has_volume():
		for part: MeshInstance3D in exterior.find_children("*", "MeshInstance3D", true, false):
			var piece := part.global_transform * part.get_aabb()
			if piece.position.y < 0.5:
				box = box.merge(piece) if box.has_volume() else piece
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


func _lay(title: StringName, plot: Dictionary) -> void:
	var rect: Rect2 = _greenery._plantable_rect(_city.get_node("CitySidewalkLayout/" + title)).grow(0.3)
	var houses: Array[Rect2] = []
	for house in _houses:
		if rect.intersects(house):
			houses.append(house)
	var paths := _paths(rect, houses)
	var gardens: Array[Rect2] = []
	if "garden" in plot.extras:
		gardens = _gardens(rect, houses, paths)
	var columns := _lines(rect.position.x, rect.end.x, houses.map(func(h: Rect2) -> Array: return [h.position.x, h.end.x]))
	var rows := _lines(rect.position.y, rect.end.y, houses.map(func(h: Rect2) -> Array: return [h.position.y, h.end.y]))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	var origin := rect.get_center()
	for z in rows:
		for x in columns:
			surface.set_color(_mix(Vector2(x, z), houses, paths, gardens, plot))
			surface.add_vertex(Vector3(x - origin.x, 0, z - origin.y))
	for row in rows.size() - 1:
		for column in columns.size() - 1:
			var middle := Vector2(columns[column] + columns[column + 1], rows[row] + rows[row + 1]) / 2.0
			if houses.any(func(h: Rect2) -> bool: return h.has_point(middle)):
				continue
			var a := row * columns.size() + column
			var c := a + columns.size()
			for index in [a, a + 1, c + 1, a, c + 1, c]:
				surface.add_index(index)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key in ["cover", "patches", "stones", "earth"]:
		material.set_shader_parameter(key, load(plot[key]))
	for key in ["cover_tint", "patch_tint", "stone_tint", "path_tint", "tiles", "patchiness"]:
		if plot.has(key):
			material.set_shader_parameter(key, plot[key])
	material.set_shader_parameter("path_kind", plot.path)
	material.set_shader_parameter("slab", SLAB)
	material.set_shader_parameter("noise", NOISE)
	var ground := MeshInstance3D.new()
	ground.name = "%sGround" % title
	ground.mesh = surface.commit()
	ground.material_override = material
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	ground.global_position = Vector3(origin.x, HEIGHT, origin.y)
	_scatter(ground, rect, houses, paths, gardens, plot)


func _lines(from: float, to: float, walls: Array) -> Array[float]:
	var lines: Array[float] = [from, to]
	for pair: Array in walls:
		for wall: float in pair:
			if wall > from and wall < to:
				lines.append(wall)
	var at := from + CELL
	while at < to - 0.05:
		if lines.all(func(line: float) -> bool: return absf(line - at) > 0.12):
			lines.append(at)
		at += CELL
	lines.sort()
	return lines


## A straight way from every street door to the pavement.
func _paths(rect: Rect2, houses: Array[Rect2]) -> Array[Rect2]:
	var paths: Array[Rect2] = []
	for door: Vector2 in _greenery._door_points:
		for house in houses:
			if not house.grow(0.6).has_point(door):
				continue
			var gaps := [door.x - house.position.x, house.end.x - door.x, door.y - house.position.y, house.end.y - door.y]
			var side := gaps.find(gaps.min())
			if gaps.min() > 0.8:
				continue
			match side:
				0: paths.append(Rect2(rect.position.x, door.y - 0.85, maxf(house.position.x - rect.position.x, 0), 1.7))
				1: paths.append(Rect2(house.end.x, door.y - 0.85, maxf(rect.end.x - house.end.x, 0), 1.7))
				2: paths.append(Rect2(door.x - 0.85, rect.position.y, 1.7, maxf(house.position.y - rect.position.y, 0)))
				3: paths.append(Rect2(door.x - 0.85, house.end.y, 1.7, maxf(rect.end.y - house.end.y, 0)))
			break
	return paths


func _gardens(rect: Rect2, houses: Array[Rect2], paths: Array[Rect2]) -> Array[Rect2]:
	var gardens: Array[Rect2] = []
	for attempt in 200:
		var size := Vector2(_random.randf_range(2.6, 4.2), _random.randf_range(1.9, 2.8))
		if _random.randf() < 0.5:
			size = Vector2(size.y, size.x)
		var room := rect.grow(-0.5)
		if room.size.x < size.x or room.size.y < size.y:
			continue
		var bed := Rect2(room.position + (room.size - size) * Vector2(_random.randf(), _random.randf()), size)
		if (houses + paths + gardens).any(func(other: Rect2) -> bool: return other.grow(0.6).intersects(bed)):
			continue
		if _greenery._available(Vector3(bed.get_center().x, 0, bed.get_center().y), _city, 1.6):
			gardens.append(bed)
		if gardens.size() == 2:
			break
	return gardens


func _distance(rect: Rect2, point: Vector2) -> float:
	return point.distance_to(point.clamp(rect.position, rect.end))


## Vertex colour: path, pebbles, earth. 0.5 is the edge of each.
func _mix(point: Vector2, houses: Array[Rect2], paths: Array[Rect2], gardens: Array[Rect2], plot: Dictionary) -> Color:
	var path := 0.0
	for way in paths:
		if way.has_area():
			path = maxf(path, 1.0 - _distance(way, point) / 0.8)
	var wall := INF
	for house in houses:
		wall = minf(wall, _distance(house, point))
	if plot.has("paved"):
		path = maxf(path, 0.5 + (plot.paved - wall) * 0.6)
		wall -= plot.paved
	var earth := 0.0
	for bed in gardens:
		earth = maxf(earth, 1.0 - _distance(bed, point) / 0.8)
	return Color(clampf(path, 0, 1), clampf(0.5 + (plot.band - wall) * 0.7, 0, 1), clampf(earth, 0, 1))


func _scatter(ground: Node3D, rect: Rect2, houses: Array[Rect2], paths: Array[Rect2], gardens: Array[Rect2], plot: Dictionary) -> void:
	var at := Vector3(rect.get_center().x, HEIGHT, rect.get_center().y)
	var stones: Array[Transform3D] = []
	var stone_colours: Array[Color] = []
	var tufts: Array[Transform3D] = []
	var dry: Array[Transform3D] = []
	for index in int(rect.get_area() * 11.0):
		var point := Vector2(_random.randf_range(rect.position.x, rect.end.x), _random.randf_range(rect.position.y, rect.end.y))
		if houses.any(func(h: Rect2) -> bool: return h.grow(0.04).has_point(point)):
			continue
		var mix := _mix(point, houses, paths, gardens, plot)
		var stony: bool = plot.cover in [CRUSHED, RIVER, LEAF_GRAVEL]
		var place := Vector3(point.x, HEIGHT, point.y) - at
		if mix.r < 0.45 and mix.b < 0.4 and _random.randf() < (0.9 if mix.g > 0.5 else 0.35 if stony else 0.07):
			var size := _random.randf_range(0.012, 0.032) * (2.0 if _random.randf() < 0.05 else 1.0)
			var turn := Basis.from_euler(Vector3(_random.randf_range(-0.3, 0.3), _random.randf() * TAU, 0))
			stones.append(Transform3D(turn.scaled(Vector3(size, size * 0.65, size * _random.randf_range(0.7, 1.0))), place + Vector3.UP * size * 0.2))
			stone_colours.append((plot.pebble as Color).lerp(Color(0.3, 0.27, 0.24), _random.randf() * 0.5).darkened(_random.randf() * 0.25))
		elif _random.randf() < plot.tufts / 11.0 * (0.12 if mix.r > 0.5 or mix.b > 0.45 else 0.45 if mix.g > 0.5 else 1.0) * 1.6:
			var scale := _random.randf_range(0.9, 1.7)
			# It grows tallest where nobody walks: along the walls and the kerbs.
			var edge := minf(minf(point.x - rect.position.x, rect.end.x - point.x), minf(point.y - rect.position.y, rect.end.y - point.y))
			var height := scale * (3.2 if edge < 0.5 or mix.g > 0.35 else 1.6)
			var pose := Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(scale, height, scale)), place)
			if _random.randf() < plot.get("dry", 0.22):
				dry.append(pose)
			else:
				tufts.append(pose)
	_batch(ground, "Pebbles", _stone, stones, stone_colours, 16.0)
	_batch(ground, "Tufts", _tuft, tufts, _greens(tufts.size()), 34.0, TUFT_MATERIAL)
	_batch(ground, "DryTufts", _dry_tuft, dry, _greens(dry.size()), 34.0, TUFT_MATERIAL)
	if "edging" in plot.extras:
		_edging(ground, at, paths)
	for bed in gardens:
		_plant(ground, at, bed)
	if "tyres" in plot.extras:
		_tyres(ground, at, rect, houses, paths, gardens)


func _greens(count: int) -> Array[Color]:
	var colours: Array[Color] = []
	for index in count:
		colours.append(Color(1.5, 1.7, 1.1).lerp(Color(2.4, 2.1, 1.5), _random.randf()))
	return colours


## Whitewashed kerb stones on both sides of the paths, set by hand and never quite straight.
func _edging(ground: Node3D, at: Vector3, paths: Array[Rect2]) -> void:
	var blocks: Array[Transform3D] = []
	var colours: Array[Color] = []
	for way in paths:
		if not way.has_area():
			continue
		var along := way.size.x > way.size.y if way.size.x != 1.7 else false
		var length := way.size.x if along else way.size.y
		if length < 1.0:
			continue
		for side: float in [-0.98, 0.98]:
			var step := 0.25
			while step < length - 0.2:
				var middle := way.get_center()
				var point := Vector2(way.position.x + step, middle.y + side) if along else Vector2(middle.x + side, way.position.y + step)
				step += 0.41
				if _random.randf() < 0.1:
					continue
				var turn := Basis.from_euler(Vector3(_random.randf_range(-0.12, 0.12), (0.0 if along else PI / 2) + _random.randf_range(-0.08, 0.08), _random.randf_range(-0.05, 0.05)))
				blocks.append(Transform3D(turn, Vector3(point.x, HEIGHT + 0.03, point.y) - at))
				colours.append(Color(0.62, 0.61, 0.57).darkened(_random.randf() * 0.4))
	_batch(ground, "Edging", _block, blocks, colours, 45.0)


func _plant(ground: Node3D, at: Vector3, bed: Rect2) -> void:
	var heads: Array[Transform3D] = []
	var colours: Array[Color] = []
	var x := bed.position.x + 0.25
	while x < bed.end.x - 0.1:
		var z := bed.position.y + 0.25
		while z < bed.end.y - 0.1:
			if _random.randf() < 0.75:
				var size := _random.randf_range(0.6, 1.15)
				heads.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x + _random.randf_range(-0.05, 0.05), HEIGHT + 0.06, z) - at))
				colours.append(Color(0.25, 0.32, 0.24).lerp(Color(0.38, 0.4, 0.27), _random.randf()))
			z += 0.42
		x += 0.62
	_batch(ground, "Cabbages", _cabbage, heads, colours, 30.0)


## Old tyres painted white and filled with earth and weeds, the usual flower bed in front of a block.
func _tyres(ground: Node3D, at: Vector3, rect: Rect2, houses: Array[Rect2], paths: Array[Rect2], gardens: Array[Rect2]) -> void:
	var rings: Array[Transform3D] = []
	var colours: Array[Color] = []
	var weeds: Array[Transform3D] = []
	for way in paths:
		if way.size.x < 1.2 or way.size.y < 1.2:
			continue
		for side: float in [-1.35, 1.35]:
			var along := way.size.x > way.size.y
			var point := way.get_center() + (Vector2(0, side) if along else Vector2(side, 0))
			if not rect.grow(-0.4).has_point(point) or (houses + gardens).any(func(other: Rect2) -> bool: return other.grow(0.4).has_point(point)) \
					or paths.any(func(other: Rect2) -> bool: return other.grow(0.3).has_point(point)):
				continue
			var place := Vector3(point.x, HEIGHT + 0.07, point.y) - at
			rings.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(1, 1.3, 1)), place))
			colours.append([Color(0.66, 0.65, 0.6), Color(0.28, 0.36, 0.42), Color(0.38, 0.2, 0.17)][_random.randi() % 3])
			for index in 4:
				weeds.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(0.8, 3.6, 0.8)), place + Vector3(_random.randf_range(-0.12, 0.12), 0, _random.randf_range(-0.12, 0.12))))
	_batch(ground, "Tyres", _tyre, rings, colours, 45.0)
	_batch(ground, "TyreWeeds", _tuft, weeds, _greens(weeds.size()), 34.0, TUFT_MATERIAL)


func _batch(ground: Node3D, title: String, mesh: Mesh, poses: Array[Transform3D], colours: Array[Color], reach: float, override: Material = null) -> void:
	# Square pieces of ground, so that far ones are dropped on their own.
	var cells: Dictionary[Vector2i, Array] = {}
	for index in poses.size():
		cells.get_or_add(Vector2i((Vector2(poses[index].origin.x, poses[index].origin.z) / 12.0).floor()), []).append(index)
	for cell in cells:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = mesh
		multi.instance_count = cells[cell].size()
		var middle := Vector3((cell.x + 0.5) * 12.0, 0, (cell.y + 0.5) * 12.0)
		for index in cells[cell].size():
			multi.set_instance_transform(index, poses[cells[cell][index]].translated(-middle))
			multi.set_instance_color(index, colours[cells[cell][index]])
		var node := MultiMeshInstance3D.new()
		node.name = title
		node.multimesh = multi
		node.material_override = override
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = middle
		node.visibility_range_end = reach + 6.0
		node.visibility_range_end_margin = 4.0
		ground.add_child(node, true)


func _plain(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


## A round head with loose leaves lying open around it.
func _cabbage_head() -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.15
	ball.radial_segments = 8
	ball.rings = 4
	surface.append_from(ball, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	surface.deindex()
	surface.set_smooth_group(-1)
	for index in 12:
		var inner := index % 2 == 0
		var turn := Basis(Vector3.UP, index * TAU / 12.0)
		var reach := 0.15 if inner else 0.22
		var high := 0.11 if inner else 0.045
		var rim: Array[Vector3] = [Vector3(-0.05, high * 0.6, reach * 0.4), Vector3(-0.085, high, reach * 0.75), Vector3(-0.04, high * 1.15, reach), Vector3(0.045, high * 1.05, reach * 0.97), Vector3(0.085, high * 0.9, reach * 0.72), Vector3(0.05, high * 0.6, reach * 0.4)]
		for edge in rim.size() - 1:
			for corner: Vector3 in [Vector3(0, 0, 0.03), rim[edge + 1], rim[edge]]:
				surface.set_normal((turn * corner + Vector3.UP * 0.12).normalized())
				surface.set_uv(Vector2.ZERO)
				surface.add_vertex(turn * corner)
	var material := _plain(0.8)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	return surface.commit()


## The bushes in the yards were plain green domes; the same places get real shrubs.
func _replant_shrubs() -> void:
	var shrubs := _greenery.find_children("Shrubs*", "MultiMeshInstance3D", true, false)
	for number in shrubs.size():
		var old: MultiMeshInstance3D = shrubs[number]
		var mesh: Mesh = load("res://Models/polyhaven/shrub_02/shrub_%s.res" % ("b" if number % 2 else "d"))
		var size := 1.0 / maxf(mesh.get_aabb().size.x, mesh.get_aabb().size.z)
		var multi: MultiMesh = old.multimesh
		for index in multi.instance_count:
			var pose := multi.get_instance_transform(index)
			var scale := pose.basis.get_scale().x * size
			multi.set_instance_transform(index, Transform3D(pose.basis.orthonormalized().scaled(Vector3.ONE * scale), pose.origin))
			multi.set_instance_color(index, Color.WHITE)
		multi.mesh = mesh


## A small stone, twenty uneven triangles.
func _pebble() -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 6
	sphere.rings = 2
	sphere.material = _plain(0.9)
	return sphere
