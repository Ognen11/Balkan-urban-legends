extends RefCounted
## Dresses the insides of the town's buildings: worn wall paint, floors and stairs, and in the
## blocks of flats real apartment doors with numbers, mailboxes, rails and hallway fittings.
## Walls, doors and stairs keep their places and collision; nothing added here is solid.
## Each building is seeded by its name, so every player sees the same rooms.

const KIT := "res://CityAssets/Interiors/"
const SURFACE := preload("res://CityAssets/Interiors/interior_surface.gdshader")
const PARTS: Array[PackedScene] = [preload("res://CityAssets/Interiors/InteriorDoors.glb"), preload("res://CityAssets/Interiors/InteriorFittings.glb")]
const LAYER := 1 << 17
const STOREY := 3.0
const FITTING_RANGE := 22.0
const DOOR_RANGE := 34.0
const MAILBOX := Vector2(0.272, 0.352)
## Front of a door leaf, a little back from the wall.
const LEAF_BACK := -0.034
const WING := 0.98

## Upper wall, painted lower wall, hall floor.
const STYLES := {
	&"Apartments3Story": [Color(0.66, 0.60, 0.46), Color(0.21, 0.27, 0.215), "terrazzo"],
	&"CornerApartments": [Color(0.60, 0.60, 0.52), Color(0.34, 0.17, 0.12), "tiles"],
	&"Apartments3Story2": [Color(0.64, 0.56, 0.46), Color(0.20, 0.27, 0.33), "terrazzo"],
	&"Apartments3Story3": [Color(0.62, 0.61, 0.54), Color(0.40, 0.29, 0.13), "tiles"],
	&"Apartments5Story": [Color(0.60, 0.60, 0.54), Color(0.36, 0.25, 0.15), "terrazzo"],
	&"Apartments5Story2": [Color(0.66, 0.59, 0.44), Color(0.22, 0.33, 0.35), "terrazzo"],
	&"Apartments5Story3": [Color(0.62, 0.58, 0.48), Color(0.21, 0.27, 0.215), "terrazzo"],
	&"Apartments5Story4": [Color(0.58, 0.60, 0.55), Color(0.33, 0.16, 0.13), "tiles"],
	&"Apartments5Story5": [Color(0.65, 0.58, 0.47), Color(0.29, 0.32, 0.22), "terrazzo"],
	&"Motel": [Color(0.62, 0.50, 0.36), Color(0.28, 0.13, 0.09), "tiles"],
	&"2_Story": [Color(0.62, 0.58, 0.47), Color(0.36, 0.25, 0.14), "tiles"],
	&"3_Story": [Color(0.60, 0.58, 0.50), Color(0.21, 0.27, 0.235), "tiles"],
	&"4_Story": [Color(0.62, 0.56, 0.45), Color(0.20, 0.26, 0.32), "terrazzo"],
	&"2_Story_Double": [Color(0.62, 0.60, 0.50), Color(0.33, 0.17, 0.12), "tiles"],
	&"2_Story_Double2": [Color(0.58, 0.60, 0.52), Color(0.19, 0.28, 0.21), "terrazzo"],
	&"Restaurant": [Color(0.62, 0.54, 0.40), Color(0.30, 0.13, 0.09), "tiles"],
	&"LiquorStore": [Color(0.60, 0.57, 0.46), Color(0.20, 0.29, 0.24), "terrazzo"],
	&"Hospital": [Color(0.60, 0.63, 0.57), Color(0.24, 0.32, 0.29), "terrazzo"],
}
const SURFACES := ["MI_InteriorWall", "MI_InteriorFloor", "MI_InteriorRoof", "Interior lime plaster", "Hall and stair concrete"]

## The material on the walls, floors and ceilings of each building.
var paint: Dictionary[StringName, ShaderMaterial] = {}

var _parts: Dictionary[String, Mesh] = {}
var _rng := RandomNumberGenerator.new()
var _home: Transform3D
var _building: Node3D
var _material: ShaderMaterial
## Numbers of the flats whose doors open, which may hold a gramophone.
var _ways_in: Array[int] = []


