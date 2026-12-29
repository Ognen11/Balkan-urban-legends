extends Node3D

const MAP_ITEM := &"drekavac_world_map"
const CROSS_ITEM := &"drekavac_cross"

@onready var _player: CharacterBody3D = $"../CharacterBody3D"
@onready var _tracker := _player.get_node("HealthHUD/ObjectiveTracker")
@onready var _scream: AudioStreamPlayer3D = $CampScream
@onready var _entrance: Area3D = $CampBoundary
@onready var _map: Area3D = $EastHouseRuin/painted_wooden_cabinet_1k/WorldMap
@onready var _cross: Area3D = $"RuinedChurch/Altar stone/AltarCross"

var _objectives_started := false
var _camp_entered := false
var _map_found := false
var _cross_found := false


func _ready() -> void:
	add_to_group(&"shared_objectives")
	_carry_scream_to_spawn()
	_scream.finished.connect(_start_objectives)
	_entrance.body_entered.connect(_on_camp_entered)
	AdventureInventory.item_added.connect(_on_item_added)
	_map_found = _was_found(MAP_ITEM, _map)
	_cross_found = _was_found(CROSS_ITEM, _cross)
	await get_tree().create_timer(1.0, false).timeout
	_scream.play()
	await get_tree().create_timer(5.0, false).timeout
	_start_objectives()


## The camp scream opens the level, so it must reach the player wherever they start.
## The range follows the start point, so moving the player in the scene cannot silence it again.
func _carry_scream_to_spawn() -> void:
	var distance := _scream.global_position.distance_to(_player.global_position)
	_scream.max_distance = maxf(_scream.max_distance, distance * 2.5)
	_scream.unit_size = maxf(_scream.unit_size, distance * 0.5)
	# Louder the closer they are, up to very loud in the camp itself.
	_scream.max_db = 6.0
	# Only the distance counts, not where the player looks or what stands in between (world_audio.gd).
	_scream.panning_strength = 0.0
	_scream.set_meta(&"proximity_voice", true)


func _was_found(item: StringName, pickup: Area3D) -> bool:
	return AdventureInventory.find(item) >= 0 or AdventureInventory.collected.has(AdventureInventory.source_key(pickup))


func _start_objectives() -> void:
	if _objectives_started:
		return
	_objectives_started = true
	_update_objective()


func _on_camp_entered(body: Node3D) -> void:
	if body != _player or _camp_entered:
		return
	_camp_entered = true
	Party.share_progress("camp")
	_update_objective()


## A friend reached the camp, or picked up something every player was looking for.
func on_party_progress(camp_reached := false) -> void:
	_camp_entered = _camp_entered or camp_reached
	_map_found = _map_found or _map.collected
	_cross_found = _cross_found or _cross.collected
	if not get_tree().get_nodes_in_group(&"palace_quest").any(func(quest: Node): return quest.is_active()):
		_update_objective()


func _on_item_added(item: StringName) -> void:
	match item:
		MAP_ITEM:
			_map_found = true
		CROSS_ITEM:
			_cross_found = true
		_:
			return
	_update_objective()


func _update_objective() -> void:
	if not _objectives_started:
		return
	var ritual := get_tree().get_first_node_in_group(&"ritual_quest")
	if ritual and ritual.has_objective():
		ritual.refresh()
		return
	if not _camp_entered:
		_tracker.present("Investigate the camp")
	elif not _map_found:
		_tracker.present_checklist("Find the map")
	else:
		var cross_line := "[s]Find the cross[/s]" if _cross_found else "Find the cross"
		var palace_line := "\nSearch the abandoned palace beyond the village" if _cross_found else ""
		_tracker.present_checklist("[s]Find the map[/s]\n" + cross_line + palace_line)
