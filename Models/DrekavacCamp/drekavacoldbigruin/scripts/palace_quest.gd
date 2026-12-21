extends Node3D
## Objective tracker flow for the palace ruins. Only drives the tracker while the player is
## inside the palace grounds (or still carrying the quest out), then hands it back to the camp.

@export var grounds_path: NodePath
@export var vault_zone_path: NodePath
@export var exit_zone_path: NodePath
@export var puzzle_path: NodePath

var _player: CharacterBody3D
var _tracker: Node
var _inside := false
var _finished := false

@onready var grounds: Area3D = get_node(grounds_path)
@onready var vault_zone: Area3D = get_node_or_null(vault_zone_path)
@onready var exit_zone: Area3D = get_node_or_null(exit_zone_path)
@onready var puzzle: Node = get_node_or_null(puzzle_path)


func _ready() -> void:
	add_to_group("palace_quest")
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if _player:
		_tracker = _player.get_node_or_null("HealthHUD/ObjectiveTracker")
	grounds.body_entered.connect(_on_grounds_entered)
	grounds.body_exited.connect(_on_grounds_exited)
	if vault_zone:
		vault_zone.body_entered.connect(func(body: Node) -> void:
			if body == _player:
				PalaceState.set_flag("entered_vault")
				refresh())
	AdventureInventory.item_added.connect(func(item: StringName) -> void:
		if item == PalaceState.BLOOD_ITEM:
			refresh())
	_finished = PalaceState.get_flag("left_with_blood")


## Whether the palace currently decides which objective is shown.
func is_active() -> bool:
	return _inside


func on_guardian_progress() -> void:
	refresh()


func on_guardians_solved() -> void:
	refresh()


func on_compartment_opened() -> void:
	refresh()


func on_readable_read(_readable: Node) -> void:
	refresh()


func _on_grounds_entered(body: Node) -> void:
	if body != _player:
		return
	_inside = true
	if _tracker:
		_tracker.set_aside()
	PalaceState.set_flag("visited")
	refresh()


func _on_grounds_exited(body: Node) -> void:
	if body != _player or not is_inside_tree() or _player.is_queued_for_deletion():
		return
	_inside = false
	if _has_blood() and not _finished:
		_finished = true
		PalaceState.set_flag("left_with_blood")
		if _tracker:
			_tracker.present("You escaped the palace with the Drekavac's blood.")
		await get_tree().create_timer(6.0, false).timeout
		if not is_inside_tree():
			return
	_hand_back()


func _hand_back() -> void:
	if _inside or not is_inside_tree():
		return
	if _tracker:
		_tracker.set_aside()
	var camp := get_tree().current_scene.get_node_or_null("Campside")
	if camp and camp.has_method("_update_objective"):
		camp._update_objective()
	elif _tracker:
		_tracker.present("")


func _has_blood() -> bool:
	# One vial is enough for the whole party.
	return AdventureInventory.find(PalaceState.BLOOD_ITEM) >= 0 or (Party.in_game() and PalaceState.get_flag("blood_taken"))


func refresh() -> void:
	if not _tracker or not _inside:
		return
	if _has_blood():
		_tracker.present("Leave the palace through the main gate")
		return
	if PalaceState.get_flag("compartment_open"):
		_tracker.present("Take the sealed vial")
		return
	if PalaceState.get_flag("guardians_solved"):
		if PalaceState.get_flag("read_final_note"):
			_tracker.present("Find the specimen marked with the broken circle", -1.0, "It is hidden where the dead cannot see.")
		elif PalaceState.get_flag("entered_vault"):
			_tracker.present("Search the storage chamber beneath the laboratory")
		else:
			_tracker.present("Find what opened beneath the laboratory")
		return
	if PalaceState.get_flag("read_journal"):
		var done: Array[StringName] = puzzle.pressed_symbols() if puzzle else []
		var lines := PackedStringArray()
		for entry in [[&"eye", "The Eye that witnesses"], [&"hand", "The Hand that takes"], [&"heart", "The Heart that remembers"]]:
			lines.append("[s]%s[/s]" % entry[1] if entry[0] in done else entry[1])
		_tracker.present_checklist("\n".join(lines))
		return
	_tracker.present("Explore the abandoned palace")