func build(city: Node3D) -> void:
	_load_parts()
	for title: StringName in STYLES:
		_building = city.get_node(NodePath(title))
		_dress(STYLES[title])


func _load_parts() -> void:
	for kit in PARTS:
		var scene := kit.instantiate()
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var material: BaseMaterial3D = part.mesh.surface_get_material(0)
			material.disable_ambient_light = true
			material.disable_fog = true
			_parts[String(part.name)] = part.mesh
		scene.free()


func _dress(style: Array) -> void:
	_rng.seed = hash(String(_building.name))
	_home = _building.global_transform.affine_inverse()
	var flats := _building.has_node(^"Hallway/Switchback_01") and _building.name != &"Hospital"
	var narrow := _building.has_node(^"EnterableApartment")
	_material = _surface(style, flats, narrow)
	paint[_building.name] = _material
	for section: NodePath in [^"Exterior", ^"EmptyInterior", ^"EnterableApartment", ^"Hallway"]:
		if _building.has_node(section):
			_paint(_building.get_node(section))
	_ceilings()
	if _building.name == &"Hospital":
		return
	for frame: MeshInstance3D in _building.find_children("*DoorFrame", "MeshInstance3D", true, false):
		if _building.has_node(^"EmptyInterior") and _building.get_node(^"EmptyInterior").is_ancestor_of(frame):
			_doorway(frame)
	for header: MeshInstance3D in _building.find_children("FixedDoorHeader*", "MeshInstance3D", true, false):
		if not _building.get_node(^"Exterior").is_ancestor_of(header):
			var box := _home * header.global_transform * header.get_aabb()
			header.hide()
			_place("DoorCasing", _facing_hall(Vector3(box.get_center().x, floorf(box.position.y / STOREY) * STOREY, -6.122), -1.0), DOOR_RANGE)
	var doors := _doors(narrow, flats)
	if flats:
		_hallway(doors, narrow)


