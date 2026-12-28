extends "res://Items/pickup.gd"
## One of the four torn pieces of the hospital's patient list. They stack into one sheet in the bag.

## What the phone says while this is the next piece to look for.
@export_multiline var hint := ""


func _ready() -> void:
	super()
	add_to_group(&"patient_piece")
