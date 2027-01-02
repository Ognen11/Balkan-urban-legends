extends Node
## What the player's hands and body do to the view: small pushes when something is grabbed, shoved or hit,
## the head going back to drink, and the move into and out of a hiding spot.
## It is added on top of whatever the player script did with the camera this tick and taken off again
## before the next one, so nothing else has to know about it.

const STIFFNESS := 150.0
const DAMPING := 19.0
const MOST_TURN := 0.14
const MOST_SHIFT := 0.09
## How far the upper body bends toward something the arm does not reach, in metres, and how fast (1/s).
const MOST_LEAN := 0.84
const LEAN_PACE := 17.0
## The eyes stay this far from whatever is in the way.
const LEAN_CLEARANCE := 0.35

var player: CharacterBody3D
var camera: Camera3D
var _turn := Vector3.ZERO
var _turn_speed := Vector3.ZERO
var _shift := Vector3.ZERO
var _shift_speed := Vector3.ZERO
var _tilt := 0.0
var _tilt_target := 0.0
var _tilt_pace := 5.0
var _glide_from := Transform3D.IDENTITY
var _glide_time := 0.0
var _glide_length := 0.0
var _glide_dip := 0.0
var _glide_began := false
var _body_shown := true
## Where the upper body is bent to, in world directions, and where it goes while a hand asks for it.
var _lean := Vector3.ZERO
var _lean_speed := Vector3.ZERO
var _lean_goal := Vector3.ZERO
var _lean_left := 0.0
var _natural := Transform3D.IDENTITY
var _applied := Transform3D.IDENTITY
var _is_applied := false


func setup(for_player: CharacterBody3D) -> void:
	player = for_player
	camera = player.camera
	process_physics_priority = 50
	get_tree().physics_frame.connect(_take_off)


## A push that springs back. `turn` is in degrees (up, left, roll) and `shift` in centimetres, both roughly
## how far it goes at most.
func kick(turn: Vector3, shift := Vector3.ZERO) -> void:
	if not player.get_meta(&"camera_shake", true):
		return
	_turn_speed += turn * deg_to_rad(33.0)
	_shift_speed += shift * 0.33


## The body follows the hand a little way toward `point`.
func lean_to(point: Vector3, centimetres := 2.5) -> void:
	var way := camera.global_basis.inverse() * camera.global_position.direction_to(point)
	kick(Vector3(way.y * 1.2, -way.x * 1.2, -way.x * 0.6), way * centimetres)


## Bends the body so that a hand `reach` metres from `shoulder` (in view space) gets to `point`. Has to be
## asked for again every frame; without that the body straightens up by itself.
func lean_within(point: Vector3, shoulder: Vector3, reach: float, most := MOST_LEAN) -> void:
	_lean_goal = _lean_to_reach(point, shoulder, reach, most)
	_lean_left = 0.1


## How much longer a hand needs to `point` because of the way the body has to bend first.
func lean_time(point: Vector3, shoulder: Vector3, reach: float, most := MOST_LEAN) -> float:
	return (_lean_to_reach(point, shoulder, reach, most) - _lean).length() * 0.32