func _surface(style: Array, flats: bool, narrow: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	var tiles: bool = style[2] == "tiles"
	var settings := {
		"plaster_color": load("res://Textures/walls/white_rough_plaster_diff_1k.jpg"),
		"plaster_normal": load("res://Textures/walls/white_rough_plaster_nor_gl_1k.jpg"),
		"blotches": load("res://CityAssets/Streets/blotches.png"),
		"roller": load(KIT + "flat_roller_patterns.png"),
		"hall_floor": load(KIT + ("hall_cement_tiles_color.png" if tiles else "hall_terrazzo_color.png")),
		"hall_floor_normal": load(KIT + ("hall_cement_tiles_normal.png" if tiles else "hall_terrazzo_normal.png")),
		"flat_floor": load(KIT + "flat_parquet_color.png"),
		"flat_floor_normal": load(KIT + "flat_parquet_normal.png"),
		"stone": load(KIT + "hall_terrazzo_color.png"),
		"to_building": Projection(_home),
		"hall_wall": style[0], "hall_paint": style[1], "hall_floor_size": 0.8,
		"flats": flats, "seed": float(hash(String(_building.name)) % 997),
	}
	if narrow:
		settings.merge({"passage_ground": 20.0, "passage_upper": 0.0, "hall_front": -6.15, "flight": Vector3(-7.8, -10.2, 0.3), "narrow_house": true}, true)
	elif not _building.has_node(^"Hallway/Switchback_01"):
		settings["flight"] = Vector3.ZERO
	var walls: Array[float] = [0.0]
	for wall: MeshInstance3D in _building.find_children("*Divider*", "MeshInstance3D", true, false):
		var x := snappedf((_home * wall.global_position).x, 0.01)
		if absf(x) > 1.7 and not x in walls:
			walls.append(x)
	walls.sort()
	walls.resize(4)
	settings["dividers"] = Vector4(walls[0], walls[1] if walls[1] else 99.0, walls[2] if walls[2] else 99.0, walls[3] if walls[3] else 99.0)
	for key: String in settings:
		material.set_shader_parameter(key, settings[key])
	return material


func _paint(section: Node) -> void:
	for part: MeshInstance3D in section.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var bare := part.name.begins_with("Tile_") or part.name.begins_with("WoodFloor") or part.name.contains("Tread")
		var ward := part.material_override as ShaderMaterial
		if ward and ward.shader.resource_path.contains("ward"):
			part.material_override = _material
			continue
		if part.material_override and (part.material_override.resource_name in SURFACES or part.name == &"InteriorPlaster" or bare):
			part.material_override = _material
			continue
		for surface in part.mesh.get_surface_count():
			var old := part.get_active_material(surface)
			if old == null:
				continue
			var title := old.resource_name
			if title in SURFACES or part.name == &"InteriorPlaster" or (bare and title == "" and section.name != &"Exterior"):
				part.set_surface_override_material(surface, _material)


## A plastered ceiling under every flat roof, which until now showed its tar from below.
func _ceilings() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var found := false
	for deck: MeshInstance3D in _building.find_children("*", "MeshInstance3D", true, false):
		if deck.mesh == null or deck.mesh.get_surface_count() == 0 or not deck.visible:
			continue
		var tar := deck.get_active_material(0)
		if tar == null or not (tar.resource_name == "MI_Asphalt" or tar.resource_name == "Weathered terrace concrete"):
			continue
		var box := _home * deck.global_transform * deck.get_aabb()
		if box.size.y > 0.4:
			continue
		var y := box.position.y - 0.012
		tool.set_normal(Vector3.DOWN)
		var corners := [Vector3(box.position.x, y, box.position.z), Vector3(box.end.x, y, box.position.z), Vector3(box.end.x, y, box.end.z), Vector3(box.position.x, y, box.end.z)]
		for index: int in [0, 2, 1, 0, 3, 2]:
			tool.add_vertex(corners[index])
		found = true
	if found:
		var sheet := MeshInstance3D.new()
		sheet.name = "PlasterCeilings"
		sheet.mesh = tool.commit()
		sheet.set_surface_override_material(0, _material)
		_add(sheet, Transform3D.IDENTITY, 0.0)


## The street-front stonework round each flat's door gives way to plain wall and a wooden casing.
func _doorway(frame: MeshInstance3D) -> void:
	var box := _home * frame.global_transform * frame.get_aabb()
	var plane := box.position.z
	var out := -1.0
	for wall: MeshInstance3D in frame.get_parent().find_children("*Door_West", "MeshInstance3D", false, false):
		plane = (_home * wall.global_transform * wall.get_aabb()).position.z
	if absf(plane - box.position.z) > absf(plane - box.end.z):
		out = 1.0
	var pose := _facing_hall(Vector3(box.get_center().x, box.position.y, plane), out)
	var half := box.size.x / 2.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece: Rect2 in [Rect2(-half, 0, half - 0.8, 3), Rect2(0.8, 0, half - 0.8, 3), Rect2(-0.8, 2.2, 1.6, 0.8)]:
		tool.set_normal(pose.basis.z)
		var corners: Array[Vector3] = []
		for corner: Vector2 in [piece.position, Vector2(piece.end.x, piece.position.y), piece.end, Vector2(piece.position.x, piece.end.y)]:
			corners.append(pose * Vector3(corner.x, corner.y, 0))
		for index: int in [0, 2, 1, 0, 3, 2]:
			tool.add_vertex(corners[index])
	var wall := MeshInstance3D.new()
	wall.name = frame.name + "Wall"
	wall.mesh = tool.commit()
	wall.set_surface_override_material(0, _material)
	_add(wall, Transform3D.IDENTITY, 0.0)
	frame.hide()
	_place("DoorCasing", pose, DOOR_RANGE)


## Local +z looks out of the wall into the hall.
func _facing_hall(point: Vector3, out: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.0 if out > 0.0 else PI), point)


