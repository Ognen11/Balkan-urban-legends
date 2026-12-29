extends Node
## Places the story notes that belong to the final chapter at anchors that already exist in the
## level: the torn parish page beside the village cross, and the hermit's notes on the mountain
## (HermitShelter/Interactables markers were left for them). Created at runtime so the shared
## village and shelter scenes stay untouched; the texts live here so they are easy to edit.

const READABLE := preload("res://Models/DrekavacCamp/drekavacmountainritual/ritual/scripts/ritual_readable.gd")
const NOTE_MESH := preload("res://Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_NoteB.res")

const PARISH_TEXT := "The old cross on our altar was not made for this church. My grandfather said the first villagers carried it down from the sanctuary on the mountain, when the forest closed over the old road.\n\nOn its back are three small signs: an eye, a hand and a heart. The same signs are cut into a stone up there, he said, and the cross was made to fit that stone the way a key fits its lock.\n\nIt holds the creature back for a breath, no longer. It was never meant to keep it away. It was meant to finish it."
const SYMBOLS_TEXT := "Three pillars stand around the circle. The old people called them guardians.\n\nThe Eye, that it may witness. The Hand, that it may take. The Heart, that it may remember.\n\nThey wake in that order and in no other. And they do not wake at all unless the creature is near enough to be seen. A guardian cannot hold what it has not witnessed."
const ALTAR_TEXT := "The altar has a basin cut like a shallow eye, and channels that run from it towards the circle. Above the basin, a recess shaped like a small cross. Without the cross the stone is only stone.\n\nA man from the palace climbed up here twice, a sealed vial in his coat. He measured the basin and wept. He said the blood still remembers how the creature died.\n\nI did not see him a third time."
const CREATURE_TEXT := "It does not swim. It crosses the river on the fallen log, as a man would, or it does not cross at all.\n\nIt answers its own kind. When one of them dies, the others come to the place where it screamed its last. The people who built the sanctuary knew this. They called it the Last Cry, and they built a trap around it."

@export var church_altar_path := "Campside/RuinedChurch/Altar stone"
@export var shelter_markers_path: NodePath = ^"../../../../../HermitShelter/Interactables"


func _ready() -> void:
	_spawn.call_deferred()


func _spawn() -> void:
	var level := get_tree().current_scene
	var altar := level.get_node_or_null(church_altar_path) as Node3D if level else null
	if altar:
		_note(altar, "ParishPage", "A Torn Page from the Parish Book", PARISH_TEXT, "the torn page",
			Transform3D(Basis(Vector3.UP, 0.35), Vector3(-0.3, 0.934, 0.02)), true, Vector3(0.3, 0.06, 0.34), "cross_lore_read")
	var shelter := get_node_or_null(shelter_markers_path)
	if shelter:
		var entries := {
			"ReadSymbolsNote": ["The Hermit's Notes: the Guardians", SYMBOLS_TEXT, Vector3(0.32, 0.1, 0.36)],
			"ReadAltarNote": ["The Hermit's Notes: the Altar", ALTAR_TEXT, Vector3(0.32, 0.1, 0.36)],
			"ReadCreatureNote": ["The Hermit's Notes: What It Is", CREATURE_TEXT, Vector3(0.4, 0.45, 0.22)],
		}
		for marker_name: String in entries:
			var marker := shelter.get_node_or_null(marker_name) as Node3D
			if marker:
				var e: Array = entries[marker_name]
				_note(marker, marker_name + "Readable", e[0], e[1], "the notes", Transform3D.IDENTITY, false, e[2], "")


func _note(parent: Node3D, node_name: String, title: String, text: String, object_name: String, xform: Transform3D, with_mesh: bool, size: Vector3, flag: String) -> void:
	if parent.has_node(node_name):
		return
	var body := StaticBody3D.new()
	body.set_script(READABLE)
	body.name = node_name
	body.set("title", title)
	body.set("text", text)
	body.set("object_name", object_name)
	body.set("ritual_flag", flag)
	body.transform = xform
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if with_mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = NOTE_MESH
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
	parent.add_child(body)
