extends RefCounted
## Gives each of the town's repeated blocks its own paint, windows, balconies, shops, lamps and roof.
## Everything for one building is one mesh, added next to its "Exterior" and never inside it: the
## Lady's barriers, her sight through windows and the rain shelters are measured from "Exterior".
## Nothing here is solid. Each building is seeded by its name, so every player sees the same town.

const SHADERS := "res://CityAssets/Fronts/"
const PLASTER := preload("res://Textures/walls/damaged_plaster_diff_2k.jpg")
const DRIPS := preload("res://CityAssets/DowntownCity/Textures/T_Noise_Drips.png")
const BLOTCHES := preload("res://CityAssets/Streets/blotches.png")
const ROOF_TILES := preload("res://materials/clay_roof_tiles_02.tres")
const SIGN_FONT := preload("res://UI/Fonts/Newsreader.ttf")

## What front_parts.gdshader makes of a colour's alpha.
const PLAIN := 1.0
const SLATS := 0.5
const CLOTH := 0.0

const STOREY := 3.0
## Everything but room interiors and the hall apparition; these lamps cast no shadows, so they would shine through walls.
const OUTDOOR_LIGHT := 0xFFFFFFFF & ~(1 << 13 | 1 << 17 | 1 << 18)
## Paint (null keeps the brick), ground-floor paint, how much has come off, trim, balcony rail
## ("bars", "solid", "glazed" or none) and roof ("tiles" or flat).
const STYLES := {
	&"Apartments3Story": [Color(0.72, 0.55, 0.31), Color(0.36, 0.31, 0.27), 0.35, Color(0.74, 0.68, 0.55), "bars", ""],
	&"CornerApartments": [Color(0.45, 0.53, 0.45), Color(0.31, 0.32, 0.31), 0.40, Color(0.68, 0.68, 0.6), "solid", ""],
	&"Apartments3Story2": [Color(0.70, 0.47, 0.40), Color(0.35, 0.29, 0.27), 0.40, Color(0.74, 0.67, 0.58), "bars", ""],
	&"Apartments3Story3": [Color(0.50, 0.57, 0.63), Color(0.30, 0.32, 0.35), 0.30, Color(0.70, 0.70, 0.68), "glazed", ""],
	&"Apartments5Story": [Color(0.57, 0.55, 0.51), Color(0.37, 0.36, 0.34), 0.10, Color(0.62, 0.60, 0.55), "solid", ""],
	&"Apartments5Story2": [null, null, 0.0, Color(0.76, 0.71, 0.60), "bars", ""],
	&"Apartments5Story3": [Color(0.73, 0.61, 0.36), Color(0.38, 0.33, 0.27), 0.25, Color(0.70, 0.66, 0.55), "glazed", ""],
	&"Apartments5Story4": [null, null, 0.0, Color(0.70, 0.67, 0.6), "glazed", ""],
	&"Apartments5Story5": [Color(0.43, 0.55, 0.54), Color(0.31, 0.34, 0.34), 0.30, Color(0.70, 0.69, 0.62), "bars", ""],
	&"Motel": [Color(0.76, 0.66, 0.48), Color(0.45, 0.30, 0.24), 0.25, Color(0.76, 0.70, 0.58), "", "tiles"],
	&"Hospital": [Color(0.66, 0.69, 0.66), Color(0.33, 0.45, 0.42), 0.22, Color(0.60, 0.63, 0.61), "", ""],
	&"Restaurant": [Color(0.62, 0.52, 0.38), Color(0.62, 0.52, 0.38), 0.35, Color(0.55, 0.5, 0.4), "", ""],
	&"2_Story_Double": [Color(0.74, 0.70, 0.60), Color(0.74, 0.70, 0.60), 0.45, Color(0.6, 0.56, 0.48), "", "tiles"],
	&"2_Story_Double2": [Color(0.52, 0.57, 0.50), Color(0.52, 0.57, 0.50), 0.45, Color(0.62, 0.60, 0.52), "", "tiles"],
	&"2_Story": [Color(0.68, 0.52, 0.42), Color(0.4, 0.34, 0.3), 0.4, Color(0.62, 0.58, 0.5), "", ""],
	&"3_Story": [null, null, 0.0, Color(0.62, 0.58, 0.5), "", ""],
	&"4_Story": [Color(0.60, 0.60, 0.56), Color(0.36, 0.35, 0.33), 0.4, Color(0.62, 0.58, 0.5), "", ""],
}
const SHOP_NAMES := ["PEKARA", "APOTEKA", "FRIZER", "MESARA", "CVEĆARA", "MENJAČNICA", "KNJIŽARA", "OBUĆAR"]
const SHOP_PAINT := [Color(0.36, 0.12, 0.10), Color(0.10, 0.24, 0.18), Color(0.12, 0.18, 0.32), Color(0.42, 0.30, 0.12)]
const SHUTTERS := [Color(0.62, 0.60, 0.54), Color(0.42, 0.34, 0.25), Color(0.34, 0.40, 0.36), Color(0.52, 0.53, 0.55), Color(0.55, 0.47, 0.33)]
const CURTAINS := [Color(0.78, 0.72, 0.6), Color(0.62, 0.3, 0.24), Color(0.42, 0.5, 0.42), Color(0.7, 0.62, 0.4), Color(0.6, 0.62, 0.66)]
const LAMPLIGHT := [Color(1, 0.76, 0.45), Color(1, 0.68, 0.36), Color(0.95, 0.85, 0.66), Color(0.62, 0.75, 0.95)]
const LAUNDRY := [Color(0.75, 0.74, 0.7, CLOTH), Color(0.5, 0.2, 0.18, CLOTH), Color(0.28, 0.35, 0.48, CLOTH), Color(0.62, 0.58, 0.45, CLOTH)]
const BALCONY_FRAMES := [Color(0.7, 0.7, 0.68), Color(0.38, 0.3, 0.22), Color(0.5, 0.55, 0.52)]