## Swaps every inside door for one of the flats' own, and numbers them. Returns their numbers.
func _doors(narrow: bool, numbered: bool) -> Array[int]:
	var leaves: Array[MeshInstance3D] = []
	for leaf: MeshInstance3D in _building.find_children("*DoorClosedLeaf", "MeshInstance3D", true, false) + _building.find_children("LockedDoor*", "MeshInstance3D", true, false):
		leaves.append(leaf)
	if _building.has_node(^"Doors"):
		for door: Node3D in _building.get_node(^"Doors").get_children():
			if door.name != &"FrontEntrance" and door.has_node(^"Pivot/MeshInstance3D"):
				leaves.append(door.get_node(^"Pivot/MeshInstance3D"))
	var spots: Dictionary[MeshInstance3D, AABB] = {}
	for leaf in leaves:
		spots[leaf] = _home * leaf.global_transform * leaf.get_aabb()
	leaves.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		var p := spots[a].position
		var q := spots[b].position
		return p.y < q.y - 1.0 or absf(p.y - q.y) < 1.0 and p.x < q.x)
	var numbers: Array[int] = []
	_ways_in.clear()
	for index in leaves.size():
		var leaf := leaves[index]
		var padded := numbered and _rng.randf() < 0.5
		var number := index + 1
		numbers.append(number)
		var holder := Node3D.new()
		holder.name = "FlatDoor%02d" % number
		var door := leaf.get_parent().get_parent()
		if leaf.get_parent().name == &"Pivot":
			_ways_in.append(number)
			leaf.get_parent().add_child(holder)
			holder.position.z = 0.016 if narrow else LEAF_BACK
			door.handle_position = Vector3(WING - 0.045, 1.01, -0.05)
		else:
			var box := spots[leaf]
			_building.add_child(holder)
			holder.transform = _facing_hall(Vector3(box.end.x, box.position.y, -6.15 if narrow else -6.0), -1.0)
			holder.position.z -= 0.016 if narrow else LEAF_BACK
		leaf.hide()
		_put(holder, "DoorPadded" if padded else "DoorPanelled", Transform3D.IDENTITY, DOOR_RANGE)
		if not numbered:
			continue
		var sign_at := Vector3(WING / 2.0 - 0.02, 1.66, 0.024 if padded else -0.004)
		_number(holder, sign_at, ("%02d" if _building.name == &"Motel" else "%d") % number)
	return numbers


func _number(holder: Node3D, at: Vector3, text: String) -> void:
	_put(holder, "NumberPlate", Transform3D(Basis(Vector3.BACK, _rng.randf_range(-0.05, 0.05)), at), FITTING_RANGE)
	_digits(holder, at + Vector3(0, 0, 0.0054), text, 1.0)


func _digits(holder: Node3D, at: Vector3, text: String, size: float) -> void:
	for index in text.length():
		var x := (index - (text.length() - 1) / 2.0) * 0.050 * size
		_put(holder, "Digit" + text[index], Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at + Vector3(x, 0, 0)), FITTING_RANGE)


## The number on a flat's door or mailbox.
static func number_on(holder: Node) -> String:
	var number := ""
	for digit in holder.get_children():
		if digit.name.begins_with("Digit"):
			number += digit.name.substr(5, 1)
	return number


