extends Node3D
## Bake-time generator: builds the town's landmark lots: church and graveyard, folk-dance square with
## kafana, open-air market and bus station. Everything is generated from primitives
## and the project's own CC0 materials. Run tests/bake_town.tscn to save the result
## as editable scenes under res://Models/SerbianDancingLady/Landmarks/; the level
## instances those scenes and does not call this script.

const PLASTER := preload("res://materials/damaged_plaster.tres")
const ROOF := preload("res://materials/clay_roof_tiles_02.tres")
const PLANKS := preload("res://materials/weathered_planks.tres")
const STONE := preload("res://materials/weathered_wall_stone.tres")
const RUST := preload("res://materials/rusty_metal.tres")
const TIMBER := preload("res://materials/weathered_peeling_timber.tres")
const STREET := preload("res://CityAssets/Streets/town_street.tres")
const MANHOLE := preload("res://CityAssets/Streets/manhole.tres")
const DRAIN := preload("res://CityAssets/Streets/drain.tres")

# Rects are the plantable interior of each empty block, in world space (x, z, width, depth).
const SQUARE_LOT := Rect2(-53.0, -89.0, 44.0, 17.5)
const CHURCH_LOT := Rect2(9.0, -89.0, 26.8, 17.5)
const MARKET_LOT := Rect2(50.8, -89.0, 28.2, 17.5)
const BUS_LOT := Rect2(50.8, 9.0, 28.2, 18.0)

var footprints: Array[AABB] = []
var _terrain: Terrain3D
var _random := RandomNumberGenerator.new()
var _materials: Dictionary = {}
var _body: StaticBody3D


func populate(city: Node3D) -> void:
	_random.seed = 20261211
	_terrain = city.get_node("Terrain3D")
	_build_church()
	_build_square()
	_build_market()
	_build_bus_station()
	_build_road_markings()
	_remove_signs(city)


# ---------------------------------------------------------------- helpers

func _ground(x: float, z: float) -> float:
	return _terrain.data.get_height(Vector3(x, 0.0, z))


func _anchor(name_: String, rect: Rect2, facing_south := true) -> Node3D:
	var root := Node3D.new()
	root.name = name_
	var center := rect.get_center()
	root.position = Vector3(center.x, _ground(center.x, center.y), center.y)
	if not facing_south:
		root.rotation.y = PI
	add_child(root)
	_body = StaticBody3D.new()
	_body.name = "Collision"
	root.add_child(_body)
	return root


func _tint(base: Material, color: Color, key: String) -> Material:
	if not _materials.has(key):
		var copy := base.duplicate() as BaseMaterial3D
		copy.albedo_color = color
		_materials[key] = copy
	return _materials[key]


func _flat(color: Color, rough := 0.9, key := "") -> StandardMaterial3D:
	var id := key if key != "" else "flat_%s_%s" % [color.to_html(), rough]
	if not _materials.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[id] = m
	return _materials[id]


func _glow(color: Color, energy := 3.0) -> StandardMaterial3D:
	var id := "glow_%s_%s" % [color.to_html(), energy]
	if not _materials.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		m.disable_fog = false
		_materials[id] = m
	return _materials[id]


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation = rot
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, solid := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := _mesh(parent, mesh, mat, pos, rot)
	if solid:
		_collide_box(parent, size, pos, rot)
	return node


