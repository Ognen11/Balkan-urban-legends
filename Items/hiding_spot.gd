extends StaticBody3D

@export var spot_name := "hiding spot"
@export var cover_swings: Array[Vector3] = []
@export var imported_lid: Node3D
@export var snap_to_terrain := false
@export var peek_distance := 0.44
@export var peek_rise := 0.08
@export var allows_photography := false

@onready var seats: Node3D = $Seats
@onready var exit_point: Marker3D = $Exit
@onready var covers: Node3D = $Covers
var occupants: Dictionary = {}
var cover_tween: Tween


func _ready() -> void:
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
	return occupants.size()


func peek_offset() -> Vector3:
	return global_basis.z.normalized() * peek_distance + Vector3.UP * peek_rise


func interaction_prompt(key_label: String) -> String:
	if get_player_count() >= seats.get_child_count():
		return "The %s is occupied" % spot_name
	return "%s  Hide in the %s" % [key_label, spot_name]


func interact(player: CharacterBody3D) -> void:
	if get_player_count() >= seats.get_child_count():
		player.show_interaction_message("The %s is occupied." % spot_name)
		return
	for seat: Marker3D in seats.get_children():
		if seat in occupants.values():
			continue
		if player.enter_hiding_spot(self, seat):
			occupants[player] = seat
			_animate_cover()
		return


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


func _animate_cover() -> void:
	if cover_tween:
		cover_tween.kill()
	cover_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for index in cover_swings.size():
		var hinge := covers.get_child(index)
		var resting_rotation := cover_swings[index] * 0.11 if get_player_count() > 0 else Vector3.ZERO
		cover_tween.tween_property(hinge, "rotation", cover_swings[index], 0.17)
		cover_tween.tween_property(hinge, "rotation", resting_rotation, 0.22).from(cover_swings[index]).set_delay(0.20)
