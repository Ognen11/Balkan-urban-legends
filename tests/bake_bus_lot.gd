extends "res://Models/SerbianDancingLady/town_landmarks.gd"
## Editor helper: re-bakes ONLY Landmarks/BusStationLot.tscn from _build_bus_station(),
## leaving the other baked lots (and any hand edits in them) untouched. Run with:
##   godot --path . res://tests/bake_bus_lot.tscn
## The lot keeps the ground height of the currently baked scene.

const LOT_PATH := "res://Models/SerbianDancingLady/Landmarks/BusStationLot.tscn"
var _lot_y := 0.0


func _ground(_x: float, _z: float) -> float:
	return _lot_y


func _ready() -> void:
	var old: Node3D = load(LOT_PATH).instantiate()
	_lot_y = old.position.y
	old.free()
	_build_bus_station()
	var lot := get_node("BusStationLot")
	_own(lot, lot)
	var packed := PackedScene.new()
	var err := packed.pack(lot)
	if err == OK:
		err = ResourceSaver.save(packed, LOT_PATH)
	print("BAKED BusStationLot ", err)
	get_tree().quit()


func _own(node: Node, root: Node) -> void:
	for child in node.get_children():
		child.owner = root
		_own(child, root)
