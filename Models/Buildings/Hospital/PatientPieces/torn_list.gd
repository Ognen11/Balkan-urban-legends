extends Node3D
## The hospital's patient list, torn in four. In the hand it shows the pieces found so far; lying in the hospital it
## shows the one that would be found next, so the sheet always grows in order.
const MODEL := preload("res://Models/Buildings/Hospital/PatientPieces/Pieces.glb")
const PRINT := preload("res://Models/QuestItems/PatientList_PatientList_BaseColor.jpg")
const GRIPS := [Vector3(0.000, 0.0, -0.035), Vector3(0.100, 0.0, -0.010), Vector3(0.100, 0.0, -0.010), Vector3(0.100, 0.0, 0.100)]

@export var next_only := false
var _pieces: Array[MeshInstance3D] = []


func _ready() -> void:
	var paper := StandardMaterial3D.new()
	paper.resource_name = "Patient list paper"
	paper.albedo_texture = PRINT
	paper.roughness = 0.9
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	var model := MODEL.instantiate()
	add_child(model)
	for number in range(1, AdventureInventory.PATIENT_LIST_PIECES + 1):
		var piece: MeshInstance3D = model.find_child("Piece%d" % number, true, false)
		piece.set_surface_override_material(0, paper)
		_pieces.append(piece)
		if next_only:
			var middle := piece.get_aabb().get_center()
			piece.position -= Vector3(middle.x, 0.0, middle.z)
	AdventureInventory.item_added.connect(_refresh.unbind(1))
	_refresh()


## Where a hand holds the sheet: by the lower right corner of what is there of it so far.
func grip() -> Vector3:
	return GRIPS[clampi(AdventureInventory.patient_list_pieces(), 1, GRIPS.size()) - 1]


func _refresh() -> void:
	var found: int = AdventureInventory.patient_list_pieces()
	for index in _pieces.size():
		_pieces[index].visible = index == mini(found, _pieces.size() - 1) if next_only else index < maxi(found, 1)