var _rng := RandomNumberGenerator.new()
var _parts: SurfaceTool
var _panes: SurfaceTool
var _tiles: SurfaceTool
var _glow: SurfaceTool
var _parts_material: ShaderMaterial
var _panes_material: ShaderMaterial
var _glow_material: ShaderMaterial
var _painted: Dictionary[Array, ShaderMaterial] = {}
var _bounds: Dictionary[Node3D, AABB] = {}
## Air conditioners, dishes and notices that already hang on the walls.
var _hung: Array[Vector3] = []
var _shops := 0


## Call once the level is finished: the wall occluder only trusts walls that still have their plain
## materials, and paint is a shader.
func build(city: Node3D) -> void:
	_parts_material = _material("front_parts", {"grain": PLASTER, "drips": DRIPS})
	_panes_material = _material("front_panes", {})
	_glow_material = _material("front_glow", {})
	for building: Node in city.get_children():
		if building.has_node(^"Exterior"):
			_bounds[building as Node3D] = _measure(building.get_node(^"Exterior"), Transform3D.IDENTITY)
	for kind in ["AirConditioners", "SatelliteDishes", "WallNotices0", "WallNotices1"]:
		# The optimizer may have cut the batch into squares.
		for batch: MultiMeshInstance3D in city.get_node(^"StreetDetail").find_children(kind + "*", "MultiMeshInstance3D", false, false):
			for index in batch.multimesh.instance_count:
				_hung.append(batch.global_transform * batch.multimesh.get_instance_transform(index).origin)
	# Flat patches of old brick repairs, which no longer match the painted walls.
	for patch: MeshInstance3D in city.get_node(^"ResidentialStreetPilot").find_children("*", "MeshInstance3D", false, false):
		if patch.mesh is QuadMesh:
			patch.hide()
	for building in _bounds:
		if STYLES.has(building.name):
			_dress(building, STYLES[building.name])


func _material(file: String, textures: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + file + ".gdshader")
	for parameter in textures:
		material.set_shader_parameter(parameter, textures[parameter])
	return material


