extends Node3D

const LATCH := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")
const Sounds := preload("res://SFX/interaction_sounds.gd")
## How a player works the door: crouching eases it, sprinting shoulders it. `time` is a share of open_time,
## `noise` is how far the monsters hear it, in metres.
const MANNERS := {
	&"": {time = 1.25, noise = 15.0, volume = -9.0, rebound = 0.035},
	&"ease": {time = 3.0, noise = 5.0, volume = -22.0, rebound = 0.0},
	&"shove": {time = 0.62, noise = 22.0, volume = -4.0, rebound = 0.11},
}

@export var open_angle_deg: float = 90.0
@export var open_time: float = 0.4
@export var interact_distance: float = 2.5
@export var locked: bool = false
@export var requires_headlamp := false
@export var unlock_item: StringName
@export var opening_clip: AudioStream
@export var closing_clip: AudioStream
@export var handle_position := Vector3(1.15, 1.01, -0.092)

@onready var pivot: Node3D = $Pivot
@onready var movement_sound := get_node_or_null("MovementSound") as AudioStreamPlayer3D

var is_open := false
var party_open_angle := 0.0
## The manner it last moved in, a key of MANNERS.
var party_manner: StringName
var _tween: Tween
var _closed_y: float
var _passing_witch: Node3D
var _player_reaching := false

func _ready() -> void:
	_closed_y = pivot.rotation.y
	set_physics_process(false)
	add_to_group("interactable_door")
	if locked and AdventureInventory.unlocked_doors.has(AdventureInventory.source_key(self)):
		locked = false
	if movement_sound:
		movement_sound.unit_size = 2.0
		movement_sound.max_distance = 16.0
		movement_sound.volume_db = -9.0
		movement_sound.bus = &"SFX"


func interaction_prompt(key_label: String) -> String:
	if locked:
		return "%s  Try the locked door" % key_label
	return "%s  %s the door" % [key_label, "Close" if is_open else "Open"]


func _on_flashlight_cutoff_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		body.flashlight.switch_off()


func interact(player: CharacterBody3D) -> void:
	if _player_reaching:
		return
	var unlocking := false
	if not _lets_in(player):
		return
	if locked:
		unlocking = true
		locked = false
		AdventureInventory.unlocked_doors[AdventureInventory.source_key(self)] = true
		player.show_interaction_message("You unlocked the door.")
	var manner: StringName = player.touch_manner()
	var contact := _contact(player)
	var away_angle := absf(open_angle_deg)
	if (pivot.to_local(player.camera.global_position).z - handle_position.z) * contact.x < 0.0:
		away_angle = -away_angle
	var reach_time := 0.0 if player.online_replica else _reach(player, contact, manner, unlocking)
	if player.online_replica:
		_play_handle(contact, manner, unlocking)
	if reach_time <= 0.0:
		_set_open(not is_open, true, false, away_angle, manner)
		return
	_player_reaching = true
	var was_open := is_open
	await get_tree().create_timer(reach_time, false).timeout
	_player_reaching = false
	if is_open == was_open:
		if not player.online_replica and manner == &"shove" and not is_open:
			player.feel.kick(Vector3(-1.6, 0.0, 1.4), Vector3(0.0, -1.5, -4.0))
			Controller.rumble(0.25, 0.4, 0.14)
		_set_open(not is_open, true, false, away_angle, manner)


## For a guest in co-op, whose press travels to the leader first: the hand goes out at once.
func feel(player: CharacterBody3D) -> void:
	if _lets_in(player) and not _player_reaching:
		_reach(player, _contact(player), player.touch_manner(), locked)


func _is_shut_to(player: CharacterBody3D) -> bool:
	return (requires_headlamp and not player.has_inventory_item(&"headlamp")
			or locked and (unlock_item == &"" or not player.has_inventory_item(unlock_item)))


## False when the door stays shut for this player, who then hears and sees why.
func _lets_in(player: CharacterBody3D) -> bool:
	if not _is_shut_to(player):
		return true
	if requires_headlamp and not player.has_inventory_item(&"headlamp"):
		player.show_interaction_message("Find the headlamp in the restaurant before entering the hospital.")
	else:
		player.show_interaction_message("The door will not open." if unlock_item == &"" else "The door is locked. You need the house key.")
	_rattle(player)
	return false


## Where the hand meets the door, on the player's side of it.
func _contact(player: CharacterBody3D) -> Vector3:
	var contact := handle_position
	contact.z += 0.066 if pivot.to_local(player.camera.global_position).z >= contact.z else -0.066
	return contact


func _reach(player: CharacterBody3D, contact: Vector3, manner: StringName, unlocking: bool) -> float:
	var swing: float = open_time * MANNERS[manner].time
	var reach_time: float = player.emotes.reach_for(pivot, contact, swing * 0.68, 0.07 if manner == &"shove" else 0.16)
	player.feel.lean_to(pivot.to_global(contact))
	_play_handle(contact, manner, unlocking)
	return reach_time + (0.42 if unlocking and reach_time > 0.0 else 0.0)


