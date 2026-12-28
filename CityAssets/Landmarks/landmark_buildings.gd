extends RefCounted
## The look of the motel and the restaurant. Their models hold only shapes with material names; the
## materials are made here, once for the street and once for the rooms, which no street lamp or moon reaches.

const TEXTURES := "res://CityAssets/Landmarks/Textures/"
const INTERIOR := 1 << 17
## The lamp and the glass glow for the street too.
const BOTH := 1 | INTERIOR
## The night fog has swallowed a room seen through a window from further off than this.
const ROOM_RANGE := 60.0
const STREET_PARTS := ["Out"]
const SHARED_PARTS := ["Mid", "FrontDoor", "FrontLeft", "FrontRight"]

## Surfaces cut from photo scans: tint, roughness, how strong the relief is.
const SCANNED := {
	"wall": [Color.WHITE, 1.0, 0.7], "stucco": [Color.WHITE, 1.0, 1.0], "ceiling": [Color(0.86, 0.80, 0.74), 1.0, 0.6],
	"brick": [Color(1.35, 1.02, 0.98), 1.0, 0.8], "stone": [Color.WHITE, 1.0, 1.0], "tiles": [Color(1.0, 0.93, 0.80), 1.0, 0.7],
	"cream": [Color(0.82, 0.82, 0.80), 1.0, 1.0], "white": [Color.WHITE, 1.0, 1.0], "brown": [Color(0.80, 0.86, 0.88), 1.0, 1.0],
	"walnut": [Color(1.15, 1.25, 1.25), 1.0, 1.0], "wallpaper": [Color.WHITE, 1.0, 1.0], "gingham": [Color.WHITE, 1.0, 1.0], "leather": [Color.WHITE, 1.0, 1.0],
	"kitchen": [Color(0.88, 0.95, 0.93), 1.0, 1.0],
	"range": [Color.WHITE, 1.0, 1.0], "oldsteel": [Color.WHITE, 1.0, 1.0], "castiron": [Color.WHITE, 1.0, 1.0],
}
## Plain paint and metal: colour, roughness, metal.
const PLAIN := {
	"iron": [Color(0.075, 0.055, 0.045), 0.62, 0.5], "steel": [Color(0.42, 0.43, 0.43), 0.38, 0.75], "tin": [Color(0.20, 0.17, 0.155), 0.45, 0.6],
	"enamel": [Color(0.62, 0.58, 0.50), 0.4, 0.0], "enamelware": [Color(0.72, 0.69, 0.60), 0.28, 0.0], "steelpaint": [Color(0.36, 0.40, 0.39), 0.42, 0.2],
	"pot": [Color(0.30, 0.30, 0.29), 0.36, 0.7], "letters": [Color(0.80, 0.71, 0.52), 0.6, 0.0], "ink": [Color(0.045, 0.038, 0.032), 0.8, 0.0],
	"paper": [Color(0.58, 0.51, 0.38), 0.95, 0.0], "dial": [Color(0.66, 0.58, 0.42), 0.45, 0.0], "goldcloth": [Color(0.30, 0.22, 0.12), 0.9, 0.0],
	"towel": [Color(0.55, 0.49, 0.40), 0.95, 0.0], "ovenglass": [Color(0.02, 0.022, 0.025), 0.08, 0.0], "cardboard": [Color(0.30, 0.21, 0.13), 0.95, 0.0],
	"darkwood": [Color(0.060, 0.042, 0.030), 0.8, 0.0], "black": [Color(0.035, 0.033, 0.032), 0.5, 0.0], "bakelite": [Color(0.022, 0.020, 0.020), 0.18, 0.0],
	"brass": [Color(0.50, 0.35, 0.13), 0.34, 0.85], "navy": [Color(0.028, 0.045, 0.105), 0.45, 0.1], "navyenamel": [Color(0.035, 0.075, 0.21), 0.25, 0.0],
	"page": [Color(0.70, 0.64, 0.50), 0.95, 0.0], "pipe": [Color(0.33, 0.27, 0.19), 0.6, 0.2], "radiator": [Color(0.60, 0.53, 0.40), 0.45, 0.0],
	"rail": [Color(0.24, 0.115, 0.050), 0.3, 0.1], "riser": [Color(0.27, 0.22, 0.175), 0.8, 0.0], "blanket": [Color(0.20, 0.055, 0.050), 1.0, 0.0],
	"stoneware": [Color(0.36, 0.27, 0.17), 0.35, 0.0], "straw": [Color(0.42, 0.31, 0.16), 1.0, 0.0], "blind": [Color(0.44, 0.40, 0.31), 0.7, 0.0],
	"darkglass": [Color(0.012, 0.016, 0.020), 0.08, 0.0], "night": [Color(0.010, 0.012, 0.015), 0.9, 0.0],
	"globe": [Color(0.55, 0.53, 0.47), 0.22, 0.0],
}
## See-through things.
const GLASS := {"glass": Color(0.035, 0.05, 0.06, 0.30), "clearglass": Color(0.42, 0.48, 0.44, 0.26), "crack": Color(0.75, 0.82, 0.85, 0.5)}
## Lamps that are on: colour, strength.
const LIT := {
	"globe_lit": [Color(1.0, 0.72, 0.38), 2.2], "bulb_lit": [Color(1.0, 0.70, 0.36), 7.0], "enamel_lit": [Color(1.0, 0.62, 0.28), 1.1],
	"tube_lit": [Color(0.72, 0.92, 1.0), 4.0], "neon": [Color(1.0, 0.07, 0.04), 9.0], "litroom": [Color(1.0, 0.62, 0.28), 3.5],
	"amberglass": [Color(1.0, 0.58, 0.24), 1.3], "shade_lit": [Color(1.0, 0.66, 0.34), 1.6], "caged_lit": [Color(1.0, 0.78, 0.48), 4.0],
}

