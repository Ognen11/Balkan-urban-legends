extends Area3D

@export var item_id: StringName = &"cigarette_box"
@export var display_name := "Cigarettes"
@export var pickup_message := ""
@export var available := true
@export var show_while_unavailable := false
var collected := false


func _ready() -> void:
	_set_collected(AdventureInventory.collected.has(AdventureInventory.source_key(self)))


func collect(player: CharacterBody3D) -> bool:
	if collected or not available or not player.add_inventory_item(item_id, display_name, self):
		return false
	_set_collected(true)
	if not pickup_message.is_empty():
		player.show_interaction_message(pickup_message)
	return true


func respawn() -> void:
	_set_collected(false)


func set_available(value: bool) -> void:
	available = value
	_set_collected(collected)


func _set_collected(value: bool) -> void:
	collected = value
	collision_layer = 128 if available and not collected else 0
	visible = not collected and (available or show_while_unavailable)
