extends Node
## Orchestrates the final ritual in the Forgotten Sanctuary: cross -> Last Cry -> Eye, Hand, Heart ->
## binding circle -> binding and death of the Drekavac -> dawn. The individual pieces (altar, pillars,
## circle, boss encounter, cinematics) live in their own nodes and report back through signals.
## All progress is kept in RitualState (AdventureInventory.world_flags) so a death retry, which
## reloads the level from the last checkpoint, rebuilds the same state without duplicates.

signal cross_placed
signal blood_poured
signal pillar_progress_changed(count: int)
signal sequence_reset
signal circle_activated
signal creature_bound
signal ritual_completed

@export var altar_path: NodePath = ^"../../AltarRitual"
@export var pillar_paths: Array[NodePath] = [^"../../RitualPillars/EyePillar", ^"../../RitualPillars/HandPillar", ^"../../RitualPillars/HeartPillar"]
@export var circle_path: NodePath = ^"../../BindingCircle"
@export var boss_path: NodePath = ^"../BossEncounterManager"
@export var tracker_path: NodePath = ^"../QuestTriggers/QuestTracker"
@export var binding_sequence_path: NodePath = ^"../../Cinematics/BindingSequence"
@export var death_sequence_path: NodePath = ^"../../Cinematics/DeathSequence"
@export var ending_sequence_path: NodePath = ^"../../Cinematics/EndingSequence"
## Where a player who died during the encounter wakes up again (inside the sanctuary gate).
@export var respawn_marker_path: NodePath = ^"../../../../GameplayAnchors/RitualStartPoint"

const WRONG_ORDER := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wrong_order.wav")
const GROAN := preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_stone_groan.wav")

var player: CharacterBody3D
var level: Node
var creature: CharacterBody3D
var sanctuary: Node3D

@onready var channel: Node = $Channel
@onready var altar: Node3D = get_node(altar_path)
@onready var circle: Node3D = get_node(circle_path)
@onready var boss: Node = get_node(boss_path)
@onready var tracker: Node = get_node_or_null(tracker_path)
@onready var binding_sequence: Node = get_node_or_null(binding_sequence_path)
@onready var death_sequence: Node = get_node_or_null(death_sequence_path)
@onready var ending_sequence: Node = get_node_or_null(ending_sequence_path)
var pillars: Array[Node3D] = []
var _resetting := false


func _ready() -> void:
	add_to_group(&"ritual_manager")
	sanctuary = get_node("../../..") as Node3D
	for path in pillar_paths:
		pillars.append(get_node(path) as Node3D)
	AdventureInventory.item_added.connect(_on_item_added)
	_setup.call_deferred()


func _setup() -> void:
	level = get_tree().current_scene
	player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	creature = level.get_node_or_null("DrekavacCreature") as CharacterBody3D if level else null
	channel.player = player
	# remember items the player already carries (older checkpoints never set these flags)
	if RitualState.has_cross():
		RitualState.set_flag(RitualState.CROSS_COLLECTED)
	if RitualState.blood_taken():
		RitualState.set_flag(RitualState.BLOOD_COLLECTED)
	_restore()


func _on_item_added(item: StringName) -> void:
	if item == RitualState.CROSS_ITEM:
		RitualState.set_flag(RitualState.CROSS_COLLECTED)
	elif item == RitualState.BLOOD_ITEM:
		RitualState.set_flag(RitualState.BLOOD_COLLECTED)
	if tracker:
		tracker.refresh()


## Rebuild everything from the saved flags (fresh level load or death retry).
func _restore() -> void:
	if RitualState.get_flag(RitualState.TRAPPED) and not RitualState.defeated():
		# the binding cannot be undone; a reload during the last seconds counts as the kill
		RitualState.set_flag(RitualState.DEFEATED)
	var progress := RitualState.pillar_progress()
	for i in pillars.size():
		pillars[i].restore(i < progress)
	if RitualState.get_flag(RitualState.CIRCLE_ACTIVE) or RitualState.defeated():
		circle.restore_active(RitualState.defeated())
	if RitualState.defeated():
		if is_instance_valid(creature):
			creature.queue_free()
			creature = null
		altar.set_spent()
		for p in pillars:
			p.set_spent()
	elif RitualState.get_flag(RitualState.CROSS_PLACED) and is_instance_valid(player):
		_respawn_player_in_sanctuary()
	if RitualState.encounter_active():
		boss.resume_encounter()
	if tracker:
		tracker.refresh()