static var _made := {}


## The second leaf of the motel's front door swings with the first.
class MirrorLeaf extends Node3D:
	var leads: Node3D
	func _process(_delta: float) -> void:
		rotation.y = -leads.rotation.y


## Takes down the dishes, air conditioners and notices that were hung on the old walls.
static func clear_walls(town: Node, building: Node3D, room: AABB) -> void:
	for kind in ["AirConditioners", "SatelliteDishes", "WallNotices0", "WallNotices1"]:
		for found: MultiMeshInstance3D in town.find_children(kind + "*", "MultiMeshInstance3D", true, false):
			for i in found.multimesh.instance_count:
				var at := found.multimesh.get_instance_transform(i)
				if room.has_point(building.to_local(found.to_global(at.origin))):
					found.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), at.origin))


## Call from the city's _enter_tree(), before the renderer has seen the old pieces and lamps.
static func build(city: Node3D) -> void:
	_dress_restaurant(city.get_node(^"Restaurant"))
	_dress_motel(city.get_node(^"Motel"))


## Puts the model in the place of what the building was drawn with. Its outer walls stay, unseen: the Lady's
## barriers, her view through the windows, the paving and what hides behind the building are all measured from them.
static func _dress(building: Node3D, title: String, kept: Array[NodePath]) -> void:
	var keep: Array[Node] = []
	for path in kept:
		if building.has_node(path):
			keep.append(building.get_node(path))
	var walls := building.get_node(^"Exterior")
	var parts := building.find_children("*", "GeometryInstance3D", true, false)
	parts.reverse()
	for part: GeometryInstance3D in parts:
		if walls.is_ancestor_of(part):
			part.layers = 0
		elif not keep.any(func(node: Node) -> bool: return node == part or node.is_ancestor_of(part)):
			part.free()
	var body := building.get_node(^"Collisions")
	for box: Array in load("res://CityAssets/Landmarks/%s_solids.json" % title).data:
		var solid := CollisionShape3D.new()
		solid.name = "Solid"
		var shape := BoxShape3D.new()
		shape.size = Vector3(box[3], box[4], box[5])
		solid.shape = shape
		body.add_child(solid, true)
		solid.transform = Transform3D(Basis.from_euler(Vector3(0, deg_to_rad(box[6]), deg_to_rad(box[7]))), Vector3(box[0], box[1], box[2]))
	var model: Node3D = load("res://CityAssets/Landmarks/%s.glb" % title).instantiate()
	model.name = "Landmark"
	building.add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_paint(part)
		if part.name == &"Glow":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif part.layers == INTERIOR:
			part.visibility_range_end = ROOM_RANGE


static func _paint(part: MeshInstance3D) -> void:
	var street := String(part.name) in STREET_PARTS
	part.layers = 1 if street else (BOTH if String(part.name) in SHARED_PARTS else INTERIOR)
	for surface in part.mesh.get_surface_count():
		var title := part.mesh.surface_get_material(surface).resource_name
		part.set_surface_override_material(surface, _material(title, not street))