func _hallway(numbers: Array[int], narrow: bool) -> void:
	var levels := 0
	for landing: Node in _building.get_node(^"Hallway").get_children():
		if landing.name.begins_with("Landing_"):
			levels += 1
	var slope := atan2(1.5, 2.4 if narrow else 2.56)
	var side := 1.46 if narrow else 1.45
	var middle := -9.0 if narrow else -9.38
	for level in levels:
		var y := level * STOREY
		if _building.has_node("Hallway/Switchback_%02d" % (level + 1)):
			for flight: Array in [[-side, y + 1.67, -1.0], [side, y + 3.17, 1.0]]:
				var along := Vector3(0, sin(slope), flight[2] * cos(slope))
				var out := Vector3(-signf(flight[0]), 0, 0)
				_place("Handrail", Transform3D(Basis(along, out.cross(along), out), Vector3(flight[0], flight[1], middle)), FITTING_RANGE)
		var under := y + (2.80 if narrow else 2.90)
		if level < levels - 1 or not narrow:
			_place("CeilingLamp", Transform3D(Basis.IDENTITY, Vector3(0.0, under, -6.95 if narrow else -7.05)), FITTING_RANGE)
		if not narrow and level < levels - 1:
			_place("CeilingLamp", Transform3D(Basis.IDENTITY, Vector3(0.0, under, -3.0)), FITTING_RANGE)
	if _building.name == &"Motel":
		return
	var reach := 1.6
	if narrow:
		reach = 3.0 if _building.has_node(^"EnterableApartment/RoomDivider_0") else 1.5
	var left := Basis(Vector3.UP, PI / 2.0)     # looks +x, from the wall on the -x side
	var right := Basis(Vector3.UP, -PI / 2.0)
	var post := Transform3D(left, Vector3(-reach + 0.004, 0.98, -6.95 if narrow else -3.4))
	_mailboxes(post, numbers)
	_place("SpilledPost", Transform3D(Basis(Vector3.UP, 0.7), Vector3(-reach + 0.32, 0.066, post.origin.z + 0.25)), FITTING_RANGE)
	_place("MeterCabinet", Transform3D(right, Vector3(reach - 0.004, 0.80, -6.95 if narrow else -4.35)), FITTING_RANGE)
	_place("LightSwitch", Transform3D(right, Vector3(reach - 0.002, 1.25, -0.55)), FITTING_RANGE)
	if not narrow:
		_place("Radiator", Transform3D(right, Vector3(reach - 0.004, 0.06, -2.1)), FITTING_RANGE)


func _mailboxes(corner: Transform3D, numbers: Array[int]) -> void:
	var rows := 3 if numbers.size() > 4 else 1
	var columns := ceili(numbers.size() / float(rows))
	var holder := Node3D.new()
	holder.name = "Mailboxes"
	_building.add_child(holder)
	holder.transform = corner
	var names := range(10)
	for index in names.size():
		var other := _rng.randi_range(index, names.size() - 1)
		var name_card: int = names[other]
		names[other] = names[index]
		names[index] = name_card
	for index in numbers.size():
		var at := Vector3((index % columns - (columns - 1) / 2.0) * MAILBOX.x, (rows - 1 - index / columns) * MAILBOX.y, 0)
		var roll := _rng.randf()
		var kind := "MailClosed" if roll < 0.62 else ("MailStuffed" if roll < 0.86 else "MailOpen")
		if kind == "MailOpen" and numbers[index] in _ways_in:
			kind = "MailClosed"  # An open one has no name or number for gramophone_clues.gd to mark.
		_put(holder, kind, Transform3D(Basis.IDENTITY, at), FITTING_RANGE)
		if kind != "MailOpen":
			# A bent door hangs nine degrees open, and its card and number with it.
			var flap := Node3D.new()
			holder.add_child(flap)
			flap.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(-9.0) if kind == "MailStuffed" else 0.0), at + Vector3(-0.1265, 0.0, 0.137))
			_put(flap, "NameCard%d" % names[index % 10], Transform3D(Basis(Vector3.BACK, _rng.randf_range(-0.03, 0.03)), Vector3(0.1265, 0.212, 0.0005)), FITTING_RANGE)
			_digits(flap, Vector3(0.075, 0.125, 0.0012), str(numbers[index]), 0.52)


func _place(part: String, pose: Transform3D, reach: float) -> void:
	_put(_building, part, pose, reach)


func _put(holder: Node3D, part: String, pose: Transform3D, reach: float) -> void:
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = _parts[part]
	node.transform = pose
	_finish(node, reach)
	holder.add_child(node, true)


func _add(node: MeshInstance3D, pose: Transform3D, reach: float) -> void:
	node.transform = pose
	_finish(node, reach)
	_building.add_child(node, true)


func _finish(node: MeshInstance3D, reach: float) -> void:
	node.layers = 1 << 18 if _building.name == &"Hospital" else LAYER
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = reach
	if reach == FITTING_RANGE and node.mesh.get_aabb().size.length() < 0.35:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
