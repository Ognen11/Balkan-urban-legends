extends Node3D
## The snowed-in village. Built by Source/build_village.gd; run that again after changing the layout.
## Places where the Karakundzula cannot follow are Marker3Ds in the group "karakundzula_refuge",
## with the meta "kind" ("church" or "hearth") and "radius" in metres.

const TRUNK_RADIUS := 0.26

## Foot of every tree near a place the player can reach.
@export var trunks: PackedVector3Array
## The road, a point for every metre, from the forest up to the church.
@export var road: PackedVector3Array
@onready var _snowfall: GPUParticles3D = $Snowfall


func _ready() -> void:
	# One body holds all the trunks, instead of a node for each.
	var body := StaticBody3D.new()
	body.name = "Trunks"
	add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = TRUNK_RADIUS
	trunk.height = 5.0
	for foot in trunks:
		PhysicsServer3D.body_add_shape(body.get_rid(), trunk.get_rid(), Transform3D(Basis.IDENTITY, foot + Vector3.UP * 2.0))
	body.set_meta(&"shape", trunk)  # keeps the shape alive


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		_snowfall.global_position = camera.global_position + Vector3.UP * 3.0
