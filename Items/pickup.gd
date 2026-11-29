extends Area3D

@export var item_id: StringName = &"cigarette_box"
@export var display_name := "Cigarettes"
@export var pickup_message := ""
var collected := false


func _ready() -> void:
	if AdventureInventory.collected.has(AdventureInventory.source_key(self)):
		_set_collected(true)


func collect(player: CharacterBody3D) -> bool:
	if collected or not player.add_inventory_item(item_id, display_name, self):
		return false
	_set_collected(true)
	if not pickup_message.is_empty():
		player.show_interaction_message(pickup_message)
	return true


func respawn() -> void:
	_set_collected(false)


func _set_collected(value: bool) -> void:
	collected = value
	collision_layer = 0 if value else 128
	visible = not value
