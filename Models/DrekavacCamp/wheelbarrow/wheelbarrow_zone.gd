extends Area3D
## One of the two places on the wheelbarrow a player can take: the handles or the tub.

@export_enum("push", "ride") var role := "push"

@onready var barrow: Node3D = get_parent()


func interaction_prompt(key: String) -> String:
	return barrow.prompt_for(StringName(role), key)


func interact(player: CharacterBody3D) -> void:
	barrow.take(player, StringName(role))


## Lets the co-op leader accept "let go" without the player looking at the zone.
func is_used_by(player: CharacterBody3D) -> bool:
	return barrow.role_of(player) != &""


# The wheelbarrow itself shares its state. The zones only route the interaction.
func party_state() -> Array:
	return []


func apply_party_state(_state: Array) -> void:
	pass