static func _material(title: String, indoors: bool) -> StandardMaterial3D:
	var key := [title, indoors]
	if _made.has(key):
		return _made[key]
	var made := StandardMaterial3D.new()
	made.resource_name = title
	made.vertex_color_use_as_albedo = true
	made.disable_ambient_light = indoors
	made.disable_fog = indoors
	made.metallic_specular = 0.4
	if SCANNED.has(title):
		_scan(made, title, SCANNED[title])
		made.metallic = {"oldsteel": 0.75, "castiron": 0.35}.get(title, 0.0)
	elif title == "kitchenfloor":
		_scan(made, "kitchen", [Color(0.36, 0.46, 0.44), 1.0, 1.0])
	elif title == "terrazzo" or title == "parquet":
		var source := "res://CityAssets/Interiors/%s" % {"terrazzo": "hall_terrazzo", "parquet": "flat_parquet"}[title]
		made.albedo_texture = load(source + "_color.png")
		made.albedo_color = Color(1.0, 0.92, 0.80) if title == "terrazzo" else Color(0.70, 0.60, 0.50)
		made.normal_enabled = true
		made.normal_texture = load(source + "_normal.png")
		made.roughness = 0.5
	elif title == "rooftiles" or title == "clay":
		made.albedo_texture = load("res://Textures/roof/clay_roof_tiles_02_diff_2k.jpg")
		made.normal_enabled = title == "rooftiles"
		made.normal_texture = load("res://Textures/roof/clay_roof_tiles_02_nor_gl_2k.jpg")
		made.roughness = 0.9
	elif title == "mud":
		made.albedo_color = Color(0.09, 0.06, 0.04, 0.55)
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.roughness = 0.7
	elif title == "signred":
		made.albedo_color = Color(0.42, 0.04, 0.035)
		made.roughness = 0.42
	elif title == "binpaint" or title == "rust":
		made.albedo_texture = load("res://Textures/props/rusty_metal_diff_1k.jpg")
		made.albedo_color = Color(0.30, 0.55, 0.50) if title == "binpaint" else Color(0.34, 0.22, 0.17)
		made.roughness = 0.6
		made.metallic = 0.3
	elif title == "lace" or title == "damp":
		made.albedo_texture = load(TEXTURES + title + ".png")
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS if title == "lace" else BaseMaterial3D.TRANSPARENCY_ALPHA
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		made.backlight_enabled = title == "lace"
		made.backlight = Color(0.35, 0.31, 0.24)
		made.roughness = 1.0
	elif title.begins_with("photo") or title.begins_with("painting"):
		made.albedo_texture = load(TEXTURES + title + ".jpg")
		made.roughness = 0.35
	elif GLASS.has(title):
		made.albedo_color = GLASS[title]
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		made.roughness = 0.06
		made.metallic_specular = 0.7
		made.vertex_color_use_as_albedo = false
	elif LIT.has(title):
		made.albedo_color = LIT[title][0]
		made.emission_enabled = true
		made.emission = LIT[title][0]
		made.emission_energy_multiplier = LIT[title][1]
	else:
		var look: Array = PLAIN[title]
		made.albedo_color = look[0]
		made.roughness = look[1]
		made.metallic = look[2]
		if title == "letters":
			made.emission_enabled = true
			made.emission = Color(0.30, 0.25, 0.16)
	if title in ["gingham", "towel", "enamel", "enamel_lit", "paper", "tin", "binpaint", "rust", "enamelware", "pot", "darkwood", "clay", "shade_lit", "stoneware", "brass", "straw", "blanket", "clearglass", "iron", "oldsteel"]:
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
	_made[key] = made
	return made


static func _scan(made: StandardMaterial3D, title: String, look: Array) -> void:
	made.albedo_texture = load(TEXTURES + title + "_color.jpg")
	made.albedo_color = look[0]
	made.roughness_texture = load(TEXTURES + title + "_rough.jpg")
	made.roughness = look[1]
	made.normal_enabled = true
	made.normal_texture = load(TEXTURES + title + "_normal.jpg")
	made.normal_scale = look[2]
	made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


const WARM := Color(1.0, 0.85, 0.66)
const TUBE := Color(0.88, 0.95, 0.96)
const COLD := Color(0.62, 0.86, 1.0)
const STREET_MASK := ~((1 << 17) | (1 << 18) | (1 << 13))


