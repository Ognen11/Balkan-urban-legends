extends StaticBody3D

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


func _animate_cover() -> void:
	if cover_tween:
		cover_tween.kill()
	cover_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for index in cover_swings.size():
		var hinge := covers.get_child(index)
		var resting_rotation := cover_swings[index] * 0.11 if get_player_count() > 0 else Vector3.ZERO
		cover_tween.tween_property(hinge, "rotation", cover_swings[index], 0.17)
		cover_tween.tween_property(hinge, "rotation", resting_rotation, 0.22).from(cover_swings[index]).set_delay(0.20)
