extends Node3D

const Sounds := preload("res://SFX/interaction_sounds.gd")
## The rope comes up in this many pulls, one hand over the other.
const PULLS := 7
## Where the hand takes the rope, a bit above the key's last stop.
const GRIP_HEIGHT := 1.5

@export var hoist_seconds := 2.8
@onready var key = $HouseKey
@onready var rope: Node3D = $Rope
@onready var anchor: Marker3D = $RopeAnchor
@onready var top: Marker3D = $KeyPickupPoint
@onready var bottom: Vector3 = key.position
var progress := 0.0
var _heard_pull := 0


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


## Each pull starts hard and runs out, so the key rises in heaves. Everyone hears them.
func _pulled(amount: float) -> float:
	var pull := amount * PULLS
	return (floorf(pull) + 1.0 - pow(1.0 - fposmod(pull, 1.0), 2.2)) / PULLS if amount < 1.0 else 1.0


func _update_key() -> void:
	key.position = bottom.lerp(top.position, _pulled(progress))
	_update_rope()
	var pull := floori(progress * PULLS + 0.999)
	if pull != _heard_pull:
		_heard_pull = pull
		Sounds.play(self, &"rope", anchor.global_position, -11.0, 15.0)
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


## Seconds between two pulls, 0 when there is nothing left to haul.
func hold_beat() -> float:
	return 0.0 if key.collected or progress >= 1.0 else hoist_seconds / PULLS


## The hand takes the rope, goes up with it and reaches down again for the next pull.
func take_hold(player: CharacterBody3D) -> void:
	var contact := Vector3(0.0, (GRIP_HEIGHT - key.position.y) / key.scale.y, 0.0)
	player.emotes.reach_for(key, contact, hold_beat() - 0.14, 0.10, player.emotes.PALM_ACROSS)