func _play_handle(contact: Vector3, manner: StringName, unlocking: bool) -> void:
	if unlocking:
		Sounds.play(self, &"unlock", pivot.to_global(contact), -9.0)
	elif not is_open and manner != &"shove":
		Sounds.play(self, &"handle", pivot.to_global(contact), -24.0 if manner == &"ease" else -15.0)


## Somebody tries it and it holds: the whole leaf jumps in its frame.
func _rattle(player: CharacterBody3D) -> void:
	if is_open or _player_reaching or (_tween and _tween.is_running()):
		return
	var contact := _contact(player)
	var wait := 0.05
	if not player.online_replica:
		wait = maxf(wait, player.emotes.reach_for(pivot, contact, 0.5))
		player.feel.lean_to(pivot.to_global(contact))
	_tween = create_tween()
	_tween.tween_interval(wait)
	_tween.tween_callback(func() -> void:
		Sounds.play(self, &"locked", pivot.to_global(contact), -10.0)
		get_tree().call_group("world_audio", "report_noise", global_position + Vector3.UP, 8.0)
		if not player.online_replica:
			player.feel.kick(Vector3(0.5, 0.0, -0.7), Vector3(0.0, 0.0, -0.8)))
	for swing: float in [1.0, -0.4, 0.8, -0.3, 0.6, 0.0]:
		_tween.tween_property(pivot, "rotation:y", _closed_y + deg_to_rad(swing), 0.07).set_trans(Tween.TRANS_SINE)


func toggle(report_to_enemy: bool = true, slam: bool = false) -> void:
	if locked and not is_open:
		return
	_set_open(not is_open, report_to_enemy, slam)


func open_for_baba_roga(witch: Node3D) -> bool:
	if is_open:
		return false
	_set_open(true, false)
	if locked:
		_passing_witch = witch
		set_physics_process(true)
	return true


func _physics_process(_delta: float) -> void:
	if not locked or not is_open:
		set_physics_process(false)
		_passing_witch = null
		return
	var threshold := to_global(Vector3(0.65, 0.0, 0.0))
	if is_instance_valid(_passing_witch) and _passing_witch.global_position.distance_squared_to(threshold) < 9.0:
		return
	for player: Node3D in get_tree().get_nodes_in_group("player"):
		if player.global_position.distance_squared_to(threshold) < 6.25:
			return
	_set_open(false, false)


func _set_open(value: bool, report_to_enemy: bool, slam := false, player_angle := 0.0, manner: StringName = &"") -> void:
	is_open = value
	party_open_angle = player_angle
	party_manner = manner
	var how: Dictionary = MANNERS.get(manner, MANNERS[&""])
	if report_to_enemy:
		get_tree().call_group("world_audio", "report_noise", global_position + Vector3.UP, how.noise)
	if movement_sound:
		movement_sound.stream = opening_clip if is_open else closing_clip
		movement_sound.volume_db = how.volume
		if movement_sound.stream and manner != &"shove":
			movement_sound.play()
	if manner != &"":
		Sounds.play(self, &"creak_slow" if manner == &"ease" else &"creak_quick", _middle(), -23.0 if manner == &"ease" else -11.0)
	if _tween:
		_tween.kill()
	var angle := open_angle_deg if is_zero_approx(player_angle) else player_angle
	var target := _closed_y + deg_to_rad(angle) if is_open else _closed_y
	_tween = create_tween()
	if slam:
		_tween.tween_property(pivot, "rotation:y", target, open_time * 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_callback(_play_latch.bind(true))
		return
	var from := pivot.rotation.y
	var move := _push if is_open else _pull_shut
	_tween.tween_method(func(weight: float) -> void: pivot.rotation.y = lerpf(from, target, move.call(weight)), 0.0, 1.0, open_time * float(how.time))
	if not is_open:
		_tween.tween_callback(_play_latch.bind(manner == &"shove"))
		if manner != &"ease":
			_tween.tween_callback(Sounds.play.bind(self, &"door_shut", _middle(), -5.0 if manner == &"shove" else -13.0))
	elif manner == &"shove":
		_tween.tween_callback(Sounds.play.bind(self, &"door_thrown", _middle(), -5.0, 20.0))
	# It comes off its stop, or off the frame, and settles.
	var rebound: float = how.rebound * (target - from) * (1.0 if is_open else 0.45)
	if not is_zero_approx(rebound):
		_tween.tween_property(pivot, "rotation:y", target - rebound, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_property(pivot, "rotation:y", target, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## A hand sets the weight of the door going, and it runs on by itself.
static func _push(weight: float) -> float:
	return (1.0 - pow(1.0 - weight, 2.4)) * smoothstep(0.0, 0.3, weight)


## It gathers speed and meets the frame while still moving.
static func _pull_shut(weight: float) -> float:
	return lerpf(smoothstep(0.0, 1.0, weight), weight * weight, 0.6)


func _middle() -> Vector3:
	return pivot.to_global(Vector3(handle_position.x * 0.5, 1.1, handle_position.z))


func _play_latch(slam: bool) -> void:
	var origin := movement_sound.global_position if movement_sound else global_position + Vector3.UP
	get_tree().call_group("world_audio", "play_at", LATCH, origin, &"SFX", -4.0 if slam else -14.0, 20.0 if slam else 12.0)
