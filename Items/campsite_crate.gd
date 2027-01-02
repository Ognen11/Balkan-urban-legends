extends StaticBody3D

const Sounds := preload("res://SFX/interaction_sounds.gd")

@onready var lighter = $Lighter
@onready var hinge: Node3D = $LidHinge
@onready var lid: Node3D = $CrateModel/wooden_crate_02_lid
var opened := false
var opening := false


func _ready() -> void:
	add_to_group(&"party_quest")
	lid.reparent(hinge, true)
	if lighter.collected:
		opened = true
		hinge.rotation.z = -1.65


func interaction_prompt(key_label: String) -> String:
	if opening:
		return "Opening the crate…"
	if not opened:
		return "%s  Open the wooden crate" % key_label
	if lighter.collected:
		return "The crate is empty."
	return "%s  Take the lighter" % key_label


func interact(player: CharacterBody3D) -> void:
	if opening:
		return
	if opened:
		if not lighter.collected and not lighter.collect(player):
			player.show_interaction_message("Make room for the lighter.")
		return
	opening = true
	await _throw_back_lid(player).finished
	opening = false
	opened = true
	lighter.set_available(true)


func party_state() -> Array:
	return [opened, lighter.collected]


func apply_party_state(state: Array) -> void:
	if state[0] and not opened:
		_throw_back_lid(null)
	opened = state[0]
	lighter.set_available(opened)
	lighter._set_collected(state[1])


func _throw_back_lid(player: CharacterBody3D) -> Tween:
	var wait := 0.0
	if player and not player.online_replica:
		var edge := Vector3(-0.52, -0.03, 0.0)
		wait = player.emotes.reach_for(hinge, edge, 0.24, player.emotes.REACH_TIME, player.emotes.PALM_UP)
		player.feel.lean_to(hinge.to_global(edge))
	var swing := create_tween()
	swing.tween_interval(maxf(wait, 0.01))
	swing.tween_callback(Sounds.play.bind(self, &"lid_open", global_position + Vector3.UP * 0.4, -10.0, 14.0))
	swing.tween_property(hinge, "rotation:z", -1.65, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	swing.tween_property(hinge, "rotation:z", -1.54, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	swing.tween_property(hinge, "rotation:z", -1.65, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return swing