func _collide_box(parent: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = _body.global_transform.affine_inverse() * parent.global_transform * Transform3D(Basis.from_euler(rot), pos)
	_body.add_child(col)


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, top_radius := -1.0, segments := 16, solid := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var node := _mesh(parent, mesh, mat, pos)
	if solid:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		var col := CollisionShape3D.new()
		col.shape = shape
		col.transform = _body.global_transform.affine_inverse() * parent.global_transform * Transform3D(Basis.IDENTITY, pos)
		_body.add_child(col)
	return node


func _gable(parent: Node3D, width: float, rise: float, depth: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(width, rise, depth)
	return _mesh(parent, mesh, mat, pos + Vector3(0, rise * 0.5, 0))


func _pyramid(parent: Node3D, base: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = base * 0.7071
	mesh.height = height
	mesh.radial_segments = 4
	mesh.rings = 1
	return _mesh(parent, mesh, mat, pos + Vector3(0, height * 0.5, 0), Vector3(0, PI * 0.25, 0))


func _label(parent: Node3D, text: String, pos: Vector3, size: float, color: Color, rot := Vector3.ZERO) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.pixel_size = 0.004 * size
	label.font_size = 96
	label.modulate = color
	label.outline_size = 6
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.position = pos
	label.rotation = rot
	label.double_sided = false
	parent.add_child(label)
	return label


func _light(parent: Node3D, pos: Vector3, color: Color, energy: float, light_range: float, flicker := false) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 0.4
	parent.add_child(light)
	return light


func _register(root: Node3D, local: Rect2) -> void:
	# Footprint in world space, used to keep the Lady and street pathfinding out of the building.
	var a := root.to_global(Vector3(local.position.x, 0.0, local.position.y))
	var b := root.to_global(Vector3(local.end.x, 6.0, local.end.y))
	var box := AABB(a, Vector3.ZERO).expand(b)
	footprints.append(box)
	root.add_to_group(&"town_landmark", true)
	root.set_meta(&"footprint", local)


# ---------------------------------------------------------------- church

const Flicker = preload("res://Models/SerbianDancingLady/light_flicker.gd")
const DT := "res://CityAssets/DowntownCity/Textures/"
const DOOR_SCRIPT := preload("res://door.gd")
const DOOR_OPEN := preload("res://SFX/BabaRogaSFX/door_open.wav")
const DOOR_CLOSE := preload("res://SFX/BabaRogaSFX/door_close.wav")


func _pbr(key: String, albedo: String, normal: String, orm: String, tint: Color, uv_scale: float, rough := 1.0) -> ORMMaterial3D:
	if not _materials.has(key):
		var m := ORMMaterial3D.new()
		m.albedo_texture = load(albedo)
		m.albedo_color = tint
		if normal != "":
			m.normal_enabled = true
			m.normal_texture = load(normal)
		if orm != "":
			m.orm_texture = load(orm)
		m.roughness = rough
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * uv_scale
		_materials[key] = m
	return _materials[key]


func _church_materials() -> Dictionary:
	return {
		"plaster": _pbr("ch_plaster", DT + "T_Concrete_BaseColor.png", DT + "T_Concrete_Normal.png", DT + "T_Concrete_ORM.png", Color(1.42, 1.34, 1.16), 0.35),
		"stone": _pbr("ch_stone", "res://Textures/walls/coral_fort_wall_02_diff_1k.jpg", "res://Textures/walls/coral_fort_wall_02_nor_gl_1k.jpg", "res://Textures/walls/coral_fort_wall_02_arm_1k.jpg", Color(0.78, 0.76, 0.72), 0.5),
		"floor": _pbr("ch_floor", DT + "T_MarbleFloor_BaseColor.png", DT + "T_MarbleFloor_Normal.png", DT + "T_MarbleFloor_ORM.png", Color(0.42, 0.38, 0.34), 0.3),
		"wood": _pbr("ch_wood", "res://Textures/wood/distressed_painted_planks_diff_2k.jpg", "res://Textures/wood/distressed_painted_planks_nor_gl_2k.jpg", "res://Textures/wood/distressed_painted_planks_arm_2k.jpg", Color(0.36, 0.25, 0.17), 0.7),
		"dark_wood": _pbr("ch_dark_wood", "res://Textures/wood/distressed_painted_planks_diff_2k.jpg", "res://Textures/wood/distressed_painted_planks_nor_gl_2k.jpg", "res://Textures/wood/distressed_painted_planks_arm_2k.jpg", Color(0.2, 0.13, 0.09), 0.7),
		"roof": _pbr("ch_roof", "res://Textures/roof/clay_roof_tiles_02_diff_2k.jpg", "res://Textures/roof/clay_roof_tiles_02_nor_gl_2k.jpg", "res://Textures/roof/clay_roof_tiles_02_arm_2k.jpg", Color(0.62, 0.5, 0.46), 0.5),
		"copper": _tint(RUST, Color(0.26, 0.42, 0.36), "church_dome"),
		"gold": _glow(Color(0.85, 0.62, 0.2), 0.35),
	}


# Builds an axis-aligned wall with rectangular openings. axis 0 runs along x at z=fixed, axis 1 along z at x=fixed.
func _wall(root: Node3D, axis: int, fixed: float, s0: float, s1: float, t: float, h: float, openings: Array, mat: Material) -> void:
	var sorted := openings.duplicate()
	sorted.sort_custom(func(a, b): return a.x < b.x)
	var cursor := s0
	for o: Vector4 in sorted:
		var lo := o.x - o.y * 0.5
		var hi := o.x + o.y * 0.5
		if lo > cursor:
			_wall_piece(root, axis, fixed, cursor, lo, 0.0, h, t, mat)
		if o.z > 0.01:
			_wall_piece(root, axis, fixed, lo, hi, 0.0, o.z, t, mat)
		if o.w < h - 0.01:
			_wall_piece(root, axis, fixed, lo, hi, o.w, h, t, mat)
		cursor = hi
	if cursor < s1:
		_wall_piece(root, axis, fixed, cursor, s1, 0.0, h, t, mat)


func _wall_piece(root: Node3D, axis: int, fixed: float, a: float, b: float, y0: float, y1: float, t: float, mat: Material) -> void:
	var length := b - a
	var mid := (a + b) * 0.5
	var size := Vector3(length, y1 - y0, t) if axis == 0 else Vector3(t, y1 - y0, length)
	var pos := Vector3(mid, (y0 + y1) * 0.5, fixed) if axis == 0 else Vector3(fixed, (y0 + y1) * 0.5, mid)
	_box(root, size, pos, mat, Vector3.ZERO, true)


# A stained-glass window set into a wall opening: glass grid, mullions, stone sill and arch.
func _window(root: Node3D, axis: int, fixed: float, c: float, width: float, sill: float, top: float, t: float, mats: Dictionary, seed_i: int) -> void:
	var palette: Array[Color] = [Color(0.85, 0.35, 0.1), Color(0.75, 0.12, 0.1), Color(0.15, 0.3, 0.7), Color(0.9, 0.65, 0.15), Color(0.2, 0.5, 0.35)]
	var holder := Node3D.new()
	holder.position = Vector3(c, 0, fixed) if axis == 0 else Vector3(fixed, 0, c)
	holder.rotation.y = 0.0 if axis == 0 else PI * 0.5
	root.add_child(holder)
	var h := top - sill
	var cols := 2
	var rows := 5
	for i in cols:
		for j in rows:
			var col := palette[(i * 3 + j * 2 + seed_i) % palette.size()]
			var cw := (width - 0.12) / cols
			var ch := (h - 0.12) / rows
			_box(holder, Vector3(cw - 0.04, ch - 0.04, 0.05), Vector3(-width * 0.5 + 0.06 + cw * (i + 0.5), sill + 0.06 + ch * (j + 0.5), 0), _glow(col.lerp(Color(0.25, 0.2, 0.15), 0.35), 0.5))
	var dark := _flat(Color(0.05, 0.04, 0.04), 0.8, "mullion")
	_box(holder, Vector3(0.06, h, 0.1), Vector3(0, sill + h * 0.5, 0), dark)
	_box(holder, Vector3(width, 0.06, 0.1), Vector3(0, sill + h * 0.5, 0), dark)
	var stone := mats["stone"] as Material
	_box(holder, Vector3(width + 0.5, 0.18, t + 0.3), Vector3(0, sill - 0.05, 0), stone)
	# pointed stone arch over the opening
	_box(holder, Vector3(width + 0.4, 0.22, t + 0.14), Vector3(0, top + 0.1, 0), stone)
	_box(holder, Vector3(width * 0.55, 0.2, t + 0.14), Vector3(-width * 0.2, top + 0.3, 0), stone, Vector3(0, 0, 0.5))
	_box(holder, Vector3(width * 0.55, 0.2, t + 0.14), Vector3(width * 0.2, top + 0.3, 0), stone, Vector3(0, 0, -0.5))


func _build_church() -> void:
	var root := _anchor("ChurchLot", CHURCH_LOT)
	var mats := _church_materials()
	var plaster: Material = mats["plaster"]
	var stone: Material = mats["stone"]
	var wood: Material = mats["wood"]
	var dark_wood: Material = mats["dark_wood"]
	var roof: Material = mats["roof"]
	var gold: Material = mats["gold"]
	var copper: Material = mats["copper"]
	var dark := _flat(Color(0.03, 0.025, 0.02), 1.0, "church_dark")
	var gold_metal := _tint(RUST, Color(0.62, 0.48, 0.2), "church_gold")
	# Yard
	_box(root, Vector3(26.2, 0.06, 16.6), Vector3(0, 0.03, 0), _pbr("ch_yard", "res://Textures/walls/coral_fort_wall_02_diff_1k.jpg", "res://Textures/walls/coral_fort_wall_02_nor_gl_1k.jpg", "res://Textures/walls/coral_fort_wall_02_arm_1k.jpg", Color(0.36, 0.37, 0.32), 0.55))
	# Main dimensions (local space)
	var cx := 1.6
	var nz := -0.6
	var w := 9.0
	var d := 10.5
	var h := 6.4
	var t := 0.45
	var x0 := cx - w * 0.5
	var x1 := cx + w * 0.5
	var z0 := nz - d * 0.5
	var z1 := nz + d * 0.5
	# --- shell
	var side_windows: Array[float] = [-4.5, -2.45, -0.4, 1.65, 3.7]
	var side_open: Array = []
	for sz in side_windows:
		side_open.append(Vector4(sz, 0.95, 1.7, 4.4))
	_wall(root, 1, x0 + t * 0.5, z0, z1, t, h, side_open, plaster)
	_wall(root, 1, x1 - t * 0.5, z0, z1, t, h, side_open, plaster)
	for sz in side_windows:
		_window(root, 1, x0 + t * 0.5, sz, 0.95, 1.7, 4.4, t, mats, int(sz * 3))
		_window(root, 1, x1 - t * 0.5, sz, 0.95, 1.7, 4.4, t, mats, int(sz * 5))
	# front wall: door and two windows
	_wall(root, 0, z1 - t * 0.5, x0, x1, t, h, [Vector4(cx, 2.2, 0.0, 3.4), Vector4(cx - 2.9, 0.95, 1.9, 4.5), Vector4(cx + 2.9, 0.95, 1.9, 4.5)], plaster)
	_window(root, 0, z1 - t * 0.5, cx - 2.9, 0.95, 1.9, 4.5, t, mats, 1)
	_window(root, 0, z1 - t * 0.5, cx + 2.9, 0.95, 1.9, 4.5, t, mats, 4)
	# back wall opens into the sanctuary
	_wall(root, 0, z0 + t * 0.5, x0, x1, t, h, [Vector4(cx, 2.6, 0.0, 3.6)], plaster)
	# sanctuary alcove behind the iconostasis
	var ax0 := cx - 2.3
	var ax1 := cx + 2.3
	var az0 := z0 - 2.6
	var ah := 4.8
	_wall(root, 1, ax0 + t * 0.5, az0, z0, t, ah, [], plaster)
	_wall(root, 1, ax1 - t * 0.5, az0, z0, t, ah, [], plaster)
	_wall(root, 0, az0 + t * 0.5, ax0, ax1, t, ah, [Vector4(cx, 0.8, 2.0, 3.6)], plaster)
	_window(root, 0, az0 + t * 0.5, cx, 0.8, 2.0, 3.6, t, mats, 2)
	_gable(root, ax1 - ax0 + 0.9, 1.6, 3.5, Vector3(cx, ah, (az0 + z0) * 0.5), roof)
	_box(root, Vector3(ax1 - ax0, 0.15, 2.6), Vector3(cx, ah - 0.08, (az0 + z0) * 0.5), dark_wood)
	# plinth and cornices
	for edge in [[Vector3(w + 0.3, 0.55, 0.3), Vector3(cx, 0.275, z1 + 0.05)], [Vector3(w + 0.3, 0.55, 0.3), Vector3(cx, 0.275, z0 - 0.05)], [Vector3(0.3, 0.55, d + 0.3), Vector3(x0 - 0.05, 0.275, nz)], [Vector3(0.3, 0.55, d + 0.3), Vector3(x1 + 0.05, 0.275, nz)]]:
		_box(root, edge[0], edge[1], stone)
	for edge in [[Vector3(w + 0.6, 0.28, 0.4), Vector3(cx, h - 0.1, z1 + 0.1)], [Vector3(w + 0.6, 0.28, 0.4), Vector3(cx, h - 0.1, z0 - 0.1)], [Vector3(0.4, 0.28, d + 0.6), Vector3(x0 - 0.1, h - 0.1, nz)], [Vector3(0.4, 0.28, d + 0.6), Vector3(x1 + 0.1, h - 0.1, nz)]]:
		_box(root, edge[0], edge[1], stone)
	# buttresses between the windows
	for bz in [-3.475, -1.425, 0.625, 2.675]:
		for bx in [x0 - 0.22, x1 + 0.22]:
			_box(root, Vector3(0.5, h - 0.6, 0.55), Vector3(bx, (h - 0.6) * 0.5, bz), plaster, Vector3.ZERO, true)
			_box(root, Vector3(0.62, 0.3, 0.67), Vector3(bx, h - 0.55, bz), stone)
	# --- roof
	_gable(root, w + 1.3, 3.0, d + 1.3, Vector3(cx, h, nz), roof)
	_box(root, Vector3(0.22, 0.2, d + 1.4), Vector3(cx, h + 3.0, nz), stone)
	# --- dome with drum
	var dome_pos := Vector3(cx, h + 1.0, nz + 0.6)
	_cyl(root, 1.7, 2.2, dome_pos + Vector3(0, 0.3, 0), plaster, -1.0, 12)
	for k in 6:
		var ang := k * TAU / 6.0
		_box(root, Vector3(0.45, 1.0, 0.1), dome_pos + Vector3(cos(ang) * 1.71, 0.5, sin(ang) * 1.71), _glow(Color(0.9, 0.6, 0.2), 0.9), Vector3(0, -ang + PI * 0.5, 0))
	var dome := SphereMesh.new()
	dome.radius = 1.8
	dome.height = 2.7
	dome.radial_segments = 14
	dome.rings = 7
	_mesh(root, dome, copper, dome_pos + Vector3(0, 1.45, 0))
	_cross(root, dome_pos + Vector3(0, 2.78, 0), 1.0, gold_metal)  # foot sunk into the dome top (2.8)
	# --- bell tower
	var tower_x := x0 - 1.4
	var tower_z := z1 + 1.7
	_box(root, Vector3(3.4, 9.5, 3.4), Vector3(tower_x, 4.75, tower_z), plaster, Vector3.ZERO, true)
	_box(root, Vector3(3.8, 1.0, 3.8), Vector3(tower_x, 0.5, tower_z), stone)
	# narrow arched slit windows, dark with a faint candle glow behind
	for level_y in [3.2, 6.6]:
		_box(root, Vector3(0.42, 1.3, 0.06), Vector3(tower_x, level_y, tower_z + 1.72), _glow(Color(0.16, 0.08, 0.04), 0.12))
		_box(root, Vector3(0.62, 0.12, 0.16), Vector3(tower_x, level_y - 0.7, tower_z + 1.74), stone)
		_box(root, Vector3(0.12, 1.4, 0.12), Vector3(tower_x - 0.27, level_y, tower_z + 1.74), stone)
		_box(root, Vector3(0.12, 1.4, 0.12), Vector3(tower_x + 0.27, level_y, tower_z + 1.74), stone)
		_gable(root, 0.66, 0.28, 0.14, Vector3(tower_x, level_y + 0.65, tower_z + 1.74), stone)
	_box(root, Vector3(3.8, 0.4, 3.8), Vector3(tower_x, 9.7, tower_z), stone)
	for sx in [-1.1, 1.1]:
		for sz in [-1.1, 1.1]:
			_box(root, Vector3(0.5, 2.6, 0.5), Vector3(tower_x + sx, 11.0, tower_z + sz), plaster)
	for side in 4:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, side * PI * 0.5)
		# louvre panels sit on the belfry floor between the pillars
		_box(root, Vector3(1.8, 2.0, 0.1), Vector3(tower_x, 10.9, tower_z) + dir * 1.1, dark, Vector3(0, side * PI * 0.5, 0))
	_pyramid(root, 4.0, 4.6, Vector3(tower_x, 12.3, tower_z), copper)
	_cross(root, Vector3(tower_x, 16.9, tower_z), 1.2, gold_metal)
	_cyl(root, 0.5, 0.7, Vector3(tower_x, 11.0, tower_z), gold_metal, 0.18, 10).name = "Bell"
	# the bell hangs from a beam spanning the belfry pillars
	_box(root, Vector3(2.7, 0.18, 0.18), Vector3(tower_x, 11.44, tower_z), _tint(PLANKS, Color(0.3, 0.24, 0.18), "pole_wood")).name = "BellBeam"
	# --- porch (roof rests on the posts and the wall)
	var porch_z := z1 + 1.2
	_box(root, Vector3(4.2, 0.2, 2.6), Vector3(cx, 0.1, porch_z), stone, Vector3.ZERO, true)
	_box(root, Vector3(3.2, 0.12, 0.5), Vector3(cx, 0.06, z1 + 2.55), stone)
	for px in [cx - 1.8, cx + 1.8]:
		_box(root, Vector3(0.24, 3.6, 0.24), Vector3(px, 1.9, z1 + 2.3), wood, Vector3.ZERO, true)
	_box(root, Vector3(4.2, 0.25, 0.3), Vector3(cx, 3.72, z1 + 2.3), wood)
	_gable(root, 4.6, 1.3, 2.6, Vector3(cx, 3.84, porch_z + 0.05), roof)
	# double door that really opens: each leaf uses the game's door script, so players
	# (and co-op partners) open it with the interact key and hear it creak
	for sign in [-1.0, 1.0]:
		_church_door(root, Vector3(cx + sign * 1.1, 0.0, z1 - 0.07), sign > 0.0, dark_wood, wood, gold_metal)
	# rose window above the porch
	var rose := CylinderMesh.new()
	rose.top_radius = 0.7
	rose.bottom_radius = 0.7
	rose.height = 0.08
	rose.radial_segments = 24
	_mesh(root, rose, _glow(Color(0.8, 0.3, 0.12), 1.1), Vector3(cx, 5.35, z1 + 0.02), Vector3(PI * 0.5, 0, 0), false)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.7
	ring.outer_radius = 0.85
	ring.rings = 24
	ring.ring_segments = 6
	_mesh(root, ring, stone, Vector3(cx, 5.35, z1 + 0.04), Vector3(PI * 0.5, 0, 0), false)
	_cross(root, Vector3(cx, h + 2.95, z1 + 0.3), 0.9, gold_metal)
	# lanterns beside the door
	for lx in [cx - 1.5, cx + 1.5]:
		_box(root, Vector3(0.18, 0.3, 0.18), Vector3(lx, 3.0, z1 + 0.1), _glow(Color(1.0, 0.6, 0.25), 3.0))
		_light(root, Vector3(lx, 3.0, z1 + 0.5), Color(1.0, 0.62, 0.28), 0.9, 5.0)
	# --- interior
	_church_interior(root, mats, Vector2(cx, nz), Vector2(w - t * 2.0, d - t * 2.0), h, Vector2(ax0, ax1), az0)
	# --- yard
	_graveyard(root, Rect2(7.5, -7.4, 5.0, 14.0))
	_box(root, Vector3(11.0, 0.8, 0.3), Vector3(-1.5, 0.4, 8.1), stone)
	_box(root, Vector3(7.5, 0.8, 0.3), Vector3(9.4, 0.4, 8.1), stone)
	_register(root, Rect2(-5.7, -8.6, 12.1, 16.8))


func _church_interior(root: Node3D, mats: Dictionary, center: Vector2, inner: Vector2, h: float, alcove_x: Vector2, alcove_z: float) -> void:
	var cx := center.x
	var nz := center.y
	var floor_mat: Material = mats["floor"]
	var wood: Material = mats["wood"]
	var dark_wood: Material = mats["dark_wood"]
	var gold: Material = mats["gold"]
	var carpet := _flat(Color(0.35, 0.04, 0.05), 1.0, "church_carpet")
	var candle_glow := _glow(Color(1.0, 0.7, 0.3), 5.0)
	var wax := _flat(Color(0.85, 0.8, 0.65), 0.9, "wax")
	var z_back := nz - inner.y * 0.5
	var z_front := nz + inner.y * 0.5
	# floor and ceiling
	_box(root, Vector3(inner.x + 0.2, 0.12, inner.y + 0.2), Vector3(cx, 0.06, nz), floor_mat, Vector3.ZERO, true)
	_box(root, Vector3(alcove_x.y - alcove_x.x, 0.4, z_back - alcove_z + 0.2), Vector3(cx, 0.2, (z_back + alcove_z) * 0.5), floor_mat, Vector3.ZERO, true)
	_box(root, Vector3(inner.x, 0.2, inner.y), Vector3(cx, h - 0.12, nz), dark_wood)
	for k in 6:
		_box(root, Vector3(inner.x, 0.28, 0.3), Vector3(cx, h - 0.35, z_back + 0.9 + k * (inner.y - 1.8) / 5.0), dark_wood)
	# red runner down the aisle
	_box(root, Vector3(1.3, 0.02, inner.y - 3.4), Vector3(cx, 0.13, nz + 1.0), carpet)
	# wainscot along the side walls
	for sx in [cx - inner.x * 0.5 + 0.03, cx + inner.x * 0.5 - 0.03]:
		_box(root, Vector3(0.06, 1.1, inner.y - 0.2), Vector3(sx, 0.65, nz), dark_wood)
	# pews, a few knocked over
	var row_z: Array[float] = [3.6, 2.4, 1.2, 0.0, -1.2]
	var index := 0
	for side in [-1.0, 1.0]:
		for rz in row_z:
			var pew := Node3D.new()
			pew.position = Vector3(cx + side * 2.45, 0.12, nz + rz - 0.6 + 0.6)
			index += 1
			if index == 4:
				pew.rotation = Vector3(0, 0.5, 0)
				pew.position.x += side * 0.2
			if index == 7:
				pew.rotation = Vector3(0, 0, 1.35 * side)
				pew.position.y = 0.55
			root.add_child(pew)
			_box(pew, Vector3(3.0, 0.07, 0.5), Vector3(0, 0.45, 0), wood)
			_box(pew, Vector3(3.0, 0.85, 0.07), Vector3(0, 0.85, -0.24), wood, Vector3(-0.1, 0, 0))
			for ex in [-1.45, 1.45]:
				_box(pew, Vector3(0.07, 0.9, 0.5), Vector3(ex, 0.45, 0), dark_wood)
			if index not in [4, 7]:
				_collide_box(pew, Vector3(3.0, 0.9, 0.55), Vector3(0, 0.45, 0))
	# iconostasis: carved screen with two tiers of icons and a curtained royal door
	var sz := nz - 3.6
	var sx0 := cx - inner.x * 0.5
	var sw := inner.x
	var gap := 1.5
	var left_w := sw * 0.5 - gap * 0.5
	for side in [-1.0, 1.0]:
		var sx: float = cx + side * (gap * 0.5 + left_w * 0.5)
		_box(root, Vector3(left_w, 0.9, 0.35), Vector3(sx, 0.45 + 0.12, sz), dark_wood, Vector3.ZERO, true)
		_box(root, Vector3(left_w, 4.0, 0.12), Vector3(sx, 2.6, sz - 0.1), dark_wood, Vector3.ZERO, true)
		var n := 3
		for tier in 2:
			for i in n:
				var ix: float = sx + (i - (n - 1) * 0.5) * (left_w / n)
				_icon(root, Vector3(ix, 1.75 + tier * 1.35, sz + 0.04), 0.82, 1.1, gold, tier * 7 + i)
	_box(root, Vector3(gap + 0.5, 0.35, 0.4), Vector3(cx, 4.65, sz), dark_wood)
	_box(root, Vector3(gap, 2.6, 0.06), Vector3(cx, 1.4, sz + 0.05), _flat(Color(0.3, 0.03, 0.05), 1.0, "curtain"))
	_cross(root, Vector3(cx, 4.85, sz), 1.3, gold)
	_box(root, Vector3(sw, 0.3, 0.45), Vector3(cx, 4.45, sz), dark_wood)
	_box(root, Vector3(sw, 0.2, 0.5), Vector3(cx, 1.15 + 0.12, sz + 0.05), dark_wood)
	# altar in the sanctuary with a red folk costume laid on it
	var altar_z := (z_back + alcove_z) * 0.5 - 0.2
	_box(root, Vector3(1.8, 0.95, 0.9), Vector3(cx, 0.4 + 0.475, altar_z), _flat(Color(0.8, 0.77, 0.68), 0.9, "altar_cloth"), Vector3.ZERO, true)
	_box(root, Vector3(1.6, 0.03, 0.5), Vector3(cx, 1.4, altar_z), _flat(Color(0.6, 0.03, 0.05), 1.0, "folk_costume"), Vector3(0, 0.3, 0))
	_box(root, Vector3(0.5, 0.06, 0.38), Vector3(cx - 0.5, 1.38, altar_z + 0.2), _flat(Color(0.15, 0.1, 0.07), 0.8, "open_book"), Vector3(0, -0.2, 0))
	# candles: stands and offerings
	var stand_spots: Array[Vector2] = [Vector2(cx - 2.8, nz - 2.6), Vector2(cx + 2.8, nz - 2.6), Vector2(cx - 3.0, nz + 3.9), Vector2(cx + 3.0, nz + 3.9)]
	for spot in stand_spots:
		_cyl(root, 0.03, 1.1, Vector3(spot.x, 0.65, spot.y), _flat(Color(0.05, 0.05, 0.05), 0.5, "stand_iron"))
		_cyl(root, 0.22, 0.04, Vector3(spot.x, 1.2, spot.y), _flat(Color(0.05, 0.05, 0.05), 0.5, "stand_iron"))
		for k in 6:
			var ang := k * TAU / 6.0
			var p := Vector3(spot.x + cos(ang) * 0.14, 1.28, spot.y + sin(ang) * 0.14)
			_cyl(root, 0.015, 0.12, p, wax)
			_cyl(root, 0.012, 0.025, p + Vector3(0, 0.075, 0), candle_glow)
		var lamp := _light(root, Vector3(spot.x, 1.5, spot.y), Color(1.0, 0.6, 0.25), 1.1, 5.5)
		lamp.set_script(Flicker)
		lamp.base_energy = 1.1
	# chandelier above the aisle
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.62
	ring.rings = 20
	ring.ring_segments = 6
	_mesh(root, ring, _flat(Color(0.08, 0.07, 0.05), 0.5, "stand_iron"), Vector3(cx, h - 1.6, nz + 0.8))
	for k in 3:
		var ang := k * TAU / 3.0
		# chains from the ceiling down onto the ring itself
		_box(root, Vector3(0.02, 1.6, 0.02), Vector3(cx + cos(ang) * 0.585, h - 0.8, nz + 0.8 + sin(ang) * 0.585), _flat(Color(0.08, 0.07, 0.05), 0.5, "stand_iron"))
	for k in 8:
		var ang := k * TAU / 8.0
		_cyl(root, 0.012, 0.025, Vector3(cx + cos(ang) * 0.585, h - 1.553, nz + 0.8 + sin(ang) * 0.585), candle_glow)
	var chand := _light(root, Vector3(cx, h - 1.8, nz + 0.8), Color(1.0, 0.65, 0.3), 1.5, 8.0)
	chand.set_script(Flicker)
	chand.base_energy = 1.5
	# ring of candles on the floor where the kolo is danced, plus a chalk circle
	var circle := TorusMesh.new()
	circle.inner_radius = 1.5
	circle.outer_radius = 1.56
	circle.rings = 32
	circle.ring_segments = 4
	_mesh(root, circle, _flat(Color(0.8, 0.78, 0.7), 1.0, "chalk"), Vector3(cx, 0.14, nz - 0.6), Vector3.ZERO, false)
	for k in 12:
		var ang := k * TAU / 12.0
		_cyl(root, 0.025, 0.1, Vector3(cx + cos(ang) * 1.53, 0.19, nz - 0.6 + sin(ang) * 1.53), wax)
		_cyl(root, 0.018, 0.03, Vector3(cx + cos(ang) * 1.53, 0.26, nz - 0.6 + sin(ang) * 1.53), candle_glow)
	_light(root, Vector3(cx, 0.6, nz - 0.6), Color(1.0, 0.5, 0.2), 0.9, 4.0)
	# icons on the side walls and a lectern
	for sidex in [cx - inner.x * 0.5 + 0.05, cx + inner.x * 0.5 - 0.05]:
		for k in 3:
			var iz := nz - 2.0 + k * 3.0
			var node := Node3D.new()
			node.position = Vector3(sidex, 0, iz)
			node.rotation.y = PI * 0.5 if sidex < cx else -PI * 0.5
			root.add_child(node)
			_icon(node, Vector3(0, 2.7, 0), 0.7, 1.0, gold, k * 3)
	_box(root, Vector3(0.5, 1.1, 0.5), Vector3(cx + 2.9, 0.65, nz - 2.5), dark_wood)
	_box(root, Vector3(0.6, 0.06, 0.45), Vector3(cx + 2.9, 1.28, nz - 2.5), dark_wood, Vector3(0.4, 0, 0))
	# hymn books scattered on the floor
	for k in 6:
		_box(root, Vector3(0.2, 0.03, 0.28), Vector3(cx + _random.randf_range(-2.8, 2.8), 0.14, nz + _random.randf_range(-1.5, 3.5)), _flat(Color(0.12, 0.07, 0.06), 0.8, "hymnal"), Vector3(0, _random.randf() * TAU, 0))
	_light(root, Vector3(cx, h - 0.8, nz - 1.5), Color(0.55, 0.62, 0.9), 0.25, 9.0)


func _icon(parent: Node3D, pos: Vector3, w: float, h: float, gold: Material, seed_i: int) -> void:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	var tones: Array[Color] = [Color(0.18, 0.12, 0.09), Color(0.1, 0.14, 0.12), Color(0.2, 0.1, 0.09), Color(0.09, 0.1, 0.17)]
	_box(holder, Vector3(w + 0.1, h + 0.1, 0.05), Vector3.ZERO, gold)
	_box(holder, Vector3(w, h, 0.06), Vector3(0, 0, 0.005), _flat(tones[seed_i % tones.size()], 0.7, "icon_%d" % (seed_i % tones.size())))
	var halo := CylinderMesh.new()
	halo.top_radius = 0.2
	halo.bottom_radius = 0.2
	halo.height = 0.02
	halo.radial_segments = 16
	_mesh(holder, halo, gold, Vector3(0, h * 0.2, 0.04), Vector3(PI * 0.5, 0, 0), false)
	var face := SphereMesh.new()
	face.radius = 0.1
	face.height = 0.24
	face.radial_segments = 10
	face.rings = 5
	_mesh(holder, face, _flat(Color(0.62, 0.5, 0.35), 0.8, "icon_face"), Vector3(0, h * 0.2, 0.05), Vector3.ZERO, false)
	_box(holder, Vector3(w * 0.5, h * 0.32, 0.02), Vector3(0, -h * 0.18, 0.045), _flat(Color(0.35, 0.06, 0.07), 0.9, "icon_robe"))


func _church_door(root: Node3D, hinge: Vector3, mirrored: bool, panel: Material, trim: Material, metal: Material) -> void:
	_hinged_door(root, "ChurchDoorRight" if mirrored else "ChurchDoorLeft", hinge, mirrored, 1.08, 3.3, panel, trim, metal)


## A door leaf driven by the game's door script: hinge at `hinge`, the leaf running along
## the pivot's +X (or -X when mirrored) for `width` metres.
func _hinged_door(root: Node3D, door_name: String, hinge: Vector3, mirrored: bool, width: float, height: float, panel: Material, trim: Material, metal: Material) -> void:
	var door := Node3D.new()
	door.name = door_name
	door.set_script(DOOR_SCRIPT)
	door.set(&"opening_clip", DOOR_OPEN)
	door.set(&"closing_clip", DOOR_CLOSE)
	door.set(&"open_time", 0.9)
	door.set(&"open_angle_deg", 92.0)
	door.set(&"handle_position", Vector3(width - 0.16, 1.1, 0.0))
	door.position = hinge
	door.rotation.y = PI if mirrored else 0.0
	var sound := AudioStreamPlayer3D.new()
	sound.name = "MovementSound"
	sound.position = Vector3(width * 0.5, 1.4, 0.0)
	door.add_child(sound)
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	door.add_child(pivot)
	var cx := width * 0.5 + 0.01
	_box(pivot, Vector3(width, height, 0.09), Vector3(cx, height * 0.5 + 0.01, 0.0), panel)
	for face in [-1.0, 1.0]:
		_box(pivot, Vector3(width * 0.72, height * 0.38, 0.03), Vector3(cx, height * 0.71, face * 0.055), trim)
		_box(pivot, Vector3(width * 0.72, height * 0.32, 0.03), Vector3(cx, height * 0.26, face * 0.055), trim)
		_box(pivot, Vector3(0.05, 0.22, 0.05), Vector3(width - 0.16, 1.1, face * 0.08), metal)
		for strap_y in [height * 0.15, height * 0.88]:
			_box(pivot, Vector3(width * 0.55, 0.07, 0.02), Vector3(width * 0.3, strap_y, face * 0.055), metal)
	var body := StaticBody3D.new()
	body.name = "DoorBody"
	pivot.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, 0.09)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(cx, height * 0.5 + 0.01, 0.0)
	body.add_child(col)
	root.add_child(door)


func tower_pos_offset(base: Vector3, offset: Vector3) -> Vector3:
	return base + offset


func _pyramid_cone(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = radius
	cone.height = height
	cone.radial_segments = 14
	cone.rings = 1
	_mesh(parent, cone, mat, pos + Vector3(0, height * 0.5, 0))


func _cross(parent: Node3D, pos: Vector3, scale_: float, mat: Material) -> void:
	_box(parent, Vector3(0.1, 1.5, 0.1) * scale_, pos + Vector3(0, 0.75 * scale_, 0), mat)
	_box(parent, Vector3(0.7, 0.1, 0.1) * scale_, pos + Vector3(0, 1.15 * scale_, 0), mat)
	_box(parent, Vector3(0.45, 0.08, 0.1) * scale_, pos + Vector3(0, 0.85 * scale_, 0), mat)
	_box(parent, Vector3(0.4, 0.08, 0.1) * scale_, pos + Vector3(0, 0.45 * scale_, 0), mat, Vector3(0, 0, -0.3))


func _graveyard(root: Node3D, area: Rect2) -> void:
	var stone := _tint(STONE, Color(0.42, 0.42, 0.40), "grave_stone")
	var wood := _tint(PLANKS, Color(0.30, 0.24, 0.19), "grave_wood")
	var candle := _glow(Color(1.0, 0.35, 0.12), 4.0)
	var mound := _tint(STONE, Color(0.28, 0.25, 0.2), "grave_soil")
	for row in 4:
		for col in 3:
			var x := area.position.x + 0.9 + col * 1.5 + _random.randf_range(-0.2, 0.2)
			var z := area.position.y + 1.0 + row * 3.0 + _random.randf_range(-0.3, 0.3)
			var tilt := Vector3(_random.randf_range(-0.12, 0.12), _random.randf_range(-0.25, 0.25), _random.randf_range(-0.1, 0.1))
			_box(root, Vector3(1.0, 0.12, 1.9), Vector3(x, 0.06, z), mound)
			if _random.randf() < 0.55:
				_box(root, Vector3(0.55, 1.0, 0.14), Vector3(x, 0.5, z - 0.9), stone, tilt)
				_box(root, Vector3(0.18, 0.18, 0.16), Vector3(x, 1.08, z - 0.9), stone, tilt)
			else:
				_box(root, Vector3(0.08, 1.2, 0.08), Vector3(x, 0.6, z - 0.9), wood, tilt)
				_box(root, Vector3(0.55, 0.08, 0.08), Vector3(x, 0.95, z - 0.9), wood, tilt)
			if _random.randf() < 0.6:
				_cyl(root, 0.05, 0.12, Vector3(x + 0.25, 0.14, z - 0.6), candle)


# ---------------------------------------------------------------- square

func _build_square() -> void:
	var root := _anchor("DanceSquareLot", SQUARE_LOT)
	var paving := _pbr("sq_paving", "res://Textures/walls/coral_fort_wall_02_diff_1k.jpg", "res://Textures/walls/coral_fort_wall_02_nor_gl_1k.jpg", "res://Textures/walls/coral_fort_wall_02_arm_1k.jpg", Color(0.52, 0.5, 0.47), 0.7)
	var wood := _tint(PLANKS, Color(0.55, 0.45, 0.34), "stage_wood")
	var bulb := _glow(Color(1.0, 0.72, 0.38), 5.0)
	# Cobbled plaza
	_box(root, Vector3(43.0, 0.08, 16.6), Vector3(0.0, 0.04, 0.0), paving)
	# Dance stage (kolo platform) with steps
	var stage_c := Vector3(-6.0, 0.0, 0.0)
	_cyl(root, 5.0, 0.5, stage_c + Vector3(0, 0.25, 0), wood, -1.0, 28, true)
	_cyl(root, 5.35, 0.18, stage_c + Vector3(0, 0.09, 0), _tint(STONE, Color(0.4, 0.4, 0.38), "stage_base"), -1.0, 28)
	for i in 3:
		var ang := PI * 0.5 + (i - 1) * 0.18
		_box(root, Vector3(2.4, 0.2, 0.8), stage_c + Vector3(cos(ang) * 5.4, 0.1, sin(ang) * 5.4), wood, Vector3(0, -ang + PI * 0.5, 0))
	# Painted dance ring on the stage
	var ring := TorusMesh.new()
	ring.inner_radius = 3.6
	ring.outer_radius = 3.75
	ring.rings = 32
	ring.ring_segments = 4
	_mesh(root, ring, _flat(Color(0.55, 0.06, 0.07), 0.7, "kolo_ring"), stage_c + Vector3(0, 0.52, 0), Vector3.ZERO, false)
	# Faded embroidered stripe pattern in the middle
	var ring2 := TorusMesh.new()
	ring2.inner_radius = 2.0
	ring2.outer_radius = 2.12
	ring2.rings = 28
	ring2.ring_segments = 4
	_mesh(root, ring2, _flat(Color(0.12, 0.12, 0.13), 0.7, "kolo_ring2"), stage_c + Vector3(0, 0.52, 0), Vector3.ZERO, false)
	# Wreaths, candles and offerings around the stage
	for i in 14:
		var ang := i * TAU / 14.0
		var p := stage_c + Vector3(cos(ang) * 5.9, 0.0, sin(ang) * 5.9)
		if _random.randf() < 0.5:
			var wreath := TorusMesh.new()
			wreath.inner_radius = 0.28
			wreath.outer_radius = 0.46
			wreath.rings = 14
			wreath.ring_segments = 8
			var col: Color = [Color(0.5, 0.08, 0.1), Color(0.35, 0.42, 0.2), Color(0.55, 0.5, 0.42)][i % 3]
			_mesh(root, wreath, _flat(col, 0.95), p + Vector3(0, 0.46, 0), Vector3(PI * 0.5 - 0.3, 0, 0))
		else:
			_cyl(root, 0.06, 0.2, p + Vector3(0, 0.1, 0), _glow(Color(1.0, 0.4, 0.15), 4.0))
	_light(root, stage_c + Vector3(0, 1.0, 5.8), Color(1.0, 0.45, 0.18), 1.0, 6.0)
	_light(root, stage_c + Vector3(0, 1.0, -5.8), Color(1.0, 0.45, 0.18), 1.0, 6.0)
	# Festoon bulb strings from four poles around the stage
	var pole_ring: Array[Vector3] = []
	for i in 4:
		var ang := PI * 0.25 + i * PI * 0.5
		var p := stage_c + Vector3(cos(ang) * 8.4, 0.0, sin(ang) * 8.4)
		pole_ring.append(p)
		_box(root, Vector3(0.22, 5.2, 0.22), p + Vector3(0, 2.6, 0), _tint(PLANKS, Color(0.3, 0.24, 0.18), "pole_wood"), Vector3.ZERO, true)
	for i in 4:
		_festoon(root, pole_ring[i] + Vector3(0, 5.0, 0), pole_ring[(i + 1) % 4] + Vector3(0, 5.0, 0), 1.0, bulb)
	# Kafana on the east side
	_kafana(root, Vector3(13.0, 0.0, -2.6))
	# Memorial / well on the west
	_cyl(root, 0.9, 1.0, Vector3(-17.5, 0.5, 2.0), _tint(STONE, Color(0.45, 0.45, 0.42), "well_stone"), -1.0, 14, true)
	_cyl(root, 0.68, 0.05, Vector3(-17.5, 1.01, 2.0), _flat(Color(0.01, 0.01, 0.02), 0.1, "well_water"))
	for sx in [-0.85, 0.85]:
		_box(root, Vector3(0.12, 1.9, 0.12), Vector3(-17.5 + sx, 1.95, 2.0), _tint(PLANKS, Color(0.3, 0.24, 0.18), "pole_wood"))
	_gable(root, 2.2, 0.7, 1.4, Vector3(-17.5, 2.9, 2.0), _tint(ROOF, Color(0.38, 0.26, 0.22), "church_roof"))
	# Benches and a dead lamp
	for bz in [-5.5, 5.5]:
		_bench(root, Vector3(-18.2, 0.0, bz), PI * 0.5)


func _festoon(root: Node3D, a: Vector3, b: Vector3, sag: float, bulb: Material) -> void:
	var count := 11
	for i in count + 1:
		var t := float(i) / count
		var p := a.lerp(b, t)
		p.y -= sin(t * PI) * sag
		var mesh := SphereMesh.new()
		mesh.radius = 0.07
		mesh.height = 0.14
		mesh.radial_segments = 6
		mesh.rings = 3
		var dead := (i * 7 + int(a.x)) % 5 == 0
		_mesh(root, mesh, _flat(Color(0.25, 0.22, 0.18), 0.8, "dead_bulb") if dead else bulb, p, Vector3.ZERO, false)
	# the wire runs through every bulb, so none of them hang in mid-air
	var steps := count
	for i in steps:
		var t0 := float(i) / steps
		var t1 := float(i + 1) / steps
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		p0.y -= sin(t0 * PI) * sag
		p1.y -= sin(t1 * PI) * sag
		var seg := (p0 + p1) * 0.5
		var length := p0.distance_to(p1)
		var node := _box(root, Vector3(0.015, 0.015, length), seg, _flat(Color(0.02, 0.02, 0.02)), Vector3.ZERO)
		# lot-local transform: look_at_from_position() works in world space and used to
		# drop the wire away from its bulbs whenever the lot isn't at the world origin
		node.transform = Transform3D(Basis.looking_at(p1 - p0, Vector3.UP), seg)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light(root, a.lerp(b, 0.5) - Vector3(0, sag + 0.3, 0), Color(1.0, 0.62, 0.3), 0.8, 7.5)


func _kafana(root: Node3D, at: Vector3) -> void:
	# An old village kafana you can walk into: ochre plaster, tiled roof with a chimney and a TV
	# aerial, shuttered windows, a vine pergola over the terrace, and inside a bar, tables, an
	# accordion left on a chair and a television hissing static to an empty room.
	var mats := _church_materials()
	var plaster := _pbr("kf_plaster", DT + "T_Concrete_BaseColor.png", DT + "T_Concrete_Normal.png", DT + "T_Concrete_ORM.png", Color(1.25, 0.98, 0.7), 0.35)
	var floor_wood := _pbr("kf_floor", "res://Textures/wood/distressed_painted_planks_diff_2k.jpg", "res://Textures/wood/distressed_painted_planks_nor_gl_2k.jpg", "res://Textures/wood/distressed_painted_planks_arm_2k.jpg", Color(0.3, 0.2, 0.13), 0.55)
	var stone: Material = mats["stone"]
	var wood: Material = mats["wood"]
	var dark_wood: Material = mats["dark_wood"]
	var roof: Material = mats["roof"]
	var brass := _tint(RUST, Color(0.55, 0.42, 0.2), "kf_brass")
	var w := 12.0
	var d := 7.0
	var h := 3.6
	var t := 0.35
	var x0 := at.x - w * 0.5
	var x1 := at.x + w * 0.5
	var z0 := at.z - d * 0.5
	var z1 := at.z + d * 0.5
	# floor, walls and ceiling
	_box(root, Vector3(w, 0.2, d), Vector3(at.x, 0.1, at.z), floor_wood, Vector3.ZERO, true)
	var door_x := x1 - 2.0
	var front_windows: Array[float] = [x0 + 1.9, x0 + 4.6, x0 + 7.3]
	var front_open: Array = [Vector4(door_x, 1.15, 0.0, 2.4)]
	for wx in front_windows:
		front_open.append(Vector4(wx, 1.4, 0.95, 2.45))
	_wall(root, 0, z1 - t * 0.5, x0, x1, t, h, front_open, plaster)
	_wall(root, 0, z0 + t * 0.5, x0, x1, t, h, [Vector4(at.x - 2.5, 1.0, 1.3, 2.3)], plaster)
	_wall(root, 1, x0 + t * 0.5, z0 + t, z1 - t, t, h, [Vector4(at.z, 1.3, 0.95, 2.45)], plaster)
	_wall(root, 1, x1 - t * 0.5, z0 + t, z1 - t, t, h, [Vector4(at.z - 0.6, 1.3, 0.95, 2.45)], plaster)
	for wx in front_windows:
		_house_window(root, 0, z1 - t * 0.5, wx, 1.4, 0.95, 2.45, t, wood, dark_wood, wx == front_windows[1])
	_house_window(root, 0, z0 + t * 0.5, at.x - 2.5, 1.0, 1.3, 2.3, t, wood, dark_wood, false)
	_house_window(root, 1, x0 + t * 0.5, at.z, 1.3, 0.95, 2.45, t, wood, dark_wood, false)
	_house_window(root, 1, x1 - t * 0.5, at.z - 0.6, 1.3, 0.95, 2.45, t, wood, dark_wood, false)
	# stone plinth and a damp tide line along the base
	for edge in [[Vector3(w + 0.16, 0.5, 0.12), Vector3(at.x, 0.25, z1 + 0.04)], [Vector3(w + 0.16, 0.5, 0.12), Vector3(at.x, 0.25, z0 - 0.04)], [Vector3(0.12, 0.5, d + 0.16), Vector3(x0 - 0.04, 0.25, at.z)], [Vector3(0.12, 0.5, d + 0.16), Vector3(x1 + 0.04, 0.25, at.z)]]:
		_box(root, edge[0], edge[1], stone)
	_box(root, Vector3(w - 0.3, 0.05, d - 0.3), Vector3(at.x, h - 0.03, at.z), dark_wood)
	for bx in range(int(x0) + 1, int(x1), 2):
		_box(root, Vector3(0.18, 0.2, d - t * 2.0), Vector3(bx, h - 0.15, at.z), dark_wood)
	# roof: tiles with deep eaves, a brick chimney and a bent TV aerial
	_gable(root, d + 1.6, 2.1, w + 1.4, Vector3(at.x, h, at.z), roof).rotation.y = PI * 0.5
	_box(root, Vector3(w + 1.5, 0.18, 0.22), Vector3(at.x, h + 2.1, at.z), stone)
	_box(root, Vector3(0.6, 2.4, 0.6), Vector3(x0 + 2.2, h + 1.6, at.z - 1.2), _tint(STONE, Color(0.42, 0.3, 0.26), "kf_chimney"))
	_box(root, Vector3(0.75, 0.12, 0.75), Vector3(x0 + 2.2, h + 2.85, at.z - 1.2), stone)
	var aerial := Vector3(x1 - 2.5, h + 2.1, at.z)
	_box(root, Vector3(0.04, 2.0, 0.04), aerial + Vector3(0, 1.0, 0), _flat(Color(0.5, 0.5, 0.48), 0.4, "kf_aerial"))
	for k in 4:
		_box(root, Vector3(0.02, 0.02, 1.1 - k * 0.15), aerial + Vector3(0, 1.3 + k * 0.22, 0), _flat(Color(0.5, 0.5, 0.48), 0.4, "kf_aerial"), Vector3(0.0, 0.35, 0.12 if k == 2 else 0.0))
	# a real door: same door script as the houses, so it creaks open for players and co-op partners
	_hinged_door(root, "KafanaDoor", Vector3(door_x + 0.56, 0.2, z1 - 0.06), true, 1.1, 2.2, dark_wood, wood, brass)
	_box(root, Vector3(1.4, 0.12, 0.5), Vector3(door_x, 0.06, z1 + 0.2), stone)
	# lamp over the door, its bulb nearly dead
	_box(root, Vector3(0.2, 0.26, 0.2), Vector3(door_x, 2.75, z1 + 0.18), _glow(Color(1.0, 0.62, 0.3), 1.6))
	var porch_light := _light(root, Vector3(door_x, 2.6, z1 + 0.6), Color(1.0, 0.6, 0.3), 0.7, 5.0)
	porch_light.set_script(Flicker)
	porch_light.set(&"base_energy", 0.7)
	# terrace under a vine pergola
	_box(root, Vector3(w, 0.16, 3.2), Vector3(at.x, 0.08, z1 + 1.6), stone, Vector3.ZERO, true)
	for px in [x0 + 0.2, at.x - 2.0, at.x + 2.0, x1 - 0.2]:
		_box(root, Vector3(0.16, 2.75, 0.16), Vector3(px, 1.45, z1 + 3.05), wood, Vector3.ZERO, true)
	_box(root, Vector3(w + 0.3, 0.16, 0.16), Vector3(at.x, 2.86, z1 + 3.05), wood)
	_box(root, Vector3(w + 0.3, 0.16, 0.16), Vector3(at.x, 2.86, z1 + 0.15), wood)
	for k in 9:
		_box(root, Vector3(0.1, 0.1, 3.4), Vector3(x0 + 0.4 + k * (w - 0.8) / 8.0, 2.99, z1 + 1.6), wood)
	var leaf := SphereMesh.new()
	leaf.radius = 0.11
	leaf.height = 0.12
	leaf.radial_segments = 6
	leaf.rings = 3
	var leaves: Array[Transform3D] = []
	var grapes: Array[Transform3D] = []
	for k in 420:
		# leaves grow along the slats (tops at y 3.04) so each one rests on wood;
		# same _random calls as before so the rest of the town keeps its baked layout
		var free_x := _random.randf_range(x0, x1)
		_random.randf_range(-0.05, 0.15)
		var z := z1 + _random.randf_range(0.1, 3.1)
		var spin := _random.randf() * TAU
		var size := _random.randf_range(0.7, 1.3)
		var slat := clampi(roundi((free_x - x0 - 0.4) / ((w - 0.8) / 8.0)), 0, 8)
		var slat_x := x0 + 0.4 + slat * (w - 0.8) / 8.0
		var reach := 0.05 + 0.11 * size * 0.6
		var p := Vector3(slat_x + clampf(free_x - slat_x, -reach, reach), 3.04 + 0.02 * size, z)
		leaves.append(Transform3D(Basis(Vector3.UP, spin) * Basis.from_scale(Vector3(1.0, 0.5, 1.0) * size), p))
		if k % 14 == 0:
			# grape bunches hang right under the slat
			grapes.append(Transform3D(Basis.from_scale(Vector3(0.45, 0.9, 0.45)), Vector3(slat_x, 2.89, z)))
	_multimesh(root, leaf, _flat(Color(0.12, 0.17, 0.07), 0.8, "vine_leaf"), leaves, "VineLeaves")
	_multimesh(root, leaf, _flat(Color(0.14, 0.04, 0.12), 0.4, "vine_grapes"), grapes, "VineGrapes")
	# a festoon of bulbs along the pergola, most of them dead
	_festoon(root, Vector3(x0 + 0.3, 2.75, z1 + 3.0), Vector3(x1 - 0.3, 2.75, z1 + 3.0), 0.35, _glow(Color(1.0, 0.72, 0.38), 3.0))
	# terrace tables, chairs pushed back as if everyone left at once
	var cloth := _flat(Color(0.5, 0.06, 0.07), 0.95, "kf_cloth")
	for i in 3:
		var tx := x0 + 2.2 + i * 3.6
		_table(root, Vector3(tx, 0.16, z1 + 1.7), 0.5, wood, cloth)
		_chair(root, Vector3(tx + 0.8, 0.16, z1 + 1.5), 0.6, i == 1)
		_chair(root, Vector3(tx - 0.8, 0.16, z1 + 1.9), PI + 0.3, false)
	# ---- inside
	var inner_x0 := x0 + t
	var inner_x1 := x1 - t
	var inner_z0 := z0 + t
	# bar counter along the back wall with bottles on shelves
	var bar_x := inner_x1 - 2.4
	_box(root, Vector3(3.8, 1.05, 0.6), Vector3(bar_x, 0.72, inner_z0 + 1.3), dark_wood, Vector3.ZERO, true)
	_box(root, Vector3(3.95, 0.06, 0.72), Vector3(bar_x, 1.27, inner_z0 + 1.3), brass)
	for shelf_y in [1.35, 1.85, 2.35]:
		_box(root, Vector3(3.4, 0.04, 0.26), Vector3(bar_x, shelf_y, inner_z0 + 0.15), wood)
		for k in 9:
			if _random.randf() < 0.25:
				continue
			var col: Color = [Color(0.15, 0.3, 0.12, 0.8), Color(0.45, 0.32, 0.08, 0.8), Color(0.7, 0.75, 0.78, 0.6), Color(0.3, 0.05, 0.04, 0.85)][_random.randi() % 4]
			var bottle := _cyl(root, 0.045, 0.3, Vector3(bar_x - 1.5 + k * 0.37, shelf_y + 0.17, inner_z0 + 0.15), _bottle_glass(col), 0.02, 8)
			bottle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# till, glasses and a rakija bottle on the counter
	_box(root, Vector3(0.4, 0.25, 0.35), Vector3(bar_x + 1.3, 1.42, inner_z0 + 1.3), _flat(Color(0.2, 0.2, 0.19), 0.5, "kf_till"))
	for k in 5:
		_cyl(root, 0.035, 0.09, Vector3(bar_x - 1.2 + k * 0.25, 1.345, inner_z0 + 1.25 + (k % 2) * 0.12), _bottle_glass(Color(0.8, 0.85, 0.85, 0.45)), -1.0, 8)
	_cyl(root, 0.05, 0.32, Vector3(bar_x - 0.3, 1.46, inner_z0 + 1.35), _bottle_glass(Color(0.85, 0.75, 0.5, 0.6)), 0.02, 8)
	# bar stools
	for k in 3:
		_cyl(root, 0.18, 0.06, Vector3(bar_x - 1.2 + k * 1.2, 0.95, inner_z0 + 1.95), dark_wood, -1.0, 10)
		_cyl(root, 0.04, 0.75, Vector3(bar_x - 1.2 + k * 1.2, 0.57, inner_z0 + 1.95), brass, -1.0, 6)
	# tables with cloths, an overturned chair, ashtrays
	var tables: Array[Vector3] = [Vector3(inner_x0 + 1.3, 0.2, at.z + 1.6), Vector3(inner_x0 + 3.8, 0.2, at.z + 1.6), Vector3(inner_x0 + 1.3, 0.2, at.z - 1.0), Vector3(inner_x0 + 3.8, 0.2, at.z - 1.0)]
	for i in tables.size():
		var tp := tables[i]
		_table(root, tp, 0.55, wood, cloth)
		_chair(root, tp + Vector3(0.75, 0.0, 0.1), -PI * 0.5 + 0.2, i == 2)
		_chair(root, tp + Vector3(-0.75, 0.0, -0.1), PI * 0.5 - 0.15, false)
		_cyl(root, 0.07, 0.03, tp + Vector3(0.15, 0.83, 0.1), _flat(Color(0.5, 0.52, 0.5), 0.3, "kf_ashtray"), -1.0, 10)
	# the accordion someone set down mid-song
	var accordion := Node3D.new()
	accordion.position = tables[1] + Vector3(-0.75, 0.48, -0.1)
	accordion.rotation.y = 0.4
	root.add_child(accordion)
	for k in 7:
		_box(accordion, Vector3(0.36, 0.34, 0.035), Vector3(0, 0.2, -0.12 + k * 0.04), _flat(Color(0.45, 0.04, 0.05) if k % 2 == 0 else Color(0.08, 0.05, 0.05), 0.6, "acc%d" % (k % 2)))
	_box(accordion, Vector3(0.38, 0.38, 0.08), Vector3(0, 0.2, -0.17), _flat(Color(0.85, 0.82, 0.75), 0.4, "acc_keys"))
	_box(accordion, Vector3(0.38, 0.38, 0.08), Vector3(0, 0.2, 0.17), _flat(Color(0.12, 0.1, 0.1), 0.4, "acc_bass"))
	# television on a wall bracket, hissing static
	var tv_pos := Vector3(inner_x0 + 0.35, 2.2, at.z - 2.2)
	# bracket shelf runs from the wall out under the set, which sits on it
	_box(root, Vector3(0.65, 0.06, 0.6), tv_pos - Vector3(0.025, 0.255, 0), dark_wood)
	_box(root, Vector3(0.5, 0.45, 0.6), tv_pos, _flat(Color(0.12, 0.11, 0.1), 0.6, "kf_tv"))
	_box(root, Vector3(0.02, 0.34, 0.46), tv_pos + Vector3(0.26, 0, 0), _glow(Color(0.55, 0.62, 0.7), 1.2))
	var tv_light := _light(root, tv_pos + Vector3(1.0, 0, 0), Color(0.55, 0.65, 0.85), 0.8, 4.5)
	tv_light.set_script(Flicker)
	tv_light.set(&"base_energy", 0.8)
	# framed photographs and a pendant lamp
	for k in 4:
		var px := inner_x0 + 1.0 + k * 1.3
		_box(root, Vector3(0.45, 0.55, 0.04), Vector3(px, 2.15 + (k % 2) * 0.12, inner_z0 + 0.03), _flat(Color(0.1, 0.07, 0.05), 0.5, "kf_frame"))
		_box(root, Vector3(0.36, 0.44, 0.02), Vector3(px, 2.15 + (k % 2) * 0.12, inner_z0 + 0.06), _flat(Color(0.42, 0.38, 0.32) if k != 2 else Color(0.05, 0.05, 0.05), 0.9, "kf_photo%d" % int(k == 2)))
	_box(root, Vector3(0.015, 0.8, 0.015), Vector3(inner_x0 + 2.55, h - 0.45, at.z + 0.3), _flat(Color(0.05, 0.05, 0.05), 0.5, "kf_cord"))
	_cyl(root, 0.28, 0.18, Vector3(inner_x0 + 2.55, h - 0.92, at.z + 0.3), _flat(Color(0.25, 0.3, 0.22), 0.5, "kf_shade"), 0.08, 12)
	var lamp := _light(root, Vector3(inner_x0 + 2.55, h - 1.1, at.z + 0.3), Color(1.0, 0.68, 0.38), 1.1, 6.5)
	lamp.set_script(Flicker)
	lamp.set(&"base_energy", 1.1)
	_register(root, Rect2(x0, z0, w, d))


func _table(root: Node3D, pos: Vector3, radius: float, wood: Material, cloth: Material) -> void:
	_cyl(root, radius, 0.05, pos + Vector3(0, 0.76, 0), wood, -1.0, 14)
	_cyl(root, radius + 0.06, 0.2, pos + Vector3(0, 0.68, 0), cloth, radius + 0.02, 14)
	_cyl(root, 0.05, 0.74, pos + Vector3(0, 0.37, 0), _flat(Color(0.1, 0.1, 0.1), 0.5, "table_leg"), -1.0, 6)
	_cyl(root, 0.3, 0.03, pos + Vector3(0, 0.015, 0), _flat(Color(0.1, 0.1, 0.1), 0.5, "table_leg"), -1.0, 10)
	_collide_box(root, Vector3(radius * 1.6, 0.8, radius * 1.6), pos + Vector3(0, 0.4, 0))


func _bottle_glass(col: Color) -> StandardMaterial3D:
	var key := "bottle_%s" % col.to_html()
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.08
		m.metallic_specular = 0.9
		_materials[key] = m
	return _materials[key]


# A plain house window in a wall opening: dark glass (or a warm lit one), cross frame,
# sill, a curtain inside and wooden shutters, one of them hanging off a hinge.
func _house_window(root: Node3D, axis: int, fixed: float, c: float, width: float, sill: float, top: float, t: float, frame: Material, shutter: Material, lit: bool) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(c, 0, fixed) if axis == 0 else Vector3(fixed, 0, c)
	holder.rotation.y = 0.0 if axis == 0 else PI * 0.5
	root.add_child(holder)
	var hgt := top - sill
	var glass := _glow(Color(1.0, 0.62, 0.3), 0.9) if lit else _bottle_glass(Color(0.04, 0.05, 0.06, 0.75))
	_box(holder, Vector3(width - 0.1, hgt - 0.1, 0.03), Vector3(0, sill + hgt * 0.5, 0), glass)
	_box(holder, Vector3(0.06, hgt, 0.08), Vector3(0, sill + hgt * 0.5, 0), frame)
	_box(holder, Vector3(width, 0.06, 0.08), Vector3(0, sill + hgt * 0.62, 0), frame)
	for side in [-1.0, 1.0]:
		_box(holder, Vector3(0.07, hgt, t + 0.02), Vector3(side * (width * 0.5 - 0.035), sill + hgt * 0.5, 0), frame)
	_box(holder, Vector3(width + 0.2, 0.07, t + 0.18), Vector3(0, sill - 0.035, 0.05), frame)
	_box(holder, Vector3(width + 0.1, 0.07, t + 0.04), Vector3(0, top + 0.035, 0), frame)
	# curtain on the inside, half drawn
	_box(holder, Vector3(width * 0.45, hgt * 0.9, 0.02), Vector3(-width * 0.25, sill + hgt * 0.5, -t * 0.5 - 0.04), _flat(Color(0.55, 0.5, 0.42), 1.0, "kf_curtain"))
	# shutters folded back against the outer wall, one sagging
	var hinge_z := t * 0.5 + 0.04
	for side in [-1.0, 1.0]:
		var shutter_node := Node3D.new()
		shutter_node.position = Vector3(side * (width * 0.5 + width * 0.25 + 0.04), sill + hgt * 0.5, hinge_z)
		if side > 0.0 and int(c * 10.0) % 3 == 0:
			shutter_node.rotation = Vector3(0.0, -0.9, 0.12)
			shutter_node.position += Vector3(-0.1, -0.08, 0.3)
		holder.add_child(shutter_node)
		_box(shutter_node, Vector3(width * 0.5, hgt, 0.04), Vector3.ZERO, shutter)
		for slat in 6:
			_box(shutter_node, Vector3(width * 0.46, 0.03, 0.05), Vector3(0, -hgt * 0.42 + slat * hgt * 0.17, 0.01), frame)


func _chair(root: Node3D, pos: Vector3, yaw: float, fallen: bool) -> void:
	var wood := _tint(PLANKS, Color(0.33, 0.26, 0.2), "chair_wood")
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	if fallen:
		holder.rotation.z = PI * 0.5
		holder.position.y = 0.25
	root.add_child(holder)
	_box(holder, Vector3(0.42, 0.05, 0.42), Vector3(0, 0.46, 0), wood)
	_box(holder, Vector3(0.42, 0.5, 0.05), Vector3(0, 0.72, -0.2), wood)
	for lx in [-0.18, 0.18]:
		for lz in [-0.18, 0.18]:
			_box(holder, Vector3(0.04, 0.46, 0.04), Vector3(lx, 0.23, lz), wood)


func _bench(root: Node3D, pos: Vector3, yaw: float) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	root.add_child(holder)
	var wood := _tint(PLANKS, Color(0.36, 0.28, 0.2), "chair_wood")
	var iron := _flat(Color(0.06, 0.06, 0.07), 0.6, "bench_iron")
	_box(holder, Vector3(1.8, 0.07, 0.5), Vector3(0, 0.46, 0), wood)
	_box(holder, Vector3(1.8, 0.45, 0.06), Vector3(0, 0.72, -0.24), wood, Vector3(-0.12, 0, 0))  # backrest stands on the seat
	for lx in [-0.8, 0.8]:
		_box(holder, Vector3(0.06, 0.46, 0.5), Vector3(lx, 0.23, 0), iron)


# ---------------------------------------------------------------- market

func _build_market() -> void:
	var root := _anchor("MarketLot", MARKET_LOT)
	var wood := _tint(PLANKS, Color(0.36, 0.28, 0.2), "stall_wood")
	var tarps: Array[Color] = [Color(0.45, 0.14, 0.12), Color(0.2, 0.3, 0.38), Color(0.5, 0.42, 0.22), Color(0.28, 0.4, 0.26), Color(0.55, 0.5, 0.45)]
	var crate := _tint(PLANKS, Color(0.5, 0.4, 0.27), "crate_wood")
	_box(root, Vector3(27.4, 0.06, 16.6), Vector3(0, 0.03, 0), _tint(STONE, Color(0.42, 0.41, 0.38), "market_ground"))
	var index := 0
	for row in 2:
		for i in 5:
			var x := -10.4 + i * 5.2
			var z := -3.8 + row * 7.0
			var holder := Node3D.new()
			holder.position = Vector3(x, 0.0, z)
			holder.rotation.y = _random.randf_range(-0.05, 0.05)
			root.add_child(holder)
			for px in [-1.8, 1.8]:
				_box(holder, Vector3(0.12, 2.3, 0.12), Vector3(px, 1.15, -1.2), wood)
				_box(holder, Vector3(0.12, 2.8, 0.12), Vector3(px, 1.4, 1.2), wood)
			var tarp_mat := _flat(tarps[index % tarps.size()].darkened(0.1), 0.95, "tarp_%d" % (index % tarps.size()))
			var tarp := _box(holder, Vector3(4.1, 0.05, 2.9), Vector3(0, 2.62, 0), tarp_mat, Vector3(0.22, 0, 0))
			if i % 2 == 0:
				tarp.rotation.z = 0.05
			_box(holder, Vector3(3.4, 0.9, 0.7), Vector3(0, 0.45, 0.2), wood, Vector3.ZERO, true)
			_box(holder, Vector3(3.4, 0.08, 0.9), Vector3(0, 0.94, 0.2), wood)
			# Crates with produce left to rot
			for k in 3:
				var cx := -1.2 + k * 1.2
				_box(holder, Vector3(0.7, 0.35, 0.5), Vector3(cx, 1.14, 0.15), crate)
				var fruit := SphereMesh.new()
				fruit.radius = 0.12
				fruit.height = 0.24
				fruit.radial_segments = 6
				fruit.rings = 3
				var fc: Color = [Color(0.5, 0.1, 0.08), Color(0.35, 0.28, 0.1), Color(0.2, 0.28, 0.1)][(index + k) % 3]
				for f in 4:
					_mesh(holder, fruit, _flat(fc, 0.8, "fruit_%d" % ((index + k) % 3)), Vector3(cx - 0.2 + f * 0.13, 1.36, 0.1 + (f % 2) * 0.12), Vector3.ZERO, false)
			if index % 3 == 0:
				_box(holder, Vector3(0.9, 0.9, 0.9), Vector3(2.4, 0.45, 1.0), crate, Vector3(0, 0.4, 0), true)
			index += 1
	# Hanging bulbs along the aisle, one flickering light
	for i in 3:
		var p0 := Vector3(-10.4 + i * 10.4, 3.2, 0)
		_festoon(root, p0, p0 + Vector3(10.4, 0, 0), 0.5, _glow(Color(1.0, 0.8, 0.5), 4.0))
	_register(root, Rect2(-13.0, -7.0, 26.0, 14.0))


# ---------------------------------------------------------------- bus station

func _build_bus_station() -> void:
	var root := _anchor("BusStationLot", BUS_LOT, false)
	var rust := _tint(RUST, Color(0.5, 0.4, 0.32), "bus_rust")
	_box(root, Vector3(27.4, 0.1, 17.2), Vector3(0, 0.05, 0), _tint(STONE, Color(0.2, 0.2, 0.21), "bus_asphalt"))
	# Bay markings, worn: some lines broken into faded stubs
	var line_mat := _flat(Color(0.52, 0.5, 0.38), 0.95, "bay_line")
	for i in 5:
		var x := -8.0 + i * 4.0
		if i % 2 == 1:
			_box(root, Vector3(0.14, 0.01, 2.6), Vector3(x, 0.105, 0.8), line_mat)
			_box(root, Vector3(0.14, 0.01, 2.1), Vector3(x, 0.105, 5.4), line_mat)
		else:
			_box(root, Vector3(0.14, 0.01, 7.0), Vector3(x, 0.105, 3.0), line_mat)
	_bus_shelter(root, rust)
	_bus_kiosk(root, rust)
	_register(root, Rect2(-11.0, -5.0, 22.0, 3.0))


func _bus_glass(key: String, color: Color) -> StandardMaterial3D:
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.3
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = m
	return _materials[key]


func _graffiti(parent: Node3D, text: String, pos: Vector3, rot: Vector3, size: float, color: Color) -> void:
	var tag := _label(parent, text, pos, size, color, rot)
	tag.outline_size = 0
	tag.shaded = true
	tag.font_size = 128
	tag.pixel_size = 0.003 * size


func _bus_shelter(root: Node3D, rust: Material) -> void:
	var dark_rust := _tint(RUST, Color(0.33, 0.25, 0.2), "bus_rust_dark")
	# Front posts (collision stays upright), the right one bent by a reversing bus
	_box(root, Vector3(0.14, 3.0, 0.14), Vector3(-3.0, 1.5, -2.6), rust, Vector3.ZERO, true)
	_box(root, Vector3(0.14, 3.0, 0.14), Vector3(3.0, 1.5, -2.6), rust, Vector3(0.03, 0, 0.04), true)
	# Back posts and beams so the back panel is actually held up
	for sx in [-2.95, 2.95]:
		_box(root, Vector3(0.1, 2.95, 0.1), Vector3(sx, 1.475, -3.4), dark_rust)
	_box(root, Vector3(6.2, 0.08, 0.08), Vector3(0, 2.96, -2.6), dark_rust)
	_box(root, Vector3(6.0, 0.08, 0.08), Vector3(0, 2.91, -3.4), dark_rust)
	# Corrugated roof sheets: one gone, one slid forward and drooping
	for i in 4:
		var x := -2.55 + i * 1.7
		if i == 1:
			continue
		var pos := Vector3(x, 3.05, -2.2)
		var rot := Vector3(-0.06, 0, 0)
		if i == 3:
			pos += Vector3(0.05, -0.02, 0.35)
			rot = Vector3(-0.1, 0.03, -0.04)
		_box(root, Vector3(1.72, 0.05, 2.6), pos, rust, rot)
	# The missing sheet lies on the asphalt in front of the shelter, propped on a kerb stone
	_box(root, Vector3(0.35, 0.15, 0.25), Vector3(-1.95, 0.175, -0.5), _tint(STONE, Color(0.4, 0.4, 0.38), "bus_kerb"))
	_box(root, Vector3(1.72, 0.04, 2.5), Vector3(-1.2, 0.2, -0.4), dark_rust, Vector3(0.0, 0.35, -0.1))
	# Back panel: rusted frame, one grimy pane, one smashed, one boarded
	_box(root, Vector3(5.9, 0.08, 0.08), Vector3(0, 0.85, -3.4), dark_rust)
	_box(root, Vector3(5.9, 0.08, 0.08), Vector3(0, 2.75, -3.4), dark_rust)
	for mx in [-0.97, 0.97]:
		_box(root, Vector3(0.07, 1.9, 0.07), Vector3(mx, 1.8, -3.4), dark_rust)
	var grime_glass := _bus_glass("bus_glass_grimy", Color(0.32, 0.34, 0.3, 0.55))
	_box(root, Vector3(1.85, 1.82, 0.02), Vector3(-1.93, 1.8, -3.4), grime_glass)
	# Muck crusted along the bottom of the intact pane
	_box(root, Vector3(1.85, 0.3, 0.025), Vector3(-1.93, 1.04, -3.4), _bus_glass("bus_glass_muck", Color(0.12, 0.1, 0.07, 0.75)))
	_graffiti(root, "ОНА ПЛЕШЕ", Vector3(-1.95, 1.75, -3.38), Vector3(0, 0, 0.08), 0.55, Color(0.6, 0.07, 0.05))
	_graffiti(root, "ОНА ПЛЕШЕ", Vector3(-1.95, 1.75, -3.42), Vector3(0, PI, -0.08), 0.55, Color(0.6, 0.07, 0.05))
	# Smashed middle pane: jagged shards left in the frame, the rest on the ground
	var shard := _bus_glass("bus_glass_shard", Color(0.45, 0.5, 0.48, 0.45))
	for s in [[Vector3(-0.62, 1.05, -3.4), Vector3(0.55, 0.38, 0.015), 0.55],
			[Vector3(0.58, 1.0, -3.4), Vector3(0.45, 0.3, 0.015), -0.7],
			[Vector3(-0.66, 2.55, -3.4), Vector3(0.5, 0.32, 0.015), 0.8],
			[Vector3(0.6, 2.58, -3.4), Vector3(0.4, 0.28, 0.015), -0.45],
			[Vector3(0.05, 0.98, -3.4), Vector3(0.3, 0.22, 0.015), 0.9]]:
		_box(root, s[1], s[0], shard, Vector3(0, 0, s[2]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	for i in 14:
		var p := Vector3(rng.randf_range(-0.9, 0.9), 0.104, rng.randf_range(-3.3, -2.2))
		_box(root, Vector3(rng.randf_range(0.04, 0.16), 0.006, rng.randf_range(0.03, 0.12)), p, shard, Vector3(0, rng.randf() * TAU, 0))
	# Right pane gone, boarded with planks, a torn timetable stapled over them
	var boards := _tint(TIMBER, Color(0.42, 0.38, 0.32), "bus_boards")
	for b in [[1.25, 0.05], [1.75, -0.04], [2.3, 0.07]]:
		_box(root, Vector3(1.95, 0.32, 0.03), Vector3(1.93, b[0], -3.37), boards, Vector3(0, 0, b[1]))
	var paper := _flat(Color(0.5, 0.47, 0.38), 0.95, "timetable")
	_box(root, Vector3(0.8, 0.7, 0.01), Vector3(2.0, 1.85, -3.345), paper, Vector3(0, 0, 0.06))
	_box(root, Vector3(0.45, 0.35, 0.01), Vector3(1.85, 1.33, -3.345), paper, Vector3(0, 0, 0.35))
	_graffiti(root, "НЕ ДОЛАЗИ", Vector3(2.0, 1.95, -3.335), Vector3(0, 0, 0.06), 0.3, Color(0.1, 0.09, 0.08))
	# Peeling posters on the front posts
	_box(root, Vector3(0.16, 0.5, 0.01), Vector3(-3.0, 1.55, -2.525), paper, Vector3(0, 0, -0.05))
	_box(root, Vector3(0.16, 0.22, 0.01), Vector3(-3.0, 1.15, -2.525), _flat(Color(0.5, 0.42, 0.36), 0.95, "bus_poster_old"), Vector3(0, 0, 0.3))
	_bus_broken_bench(root, Vector3(0, 0, -2.95))
	# Knocked-over bin and its rubbish
	var bin := MeshInstance3D.new()
	var bin_mesh := CylinderMesh.new()
	bin_mesh.top_radius = 0.25
	bin_mesh.bottom_radius = 0.22
	bin_mesh.height = 0.7
	bin.mesh = bin_mesh
	bin.material_override = dark_rust
	bin.position = Vector3(2.3, 0.35, -2.0)
	bin.rotation = Vector3(0, 0.6, PI * 0.5)
	root.add_child(bin)
	_bus_litter(root, rng, Rect2(1.4, -2.3, 1.8, 1.4), 9)


func _bus_broken_bench(root: Node3D, pos: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos
	root.add_child(holder)
	var wood := _tint(TIMBER, Color(0.34, 0.27, 0.2), "bus_bench_wood")
	var iron := _flat(Color(0.06, 0.06, 0.07), 0.6, "bench_iron")
	for lx in [-0.8, 0.8]:
		_box(holder, Vector3(0.06, 0.46, 0.5), Vector3(lx, 0.23, 0), iron)
	# Back slat of the seat survives; the middle one is gone; the front one snapped and dropped
	_box(holder, Vector3(1.8, 0.05, 0.14), Vector3(0, 0.485, -0.17), wood)
	_box(holder, Vector3(0.95, 0.05, 0.14), Vector3(-0.42, 0.485, 0.17), wood, Vector3(0, 0, 0.03))
	_box(holder, Vector3(0.9, 0.05, 0.14), Vector3(0.42, 0.3, 0.2), wood, Vector3(0.1, 0.15, 0.48))
	# Backrest: one plank left, hanging off a single bolt
	_box(holder, Vector3(0.05, 0.5, 0.05), Vector3(-0.8, 0.72, -0.24), iron)
	_box(holder, Vector3(0.05, 0.5, 0.05), Vector3(0.8, 0.72, -0.24), iron)
	_box(holder, Vector3(1.8, 0.14, 0.04), Vector3(0, 0.88, -0.26), wood)
	_box(holder, Vector3(1.1, 0.14, 0.04), Vector3(-0.3, 0.6, -0.27), wood, Vector3(0, 0, -0.32))


func _bus_litter(root: Node3D, rng: RandomNumberGenerator, area: Rect2, count: int) -> void:
	var colors := [Color(0.36, 0.34, 0.3), Color(0.28, 0.25, 0.21), Color(0.18, 0.16, 0.13), Color(0.22, 0.24, 0.2)]
	for i in count:
		var c: Color = colors[i % colors.size()]
		var p := Vector3(rng.randf_range(area.position.x, area.end.x), 0.106, rng.randf_range(area.position.y, area.end.y))
		_box(root, Vector3(rng.randf_range(0.12, 0.35), 0.008, rng.randf_range(0.1, 0.28)), p,
			_flat(c, 0.95, "bus_litter_%d" % (i % colors.size())), Vector3(0, rng.randf() * TAU, 0))


func _bus_kiosk(root: Node3D, rust: Material) -> void:
	var plaster := _tint(PLASTER, Color(0.38, 0.47, 0.43), "kiosk_plaster")
	var grime := _tint(PLASTER, Color(0.14, 0.14, 0.11), "kiosk_grime")
	var brick := _tint(STONE, Color(0.4, 0.22, 0.16), "kiosk_brick")
	var old_paint := _flat(Color(0.4, 0.4, 0.33), 0.95, "kiosk_old_paint")
	var stain := _flat(Color(0.09, 0.09, 0.07), 1.0, "kiosk_stain")
	var void_ := _flat(Color(0.02, 0.02, 0.02), 1.0, "kiosk_void")
	var boards := _tint(TIMBER, Color(0.42, 0.38, 0.32), "bus_boards")
	# Body: x -10.6..-7.4, z -4.2..-1.8 (front faces +z), 2.6 tall
	_box(root, Vector3(3.2, 2.6, 2.4), Vector3(-9.0, 1.3, -3.0), plaster, Vector3.ZERO, true)
	# Damp grime creeping up from the ground on the three visible faces
	_box(root, Vector3(3.22, 0.55, 0.02), Vector3(-9.0, 0.375, -1.79), grime)
	_box(root, Vector3(0.02, 0.55, 2.42), Vector3(-10.61, 0.375, -3.0), grime)
	_box(root, Vector3(0.02, 0.55, 2.42), Vector3(-7.39, 0.375, -3.0), grime)
	# Plaster fallen away to bare brick
	_box(root, Vector3(0.75, 0.5, 0.03), Vector3(-10.05, 0.95, -1.785), brick, Vector3(0, 0, 0.05))
	_box(root, Vector3(0.03, 0.7, 0.9), Vector3(-10.615, 1.75, -3.7), brick)
	_box(root, Vector3(0.03, 0.4, 0.6), Vector3(-7.385, 2.2, -2.4), brick)
	# Older paint layer showing through peeled patches
	for p in [[Vector3(-7.75, 1.1, -1.79), Vector3(0.35, 0.28, 0.015)], [Vector3(-10.35, 2.25, -1.79), Vector3(0.3, 0.2, 0.015)],
			[Vector3(-10.61, 1.0, -2.3), Vector3(0.015, 0.3, 0.45)], [Vector3(-10.61, 2.2, -2.6), Vector3(0.015, 0.22, 0.3)]]:
		_box(root, p[1], p[0], old_paint)
	# Rust and rain streaks running down from the roof edge
	for s in [[-10.3, 0.7], [-9.45, 0.45], [-7.65, 0.9]]:
		_box(root, Vector3(0.14, s[1], 0.012), Vector3(s[0], 2.6 - s[1] * 0.5, -1.789), stain)
	for s in [[-2.0, 0.8], [-3.1, 0.5], [-4.0, 1.0]]:
		_box(root, Vector3(0.012, s[1], 0.16), Vector3(-10.609, 2.6 - s[1] * 0.5, s[0]), stain)
	# Ticket window: dead and dark now, glass gone, boarded over
	_box(root, Vector3(2.1, 0.95, 0.02), Vector3(-9.0, 1.6, -1.79), void_)
	_box(root, Vector3(2.3, 0.08, 0.08), Vector3(-9.0, 2.1, -1.77), rust)
	_box(root, Vector3(2.3, 0.08, 0.1), Vector3(-9.0, 1.1, -1.76), rust)
	for fx in [-10.1, -7.9]:
		_box(root, Vector3(0.08, 1.0, 0.08), Vector3(fx, 1.6, -1.77), rust)
	var shard := _bus_glass("bus_glass_shard", Color(0.45, 0.5, 0.48, 0.45))
	_box(root, Vector3(0.4, 0.3, 0.012), Vector3(-9.95, 1.95, -1.775), shard, Vector3(0, 0, 0.7))
	_box(root, Vector3(0.35, 0.25, 0.012), Vector3(-8.05, 1.25, -1.775), shard, Vector3(0, 0, -0.6))
	for b in [[1.3, 0.14], [1.68, -0.07], [1.98, 0.2]]:
		_box(root, Vector3(2.5, 0.18, 0.035), Vector3(-9.0, b[0], -1.72), boards, Vector3(0, 0, b[1]))
	# Faded sign plate hanging crooked, letters missing
	_box(root, Vector3(2.3, 0.32, 0.03), Vector3(-9.0, 2.36, -1.785), rust, Vector3(0, 0, 0.06))
	_graffiti(root, "БЛАГ  ЈНА", Vector3(-9.0, 2.36, -1.766), Vector3(0, 0, 0.06), 0.6, Color(0.62, 0.58, 0.48))
	# Spray paint on the side facing the lot
	_graffiti(root, "НЕ ИГРАЈ", Vector3(-10.63, 1.25, -3.05), Vector3(0, -PI * 0.5, -0.06), 1.1, Color(0.58, 0.06, 0.05))
	_graffiti(root, "НЕ ИГРАЈ", Vector3(-7.36, 1.6, -2.35), Vector3(0, PI * 0.5, 0.05), 0.55, Color(0.06, 0.06, 0.06))
	# Roof: rusted sheet with a corner torn loose and a gutter hanging off
	_box(root, Vector3(3.8, 0.06, 3.0), Vector3(-9.0, 2.65, -2.8), rust)
	_box(root, Vector3(1.0, 0.05, 1.1), Vector3(-7.45, 2.47, -1.62), rust, Vector3(0.32, 0, -0.55))
	var gutter := MeshInstance3D.new()
	var gutter_mesh := CylinderMesh.new()
	gutter_mesh.top_radius = 0.05
	gutter_mesh.bottom_radius = 0.05
	gutter_mesh.height = 2.4
	gutter_mesh.radial_segments = 8
	gutter.mesh = gutter_mesh
	gutter.material_override = rust
	gutter.position = Vector3(-9.2, 2.3, -1.28)
	gutter.rotation = Vector3(0, 0, PI * 0.5 - 0.3)
	root.add_child(gutter)
	# Old tyre dumped on the roof
	var tyre := MeshInstance3D.new()
	var tyre_mesh := TorusMesh.new()
	tyre_mesh.inner_radius = 0.2
	tyre_mesh.outer_radius = 0.36
	tyre.mesh = tyre_mesh
	tyre.material_override = _flat(Color(0.05, 0.05, 0.05), 0.85, "bus_tyre")
	tyre.position = Vector3(-9.9, 2.76, -3.4)
	root.add_child(tyre)
	# Side door, padlocked shut
	_box(root, Vector3(0.04, 1.9, 0.85), Vector3(-7.37, 0.98, -3.45), _tint(TIMBER, Color(0.36, 0.42, 0.33), "kiosk_door"))
	_box(root, Vector3(0.05, 0.12, 0.18), Vector3(-7.33, 1.0, -3.12), rust)
	_box(root, Vector3(0.06, 0.1, 0.07), Vector3(-7.31, 0.9, -3.08), _flat(Color(0.2, 0.18, 0.12), 0.5, "kiosk_lock"))
	# Counter rotted through, a loose board leaning against it
	_box(root, Vector3(2.8, 0.7, 0.9), Vector3(-9.0, 0.45, -1.45), _tint(TIMBER, Color(0.24, 0.19, 0.15), "kiosk_counter"))
	_box(root, Vector3(1.2, 0.04, 0.9), Vector3(-8.4, 0.82, -1.45), _tint(TIMBER, Color(0.3, 0.24, 0.18), "kiosk_counter_top"), Vector3(0, 0, -0.04))
	_box(root, Vector3(0.14, 1.0, 0.03), Vector3(-7.95, 0.58, -0.86), boards, Vector3(-0.28, 0, 0.05))
	# Fallen plaster, glass and old newspapers along the walls
	var rng := RandomNumberGenerator.new()
	rng.seed = 1109
	for i in 9:
		var size := Vector3(rng.randf_range(0.08, 0.22), rng.randf_range(0.04, 0.09), rng.randf_range(0.08, 0.18))
		var spot := Vector3(rng.randf_range(-10.9, -10.7), 0.1 + size.y * 0.5, rng.randf_range(-4.0, -2.0)) if i % 2 == 0 \
			else Vector3(rng.randf_range(-10.5, -7.5), 0.1 + size.y * 0.5, rng.randf_range(-0.9, -0.6))
		_box(root, size, spot, plaster if i % 3 else brick, Vector3(0, rng.randf() * TAU, 0))
	for i in 6:
		_box(root, Vector3(rng.randf_range(0.04, 0.14), 0.006, rng.randf_range(0.03, 0.1)),
			Vector3(rng.randf_range(-10.0, -8.0), 0.104, rng.randf_range(-0.95, -0.55)), shard, Vector3(0, rng.randf() * TAU, 0))
	_bus_litter(root, rng, Rect2(-11.4, -1.2, 3.0, 1.6), 7)


# ---------------------------------------------------------------- roads

const ROAD_X := [-62.0, 0.0, 43.3]
const ROAD_Z := [-64.5, 0.0, 34.0]
const ROAD_X_WIDTH := [12.0, 12.0, 9.0]
const ROAD_Z_WIDTH := [8.0, 12.0, 8.0]
const MAP_MIN := Vector2(-92.0, -92.0)
const MAP_MAX := Vector2(82.0, 59.0)
## The town's roads plus the ring road around them, which has no crossings.
const STREET_X := [-96.0, -62.0, 0.0, 43.3, 86.0]
const STREET_Z := [-96.0, -64.5, 0.0, 34.0, 65.0]
const STREET_X_HALF := [4.0, 6.0, 6.0, 4.5, 4.0]
const STREET_Z_HALF := [4.0, 4.0, 6.0, 4.0, 6.0]
const ENTRY_ROAD_END := 106.0
## The town's ground is flat at zero; the road lies just above it, below leaves and puddles.
const STREET_HEIGHT := 0.01


func _multimesh(parent: Node3D, mesh: Mesh, mat: Material, transforms: Array[Transform3D], name_: String) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = name_
	node.multimesh = multi
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _on_road(x: float, z: float) -> bool:
	for i in ROAD_X.size():
		if absf(x - ROAD_X[i]) < ROAD_X_WIDTH[i] * 0.5:
			return true
	for i in ROAD_Z.size():
		if absf(z - ROAD_Z[i]) < ROAD_Z_WIDTH[i] * 0.5:
			return true
	return false


func _in_intersection(x: float, z: float, margin: float) -> bool:
	for i in ROAD_X.size():
		for j in ROAD_Z.size():
			if absf(x - ROAD_X[i]) < ROAD_X_WIDTH[i] * 0.5 + margin and absf(z - ROAD_Z[j]) < ROAD_Z_WIDTH[j] * 0.5 + margin:
				return true
	return false


## The road surface with its painted lines, the manholes and the drains.
func _build_road_markings() -> void:
	var root := Node3D.new()
	root.name = "RoadMarkings"
	add_child(root)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		# The last number shifts the texture, so no two roads match.
		_street(surface, true, i, i * 0.13)
		_street(surface, false, i, 0.65 + i * 0.07)
		for j in 5:
			_street_piece(surface, true, STREET_X[i], STREET_X_HALF[i], STREET_Z[j] - STREET_Z_HALF[j],
					STREET_Z[j] + STREET_Z_HALF[j], Color(0, 0, i * 0.13), false)
	_street_piece(surface, true, STREET_X[1], STREET_X_HALF[1], STREET_Z[4] + STREET_Z_HALF[4], ENTRY_ROAD_END, Color(1, 0, 0.13))
	surface.generate_tangents()
	var street := MeshInstance3D.new()
	street.name = "Street"
	street.mesh = surface.commit()
	street.mesh.surface_set_material(0, STREET)
	street.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(street)
	var card := PlaneMesh.new()
	card.size = Vector2.ONE
	var lids: Array[Transform3D] = []
	for i in 14:
		var rx := _random.randi() % ROAD_X.size()
		var along := _random.randf_range(MAP_MIN.y + 8.0, MAP_MAX.y - 8.0)
		var x: float = ROAD_X[rx] + _random.randf_range(-2.0, 2.0)
		if not _in_intersection(x, along, 1.0):
			lids.append(Transform3D(Basis(Vector3.UP, i * 1.7), Vector3(x, STREET_HEIGHT + 0.004, along)))
	lids.append(Transform3D(Basis.IDENTITY, Vector3(-62.6, STREET_HEIGHT + 0.004, 50.2)))  # on the way into town
	_multimesh(root, card, MANHOLE, lids, "Manholes")
	var drains: Array[Transform3D] = []
	for i in ROAD_X.size():
		for z in range(-84, 56, 28):
			if _in_intersection(ROAD_X[i], z, 3.5):
				continue
			for side: float in [-1.0, 1.0]:
				drains.append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 0.72),
						Vector3(ROAD_X[i] + side * (ROAD_X_WIDTH[i] * 0.5 - 0.25), STREET_HEIGHT + 0.004, z)))
	_multimesh(root, card, DRAIN, drains, "Drains")


## One road, cut at every junction so that crossings and dashes only appear where they belong.
func _street(surface: SurfaceTool, vertical: bool, index: int, shift: float) -> void:
	var middle: float = STREET_X[index] if vertical else STREET_Z[index]
	var half: float = STREET_X_HALF[index] if vertical else STREET_Z_HALF[index]
	var crossed: Array = STREET_Z if vertical else STREET_X
	var crossed_half: Array = STREET_Z_HALF if vertical else STREET_X_HALF
	var in_town := index in range(1, 4)
	for i in 4:
		var from: float = crossed[i] + crossed_half[i]
		var to: float = crossed[i + 1] - crossed_half[i + 1]
		if in_town and i > 0:
			_street_piece(surface, vertical, middle, half, from, from + 0.1, Color(0, 0, shift))
			_street_piece(surface, vertical, middle, half, from + 0.1, from + 2.7, Color(0, 1, shift))
			from += 2.7
		if in_town and i < 3:
			_street_piece(surface, vertical, middle, half, to - 0.1, to, Color(0, 0, shift))
			_street_piece(surface, vertical, middle, half, to - 2.7, to - 0.1, Color(0, 1, shift))
			to -= 2.7
		_street_piece(surface, vertical, middle, half, from, to, Color(1, 0, shift))


## Vertex data is explained in town_street.gdshader.
func _street_piece(surface: SurfaceTool, vertical: bool, middle: float, half: float, from: float, to: float,
		flags: Color, kerbs := true) -> void:
	# Split down the middle, so the distance to the kerb is exact on both sides.
	for side: Vector2 in [Vector2(-half, 0.0), Vector2(0.0, half)]:
		var corners := [Vector2(side.x, from), Vector2(side.y, from), Vector2(side.y, to), Vector2(side.x, to)]
		for index: int in ([0, 1, 2, 0, 2, 3] if vertical else [0, 2, 1, 0, 3, 2]):
			var corner: Vector2 = corners[index]
			surface.set_color(flags)
			surface.set_normal(Vector3.UP)
			surface.set_uv(corner)
			surface.set_uv2(Vector2(half - absf(corner.x) if kerbs else 9.0, 0.0))
			surface.add_vertex(Vector3(middle + corner.x, STREET_HEIGHT, corner.y) if vertical
					else Vector3(corner.y, STREET_HEIGHT, middle + corner.x))


# ---------------------------------------------------------------- signs

func _remove_signs(city: Node3D) -> void:
	# Only the hospital keeps its signage.
	for path in [^"Motel/Exterior/FrontSign", ^"LiquorStore/Exterior/FrontSign", ^"Restaurant/Exterior/FrontSign",
			^"ResidentialStreetPilot/KioskName", ^"ResidentialStreetPilot/BusStopName", ^"ResidentialStreetPilot/Timetable"]:
		var sign_node := city.get_node_or_null(path)
		if sign_node:
			sign_node.queue_free()