func _measure(node: Node, into: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or into != Transform3D.IDENTITY and part.get_parent().name == &"FrontSign":
			continue
		var piece := into * part.global_transform * part.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	return box


func _dress(building: Node3D, style: Array) -> void:
	_rng.seed = hash(String(building.name))
	_parts = _new_surface()
	_panes = _new_surface()
	_tiles = _new_surface()
	_glow = _new_surface()
	var home := building.global_transform.affine_inverse()
	var runs: Dictionary[String, Array] = {}
	var bays: Dictionary[int, Transform3D] = {}
	for part: MeshInstance3D in building.get_node(^"Exterior").find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		if style[0] != null:
			_paint(part, style)
		var size := part.mesh.get_aabb().size
		var pose := home * part.global_transform
		var width := size.x * pose.basis.x.length()
		pose.basis = pose.basis.orthonormalized()
		if part.name.begins_with("EntryBay"):
			bays[roundi(pose.origin.y)] = Transform3D(pose.basis, Vector3(0, pose.origin.y, pose.origin.z))
		if absf(size.y - STOREY) > 0.05:
			continue
		if _has_glass(part):
			if not part.name.contains("Entrance"):
				_curtain(pose, width)
		elif part.name.contains("Wall_"):
			# Wall pieces side by side on one storey make one run.
			var run := "%d %d %d" % [roundi(rad_to_deg(pose.basis.get_euler().y)),
				roundi(pose.basis.z.dot(pose.origin) * 10), roundi(pose.origin.y)]
			runs.get_or_add(run, []).append([pose, width])
	for run in runs:
		_blank_wall(building, runs[run], style)
	_lamp(building, Transform3D(Basis.IDENTITY, Vector3(1.75, 2.45, 0)), Color(1, 0.72, 0.42), 1.0)
	for height in bays:
		# The first one is raised a little, clear of the front door.
		var lift := Vector3(0, 0.2 if height == roundi(STOREY) else 0.0, 0)
		_balcony(building, bays[height].translated(lift), 3.5, style, false)
	var box := _measure(building.get_node(^"Exterior"), home)
	_downpipes(building, box)
	if style[5] == "tiles":
		_tiled_roof(box)
		_tiles.generate_tangents()
	else:
		# The Lady throws players off the middle of the hospital's front parapet, so no aerial there.
		_roof_clutter(box, building.name != &"Hospital")
	_add_mesh(building, "FrontParts", [[_parts, _parts_material], [_panes, _panes_material], [_tiles, ROOF_TILES]])
	# On its own, so that a building can go dark.
	_add_mesh(building, "FrontGlow", [[_glow, _glow_material]])


func _new_surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _add_mesh(building: Node3D, title: String, surfaces: Array) -> void:
	var mesh := ArrayMesh.new()
	for entry: Array in surfaces:
		var before := mesh.get_surface_count()
		(entry[0] as SurfaceTool).commit(mesh)  # an empty one adds nothing
		if mesh.get_surface_count() > before:
			mesh.surface_set_material(before, entry[1])
	if mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	building.add_child(node)


func _has_glass(part: MeshInstance3D) -> bool:
	for surface in part.mesh.get_surface_count():
		var material := part.get_active_material(surface)
		if material and material.resource_name.contains("lass"):
			return true
	return false


## Pulls a paint toward grey, the way decades of coal smoke do.
func _aged(paint: Color) -> Color:
	var grey := paint.get_luminance()
	return paint.lerp(Color(grey, grey * 0.985, grey * 0.95), 0.42)


func _paint(part: MeshInstance3D, style: Array) -> void:
	for surface in part.mesh.get_surface_count():
		var old := part.get_active_material(surface)
		if old == null:
			continue
		var title := old.resource_name
		var rear := part.name.contains("Wall_") and (title.contains("MetalConcrete") or title == "MI_Trim weathered")
		var brick := title.contains("RedBrick") or (title.contains("facade_brick") and not title.contains("doors"))
		if not (brick or rear):
			continue
		var key := [old, style[0]]
		if not _painted.has(key):
			_painted[key] = _painted_over(old, style)
		part.set_surface_override_material(surface, _painted[key])


func _painted_over(old: Material, style: Array) -> ShaderMaterial:
	var paint := _material("painted_plaster", {"plaster": PLASTER, "blotches": BLOTCHES, "drip_mask": DRIPS,
		"paint": _aged(style[0]), "paint_low": _aged(style[1]), "bare": style[2]})
	paint.resource_name = old.resource_name
	if old is ShaderMaterial:
		for parameter in ["facade_albedo", "facade_normal", "facade_orm", "facade_tint", "uv_scale", "uv_offset"]:
			var value: Variant = old.get_shader_parameter(parameter)
			if value != null:
				paint.set_shader_parameter(parameter, value)
	else:
		paint.set_shader_parameter("facade_albedo", old.albedo_texture)
		paint.set_shader_parameter("facade_normal", old.normal_texture)
		paint.set_shader_parameter("facade_orm", old.roughness_texture)
	return paint


# --- Shapes ---------------------------------------------------------------------------------------

func _quad(surface: SurfaceTool, pose: Transform3D, center: Vector3, u: Vector3, v: Vector3, colour: Color) -> void:
	surface.set_normal((pose.basis * u.cross(v)).normalized())
	surface.set_color(colour)
	var low_left := pose * (center - u - v)
	var high_right := pose * (center + u + v)
	for corner: Array in [[Vector2(0, 1), low_left], [Vector2(0, 0), pose * (center - u + v)], [Vector2(1, 0), high_right],
			[Vector2(0, 1), low_left], [Vector2(1, 0), high_right], [Vector2(1, 1), pose * (center + u - v)]]:
		surface.set_uv(corner[0])
		surface.add_vertex(corner[1])


func _box(pose: Transform3D, low: Vector3, high: Vector3, colour: Color, kind := PLAIN) -> void:
	colour.a = kind
	var center := (low + high) / 2.0
	var half := (high - low) / 2.0
	var x := Vector3(half.x, 0, 0)
	var y := Vector3(0, half.y, 0)
	var z := Vector3(0, 0, half.z)
	_quad(_parts, pose, center + z, x, y, colour)
	_quad(_parts, pose, center - z, -x, y, colour)
	_quad(_parts, pose, center + x, -z, y, colour)
	_quad(_parts, pose, center - x, z, y, colour)
	_quad(_parts, pose, center + y, x, -z, colour)
	_quad(_parts, pose, center - y, x, z, colour)


## A sheet seen from both sides.
func _sheet(pose: Transform3D, center: Vector3, u: Vector3, v: Vector3, colour: Color, gap: float) -> void:
	_quad(_parts, pose, center, u, v, colour)
	_quad(_parts, pose, center - Vector3(0, 0, gap), -u, v, colour)


func _pick(list: Array) -> Color:
	return list[_rng.randi() % list.size()]


## How brightly a room is lit; most are dark.
func _lit(chance := 0.2) -> float:
	return _rng.randf_range(0.45, 1.0) if _rng.randf() < chance else 0.0


func _pane(pose: Transform3D, center: Vector3, width: float, height: float, lit: float) -> void:
	var colour := _pick(LAMPLIGHT) if lit > 0.0 else _pick(CURTAINS)
	colour.a = lit
	var u := Vector3(width / 2.0, 0, 0)
	var v := Vector3(0, height / 2.0, 0)
	_quad(_panes, pose, center, u, v, colour)
	if lit > 0.0:
		_quad(_glow, pose, center + Vector3(0, 0, 0.004), u, v, colour)


# --- Walls ----------------------------------------------------------------------------------------

## A drawn curtain just inside a real window. One-sided, so the view out of the room stays open.
func _curtain(pose: Transform3D, width: float) -> void:
	if _rng.randf() <= 0.5:
		_pane(pose, Vector3(0, 1.5, -0.29), width - 0.3, 2.6, _lit(0.3))


## Whether another building stands at this point.
func _blocked(point: Vector3, own: Node3D) -> bool:
	for other in _bounds:
		if other != own and _bounds[other].grow(0.2).has_point(point):
			return true
	return false


## Whether nothing hangs yet on this stretch of a ground-floor wall.
func _wall_free(wall: Transform3D, x: float, half_width: float) -> bool:
	var inverse := wall.affine_inverse()
	for point in _hung:
		var at := inverse * point
		if absf(at.x - x) < half_width and absf(at.z) < 0.8 and at.y > -0.5 and at.y < STOREY + 0.2:
			return false
	return true


func _blank_wall(building: Node3D, pieces: Array, style: Array) -> void:
	var pose: Transform3D = pieces[0][0]
	var low := INF
	var high := -INF
	for piece: Array in pieces:
		var x := pose.basis.x.dot(piece[0].origin - pose.origin)
		low = minf(low, x - piece[1] / 2.0)
		high = maxf(high, x + piece[1] / 2.0)
	pose.origin += pose.basis.x * (low + high) / 2.0
	var length := high - low
	var end := length / 2.0
	var storey := roundi(pose.origin.y / STOREY)
	var wall := building.global_transform * pose
	if length < 2.4 or _blocked(wall * Vector3(0, 1.5, 0.8), building):
		return
	var trim: Color = style[3]
	if storey > 0:
		_box(pose, Vector3(-end, -0.11, 0), Vector3(end, 0.05, 0.07), trim)
	else:
		_box(pose, Vector3(-end, 0, 0), Vector3(end, 0.55, 0.06), trim.darkened(0.45))
		if length >= 7.5 and building.name != &"Hospital" and _shop_and_garage(building, pose, end, trim):
			return
	var count := maxi(1, floori(length / 2.7))
	var step := length / count
	var paint := _pick(SHUTTERS)
	for index in count:
		var x := -end + step * (index + 0.5)
		if _hung.any(func(point: Vector3) -> bool: return point.distance_to(wall * Vector3(x, 1.6, 0)) < 1.15):
			continue
		var column := (hash(String(building.name)) / 7 + index + roundi(pose.basis.z.x)) % 3 == 1
		if storey > 0 and column and style[4] != "" and count > 1:
			_balcony(building, pose * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)), minf(step - 0.1, 2.6), style, true)
		else:
			_window(pose, x, 1.25, 1.0, 2.45, trim, paint if _rng.randf() < 0.7 else _pick(SHUTTERS))


