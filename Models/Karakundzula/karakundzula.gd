extends CharacterBody3D
## The Karakundzula hunts a player, jumps on their back and rides them. It blinds, slows and steers
## its carrier until they stagger into a refuge, which throws it off, or into an open grave, where it buries them alive.
##
## An open grave is a Marker3D in the group "open_grave", see karakundzula_burial.gd. It drags its carrier to the nearest
## one, and the less sanity they have left the harder it is to walk anywhere else.
##
## A refuge is a Marker3D in the group "karakundzula_refuge" with its reach in metres as meta "radius" (a church,
## a hearth). Hide it while it gives no safety, such as when the hearth is out.
##
## It follows footprints in the snow (KarakundzulaVillage/footprints.gd) until it sees who made them or they end.
##
## The Christmas table (group "christmas_table") is where it ends: with three candles lit it must sit there, and when the
## bell is on its plate it burns itself. karakundzula_table.gd shows that.
##
## In co-op the leader's game hunts and decides, see party_state(). Only the carrier sees and hears it while it rides.
## Their friends hear heavy breathing and find deeper footprints.

signal mounted(carrier: CharacterBody3D)
signal shaken_off(carrier: CharacterBody3D)

enum State { ROAM, HUNT, LEAP, MISSED, RIDE, SHAKEN, FLEE, TRACK, SIT, BURN, DEAD, BURY }

## Ground speeds the clips were made for, from tools/blender/karakundzula_clips.py.
const CLIP_SPEEDS := {&"Walk": 1.35, &"Run": 5.2}
## Where the Ride clip expects the player's eyes, in the model's own space.
const RIDE_EYE := Vector3(0.0, 1.505, 0.14)
const LEAP_TIME := 0.7
## How much deeper than usual the carrier's footprints are.
const CARRIED_WEIGHT := 1.8
## How close it must come to footprints to notice them, and the widest gap in a trail it can follow across.
const SNIFF_RANGE := 6.0
const TRAIL_GAP := 8.0
## How long it waits for a moment when nobody looks before it takes its seat anyway.
const SHY_TIME := 12.0
const SEAT_HEIGHT := 0.46
const Burial := preload("res://Models/Karakundzula/karakundzula_burial.gd")
## How much harder it steers a carrier with no sanity left than one with all of it.
const MAD_PULL := 1.9
const BodyWeight := preload("res://Models/body_weight.gd")
const SCREAM := preload("res://SFX/BabaRogaSFX/demonicscream.mp3")

@export_group("Hunting")
@export var walk_speed := 1.35
@export var run_speed := 5.2
@export var sight_range := 24.0
@export var roam_radius := 16.0
## How long it keeps coming after losing sight of its prey.
@export var memory := 6.0
## How fast it follows footprints: slower than a walk, so whoever keeps moving stays ahead.
@export var track_speed := 2.6
## Footprints older than this, in seconds, no longer interest it.
@export var trail_age := 60.0
@export var leap_range := 3.4
## A jump lands if the player is still this close to where it comes down.
@export var landing_reach := 1.3

@export_group("Riding")
## Share of walking speed left to the carrier.
@export_range(0.1, 1.0) var carried_speed := 0.55
## How hard it drags the carrier to the nearest open grave, in metres per second.
@export var drag_speed := 1.1
## How fast it wrenches the carrier's head that way, in radians per second.
@export var turn_speed := 0.75
## Sanity the carrier loses every second.
@export var sanity_drain := 2.0
## Time it leaves players alone after being thrown off.
@export var respite := 25.0

var state := State.ROAM
var prey: CharacterBody3D
var carrier: CharacterBody3D
var burial: Burial

var _state_time := 0.0
var _unseen_time := 0.0
var _respite_left := 0.0
var _look_left := 0.0
var _goal := Vector3.INF
var _home := Vector3.INF
## Ground the carrier walked over a moment ago: always a safe place to be thrown.
var _trail := Vector3.INF
## The footprint it is walking to, and the time of the last one it is done with.
var _print := {}
var _done_with := -1.0
var _ride_time := 0.0
var _table: Node3D
var _called_to_table := false
var _called_time := 0.0
## The way to the grave it drags its carrier to, and when to look for it again.
var _way := PackedVector3Array()
var _way_left := 0.0
var _yank_left := 0.0
var _yank_wait := 1.5
var _yank_side := 1.0

