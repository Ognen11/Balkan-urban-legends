extends Area3D
## One place at the Christmas table. The table decides; in co-op the leader's table does.

var seat := 0
@onready var table: Node3D = get_parent()


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"party_quest")


## Its candle, as the thing itself is only there once it is placed.
func glow_parts() -> Array:
	return [table.get_node("Candle%d" % seat)]


func interaction_prompt(key_label: String) -> String:
	return table.prompt(seat, key_label)


func interact(player: CharacterBody3D) -> void:
	table.use(seat, player)


func party_state() -> Array:
	return []  # the table sends everything


func apply_party_state(_state: Array) -> void:
	pass