## Slides along the wall to the first stretch without notices. False if there is none.
func _shop_and_garage(building: Node3D, pose: Transform3D, end: float, trim: Color) -> bool:
	var wall := building.global_transform * pose
	var x := -end + 3.0
	while not _wall_free(wall, x, 2.95):
		x += 0.25
		if x > end - 2.9:
			return false
	_shop(building, pose, x)
	if end - 3.5 > x + 2.75 and _wall_free(wall, end - 2.0, 1.7):
		_garage(pose, end - 2.0, trim)
	return true


func _window(pose: Transform3D, x: float, width: float, low: float, high: float, trim: Color, shutter: Color, door := false) -> void:
	var frame := 0.13
	var left := x - width / 2.0
	var right := x + width / 2.0
	_box(pose, Vector3(left - frame, low, 0), Vector3(left, high + frame, 0.09), trim)
	_box(pose, Vector3(right, low, 0), Vector3(right + frame, high + frame, 0.09), trim)
	_box(pose, Vector3(left - frame - 0.05, high, 0), Vector3(right + frame + 0.05, high + frame + 0.06, 0.13), trim)
	if not door:
		_box(pose, Vector3(left - frame - 0.06, low - 0.09, 0), Vector3(right + frame + 0.06, low, 0.17), trim)
	var wood := Color(0.55, 0.53, 0.47)
	var height := high - low
	_pane(pose, Vector3(x, low + height / 2.0, 0.015), width, height, _lit())
	for line: float in [left + 0.03, x, right - 0.03]:
		_box(pose, Vector3(line - 0.03, low, 0.01), Vector3(line + 0.03, high, 0.05), wood)
	for line: float in [low + 0.03, low + height * 0.68]:
		_box(pose, Vector3(left, line - 0.03, 0.01), Vector3(right, line + 0.03, 0.048), wood)
	# The roller shutter's box, and as much of the shutter as is let down.
	_box(pose, Vector3(left, high - 0.2, 0.01), Vector3(right, high, 0.085), shutter)
	var closed: float = [0.0, 0.0, 0.25, 0.45, 0.7, 1.0][_rng.randi() % 6]
	if closed > 0.0:
		_box(pose, Vector3(left, high - 0.2 - (height - 0.2) * closed, 0.02), Vector3(right, high - 0.2, 0.062), shutter, SLATS)


