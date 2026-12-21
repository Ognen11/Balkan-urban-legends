extends StaticBody3D
## The buried chest on the starting summit of the Baba Roga chapter. It holds the player's flashlight.
## In co-op every player already starts with a flashlight, so there the chest is open and empty.

@onready var lid: Node3D = $Lid
@onready var flashlight: Node3D = $Flashlight

var key: String
var opened := false


func _ready() -> void:
	add_to_group(&"party_quest")
	key = AdventureInventory.source_key(self)
	_refresh_contents()
	if not flashlight.visible:
		opened = true
		lid.rotation.x = 1.70


func interaction_prompt(key_label: String) -> String:
	return "%s  Open the buried chest" % key_label if flashlight.visible else "The chest is empty"


func interact(player: CharacterBody3D) -> void:
	if not flashlight.visible:
		return
	if not opened:
		opened = true
		create_tween().set_trans(Tween.TRANS_SINE).tween_property(lid, "rotation:x", 1.70, 0.48)
	if not player.add_inventory_item(&"flashlight", "Flashlight", null, key + "/flashlight"):
		return
	_refresh_contents()
	var button: String = player.control_key_label(&"flashlight_toggle", "F")
	player.show_interaction_message("Flashlight taken. Press %s to switch it on." % button)


func _refresh_contents() -> void:
	flashlight.visible = not Party.in_game() and not AdventureInventory.collected.has(key + "/flashlight")


func party_state() -> Array:
	return [opened, flashlight.visible]


func apply_party_state(state: Array) -> void:
	if state[0] and not opened:
		create_tween().set_trans(Tween.TRANS_SINE).tween_property(lid, "rotation:x", 1.70, 0.48)
	opened = state[0]
	flashlight.visible = state[-1]
