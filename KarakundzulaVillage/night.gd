extends Node3D
## The Karakundzula chapter: says what to do next, and ends the night once the Karakundzula has burned at the Christmas
## table and everyone still alive is together in front of the church or in it.

const CHURCH_REACH := 7.0
const INTO_CHURCH := Vector3(0, 0, -17)  # from the marker in front to the altar screen

var _over := false  # the monster is dead and the church is the way out
var _left := false
var _here := -1

@onready var player: CharacterBody3D = $Player
@onready var church: Marker3D = $ChurchExit
@onready var table: Node3D = get_tree().get_first_node_in_group(&"christmas_table")


func _ready() -> void:
	$KarakundzulaMonster.mounted.connect(_on_mounted)
	$KarakundzulaMonster.shaken_off.connect(_on_shaken_off)
	table.goal_changed.connect(_show_goal)
	table.finished.connect(_on_finished)
	_show_goal.call_deferred()


func _process(_delta: float) -> void:
	if not _over or _left:
		return
	var living := get_tree().get_nodes_in_group(&"player").filter(func(one: CharacterBody3D) -> bool: return one.health > 0)
	var here := living.filter(func(one: CharacterBody3D) -> bool:
		return Geometry3D.get_closest_point_to_segment(one.global_position, church.global_position, church.global_position + INTO_CHURCH).distance_to(one.global_position) < CHURCH_REACH).size()
	if here != _here:
		_here = here
		if living.size() > 1:
			player.set_objective_text("Meet at the church: %d/%d" % [here, living.size()], float(here) / living.size(), "Everyone has to be there")
	if living.is_empty() or here < living.size():
		return
	if not Party.in_game():
		_left = true
		if get_tree().change_scene_to_file(Party.Relay.CHAPTERS[Party.Relay.EXITS[Party.Relay.Chapter.KARAKUNDZULA]]) != OK:
			player.show_interaction_message("Could not load the town.")
	elif Party.is_leader():
		_left = true
		Party.next_chapter()


func _show_goal() -> void:
	if player.rider:
		return
	if _over:
		player.set_objective_text("Go to the church", -1.0, "It is over. Follow the road up")
		_here = -1  # with friends, the count takes its place
	else:
		player.set_objective_text.callv(table.goal())


func _on_finished() -> void:
	_over = true
	_show_goal()


func _on_mounted(carrier: CharacterBody3D) -> void:
	if carrier == player:
		player.set_objective_text("Shake it off your back", -1.0, "Reach a house with lit windows, or the church")


func _on_shaken_off(carrier: CharacterBody3D) -> void:
	if carrier == player:
		_show_goal()