func _garage(pose: Transform3D, x: float, trim: Color) -> void:
	var shutter := _pick(SHUTTERS)
	_box(pose, Vector3(x - 1.45, 0, 0), Vector3(x - 1.25, 2.5, 0.12), trim)
	_box(pose, Vector3(x + 1.25, 0, 0), Vector3(x + 1.45, 2.5, 0.12), trim)
	_box(pose, Vector3(x - 1.5, 2.4, 0), Vector3(x + 1.5, 2.65, 0.16), trim)
	_box(pose, Vector3(x - 1.25, 0, 0), Vector3(x + 1.25, 2.4, 0.07), shutter.darkened(0.15), SLATS)


func _shop(building: Node3D, pose: Transform3D, x: float) -> void:
	var paint: Color = SHOP_PAINT[_shops % 4]
	_box(pose, Vector3(x - 2.6, 0, 0), Vector3(x + 2.6, 0.55, 0.14), paint.darkened(0.3))
	for post: float in [-2.6, -0.75, 0.55, 2.45]:
		_box(pose, Vector3(x + post, 0, 0), Vector3(x + post + 0.15, 2.4, 0.14), paint)
	_box(pose, Vector3(x - 2.7, 2.4, 0), Vector3(x + 2.7, 2.92, 0.22), paint)
	_box(pose, Vector3(x - 2.75, 2.92, 0), Vector3(x + 2.75, 2.98, 0.3), paint.lightened(0.1))
	for glass: Array in [[-1.6, 1.7], [1.57, 1.76]]:
		var middle: float = x + glass[0]
		var half: float = glass[1] / 2.0
		if _shops % 3 == 0:
			_box(pose, Vector3(middle - half, 0.5, 0), Vector3(middle + half, 2.4, 0.06), Color(0.45, 0.46, 0.45), SLATS)
		else:
			_pane(pose, Vector3(middle, 1.47, 0.03), glass[1], 1.86, 0.35 if _shops % 4 == 1 else 0.0)
	_pane(pose, Vector3(x - 0.03, 1.2, 0.03), 1.15, 2.4, 0.0)
	_box(pose, Vector3(x - 0.6, 0, 0.02), Vector3(x + 0.55, 0.9, 0.06), paint)
	if _shops % 2 == 0:
		var cloth := paint.lightened(0.25)
		cloth.a = CLOTH
		for index in 8:
			var stripe := cloth if index % 2 == 0 else Color(0.7, 0.66, 0.56, CLOTH)
			var at := x - 2.5 + (index + 0.5) * 0.625
			_sheet(pose, Vector3(at, 2.12, 0.72), Vector3(0.3125, 0, 0), Vector3(0, 0.24, -0.5), stripe, 0.01)
			_quad(_parts, pose, Vector3(at, 1.8, 1.22), Vector3(0.3125, 0, 0), Vector3(0, 0.1, 0), stripe)
		_lamp(building, pose * Transform3D(Basis.IDENTITY, Vector3(x + 2.0, 3.12, 0.1)), Color(1, 0.78, 0.5), 0.8)
	var sign := Label3D.new()
	sign.name = "ShopSign"
	sign.text = SHOP_NAMES[_shops % SHOP_NAMES.size()]
	sign.font = SIGN_FONT
	sign.font_size = 96
	sign.pixel_size = 0.0036
	sign.outline_size = 0
	sign.modulate = Color(0.80, 0.73, 0.55)
	sign.shaded = true
	sign.double_sided = false
	sign.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	sign.transform = pose * Transform3D(Basis.IDENTITY, Vector3(x, 2.67, 0.235))
	building.add_child(sign, true)
	_shops += 1


