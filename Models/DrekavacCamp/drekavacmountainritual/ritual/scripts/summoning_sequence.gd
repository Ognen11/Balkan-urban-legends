extends Node
## The Last Cry. After the blood settles in the basin a low tone wakes in the stone, the wind
## drops away, and a distorted child's cry rolls out of the sanctuary and down into the forest.
## Then the creature on the other side of the river answers (BossEncounterManager takes over).

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const TONE := preload(ROOT + "audio/rt_blood_tone.wav")
const LAST_CRY := preload(ROOT + "audio/rt_last_cry.wav")

var _running := false


func play(altar: Node3D) -> void:
	if _running:
		return
	_running = true
	var tree := get_tree()
	var origin := altar.to_global(Vector3(0, 1.6, 0))
	RitualFX.play(self, TONE, origin, &"SFX", -2.0, 45.0)
	await tree.create_timer(2.6, false).timeout
	# a held breath: the wind drops for the cry
	tree.call_group(&"ritual_atmosphere", "duck_wind", -14.0, 9.0)
	await tree.create_timer(1.2, false).timeout
	# the cry carries far: heard across the valley, it seems to come from everywhere at once
	RitualFX.play(self, LAST_CRY, origin + Vector3.UP * 1.5, &"Voice/Monster", 4.0, 900.0)
	RitualFX.shake(self, 1.4, 0.006)
	var player := tree.get_first_node_in_group(&"player")
	if player and player.has_method("change_mental_health"):
		player.change_mental_health(-8.0)
	await tree.create_timer(7.5, false).timeout
	var manager := tree.get_first_node_in_group(&"ritual_manager")
	if manager:
		manager.on_last_cry_released()
	_running = false
