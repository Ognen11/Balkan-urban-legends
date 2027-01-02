extends RefCounted
## The small sounds of hands and things. Made by tools/audio/make_interaction_sounds.py.

const FOLDER := "res://SFX/Interactions/%s.wav"
## Sounds with several takes, so the same one is never heard twice in a row.
const TAKES := {&"pocket": 3, &"raise": 2, &"gulp": 2}
## What the fingers of the hand meet. Anything else is soft.
const MATERIALS := {
	&"flashlight": &"metal", &"headlamp": &"metal", &"house_key": &"metal", &"lighter": &"metal", &"sledgehammer": &"metal",
	&"church_bell": &"metal", &"drekavac_cross": &"metal", &"battery": &"metal",
	&"rakija": &"glass", &"blinding_despair": &"glass", &"salt_jar": &"glass", &"drekavac_blood": &"glass",
	&"cake_note": &"paper", &"baba_roga_photo": &"paper", &"drekavac_world_map": &"paper", &"patient_list": &"paper",
	&"cigarette_box": &"paper",
}

static var _last := {}


static func clip(sound: StringName) -> AudioStream:
	var path := String(sound)
	if TAKES.has(sound):
		_last[sound] = (int(_last.get(sound, 0)) + 1) % int(TAKES[sound])
		path += "_%d" % (_last[sound] + 1)
	return load(FOLDER % path)


static func grab(item: StringName) -> StringName:
	return StringName("grab_%s" % MATERIALS.get(item, &"soft"))


## Plays it in the world: behind walls it is muffled, and rooms echo it (see world_audio.gd).
static func play(from: Node, sound: StringName, origin: Vector3, volume := -12.0, reach := 12.0) -> void:
	if from.is_inside_tree():
		from.get_tree().call_group(&"world_audio", &"play_at", clip(sound), origin, &"SFX", volume, reach, randf_range(0.95, 1.05))