@onready var snow: SnowFootprints = get_tree().get_first_node_in_group(&"snow_footprints")
@onready var at_table: Node3D = $AtTable
@onready var model: Node3D = $Model
@onready var animation_player: AnimationPlayer = $Model.find_child("AnimationPlayer")
## Lets the carrier make out the claws over their eyes, even in the dark.
@onready var claw_light: OmniLight3D = $Model/ClawLight
@onready var navigation: NavigationAgent3D = $NavigationAgent3D
@onready var body_shape: CollisionShape3D = $CollisionShape3D
@onready var growl: AudioStreamPlayer3D = $Growl
@onready var whispers: AudioStreamPlayer = $Whispers
## The carrier, as their friends hear them.
@onready var breathing: AudioStreamPlayer3D = $Breathing


var _weight := BodyWeight.new()
var _followed_from := Vector3.ZERO
var _followed_pace := 0.0


func _ready() -> void:
	_home = global_position
	navigation.target_position = global_position  # it starts at the origin, where prey may stand
	for clip in [&"Idle", &"Walk", &"Run", &"Ride", &"Sit"]:
		animation_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for mesh: MeshInstance3D in model.find_children("KK_Fur*", "MeshInstance3D"):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	whispers.finished.connect(whispers.play)
	breathing.finished.connect(breathing.play)
	_play(&"Idle")
	at_table.died.connect(_on_died)
	_find_table.call_deferred()


func _find_table() -> void:
	_table = get_tree().get_first_node_in_group(&"christmas_table")
	if not _table or Party.in_game() and not Party.is_leader():  # a guest's follows the leader's
		return
	_table.wrong_place.connect(hear_call)
	_table.table_ready.connect(_on_table_ready)
	_table.candles_out.connect(_on_candles_out)
	_table.bell_placed.connect(_on_bell_placed)


func _physics_process(delta: float) -> void:
	_state_time += delta
	_respite_left = maxf(0.0, _respite_left - delta)
	if _called_to_table:
		_called_time += delta
		if _called_time > SHY_TIME or not _is_watched():
			_take_seat()
	match state:
		State.ROAM:
			_roam(delta)
		State.TRACK:
			_track(delta)
		State.HUNT:
			_hunt(delta)
		State.LEAP:
			_leap(delta)
		State.MISSED:
			_stand(delta)
			if _state_time > 0.8:
				_enter(State.HUNT)
		State.RIDE:
			_ride(delta)
		State.BURY:
			# Their own game can kill or disconnect them at any moment.
			if not is_instance_valid(carrier) or carrier.health <= 0:
				_end_burial()
		State.SHAKEN:
			_stand(delta)
			if _state_time > 1.5:
				_enter(State.FLEE)
		State.FLEE:
			_travel(_goal, run_speed, delta)
			if _state_time > 6.0 or navigation.is_navigation_finished():
				_home = global_position
				_enter(State.ROAM)


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0
	match next:
		State.ROAM:
			prey = null
			_goal = Vector3.INF
		State.HUNT:
			_unseen_time = 0.0
			growl.play()
		State.LEAP:
			_trail = global_position
			_play(&"Leap", 0.12)
		State.MISSED:
			_play(&"Idle", 0.3)
		State.SHAKEN:
			_play(&"Shaken", 0.1)
		State.FLEE:
			var away := (global_position - _nearest_refuge(global_position)).slide(Vector3.UP).normalized()
			_goal = _on_ground(global_position + away * 24.0)
		State.SIT:
			_play(&"Sit", 0.0)
			at_table.sit(_table)
		State.BURN:
			_play(&"Death", 0.4)
			at_table.burn(_table)


func _roam(delta: float) -> void:
	if _respite_left <= 0.0 and _search(delta):
		return
	if not _goal.is_finite():
		_stand(delta)
		_play(&"Idle", 0.4)
		if _state_time > 2.5:
			var offset := Vector2.from_angle(randf() * TAU) * randf_range(5.0, roam_radius)
			_goal = _on_ground(_home + Vector3(offset.x, 0.0, offset.y))
			_state_time = 0.0
		return
	_travel(_goal, walk_speed, delta)
	if _state_time > 0.3 and navigation.is_navigation_finished() or _state_time > 20.0:
		_goal = Vector3.INF
		_state_time = 0.0


## Looks around a few times a second. True once it has found a player or a fresh trail.
func _search(delta: float) -> bool:
	_look_left -= delta
	if _look_left > 0.0:
		return false
	_look_left = 0.2
	for player: CharacterBody3D in get_tree().get_nodes_in_group("player"):
		if _can_hunt(player) and _sees(player):
			prey = player
			_enter(State.HUNT)
			return true
	return state != State.TRACK and _pick_up_trail()


