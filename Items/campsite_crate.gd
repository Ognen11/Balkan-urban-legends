extends StaticBody3D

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
	var animation := create_tween()
	animation.tween_property(hinge, "rotation:z", -1.65, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await animation.finished
	opening = false
	opened = true
	lighter.set_available(true)


func party_state() -> Array:
	return [opened, lighter.collected]


func apply_party_state(state: Array) -> void:
	if state[0] and not opened:
		create_tween().tween_property(hinge, "rotation:z", -1.65, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	opened = state[0]
	lighter.set_available(opened)
	lighter._set_collected(state[1])
