extends Node3D

@export var hoist_seconds := 2.8
@onready var key = $HouseKey
@onready var rope: Node3D = $Rope
@onready var anchor: Marker3D = $RopeAnchor
@onready var top: Marker3D = $KeyPickupPoint
@onready var bottom: Vector3 = key.position
var progress := 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group(&"party_quest")
	_update_rope()


func glow_parts() -> Array:
	return [key, rope]


func interaction_prompt(key_label: String) -> String:
	if key.collected:
		return "The well rope is empty."
	if progress >= 1.0:
		return "%s  Take the house key" % key_label
	return "Hold %s  Haul up the well rope (%d%%)" % [key_label, floori(progress * 100.0)]


func hold_interact(delta: float) -> void:
	if key.collected or progress >= 1.0:
		return
	progress = minf(1.0, progress + delta / hoist_seconds)
	_update_key()


func _update_key() -> void:
	key.position = bottom.lerp(top.position, smoothstep(0.0, 1.0, progress))
	_update_rope()
	if progress >= 1.0:
		key.set_available(true)


func interact(player: CharacterBody3D) -> void:
	if progress >= 1.0 and not key.collected and not key.collect(player):
		player.show_interaction_message("Make room for the house key.")


func _update_rope() -> void:
	var end: Vector3 = key.position + Vector3.UP * 0.11
	rope.position = (anchor.position + end) * 0.5
	rope.scale.y = anchor.position.y - end.y


func party_state() -> Array:
	return [snappedf(progress, 0.025), key.collected]


func apply_party_state(state: Array) -> void:
	progress = state[0]
	key._set_collected(state[1])
	_update_key()