func _lean_to_reach(point: Vector3, shoulder: Vector3, reach: float, most: float) -> Vector3:
	var eyes := camera.global_transform
	eyes.origin -= _lean if _is_applied else Vector3.ZERO
	var from := point - eyes * shoulder
	if from.length() <= reach:
		return Vector3.ZERO
	var way := eyes.origin.direction_to(point)
	# The shoulder moves along `way` until the arm is just long enough, or passes as near as it can.
	var nearest := from.dot(way)
	var gap := nearest - sqrt(maxf(reach * reach - (from.length_squared() - nearest * nearest), 0.0))
	var ray := PhysicsRayQueryParameters3D.create(eyes.origin, eyes.origin + way * (most + LEAN_CLEARANCE), 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	var room := most if hit.is_empty() else maxf(eyes.origin.distance_to(hit.position) - LEAN_CLEARANCE, 0.0)
	var lean := way * clampf(gap, 0.0, room)
	# Bending down to the own feet goes out over them, not through the chest.
	return lean - Basis(Vector3.UP, player.global_rotation.y).z * maxf(-lean.y - 0.15, 0.0) * 0.45


## Puts the head back by `degrees` (0 to look straight again) without moving where the player aims.
func tilt(degrees: float, pace := 5.0) -> void:
	_tilt_target = deg_to_rad(degrees)
	_tilt_pace = pace


func is_gliding() -> bool:
	return _glide_time < _glide_length


## The eyes travel from `from` to where they now belong, after the body was put somewhere else.
func glide(from: Transform3D, seconds: float, dip := 0.10) -> void:
	_glide_from = from
	_glide_time = 0.0
	_glide_length = seconds
	_glide_dip = dip
	# The body is there already, and the eyes would see it standing in front of them.
	_show_body(false)
	# The caller has placed the eyes: nothing of an earlier push may stay in them.
	_is_applied = false
	camera.rotation = Vector3.ZERO
	_put_on()
	_glide_began = true
	# The jump itself must never be drawn, not even for the one frame before the next tick.
	camera.reset_physics_interpolation()


func stop() -> void:
	_take_off()
	_turn = Vector3.ZERO
	_turn_speed = Vector3.ZERO
	_shift = Vector3.ZERO
	_shift_speed = Vector3.ZERO
	_tilt = 0.0
	_tilt_target = 0.0
	_lean = Vector3.ZERO
	_lean_speed = Vector3.ZERO
	_lean_left = 0.0
	_glide_time = _glide_length
	_show_body(true)


func _show_body(shown: bool) -> void:
	if _body_shown != shown:
		_body_shown = shown
		player.caretaker.get_node(^"Model").visible = shown


func _physics_process(delta: float) -> void:
	if player.health == 0 or is_instance_valid(player.captor) or is_instance_valid(player.pot_cutscene) or player._roof_fall or player._drekavac_knockdown_left > 0.0:
		stop()
		return
	_turn_speed += (-_turn * STIFFNESS - _turn_speed * DAMPING) * delta
	_turn = (_turn + _turn_speed * delta).limit_length(MOST_TURN)
	_shift_speed += (-_shift * STIFFNESS - _shift_speed * DAMPING) * delta
	_shift = (_shift + _shift_speed * delta).limit_length(MOST_SHIFT)
	_tilt = lerpf(_tilt, _tilt_target, 1.0 - exp(-_tilt_pace * delta))
	_lean_left -= delta
	var bend := (_lean_goal if _lean_left > 0.0 else Vector3.ZERO) - _lean
	# Straightening up takes its time.
	var pace := LEAN_PACE if _lean_left > 0.0 else LEAN_PACE * 0.6
	_lean_speed += (bend * pace * pace - _lean_speed * 2.0 * pace) * delta
	_lean += _lean_speed * delta
	if is_gliding():
		_glide_time += delta
		if not is_gliding():
			_show_body(true)
	if is_gliding() or _turn.length_squared() + _shift.length_squared() + _tilt * _tilt + _lean.length_squared() > 1e-9:
		_put_on()


func _put_on() -> void:
	_take_off()
	_natural = camera.transform
	camera.transform = _natural * Transform3D(Basis.from_euler(_turn + Vector3(_tilt, 0.0, 0.0)), _shift)
	camera.global_position += _lean
	if is_gliding():
		var weight := smoothstep(0.0, 1.0, _glide_time / _glide_length)
		var eyes := _glide_from.interpolate_with(camera.global_transform, weight)
		eyes.origin.y -= sin(weight * PI) * _glide_dip
		camera.global_transform = eyes
	_applied = camera.transform
	_is_applied = true


func _take_off() -> void:
	# A glide that began during this tick goes off whatever the player script has written since, or the
	# view would stay turned the way it came from.
	if _is_applied and is_instance_valid(camera) and (_glide_began or camera.transform.is_equal_approx(_applied)):
		camera.transform = _natural
	_glide_began = false
	_is_applied = false
