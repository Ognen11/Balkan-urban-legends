extends Node3D
## The Karakundzula chapter: tells the player where to go while the Karakundzula hunts them.

@onready var player: CharacterBody3D = $Player


func _ready() -> void:
	$KarakundzulaMonster.mounted.connect(_on_mounted)
	$KarakundzulaMonster.shaken_off.connect(_on_shaken_off)
	_show_goal.call_deferred()


func _show_goal() -> void:
	player.set_objective_text("Follow the road up to the church")


func _on_mounted(carrier: CharacterBody3D) -> void:
	if carrier == player:
		player.set_objective_text("Shake it off your back", -1.0, "Reach a house with lit windows, or the church")


func _on_shaken_off(carrier: CharacterBody3D) -> void:
	if carrier == player:
		_show_goal()