func _pick_up_trail() -> bool:
	if not snow:
		return false
	return _follow(snow.newest_near(global_position, SNIFF_RANGE, maxf(_done_with, snow.clock - trail_age)))


func _follow(made: Dictionary) -> bool:
	if made.is_empty() or _is_refuge(made.position):
		return false
	_print = made
	_goal = made.position
	_enter(State.TRACK)
	return true


func _track(delta: float) -> void:
	if _search(delta):
		return
	if (_goal - global_position).slide(Vector3.UP).length() < 1.0:
		var next := snow.next_after(_print, global_position)
		if next.is_empty() or next.time < snow.clock - trail_age or next.position.distance_to(_print.position) > TRAIL_GAP or not _follow(next):
			_lose_trail()
			return
	elif _state_time > 4.0:  # the prints lead where it cannot go
		_lose_trail()
		return
	_travel(_goal, track_speed, delta)


## It searches on from here, but goes home when the trail ends at a refuge, so it does not wait at the door.
func _lose_trail() -> void:
	_done_with = _print.time
	var next := snow.next_after(_print, global_position)
	if next.is_empty() or not _is_refuge(next.position):
		_home = global_position
	_enter(State.ROAM)


func _hunt(delta: float) -> void:
	if not is_instance_valid(prey) or not _can_hunt(prey):
		_enter(State.ROAM)
		return
	var sees := _sees(prey)
	_unseen_time = 0.0 if sees else _unseen_time + delta
	if sees or not _goal.is_finite():
		_goal = _feet(prey)
	if _unseen_time > memory:
		if not _pick_up_trail():
			_enter(State.ROAM)
		return
	if sees and global_position.distance_to(_feet(prey)) < leap_range:
		_enter(State.LEAP)
		return
	_travel(_goal, run_speed, delta)


## The first half of the jump follows the prey. After that it is committed, so a sprint to the side dodges it.
func _leap(delta: float) -> void:
	if is_instance_valid(prey) and _state_time < LEAP_TIME * 0.5:
		_goal = _feet(prey)
	var offset := (_goal - global_position).slide(Vector3.UP)
	_face(offset, delta)
	var pace := offset.length() / maxf(delta, LEAP_TIME - _state_time) if _state_time > LEAP_TIME * 0.3 else 0.0
	_slide(offset.normalized() * minf(pace, 9.0), delta)
	if _state_time < LEAP_TIME:
		return
	if (is_instance_valid(prey) and _can_hunt(prey) and _feet(prey).distance_to(global_position) < landing_reach
			and prey.begin_riding(self)):
		_mount(prey)
	else:
		_enter(State.MISSED)


func _mount(player: CharacterBody3D) -> void:
	_enter(State.RIDE)
	velocity = Vector3.ZERO
	body_shape.disabled = true
	animation_player.play(&"Leap", 0.05)
	animation_player.seek(LEAP_TIME * 0.55)
	animation_player.queue(&"Ride")
	_climb_on(player)


## What a ride looks and sounds like in this game: full on for its own player, only hints for a friend's.
func _climb_on(player: CharacterBody3D) -> void:
	carrier = player
	hide()
	mounted.emit(player)
	get_tree().call_group(&"snow_footprints", &"set_weight", player, CARRIED_WEIGHT)
	if player.online_replica:
		breathing.play()
		return
	_ride_time = 0.0
	_yank_left = 0.0
	_yank_wait = 1.5
	# On the camera, so its claws stay over the eyes wherever the carrier looks.
	model.reparent(player.camera, false)
	model.transform = Transform3D(Basis(Vector3.UP, PI), Basis(Vector3.UP, PI) * -RIDE_EYE)
	claw_light.show()
	whispers.play()
	get_tree().call_group("world_audio", "play_at", SCREAM, player.camera.global_position, &"Voice/Monster", -10.0, 20.0, 0.72)
	Controller.rumble(0.8, 0.8, 0.5)


## `at` is where it lands.
func _climb_off(at: Vector3) -> void:
	if is_instance_valid(carrier):  # not when a friend has left the game
		carrier.end_riding()
		get_tree().call_group(&"snow_footprints", &"set_weight", carrier, 1.0)
		shaken_off.emit(carrier)
	carrier = null
	claw_light.hide()
	whispers.stop()
	breathing.stop()
	if model.get_parent() != self:
		model.reparent(self, false)
		model.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	global_position = at
	reset_physics_interpolation()
	show()
	get_tree().call_group("world_audio", "play_at", SCREAM, at + Vector3.UP * 1.8, &"Voice/Monster", -4.0, 40.0, 0.62)


