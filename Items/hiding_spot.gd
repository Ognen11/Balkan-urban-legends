extends StaticBody3D

const Sounds := preload("res://SFX/interaction_sounds.gd")
## How long the eyes take to get in. The player counts as hidden from the first moment.
const CLIMB_TIME := 0.72

@export var spot_name := "hiding spot"
@export var cover_swings: Array[Vector3] = []
@export var imported_lid: Node3D
@export var snap_to_terrain := false
@export var peek_distance := 0.44
@export var peek_rise := 0.08
@export var allows_photography := true
## The Dancing Lady comes for players in a car trunk, but not in a vehicle with this on.
@export var hides_from_dancing_lady := false

@onready var seats: Node3D = $Seats
@onready var exit_point: Marker3D = $Exit
@onready var covers: Node3D = $Covers
## Players of this game, and the seat each one is in. There is one seat for every player who fits.
var occupants: Dictionary = {}
## Friends hiding here in co-op: party member and the number of their seat. Their own games say so.
var friends: Dictionary = {}
var cover_tween: Tween


func _ready() -> void:
	add_to_group(&"hiding_spot")
	if imported_lid:
		imported_lid.reparent(covers.get_child(0), true)
	if snap_to_terrain:
		_snap_to_terrain.call_deferred()


func _snap_to_terrain() -> void:
	var level := get_tree().current_scene
	if level == null:
		return
	var terrain := level.get_node_or_null("Terrain3D") as Terrain3D
	if terrain:
		var height := terrain.data.get_height(global_position)
		if is_finite(height):
			global_position.y = height
			reset_physics_interpolation()


func get_player_count() -> int:
	return occupants.size() + friends.size()


func _free_seat() -> Marker3D:
	for seat: Marker3D in seats.get_children():
		if seat not in occupants.values() and seat.get_index() not in friends.values():
			return seat
	return null


func peek_offset() -> Vector3:
	return global_basis.z.normalized() * peek_distance + Vector3.UP * peek_rise


func interaction_prompt(key_label: String) -> String:
	if not _free_seat():
		return "The %s is occupied" % spot_name
	return "%s  Hide in the %s" % [key_label, spot_name]


func interact(player: CharacterBody3D) -> void:
	var seat := _free_seat()
	if not seat:
		player.show_interaction_message("The %s is occupied." % spot_name)
	elif player.enter_hiding_spot(self, seat):
		occupants[player] = seat
		_animate_cover()
		tell_friends(player)


func leave(player: CharacterBody3D) -> void:
	if not occupants.has(player):
		return
	if player.exit_hiding_spot(exit_point):
		release(player)
		_animate_cover()
	else:
		player.show_interaction_message("Something is blocking the way out.")


func release(player: CharacterBody3D) -> void:
	occupants.erase(player)
	tell_friends(player)


## Tells the rest of the party which seat this player is in, or that they are out (-1).
func tell_friends(player: CharacterBody3D) -> void:
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene and Party.in_game():
		var seat: Marker3D = occupants.get(player)
		Party.share_progress("hide", [str(scene.get_path_to(self)), seat.get_index() if seat else -1])


## A friend got into a seat here, or out (-1).
func seat_friend(member: int, seat_index: int) -> void:
	if seat_index not in range(-1, seats.get_child_count()) or friends.get(member, -1) == seat_index:
		return
	if seat_index == -1:
		friends.erase(member)
	else:
		friends[member] = seat_index
	_animate_cover()
	# Two players can take the same seat before their games hear of each other. The one who joined
	# the party first keeps it, so every game settles it the same way.
	if Party.members.find(member) < Party.members.find(Party.player_id()):
		for player: CharacterBody3D in occupants.keys():
			if occupants[player].get_index() == seat_index:
				_give_way(player)


func _give_way(player: CharacterBody3D) -> void:
	var seat := _free_seat()
	if seat:
		occupants[player] = seat
		player.global_position = seat.global_position
		player.global_rotation = Vector3(0.0, seat.global_rotation.y, 0.0)
		player.reset_physics_interpolation()
		tell_friends(player)
	elif player.exit_hiding_spot(exit_point):
		release(player)
		player.show_interaction_message("Someone else got into the %s first." % spot_name)


func forget_departed() -> void:
	for member: int in friends.keys():
		if not Party.members.has(member):
			seat_friend(member, -1)


## The cover opens, stays out of the way while somebody climbs past it, and falls back to where it rests.
func _animate_cover() -> void:
	if cover_tween:
		cover_tween.kill()
	var steel := is_in_group(&"city_vehicle") or spot_name == "trashcan"
	var heavy := cover_swings.any(func(swing: Vector3) -> bool: return not is_zero_approx(swing.x))
	var middle := global_position + Vector3.UP
	Sounds.play(self, &"metal_open" if steel else &"creak_quick", middle, -13.0, 15.0)
	Sounds.play(self, &"climb_in", middle, -12.0, 12.0)
	cover_tween = create_tween().set_parallel()
	for index in cover_swings.size():
		var hinge := covers.get_child(index)
		var resting_rotation := cover_swings[index] * 0.11 if get_player_count() > 0 else Vector3.ZERO
		cover_tween.tween_property(hinge, "rotation", cover_swings[index], 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# A lid drops, a cabinet door is drawn to.
		cover_tween.tween_property(hinge, "rotation", resting_rotation, 0.26).from(cover_swings[index]).set_delay(CLIMB_TIME - 0.26) \
				.set_trans(Tween.TRANS_QUAD if heavy else Tween.TRANS_SINE).set_ease(Tween.EASE_IN if heavy else Tween.EASE_IN_OUT)
		cover_tween.tween_property(hinge, "rotation", resting_rotation + cover_swings[index] * 0.035, 0.07).set_delay(CLIMB_TIME)
		cover_tween.tween_property(hinge, "rotation", resting_rotation, 0.12).from(resting_rotation + cover_swings[index] * 0.035).set_delay(CLIMB_TIME + 0.07)
	cover_tween.tween_callback(Sounds.play.bind(self, &"metal_shut" if steel else &"door_shut", middle, -15.0, 15.0)).set_delay(CLIMB_TIME - 0.01)
