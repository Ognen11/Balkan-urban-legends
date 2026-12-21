extends Area3D

const LastLook := preload("res://Models/BabaRoga/last_look_cutscene.gd")

@onready var ritual_light: OmniLight3D = $BlueLight
@onready var whispers: AudioStreamPlayer3D = $RitualWhispers
@onready var recesses := $Offerings.get_children()
var opening := false


func _ready() -> void:
	add_to_group(&"party_exit")
	var clip := whispers.stream.duplicate() as AudioStreamMP3
	clip.loop = true
	whispers.stream = clip
	whispers.play()


func interaction_prompt(key_label: String) -> String:
	if opening:
		return "The hollow is opening…"
	var placed := _placed_count()
	if placed == recesses.size():
		return "%s  Enter the hollow" % key_label
	return "Place the offerings (%d / %d)" % [placed, recesses.size()]


func _placed_count() -> int:
	var placed := 0
	for recess in recesses:
		placed += int(recess.filled)
	return placed


func interact(player: CharacterBody3D) -> void:
	if opening:
		return
	if _placed_count() != recesses.size():
		player.show_interaction_message(interaction_prompt(""))
		return
	if Party.in_game():
		Party.exit_when_ready(self, player)
		return
	opening = true
	var normal_energy := ritual_light.light_energy
	var ritual := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	ritual.tween_property(ritual_light, "light_energy", 3.0, 0.65)
	await ritual.finished
	var relay := Party.Relay
	var destination: String = relay.CHAPTERS[relay.EXITS[relay.Chapter.BABA_ROGA]]
	if is_instance_valid(player) and player.health > 0:
		var cutscene := LastLook.new()
		cutscene.play(get_tree().current_scene)
		await cutscene.finished
		get_tree().paused = false
		if get_tree().change_scene_to_file(destination) == OK:
			return
		cutscene.cancel()
	opening = false
	ritual_light.light_energy = normal_energy
	if is_instance_valid(player) and player.health > 0:
		player.show_interaction_message("The hollow could not open.")