## A bracket lamp by a door or over a shop sign; it is what lets the wall be seen at night.
func _lamp(building: Node3D, pose: Transform3D, colour: Color, energy: float) -> void:
	if _blocked(building.global_transform * (pose * Vector3(0, 0, 1)), building):
		return
	_box(pose, Vector3(-0.02, 0.05, 0), Vector3(0.02, 0.09, 0.32), Color(0.12, 0.12, 0.12))
	_box(pose, Vector3(-0.13, 0, 0.2), Vector3(0.13, 0.05, 0.46), Color(0.12, 0.13, 0.12))
	var bulb := colour
	bulb.a = 3.0
	for out: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
		_quad(_glow, pose, Vector3(0, -0.05, 0.33) + out * 0.07, Vector3.UP.cross(out) * 0.07, Vector3(0, 0.05, 0), bulb)
	var light := OmniLight3D.new()
	light.name = "FrontLamp"
	light.light_color = colour
	light.light_energy = energy * 1.6
	light.light_volumetric_fog_energy = 0.4
	light.light_cull_mask = OUTDOOR_LIGHT
	light.omni_range = 9.0
	light.omni_attenuation = 1.1
	light.distance_fade_enabled = true
	light.distance_fade_begin = 45.0
	light.distance_fade_length = 12.0
	light.transform = pose * Transform3D(Basis.IDENTITY, Vector3(0, -0.15, 0.75))
	building.add_child(light, true)


# --- Balconies ------------------------------------------------------------------------------------

## With a door, the balcony hangs on a blank wall. Without one it is outside a real landing window,
## and its rail stays open so that the street can be watched and photographed from there.
func _balcony(building: Node3D, pose: Transform3D, width: float, style: Array, door: bool) -> void:
	var rail: String = style[4]
	if rail == "" or _blocked(building.global_transform * (pose * Vector3(0, 1, 1.3)), building):
		return
	var trim: Color = style[3]
	var depth := 1.05
	var end := width / 2.0
	if door:
		_window(pose, 0, 1.7, 0.06, 2.3, trim, _pick(SHUTTERS), true)
	_box(pose, Vector3(-end, -0.16, 0), Vector3(end, 0.02, depth), trim.darkened(0.25))
	if pose.origin.y > 4.0:
		for bracket: float in [-end + 0.2, end - 0.35]:
			_box(pose, Vector3(bracket, -0.42, 0), Vector3(bracket + 0.15, -0.16, 0.55), trim.darkened(0.3))
	# Every tenant has done something else with theirs.
	if rail == "glazed" and _rng.randf() < 0.45:
		rail = "solid"
	elif rail == "solid" and _rng.randf() < 0.25:
		rail = "glazed"
	if rail == "bars" or not door:
		_iron_rail(pose, end, depth)
	else:
		var wall := (style[0] as Color).darkened(0.12) if style[0] != null else trim.darkened(0.15)
		_box(pose, Vector3(-end, 0, depth - 0.09), Vector3(end, 1.0, depth), wall)
		_box(pose, Vector3(-end, 0, 0), Vector3(-end + 0.09, 1.0, depth - 0.09), wall)
		_box(pose, Vector3(end - 0.09, 0, 0), Vector3(end, 1.0, depth - 0.09), wall)
		_box(pose, Vector3(-end - 0.03, 1.0, depth - 0.13), Vector3(end + 0.03, 1.06, depth + 0.03), trim)
		if rail == "glazed":
			_glaze(pose, end, depth)
			return
	_belongings(pose, end, depth)


