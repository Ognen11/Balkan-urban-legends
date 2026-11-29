extends Area3D

const EYE := preload("res://Items/baba_roga_eye_model.tscn")
const DREKAVAC := "res://Drekavac.tscn"

var offering := false


func interaction_prompt(key_label: String) -> String:
	if offering:
		return "The hollow is opening…"
	if AdventureInventory.eye_offered:
		return "%s  Enter Drekavac" % key_label
	if AdventureInventory.find(&"baba_roga_eye") >= 0:
		return "%s  Drop Baba Roga's Eye into the hollow" % key_label
	return "The glowing hollow needs Baba Roga's Eye"


func interact(player: CharacterBody3D) -> void:
	if offering:
		return
	if AdventureInventory.eye_offered:
		_travel(player)
		return
	if AdventureInventory.find(&"baba_roga_eye") < 0:
		player.show_interaction_message("Bring Baba Roga's Eye to the glowing hollow.")
		return

	offering = true
	var eye := EYE.instantiate() as Node3D
	add_child(eye)
	eye.position = Vector3(0, 1.06, 0)
	eye.rotation = Vector3(-0.42, 0.3, 0)
	var fall := create_tween().set_parallel()
	fall.tween_property(eye, "position:y", 0.12, 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(eye, "rotation:x", -3.1, 0.78)
	fall.tween_property($BlueLight, "light_energy", 3.0, 0.78)
	await fall.finished
	eye.queue_free()
	offering = false
	$BlueLight.light_energy = 1.0
	if is_instance_valid(player):
		_travel(player)


func _travel(player: CharacterBody3D) -> void:
	var slot := AdventureInventory.find(&"baba_roga_eye")
	if not AdventureInventory.eye_offered and slot < 0:
		return
	if get_tree().change_scene_to_file(DREKAVAC) != OK:
		player.show_interaction_message("The hollow could not open.")
		return
	if not AdventureInventory.eye_offered:
		AdventureInventory.consume(slot)
		AdventureInventory.eye_offered = true