static func _dress_restaurant(restaurant: Node3D) -> void:
	# The kitchen's double doors stand open for good.
	restaurant.get_node(^"Doors/ServiceDoor").free()
	_dress(restaurant, "Restaurant", [^"EmptyInterior/DiningRoom/HeadlampPickup", ^"SledgehammerPickup"])
	_hang(restaurant, ^"Doors/FrontEntrance", "FrontDoor")
	var pickup_light: OmniLight3D = restaurant.get_node(^"EmptyInterior/DiningRoom/PickupLight")
	pickup_light.light_energy = 0.9
	pickup_light.omni_range = 4.2
	var beacon := _lamps(restaurant)
	_lamp(beacon, "DiningLamp", Vector3(2.75, 2.64, -2.9), WARM, 11.0, 13.0, INTERIOR, true)
	_lamp(beacon, "DiningFill", Vector3(-3.2, 2.2, -3.4), WARM, 2.2, 9.0, INTERIOR)
	_lamp(beacon, "KitchenLamp", Vector3(0.0, 2.72, -9.2), COLD, 6.0, 11.0, INTERIOR, true)
	_lamp(beacon, "HoodBulb", Vector3(0.95, 1.60, -10.14), WARM, 0.9, 2.6, INTERIOR)
	var sign_lamp := SpotLight3D.new()
	sign_lamp.name = "SignLamp"
	sign_lamp.light_color = WARM
	sign_lamp.light_energy = 40.0
	sign_lamp.spot_range = 7.0
	sign_lamp.spot_angle = 62.0
	sign_lamp.light_cull_mask = STREET_MASK
	beacon.add_child(sign_lamp)
	sign_lamp.position = Vector3(1.27, 4.25, 1.0)
	sign_lamp.rotation_degrees = Vector3(-52, 22, 0)
	for x in [-4.2, 0.0, 4.2]:
		_lamp(beacon, "WindowSpill", Vector3(x, 2.4, 2.8), WARM, 11.0, 9.0, STREET_MASK)


static func _dress_motel(motel: Node3D) -> void:
	# The lobby and its stairs lie across the old rooms: only the outer walls and the roof still fit.
	for old in motel.get_node(^"Collisions").get_children():
		if not (old.name.begins_with("Facade_") or old.name.begins_with("FrontEntrance_") or old.name.begins_with("Roof_")):
			old.free()
	for light in motel.find_children("*", "Light3D", true, false):
		light.free()
	_dress(motel, "Motel", [^"EmptyInterior/Level_01/Room_01/UploadStation"])
	_hang(motel, ^"Doors/FrontEntrance", "FrontLeft")
	motel.get_node(^"Doors/Room_01Door").position.x = -11.52  # the new doorway is narrower
	_hang(motel, ^"Doors/Room_01Door", "Leaf01")
	var mirrored := MirrorLeaf.new()
	mirrored.leads = motel.get_node(^"Doors/FrontEntrance/Pivot")
	motel.get_node(^"Doors/FrontEntrance").add_child(mirrored)
	mirrored.position = Vector3(1.6, 0, 0) + mirrored.leads.position
	var second: Node3D = motel.get_node(^"Landmark").find_child("FrontRight", true, false)
	second.owner = null
	second.reparent(mirrored, false)
	second.transform = Transform3D.IDENTITY
	var second_body: StaticBody3D = mirrored.leads.get_node(^"StaticBody3D").duplicate()
	mirrored.add_child(second_body)
	second_body.get_child(0).position.x *= -1.0
	for prop: Array in [["SatelliteDish", Vector3(-1.78, 5.25, 0.08), 0.0], ["SatelliteDish", Vector3(9.52, 5.2, 0.08), 0.0],
			["AirConditioner", Vector3(10.17, 5.55, -3.0), 90.0], ["AirConditioner", Vector3(10.17, 5.2, -6.7), 90.0], ["PosterColumn", Vector3(11.3, 0.05, 1.2), 0.0]]:
		var shown: Node3D = load("res://Models/CityProps/%s.glb" % prop[0]).instantiate()
		motel.get_node(^"Landmark").add_child(shown)
		shown.position = prop[1]
		shown.rotation_degrees.y = prop[2]
	var column := StaticBody3D.new()
	column.name = "PosterColumnBody"
	column.add_to_group(&"street_obstacle")
	var round_shape := CollisionShape3D.new()
	round_shape.shape = CylinderShape3D.new()
	round_shape.shape.radius = 0.62
	round_shape.shape.height = 3.0
	column.add_child(round_shape)
	motel.add_child(column)
	column.position = Vector3(11.3, 1.5, 1.2)
	var lamps := _lamps(motel)
	_lamp(lamps, "LobbyLamp", Vector3(-2.05, 2.20, -2.55), WARM, 6.0, 9.0, INTERIOR, true)
	_lamp(lamps, "LobbyFill", Vector3(0.9, 1.5, -0.7), WARM, 3.2, 6.5, INTERIOR).light_specular = 0.0
	_lamp(lamps, "HallFill", Vector3(-5.0, 1.9, -7.1), TUBE, 2.6, 5.0, INTERIOR).light_specular = 0.0
	_lamp(lamps, "StairLamp", Vector3(3.62, 3.34, -4.15), WARM, 6.0, 7.0, INTERIOR, true)
	_lamp(lamps, "CorridorLamp", Vector3(0, 2.66, -6.6), TUBE, 3.0, 8.0, INTERIOR, true)
	_lamp(lamps, "HallLamp", Vector3(-9.6, 2.66, -7.05), TUBE, 5.5, 9.0, INTERIOR, true)
	_lamp(lamps, "RoomLamp", Vector3(-10.42, 1.10, -4.6), WARM, 7.0, 7.5, INTERIOR)
	_lamp(lamps, "UpstairsLamp", Vector3(1.2, 5.2, -7.05), WARM, 3.4, 9.0, INTERIOR).light_specular = 0.2
	_lamp(lamps, "NeonGlow", Vector3(0, 3.35, 0.7), Color(1.0, 0.12, 0.07), 14.0, 6.0, STREET_MASK)
	_lamp(lamps, "DoorSpill", Vector3(0, 1.9, 1.6), WARM, 9.0, 8.0, STREET_MASK)
	for x in [-9.5, 9.5]:
		_lamp(lamps, "FrontWash", Vector3(x, 4.2, 6.0), WARM, 60.0, 18.0, STREET_MASK)