func _ride(_delta: float) -> void:
	# A friend's own game can hide, kill or disconnect them at any moment.
	if not is_instance_valid(carrier) or not carrier.can_be_captured() or _in_refuge(carrier):
		_shake_off()
		return
	var grave := _grave_under(_feet(carrier))
	if grave and carrier.begin_capture(self, false):
		_enter(State.BURY)
		_bury(carrier, grave)
		return
	global_position = _feet(carrier)
	if _trail.distance_to(global_position) > 3.0:
		_trail = _trail.move_toward(global_position, 0.6)


## Every game plays it, see karakundzula_burial.gd. What happens to the victim is up to the leader's.
func _bury(victim: CharacterBody3D, grave: Node3D) -> void:
	carrier = victim
	carrier.end_riding()
	get_tree().call_group(&"snow_footprints", &"set_weight", carrier, 1.0)
	whispers.stop()
	breathing.stop()
	hide()  # its model is with the burial
	global_position = grave.global_position
	reset_physics_interpolation()
	burial = Burial.new()
	get_tree().current_scene.add_child(burial)
	burial.play(carrier, self, grave)
	if is_physics_processing():
		burial.finished.connect(_on_buried)


func _on_buried() -> void:
	var victim := carrier
	victim.finish_capture("The Karakundzula buried you alive.")
	if Party.in_game():
		victim.end_capture()
		_end_burial()


func _end_burial() -> void:
	if is_instance_valid(burial):
		burial.stop()
	burial = null
	carrier = null
	show()
	if is_physics_processing():
		body_shape.disabled = false
		global_position = _on_ground(global_position)
		_home = global_position
		_respite_left = respite
		_enter(State.ROAM)


func _grave_under(feet: Vector3) -> Node3D:
	for grave: Node3D in get_tree().get_nodes_in_group(&"open_grave"):
		if Burial.is_inside(grave, feet):
			return grave
	return null


func _nearest_grave(from: Vector3) -> Node3D:
	var nearest: Node3D
	for grave: Node3D in get_tree().get_nodes_in_group(&"open_grave"):
		if not nearest or from.distance_squared_to(grave.global_position) < from.distance_squared_to(nearest.global_position):
			nearest = grave
	return nearest


func _shake_off() -> void:
	var player: CharacterBody3D = carrier if is_instance_valid(carrier) else null
	if player:
		rotation.y = _heading(_feet(player) - _trail)
	_climb_off(_trail)
	body_shape.disabled = false
	_respite_left = respite
	_enter(State.SHAKEN)


func _on_table_ready() -> void:
	if state == State.RIDE:
		_shake_off()
	_called_to_table = true
	_called_time = 0.0


func _take_seat() -> void:
	_called_to_table = false
	velocity = Vector3.ZERO
	body_shape.disabled = true
	global_transform = Transform3D(Basis(Vector3.UP, _table.seat.global_rotation.y), _table.seat.global_position + Vector3.DOWN * SEAT_HEIGHT)
	reset_physics_interpolation()
	_enter(State.SIT)


## In the dark it is gone from the chair, and hunts again from outside the house.
func _on_candles_out() -> void:
	_called_to_table = false
	if state != State.SIT:
		return
	get_tree().call_group("world_audio", "play_at", SCREAM, global_position + Vector3.UP * 1.4, &"Voice/Monster", -2.0, 50.0, 0.62)
	at_table.get_up()
	global_position = _on_ground(global_position - global_basis.z * 10.0)
	reset_physics_interpolation()
	body_shape.disabled = false
	_home = global_position
	_respite_left = 0.0
	_enter(State.ROAM)


func _on_bell_placed() -> void:
	if state != State.SIT:
		_take_seat()
	_enter(State.BURN)


func _on_died() -> void:
	if state == State.BURN and is_physics_processing():
		_enter(State.DEAD)
		_table.monster_burned()