func _iron_rail(pose: Transform3D, end: float, depth: float) -> void:
	var iron := Color(0.14, 0.14, 0.13)
	for side: Array in [[Vector3(-end, 0, depth - 0.04), Vector3(end, 0, depth - 0.04)],
			[Vector3(-end + 0.02, 0, 0.05), Vector3(-end + 0.02, 0, depth)],
			[Vector3(end - 0.02, 0, 0.05), Vector3(end - 0.02, 0, depth)]]:
		var from: Vector3 = side[0]
		var to: Vector3 = side[1]
		for height: float in [0.12, 1.0]:
			_box(pose, from + Vector3(-0.02, height, -0.02), to + Vector3(0.02, height + 0.045, 0.02), iron)
		var count := ceili(from.distance_to(to) / 0.14)
		for index in count + 1:
			var at := from.lerp(to, float(index) / count) + Vector3(0, 0.57, 0)
			for flat: Vector3 in [Vector3(0.011, 0, 0), Vector3(0, 0, 0.011)]:
				_sheet(pose, at, flat, Vector3(0, 0.44, 0), iron, 0.0)


func _glaze(pose: Transform3D, end: float, depth: float) -> void:
	var frame := _pick(BALCONY_FRAMES)
	var lit := _lit(0.3)
	var pane := (end * 2.0 - 0.1) / 4.0
	for index in 4:
		_pane(pose, Vector3(-end + 0.05 + pane * (index + 0.5), 1.72, depth - 0.05), pane, 1.3, lit)
		_box(pose, Vector3(-end + pane * index, 1.06, depth - 0.08), Vector3(-end + pane * index + 0.07, 2.4, depth - 0.01), frame)
	_box(pose, Vector3(end - 0.07, 1.06, depth - 0.08), Vector3(end, 2.4, depth - 0.01), frame)
	_box(pose, Vector3(-end, 1.06, 0), Vector3(-end + 0.05, 2.4, depth - 0.08), frame)
	_box(pose, Vector3(end - 0.05, 1.06, 0), Vector3(end, 2.4, depth - 0.08), frame)
	_box(pose, Vector3(-end - 0.05, 2.38, 0), Vector3(end + 0.05, 2.5, depth + 0.08), frame.darkened(0.3))


## Washing on a line, a cupboard, or flower pots.
func _belongings(pose: Transform3D, end: float, depth: float) -> void:
	var roll := _rng.randf()
	if roll < 0.3:
		_box(pose, Vector3(-end, 1.62, depth + 0.02), Vector3(end, 1.635, depth + 0.035), Color(0.2, 0.2, 0.2))
		var x := -end + 0.15
		while x < end - 0.5:
			var width := _rng.randf_range(0.35, 0.75)
			var height := _rng.randf_range(0.5, 1.0)
			_sheet(pose, Vector3(x + width / 2.0, 1.62 - height / 2.0, depth + 0.03), Vector3(width / 2.0, 0, 0),
				Vector3(0, height / 2.0, 0.02), _pick(LAUNDRY), 0.005)
			x += width + _rng.randf_range(0.06, 0.3)
	elif roll < 0.55:
		_box(pose, Vector3(end - 0.75, 0.02, 0.1), Vector3(end - 0.2, 1.3, 0.55), Color(0.33, 0.25, 0.18))
	elif roll < 0.75:
		for index in 3:
			var x := -end + 0.25 + index * 0.6
			_box(pose, Vector3(x, 1.04, depth - 0.12), Vector3(x + 0.35, 1.2, depth + 0.05), Color(0.45, 0.22, 0.15))


# --- Corners and roofs ----------------------------------------------------------------------------

