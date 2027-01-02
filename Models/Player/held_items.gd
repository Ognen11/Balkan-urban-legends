extends RefCounted
## How the player holds each quest item. One table, so a grip can be re-tuned in one place.
##
## HOLDS are ways of holding, for the right arm, in view space (x right, y up, -z forward):
##   upper, forearm   where the two halves of the arm point
##   fingers, across  where the straight fingers point, and the way from little finger to index finger
##   bend, thumb      how far the joints of each finger close, knuckle first, in radians
##   tuck             turns the thumb: towards the palm (x) and across it (y), in radians
## ITEMS say which hold an item uses and how it sits in the hand:
##   grip   the point of the model that the hand holds, in metres, before scaling
##          (a model with a grip() of its own says it itself)
##   at     where that point goes, seen from the wrist: along the fingers, towards the index finger,
##          out of the back of the hand (so the palm is on the minus side)
##   turn   how the model is turned in view space, in degrees
##   Any value of the hold can be given again here, for this item only.
##   read   true for papers that open full screen with a click

const HOLDS := {
	&"fist": {
		"upper": Vector3(0.30, -0.30, -0.91), "forearm": Vector3(-0.28, 0.60, -0.75),
		"fingers": Vector3(-0.86, -0.08, -0.50), "across": Vector3(0.0, 1.0, 0.0),
		"bend": Vector3(0.98, 1.12, 0.82), "thumb": Vector3(0.15, 0.25, 0.45), "tuck": Vector2(0.15, 0.75),
	},
	&"around": {
		"upper": Vector3(0.30, -0.30, -0.91), "forearm": Vector3(-0.28, 0.55, -0.79),
		"fingers": Vector3(-0.80, -0.05, -0.60), "across": Vector3(0.0, 1.0, 0.0),
		"bend": Vector3(0.55, 0.78, 0.55), "thumb": Vector3(0.10, 0.20, 0.45), "tuck": Vector2(0.10, 0.25),
	},
	&"pinch": {
		"upper": Vector3(0.30, -0.30, -0.91), "forearm": Vector3(-0.20, 0.62, -0.76),
		"fingers": Vector3(-0.76, 0.56, -0.33), "across": Vector3(0.58, 0.80, 0.05),
		"bend": Vector3(-0.10, -0.22, -0.16), "thumb": Vector3(0.10, -0.05, -0.15), "tuck": Vector2(0.55, 0.70),
	},
	&"palm": {
		"upper": Vector3(0.28, -0.42, -0.86), "forearm": Vector3(-0.25, 0.45, -0.86),
		"fingers": Vector3(-0.45, 0.20, -0.87), "across": Vector3(0.88, 0.05, -0.45),
		"bend": Vector3(0.40, 0.50, 0.40), "thumb": Vector3(0.10, 0.10, 0.20), "tuck": Vector2(0.0, 0.0),
	},
}
## Where the arm that holds the bottle goes while drinking.
const SIP := {
	"forearm": Vector3(-0.42, 0.88, 0.22),
	"fingers": Vector3(-0.86, 0.51, 0.01),
	"across": Vector3(0.0, -0.17, 0.98),
}
const ITEMS := {
	&"salt_jar": {"model": "res://Models/BabaRoga/Props/SaltJar.glb", "scale": 0.6, "hold": &"palm", "grip": Vector3(0, 0, 0), "at": Vector3(0.085, 0.0, -0.025), "turn": Vector3(0, 0, 0)},
	&"lighter": {"model": "res://Models/QuestItems/Lighter.glb", "hold": &"fist", "forearm": Vector3(-0.30, 0.72, -0.63), "grip": Vector3(0, 0.010, 0), "at": Vector3(0.095, 0.032, -0.037), "turn": Vector3(0, 180, 0)},
	&"cake_note": {"model": "res://Models/QuestItems/BirthdayCard.glb", "hold": &"pinch", "grip": Vector3(0.082, -0.018, 0), "at": Vector3(0.105, 0.015, -0.030), "turn": Vector3(0, 0, 0), "read": true},
	&"baba_roga_photo": {"model": "res://Models/QuestItems/PhotoPrint.glb", "hold": &"pinch", "grip": Vector3(0.040, -0.014, 0), "at": Vector3(0.105, 0.015, -0.030), "turn": Vector3(0, 0, 0), "read": true},
	&"house_key": {"model": "res://Models/QuestItems/HouseKey.glb", "hold": &"fist", "grip": Vector3(0, -0.045, 0), "at": Vector3(0.09, 0.0, -0.03), "turn": Vector3(0, 0, 0)},
	&"baba_roga_eye": {"model": "res://Items/baba_roga_eye_model.tscn", "scale": 0.36, "hold": &"palm", "grip": Vector3(0, 0, 0), "at": Vector3(0.09, 0.0, -0.070), "turn": Vector3(0, 0, 0)},
	&"drekavac_blood": {"model": "res://Models/DrekavacCamp/drekavacoldbigruin/quest_items/drekavac_blood_vial.tscn", "part": "Model", "hold": &"around", "grip": Vector3(0, 0.045, 0), "at": Vector3(0.082, 0.0, -0.063), "turn": Vector3(0, 0, 0)},
	&"drekavac_world_map": {"model": "res://Models/QuestItems/WorldMap.glb", "scale": 0.62, "hold": &"pinch", "forearm": Vector3(-0.14, 0.46, -0.88), "fingers": Vector3(-0.72, 0.46, -0.56), "grip": Vector3(0.150, -0.135, 0), "at": Vector3(0.105, 0.015, -0.036), "turn": Vector3(-18, 0, 0), "read": true},
	&"patient_list": {"model": "res://Models/Buildings/Hospital/PatientPieces/torn_list.tscn", "hold": &"pinch", "forearm": Vector3(-0.14, 0.46, -0.88), "fingers": Vector3(-0.72, 0.46, -0.56), "grip": Vector3(0.100, 0.0, 0.10), "at": Vector3(0.105, 0.015, -0.032), "turn": Vector3(68, 0, 0)},
	&"family_pipe": {"model": "res://KarakundzulaVillage/Items/family_pipe.tscn", "hold": &"fist", "grip": Vector3(0.03, 0.036, 0), "at": Vector3(0.09, 0.015, -0.03), "turn": Vector3(0, 35, 12)},
	&"red_scarf": {"model": "res://KarakundzulaVillage/Items/red_scarf.tscn", "scale": 0.8, "hold": &"palm", "grip": Vector3(0, 0, 0), "at": Vector3(0.085, 0.0, -0.035), "turn": Vector3(0, 25, 0)},
	&"wooden_horse": {"model": "res://KarakundzulaVillage/Items/wooden_horse.tscn", "scale": 0.8, "hold": &"palm", "grip": Vector3(0, 0, 0), "at": Vector3(0.085, 0.0, -0.052), "turn": Vector3(0, 200, 0), "bend": Vector3(0.28, 0.30, 0.20), "thumb": Vector3(-0.15, -0.10, 0.0)},
	&"church_bell": {"model": "res://KarakundzulaVillage/Items/church_bell.tscn", "hold": &"fist", "grip": Vector3(0, 0.125, 0), "at": Vector3(0.09, 0.0, -0.03), "turn": Vector3(0, 0, 0)},
	&"rakija": {"model": "res://Models/QuestItems/RakijaBottle.glb", "hold": &"fist", "forearm": Vector3(-0.30, 0.80, -0.52), "grip": Vector3(0, 0.285, 0), "at": Vector3(0.09, 0.0, -0.03), "turn": Vector3(0, 0, 0)},
}