## Whether anyone alive would see it leave where it is or appear on the chair.
func _is_watched() -> bool:
	return get_tree().get_nodes_in_group("player").any(func(player: CharacterBody3D) -> bool:
		if player.health <= 0:
			return false
		var ahead: Vector3 = -player.head.global_basis.z
		var to_seat: Vector3 = _table.seat.global_position - player.head.global_position
		var to_me: Vector3 = global_position + Vector3.UP - player.head.global_position
		return (to_seat.length() < 12.0 and ahead.dot(to_seat.normalized()) > 0.4
				or ahead.dot(to_me.normalized()) > 0.4 and _sees(player)))


## Sent by the leader with every position, so a lost packet mends itself: what it does, and whom it rides (0 is nobody).
func party_state() -> Array:
	if not is_instance_valid(carrier):
		return [state, 0]
	return [state, carrier.party_member_id if carrier.online_replica else Party.player_id()]


## Only in a guest's game. `player` is the one it rides, or null.
func apply_party_state(next: State, player: CharacterBody3D, at: Vector3) -> void:
	if next == State.HUNT and state != State.HUNT:
		growl.play()
	if next == State.BURY or state == State.BURY:
		if next == state:
			return
		if next == State.BURY:
			var grave := _nearest_grave(at)
			if player and grave:
				state = next
				_bury(player, grave)
			return
		_end_burial()
	if next != state:
		if State.SIT in [next, state]:  # it is there at once, it does not glide across the room
			global_position = at
			reset_physics_interpolation()
		match next:
			State.SIT:
				at_table.sit(_table)
			State.BURN:
				at_table.burn(_table)
			_:
				if state == State.SIT:
					at_table.get_up()
					get_tree().call_group("world_audio", "play_at", SCREAM, _table.seat.global_position + Vector3.UP, &"Voice/Monster", -2.0, 50.0, 0.62)
	state = next
	if not is_same(player, carrier):
		if state != State.RIDE or is_instance_valid(carrier):
			_climb_off(at)
		if player and player.begin_riding(self):
			_climb_on(player)


## Only in a guest's game, every frame: the legs keep up with the ground it really covers.
func follow_leader(delta: float) -> void:
	var covered := (global_position - _followed_from).slide(Vector3.UP).length() / maxf(delta, 0.001)
	_followed_from = global_position
	_followed_pace = lerpf(_followed_pace, minf(covered, 12.0), 1.0 - exp(-8.0 * delta))
	var clip := StringName(animation_player.current_animation)
	animation_player.speed_scale = clampf(_followed_pace / CLIP_SPEEDS[clip], 0.4, 1.4) if CLIP_SPEEDS.has(clip) else 1.0


## Called by the carrier every physics frame: turns the walk they asked for into the one they get.
func carry(wanted: Vector3, delta: float) -> Vector3:
	_ride_time += delta
	carrier.change_mental_health(-sanity_drain * delta)
	var away := _where_to(delta)
	# It leans the wrong way all the time, and every few seconds wrenches harder.
	_yank_left -= delta
	_yank_wait -= delta
	if _yank_wait <= 0.0:
		_yank_left = 1.0
		_yank_wait = randf_range(2.6, 4.4)
		_yank_side = 1.0 if randf() < 0.5 else -1.0
		Controller.rumble(0.3, 0.5, 0.3)
	var pull := 0.25 + (sin(PI * _yank_left) if _yank_left > 0.0 else 0.0)
	var hold := lerpf(MAD_PULL, 1.0, carrier.mental_health / 100.0)
	if not away.is_zero_approx():
		var turn := angle_difference(carrier.rotation.y, _heading(away))
		# Looking the opposite way, either way round is as good.
		var side := _yank_side if absf(turn) > 2.6 else signf(turn)
		carrier.rotate_y(side * minf(absf(turn), turn_speed * pull * hold * delta))
	# Its weight swings with every step.
	var effort := clampf(wanted.length() / carrier.walk_speed, 0.0, 1.0)
	var stagger := carrier.global_basis.x * sin(_ride_time * 2.3) * 0.7 * effort
	carrier.camera_sway.x = sin(_ride_time * 2.3) * 0.05 * effort + _yank_side * 0.05 * (pull - 0.25)
	return wanted * carried_speed + stagger + away * drag_speed * pull * hold


