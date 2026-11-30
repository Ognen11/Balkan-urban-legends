extends StaticBody3D

@onready var lid: Node3D = $Lid
@onready var scroll: Node3D = $Scroll
@onready var flashlight: Node3D = $Flashlight

var key: String
var opened := false


func _ready() -> void:
	key = AdventureInventory.source_key(self)
	_refresh_contents()
	if not scroll.visible or not flashlight.visible:
		opened = true
		lid.rotation.x = 1.70


func interaction_prompt(key_label: String) -> String:
	return "%s  Open the buried chest" % key_label if scroll.visible or flashlight.visible else "The chest is empty"


func interact(player: CharacterBody3D) -> void:
	if not scroll.visible and not flashlight.visible:
		return
	if not opened:
		opened = true
		create_tween().set_trans(Tween.TRANS_SINE).tween_property(lid, "rotation:x", 1.70, 0.48)
	var found_light: bool = flashlight.visible and player.add_inventory_item(&"flashlight", "Flashlight", null, key + "/flashlight")
	var found_scroll: bool = scroll.visible and player.add_inventory_item(&"field_scroll", "Buried Scroll", null, key + "/scroll")
	_refresh_contents()
	if found_scroll:
		player.use_inventory_slot(AdventureInventory.find(&"field_scroll"))
	elif found_light:
		var button: String = player.control_key_label(&"flashlight_toggle", "F")
		var message := "Flashlight taken. Press %s to switch it on." % button
		if scroll.visible:
			message += " Make room for the scroll."
		player.show_interaction_message(message)
	else:
		player.show_interaction_message("Make room in your inventory to take the chest’s contents.")


func _refresh_contents() -> void:
	scroll.visible = not AdventureInventory.collected.has(key + "/scroll")
	flashlight.visible = not AdventureInventory.collected.has(key + "/flashlight")
