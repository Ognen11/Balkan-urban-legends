extends Node3D
const Parts := preload("res://Models/Buildings/Hospital/PatientPieces/climb_parts.gd")


func _ready() -> void:
	add_child(Parts.part("Wheelchair"))
