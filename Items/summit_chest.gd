extends StaticBody3D
## The buried chest on the starting summit of the Baba Roga chapter. It holds the player's flashlight.
## In co-op every player already starts with a flashlight, so there the chest is open and empty.

const Sounds := preload("res://SFX/interaction_sounds.gd")
const LID_TIME := 0.62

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
	var wait := 0.0
	if not opened:
		opened = true
		wait = _throw_back_lid(player)
	if not player.add_inventory_item(&"flashlight", "Flashlight", null, key + "/flashlight"):
		return
	# It is the player's from here on. The hand comes for it once the lid is out of the way.
	player.take_in_hand(flashlight, &"flashlight", wait, 0.42)
	_refresh_contents()
	var button: String = player.control_key_label(&"flashlight_toggle", "F")
	player.show_interaction_message("Flashlight taken. Press %s to switch it on." % button)


func _refresh_contents() -> void:
	flashlight.visible = not Party.in_game() and not AdventureInventory.collected.has(key + "/flashlight")


func party_state() -> Array:
	return [opened, flashlight.visible]


func apply_party_state(state: Array) -> void:
	if state[0] and not opened:
		_throw_back_lid(null)
	opened = state[0]
	flashlight.visible = state[-1]


## Returns how long it takes until the chest stands open.
func _throw_back_lid(player: CharacterBody3D) -> float:
	var wait := 0.0
	if player:
		var edge := Vector3(0.0, -0.03, -0.83)
		wait = player.emotes.reach_for(lid, edge, LID_TIME * 0.5, player.emotes.REACH_TIME, player.emotes.PALM_UP)
		player.feel.lean_to(lid.to_global(edge))
	var swing := create_tween()
	swing.tween_interval(maxf(wait, 0.01))
	swing.tween_callback(Sounds.play.bind(self, &"lid_open", global_position + Vector3.UP * 0.5, -8.0, 16.0))
	# Heavy to get going, then it falls back by itself and bounces on its hinges.
	swing.tween_property(lid, "rotation:x", 1.70, LID_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if player:
		swing.tween_callback(player.feel.kick.bind(Vector3(-0.6, 0.0, 0.3), Vector3(0.0, -0.8, 0.0)))
	swing.tween_property(lid, "rotation:x", 1.60, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	swing.tween_property(lid, "rotation:x", 1.70, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return wait + LID_TIME