func _respawn_player_in_sanctuary() -> void:
	var marker := get_node_or_null(respawn_marker_path) as Node3D
	if not marker:
		return
	# only on a reload: the player spawns at the level start, far from the mountain
	if player.global_position.distance_to(marker.global_position) < 120.0:
		return
	var facing := (circle.global_position - marker.global_position)
	facing.y = 0.0
	player.global_position = marker.global_position + Vector3.UP * 0.1
	if facing.length() > 0.1:
		player.rotation.y = atan2(-facing.x, -facing.z)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	_settle_player(player.global_position)


## Terrain collision is streamed in around the camera: after moving the player far, hold them in
## place until there is ground under their feet (at most a few seconds).
func _settle_player(target: Vector3) -> void:
	for i in 240:
		if not is_inside_tree():
			return
		await get_tree().physics_frame
		if not is_instance_valid(player) or not player.is_inside_tree() or not is_inside_tree():
			return
		var q := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 1.5, target + Vector3.DOWN * 6.0, 1, [player.get_rid()])
		var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			player.global_position = hit.position + Vector3.UP * 0.05
			player.velocity = Vector3.ZERO
			return
		player.global_position = target
		player.velocity = Vector3.ZERO


# ---------------------------------------------------------------- altar
func on_cross_placed() -> void:
	RitualState.set_flag(RitualState.CROSS_PLACED)
	RitualState.save_progress()
	cross_placed.emit()
	if tracker:
		tracker.refresh()


func on_blood_poured() -> void:
	RitualState.set_flag(RitualState.BLOOD_POURED)
	RitualState.set_flag(RitualState.SUMMONED)
	RitualState.set_flag(RitualState.LURE_STAGE, 0)
	RitualState.save_progress()
	blood_poured.emit()
	if tracker:
		tracker.refresh()


func on_last_cry_released() -> void:
	boss.begin_lure()


# ---------------------------------------------------------------- pillars
## Pillars ask before they let the player push: guardians only wake while the creature is near.
func pillars_awake() -> bool:
	return RitualState.encounter_active() and boss.creature_has_arrived() and not RitualState.get_flag(RitualState.CIRCLE_ACTIVE)


func on_pillar_activated(pillar: Node3D) -> void:
	if _resetting:
		return
	var index := pillars.find(pillar)
	var progress := RitualState.pillar_progress()
	if index != progress:
		_reset_sequence(pillar)
		return
	progress += 1
	pillar.lock_in()
	RitualState.set_flag(RitualState.PILLARS, progress)
	RitualState.save_progress()
	pillar_progress_changed.emit(progress)
	boss.on_ritual_progress(progress)
	if tracker:
		tracker.refresh()
	if progress >= pillars.size():
		_activate_circle.call_deferred()


func _reset_sequence(wrong: Node3D) -> void:
	_resetting = true
	RitualState.set_flag(RitualState.PILLARS, 0)
	RitualState.save_progress()
	wrong.reject()
	RitualFX.play(self, WRONG_ORDER, circle.global_position + Vector3.UP * 2.0, &"SFX", 0.0, 60.0)
	RitualFX.play(self, GROAN, wrong.global_position + Vector3.UP * 2.0, &"SFX", -2.0, 50.0, 0.8)
	RitualFX.shake(self, 0.8, 0.018)
	await get_tree().create_timer(0.35, false).timeout
	for p in pillars:
		p.release()
		channel.reset(p)
	if is_instance_valid(player):
		player.show_interaction_message("The stones grind back out. The guardians were woken in the wrong order.")
	sequence_reset.emit()
	pillar_progress_changed.emit(0)
	boss.on_ritual_progress(0)
	if tracker:
		tracker.refresh()
	await get_tree().create_timer(1.2, false).timeout
	_resetting = false


func _activate_circle() -> void:
	RitualState.set_flag(RitualState.CIRCLE_ACTIVE)
	RitualState.save_progress()
	circle.activate()
	boss.on_circle_active()
	circle_activated.emit()
	if tracker:
		tracker.refresh()


# ---------------------------------------------------------------- binding and death
func on_creature_bound(bound: CharacterBody3D) -> void:
	RitualState.set_flag(RitualState.TRAPPED)
	RitualState.save_progress()
	creature_bound.emit()
	if tracker:
		tracker.refresh()
	channel.cancel()
	await binding_sequence.play(bound)
	await death_sequence.play(bound)
	_on_defeated()


func _on_defeated() -> void:
	RitualState.set_flag(RitualState.DEFEATED)
	RitualState.set_flag(RitualState.ENDING)
	creature = null
	altar.set_spent()
	for p in pillars:
		p.set_spent()
	circle.set_spent()
	RitualState.save_progress()
	ritual_completed.emit()
	if tracker:
		tracker.refresh()
	ending_sequence.play()