static func _lamps(building: Node3D) -> Node3D:
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	building.add_child(lamps)
	return lamps


## The bulbs, globes and neon of a building go out with its lamps. Room 01 keeps its bedside lamp: the
## computer for the photo stands there.
static func put_out(building: Node3D) -> void:
	for part: MeshInstance3D in building.get_node(^"Landmark").find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count() if part.name != &"Room01" else 0:
			var glow := part.get_surface_override_material(surface) as StandardMaterial3D
			if glow and glow.resource_name in LIT:
				glow = glow.duplicate()
				glow.albedo_color = glow.albedo_color.darkened(0.6)
				glow.emission_energy_multiplier *= 0.04
				part.set_surface_override_material(surface, glow)


static func _lamp(parent: Node3D, title: String, at: Vector3, color: Color, energy: float, reach: float, mask: int, shadow := false) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.name = title
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.1
	lamp.light_cull_mask = mask
	lamp.shadow_enabled = shadow
	# Stands in for the glow of the whole front, so it must not mirror as a dot in the windows
	lamp.light_specular = 0.0 if mask == STREET_MASK else 1.0
	lamp.shadow_blur = 1.6
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 45.0
	lamp.distance_fade_length = 10.0
	lamp.distance_fade_shadow = 20.0
	if mask == INTERIOR:
		lamp.add_to_group(&"restaurant_pickup_light")
	parent.add_child(lamp)
	lamp.position = at
	return lamp


## Moves a leaf of the model onto a door of the building, so that it swings with it.
static func _hang(building: Node3D, door: NodePath, part: String) -> void:
	var leaf: MeshInstance3D = building.get_node(^"Landmark").find_child(part, true, false)
	var hinge: Node3D = building.get_node(door).get_node(^"Pivot")
	leaf.owner = null
	leaf.reparent(hinge, false)
	leaf.transform = Transform3D.IDENTITY
	var bounds := leaf.get_aabb()
	building.get_node(door).handle_position = Vector3(bounds.end.x - 0.06, 1.01, 0.0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(bounds.size.x - 0.02, bounds.size.y, 0.12)
	var solid: CollisionShape3D = hinge.get_node(^"StaticBody3D/CollisionShape3D")
	solid.shape = shape
	solid.position = Vector3(bounds.get_center().x, bounds.get_center().y, 0.0)