func _downpipes(building: Node3D, box: AABB) -> void:
	var iron := Color(0.46, 0.45, 0.42)
	for x: float in [box.position.x, box.end.x]:
		var out := signf(x - box.get_center().x)
		var from := x if out > 0.0 else x - 0.09
		for z: float in [box.position.z + 0.35, box.end.z - 0.35]:
			if _blocked(building.global_transform * Vector3(x + out * 0.5, 1.5, z), building):
				continue
			_box(Transform3D.IDENTITY, Vector3(from, 0.15, z - 0.045), Vector3(from + 0.09, box.end.y - 0.7, z + 0.045), iron)
			for y in range(1, int(box.end.y), 2):
				_box(Transform3D.IDENTITY, Vector3(from - 0.02, y, z - 0.07), Vector3(from + 0.11, y + 0.06, z + 0.07), iron.darkened(0.3))


## Two chimneys and an aerial, only on the parapet, because players can walk the roof behind it.
func _roof_clutter(box: AABB, aerial: bool) -> void:
	if box.size.x < 5.0:
		return
	var top := box.end.y
	for index in 3:
		var x := box.position.x + box.size.x * (0.18 + 0.32 * index) + _rng.randf_range(-0.6, 0.6)
		if index == 1:
			if not aerial:
				continue
			var z := box.end.z - 0.3
			var iron := Color(0.22, 0.22, 0.22)
			_box(Transform3D.IDENTITY, Vector3(x - 0.025, top - 0.5, z - 0.025), Vector3(x + 0.025, top + 2.6, z + 0.025), iron)
			for rod in 5:
				var reach := 0.55 - rod * 0.05
				var y := top + 1.7 + rod * 0.18
				_box(Transform3D.IDENTITY, Vector3(x - reach, y, z - 0.012), Vector3(x + reach, y + 0.025, z + 0.012), iron)
		else:
			_chimney(Vector3(x, top - 0.6, box.position.z + 0.25), Vector3(0.45, 1.7, 0.2), 0.06, Color(0.40, 0.24, 0.19))


func _chimney(foot: Vector3, size: Vector3, lip: float, brick: Color) -> void:
	var top := foot + Vector3.UP * size.y
	_box(Transform3D.IDENTITY, foot - Vector3(size.x, 0, size.z), top + Vector3(size.x, 0, size.z), brick)
	_box(Transform3D.IDENTITY, top - Vector3(size.x + lip, 0, size.z + lip), top + Vector3(size.x + lip, 0.1, size.z + lip), Color(0.5, 0.48, 0.44))


## A hipped roof over the whole building, with its ridge along the longer side.
func _tiled_roof(box: AABB) -> void:
	var eave := box.end.y + 0.17  # its underside rests on the walls, above the ceilings
	var low := Vector3(box.position.x - 0.55, eave, box.position.z - 0.55)
	var high := Vector3(box.end.x + 0.55, eave, box.end.z + 0.55)
	var span := minf(high.x - low.x, high.z - low.z)
	var along := Vector3.RIGHT if high.x - low.x > high.z - low.z else Vector3.BACK
	var ridge_half := along * ((high - low).dot(along) - span) / 2.0
	var middle := (low + high) / 2.0 + Vector3.UP * span * 0.3
	var start := middle - ridge_half
	var stop := middle + ridge_half
	var back_right := Vector3(high.x, eave, low.z)
	var front_left := Vector3(low.x, eave, high.z)
	if along == Vector3.RIGHT:
		_slope([front_left, high, stop, start])
		_slope([back_right, low, start, stop])
		_slope([low, front_left, start])
		_slope([high, back_right, stop])
	else:
		_slope([high, back_right, start, stop])
		_slope([low, front_left, stop, start])
		_slope([front_left, high, stop])
		_slope([back_right, low, start])
	_box(Transform3D.IDENTITY, low - Vector3(0, 0.16, 0), high - Vector3(0, 0.005, 0), Color(0.30, 0.24, 0.18))
	_chimney(start.lerp(stop, 0.2) - Vector3(0, 1.2, 0), Vector3(0.4, 2.0, 0.3), 0.07, Color(0.42, 0.26, 0.2))


## Corners run along the eave left to right as seen from outside, then up to the ridge.
func _slope(points: Array[Vector3]) -> void:
	var right := (points[1] - points[0]).normalized()
	var normal := right.cross(points[2] - points[0]).normalized()
	var up := normal.cross(right)
	_tiles.set_normal(normal)
	_tiles.set_color(Color.WHITE)
	for index in range(1, points.size() - 1):
		for point: Vector3 in [points[0], points[index + 1], points[index]]:
			var from_corner := point - points[0]
			_tiles.set_uv(Vector2(from_corner.dot(right), -from_corner.dot(up)) / 2.2)
			_tiles.add_vertex(point)