## The way it wants its carrier to go: to the nearest open grave, or away from safety where there are none.
func _where_to(delta: float) -> Vector3:
	var feet := _feet(carrier)
	var grave := _nearest_grave(feet)
	if not grave:
		var refuge := _nearest_refuge(carrier.global_position)
		return (carrier.global_position - refuge).slide(Vector3.UP).normalized() if refuge.is_finite() else Vector3.ZERO
	var offset := (grave.global_position - feet).slide(Vector3.UP)
	if offset.length() < 4.0:
		return offset.normalized()
	_way_left -= delta
	if _way_left <= 0.0:
		_way_left = 1.0
		_way = NavigationServer3D.map_get_path(navigation.get_navigation_map(), feet, grave.global_position, true)
	for i in range(1, _way.size()):
		var step := (_way[i] - feet).slide(Vector3.UP)
		if step.length() > 1.5:
			return step.normalized()
	return offset.normalized()


func hear_noise(origin: Vector3, radius: float) -> void:
	if state in [State.ROAM, State.TRACK] and _respite_left <= 0.0 and global_position.distance_to(origin) < radius:
		_enter(State.ROAM)
		if snow:
			_done_with = snow.clock  # the noise is more interesting than old prints
		_goal = _on_ground(origin)


func hear_voice(origin: Vector3, radius: float) -> void:
	hear_noise(origin, radius)


## Dialing gives a player's place away, however far off they are.
func hear_call(origin: Vector3) -> void:
	hear_noise(origin, INF)


func _can_hunt(player: CharacterBody3D) -> bool:
	return player.can_be_captured() and not _in_refuge(player)


func _in_refuge(player: CharacterBody3D) -> bool:
	return _is_refuge(_feet(player))


func _is_refuge(point: Vector3) -> bool:
	return get_tree().get_nodes_in_group("karakundzula_refuge").any(func(refuge: Marker3D) -> bool:
		return refuge.is_visible_in_tree() and refuge.global_position.distance_to(point) < refuge.get_meta("radius"))


## Vector3.INF when nowhere is safe.
func _nearest_refuge(from: Vector3) -> Vector3:
	var nearest := Vector3.INF
	for refuge: Marker3D in get_tree().get_nodes_in_group("karakundzula_refuge"):
		if refuge.is_visible_in_tree() and from.distance_squared_to(refuge.global_position) < from.distance_squared_to(nearest):
			nearest = refuge.global_position
	return nearest


func _sees(player: CharacterBody3D) -> bool:
	var eyes := global_position + Vector3.UP * 1.9
	var target: Vector3 = player.head.global_position
	if eyes.distance_to(target) > sight_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(eyes, target, 1, [get_rid(), player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _feet(player: CharacterBody3D) -> Vector3:
	return player.global_position + Vector3.DOWN


func _on_ground(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(navigation.get_navigation_map(), point)


func _travel(goal: Vector3, speed: float, delta: float) -> void:
	if navigation.target_position.distance_to(goal) > 0.3:
		navigation.target_position = goal
	var heading := (navigation.get_next_path_position() - global_position).slide(Vector3.UP)
	_weight.speed = velocity.slide(Vector3.UP).length()
	_weight.turn_limit = 6.5 if speed > 3.0 else 2.8
	_weight.turn_gain = 40.0 if speed > 3.0 else 14.0
	_weight.gain = 10.0 if speed > 3.0 else 4.0
	if heading.length() > 0.05:
		var wanted := _heading(heading)
		rotation.y = _weight.turn(rotation.y, wanted, delta)
		_slide(heading.normalized() * _weight.pace(speed, angle_difference(rotation.y, wanted), delta), delta)
	else:
		_slide(Vector3.ZERO, delta)
	var pace := get_real_velocity().slide(Vector3.UP).length()
	if pace < 0.15:
		_play(&"Idle", 0.3)
	else:
		var clip := &"Run" if speed > 3.0 else &"Walk"
		_play(clip, 0.25, clampf(pace / CLIP_SPEEDS[clip], 0.4, 1.4))


func _stand(delta: float) -> void:
	_slide(Vector3.ZERO, delta)


func _slide(wanted: Vector3, delta: float) -> void:
	var flat := velocity.slide(Vector3.UP).move_toward(wanted, 22.0 * delta)
	velocity = Vector3(flat.x, velocity.y - get_gravity().length() * delta if not is_on_floor() else 0.0, flat.z)
	move_and_slide()


func _face(heading: Vector3, delta: float) -> void:
	if heading.length_squared() > 0.001:
		rotation.y = rotate_toward(rotation.y, _heading(heading), 5.0 * delta)


func _heading(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


func _play(clip: StringName, blend := 0.2, speed := 1.0) -> void:
	if animation_player.current_animation != clip:
		animation_player.play(clip, blend)
	animation_player.speed_scale = speed