static var _scenes := {}


static func can_hold(item: StringName) -> bool:
	return ITEMS.has(item)


## Papers that open full screen with a click while they are in the hand.
static func can_read(item: StringName) -> bool:
	return ITEMS.has(item) and ITEMS[item].get("read", false)


## The model alone, without the pickup around it, ready to be put in a hand. `picture` goes on the photo print.
static func create(item: StringName, picture: Texture2D = null) -> Node3D:
	var entry: Dictionary = ITEMS[item]
	if not _scenes.has(item):
		_scenes[item] = load(entry.model)
	var model: Node3D = _scenes[item].instantiate()
	if entry.has("part"):
		var part: Node3D = model.get_node(entry.part)
		model.remove_child(part)
		model.free()
		part.owner = null
		model = part
	model.scale *= entry.get("scale", 1.0)
	for mesh: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if item == &"baba_roga_photo":
		show_picture(model.find_child("Image", true, false), picture)
	return model


## Puts the picture the player took on the photo print, keeping its shape. `glow` keeps a dark
## photo of a dark night readable.
static func show_picture(paper: MeshInstance3D, picture: Texture2D, glow := 0.25) -> void:
	paper.visible = picture != null
	if not picture:
		return
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = picture
	ink.roughness = 0.4
	ink.emission_enabled = true
	ink.emission_texture = picture
	ink.emission_energy_multiplier = glow
	paper.material_override = ink
	var room := paper.mesh.get_aabb().size
	var shape := picture.get_size()
	var fit := minf(room.x / shape.x, room.y / shape.y)
	paper.scale = Vector3(shape.x * fit / room.x, shape.y * fit / room.y, 1.0)
