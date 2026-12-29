extends Node3D
## The old village wheelbarrow. One player pushes, another can sit in the tub.
##
## The root stands on the ground under the wheel and faces -Z. "Body" pivots on the axle, so lifting
## the handles tips the tub. The player who pushes is the one who moves (CharacterBody3D); the barrow
## follows from their hands and is swept ahead of them, so it cannot be driven through solid things.
## In co-op every machine builds the pose from the pusher's own transform. Only who sits where, and
## where the barrow was left, is shared.

signal occupants_changed

@export_group("Pushing")
## Top speed, compared with the pusher's normal run. The Drekavac's chase speeds up by the same factor.
@export_range(1.0, 1.6, 0.01) var run_factor := 1.15
## How high the handles are carried, in metres above the pusher's feet. Higher tips the nose lower.
@export_range(0.70, 1.05, 0.01) var handle_height := 0.93
## How quickly it gets up to speed and stops, in m/s per second.
@export_range(1.0, 12.0, 0.1) var acceleration := 4.4
@export_range(2.0, 20.0, 0.1) var braking := 9.0
## Walking pace when pulling back with S.
@export_range(0.5, 4.0, 0.1) var pull_speed := 1.7
@export_group("Steering")
## Turning rate in radians per second, standing still and at full speed.
@export_range(0.5, 5.0, 0.05) var turn_slow := 2.5
@export_range(0.3, 4.0, 0.05) var turn_fast := 1.25
@export_group("Ground")
## Slope in degrees where the pusher starts to slow down, and the steepest one the wheel still takes.
@export_range(0.0, 30.0, 0.5) var climb_easy := 9.0
@export_range(10.0, 45.0, 0.5) var climb_limit := 31.0
@export_group("Feel")
## Rocking and knocks from the ground. 0 is perfectly smooth.
@export_range(0.0, 3.0, 0.05) var shaking := 1.0
## Everything the barrow sounds like, louder or quieter, in decibels.
@export_range(-24.0, 12.0, 0.5) var sound_volume := 0.0
## Average seconds between two creaks of the wood while rolling. 0 turns them off.
@export_range(0.0, 60.0, 1.0) var creak_every := 9.0
## Loudness of the boards shifting over bumps, in decibels.
@export_range(-60.0, 0.0, 1.0) var rattle_volume := -17.0
@export_group("")

const PARKED_FLAG := "drekavac_wheelbarrow/parked"
## Barrows in use are solid only to each other, on this layer.
const BARROW_LAYER := 1 << 19

const AXLE_HEIGHT := 0.29
const LEG_Z := 1.22
const GRIP := Vector3(0.314, 0.252, 1.86)          # on the body, from the axle
const SEAT := Vector3(0.0, 0.215, 1.02)            # tub floor under the passenger, from the axle
const RIM := Vector3(0.374, 0.515, 0.74)           # where the passenger holds on
const PUSHER_GAP := 2.21                           # axle to the pusher's spine, along the ground
const EYE_ABOVE_SEAT := 0.80
const STANDING := 1.0                              # player origin above the feet

const DROP_LIMIT := 40.0                           # degrees
const STEP_LIMIT := 0.34

const Audio := "res://Models/DrekavacCamp/wheelbarrow/audio/"
const CREAKS := [preload(Audio + "wb_creak_1.res"), preload(Audio + "wb_creak_2.res"), preload(Audio + "wb_creak_3.res"), preload(Audio + "wb_creak_4.res")]
const RATTLES := [preload(Audio + "wb_rattle_1.res"), preload(Audio + "wb_rattle_2.res"), preload(Audio + "wb_rattle_3.res"), preload(Audio + "wb_rattle_4.res")]
const THUD := preload(Audio + "wb_thud.res")
const SET_DOWN := preload(Audio + "wb_set_down.res")

@onready var body: Node3D = $Body
@onready var wheel: Node3D = $Body/Wheel
@onready var solid: StaticBody3D = $Solid
@onready var roll_sound: AudioStreamPlayer3D = $RollSound
@onready var creak_sound: AudioStreamPlayer3D = $CreakSound
@onready var rattle_sound: AudioStreamPlayer3D = $RattleSound
@onready var knock_sound: AudioStreamPlayer3D = $KnockSound

var pusher: CharacterBody3D
var rider: CharacterBody3D
## Signed speed along the ground, in m/s. Measured for everyone, driven only by the local pusher.
var speed := 0.0

var _tilt := 0.0
var _roll := 0.0
var _spin := 0.0
var _bump := 0.0
var _bump_speed := 0.0
var _ground := 0.0
var _last := Vector3.INF
var _creak_left := 2.0
var _rattle_left := 0.0
var _last_creak := -1
var _last_rattle := -1
var _knock_left := 0.0
var _travelled := 0.0
var _nudge_side := 0.0
var _nudge_left := 0.0
var _terrain: Node
var _river: Node
var _tub_shape := BoxShape3D.new()
var _wheel_shape := BoxShape3D.new()
var _shape_query := PhysicsShapeQueryParameters3D.new()
var _ray_query := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	add_to_group(&"wheelbarrow")
	add_to_group(&"party_quest")
	process_physics_priority = 10  # after the players have moved
	_tub_shape.size = Vector3(0.70, 0.40, 1.30)
	_wheel_shape.size = Vector3(0.12, 0.22, 0.46)
	_shape_query.collision_mask = 1
	_shape_query.margin = 0.01
	_ray_query.collision_mask = 1
	_terrain = get_node_or_null("../Terrain3D")
	_river = get_node_or_null("../River")
	var parked: Variant = AdventureInventory.world_flags.get(_parked_flag())
	if parked is Array and parked.size() == 4 and not Party.in_game():
		global_transform = Transform3D(Basis(Vector3.UP, parked[3]), Vector3(parked[0], parked[1], parked[2]))
	_ground = global_position.y
	_settle.call_deferred()


func _settle() -> void:
	for i in 2:
		if not is_inside_tree():
			return  # the level was left while it loaded
		await get_tree().physics_frame
	if not is_inside_tree() or is_instance_valid(pusher):
		return
	var height := _ground_height(global_position, 1.5)
	if is_finite(height):
		_ground = height
		global_position.y = height
	_tilt = _parked_tilt()
	_pose_body()
	reset_physics_interpolation()


# ---------------------------------------------------------------- taking and leaving
func role_of(player: CharacterBody3D) -> StringName:
	if player == pusher and is_instance_valid(pusher):
		return &"push"
	return &"ride" if player == rider and is_instance_valid(rider) else &""


func is_in_use() -> bool:
	return is_instance_valid(pusher) or is_instance_valid(rider)


func prompt_for(role: StringName, key: String) -> String:
	if role == &"push":
		return "Someone is already pushing" if is_instance_valid(pusher) else "%s  Push the wheelbarrow" % key
	return "Someone is already in the tub" if is_instance_valid(rider) else "%s  Sit in the wheelbarrow" % key


func take(player: CharacterBody3D, role: StringName) -> void:
	if role_of(player) != &"":
		leave(player)
		return
	if player.health <= 0 or is_instance_valid(player.captor) or player.is_hiding():
		return
	if role == &"push":
		if is_instance_valid(pusher):
			player.show_interaction_message("Someone is already pushing.")
			return
		# There must be room behind the handles before the player is put there.
		var spot := _pusher_spot()
		if not spot.is_finite() or not _player_fits(player, spot):
			player.show_interaction_message("There is no room behind the handles.")
			return
		_seat_pusher(player)
	else:
		if is_instance_valid(rider):
			player.show_interaction_message("Someone is already in the tub.")
			return
		_seat_rider(player)


func leave(player: CharacterBody3D, thrown := false) -> void:
	match role_of(player):
		&"push":
			_clear_pusher(thrown)
		&"ride":
			_clear_rider(thrown)


func _seat_pusher(player: CharacterBody3D) -> void:
	pusher = player
	speed = 0.0
	if not player.online_replica:
		var spot := _pusher_spot()
		player.global_position = spot + Vector3.UP * (STANDING + 0.02)
		player.global_rotation = Vector3(0.0, global_rotation.y, 0.0)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	_occupy(player, &"push")
	_knock(SET_DOWN, -16.0)


func _seat_rider(player: CharacterBody3D) -> void:
	rider = player
	_occupy(player, &"ride")
	_bump_speed -= 0.5
	_knock(SET_DOWN, -14.0)


func _occupy(player: CharacterBody3D, role: StringName) -> void:
	if is_instance_valid(pusher) and is_instance_valid(rider):
		pusher.add_collision_exception_with(rider)
		rider.add_collision_exception_with(pusher)
	player.board_wheelbarrow(self, role)
	_refresh_solid()
	occupants_changed.emit()


func _clear_pusher(thrown: bool) -> void:
	var player := pusher
	pusher = null
	_part(player)
	player.leave_wheelbarrow()
	if not thrown:
		player.velocity = Vector3.ZERO
	speed = 0.0
	_ground = _ground_height(global_position, 1.5) if is_finite(_ground_height(global_position, 1.5)) else _ground
	_knock(SET_DOWN, -9.0)
	_refresh_solid()
	_remember_parking()
	occupants_changed.emit()


func _clear_rider(thrown: bool) -> void:
	var player := rider
	rider = null
	_part(player)
	if not player.online_replica:
		player.global_position = _dismount_spot(player)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	player.leave_wheelbarrow()
	_bump_speed += 0.35
	if thrown:
		_knock(THUD, -8.0)
	_refresh_solid()
	occupants_changed.emit()


func _part(player: CharacterBody3D) -> void:
	for other in [pusher, rider]:
		if is_instance_valid(other):
			other.remove_collision_exception_with(player)
			player.remove_collision_exception_with(other)


## Solid only while nobody uses it, so it never blocks its own crew. Other barrows always meet it.
func _refresh_solid() -> void:
	solid.collision_layer = BARROW_LAYER if is_in_use() else 1


func _remember_parking() -> void:
	AdventureInventory.world_flags[_parked_flag()] = [global_position.x, global_position.y, global_position.z, global_rotation.y]


## Each barrow remembers its own place. The first one keeps the flag that older saves know.
func _parked_flag() -> String:
	return PARKED_FLAG if name == &"Wheelbarrow" else "%s_%s" % [PARKED_FLAG, name]


func _pusher_spot() -> Vector3:
	var spot := global_position + global_basis.z * PUSHER_GAP
	spot.y = _ground_height(spot, 1.3)
	return spot


func _dismount_spot(player: CharacterBody3D) -> Vector3:
	var middle := global_position + global_basis.z * 0.9
	var side := global_basis.x
	for offset: Vector3 in [side * 1.05, -side * 1.05, side * 1.35 + global_basis.z * 0.6, -side * 1.35 + global_basis.z * 0.6,
			-global_basis.z * 2.0, global_basis.z * 2.6, side * 1.7, -side * 1.7]:
		var spot := middle + offset
		spot.y = _ground_height(spot, 1.2)
		if spot.is_finite() and _player_fits(player, spot):
			return spot + Vector3.UP * (STANDING + 0.03)
	return player.global_position + Vector3.UP * 0.1


func _player_fits(player: CharacterBody3D, feet: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player.standing_capsule
	query.transform.origin = feet + Vector3.UP * (STANDING + 0.06)
	query.collision_mask = 1
	query.exclude = _crew([player.get_rid(), solid.get_rid()])
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


# ---------------------------------------------------------------- driving (local pusher only)
## Steers and moves the pusher. `look` is where they look relative to the barrow; the barrow turns after it.
func push(player: CharacterBody3D, input: Vector2, look: float, careful: bool, delta: float) -> float:
	var top: float = player.sprint_speed * run_factor
	var target := 0.0
	if input.y < -0.05:
		target = (player.crouch_speed if careful else top) * minf(1.0, -input.y)
		target *= _grade_factor(player)
	elif input.y > 0.05:
		target = -pull_speed * minf(1.0, input.y)
	var changing := braking if absf(target) < absf(speed) or signf(target) != signf(speed) else acceleration
	speed = move_toward(speed, target, changing * delta)

	var pace := clampf(absf(speed) / top, 0.0, 1.0)
	var rate := lerpf(turn_slow, turn_fast, pace)
	_nudge_left = maxf(0.0, _nudge_left - delta)
	if input.y < -0.05 and target == 0.0 and absf(speed) < 1.0:
		_nudge_past(player, 1.0)
	var turn := clampf(look * 3.2 - input.x * rate, -rate, rate)
	if _nudge_left > 0.0 and absf(input.y) > 0.05 and absf(input.x) < 0.3:
		turn = _nudge_side * maxf(1.1, rate)  # the wheel is being worked round something
	player.rotation.y += _allowed_turn(player, turn * delta)

	if absf(speed) > 0.02:
		var travel := -player.global_basis.z * speed * delta
		var room := _room_ahead(player, travel)
		if room < 0.999:
			if absf(speed) > 2.4 and _nudge_left <= 0.0:
				_knock(THUD, -6.0)
				_bump_speed += 0.8
				player.camera_sway.x = clampf(player.camera_sway.x + 0.03, -0.05, 0.05)
			_nudge_past(player, signf(speed))
			speed *= room
			if absf(speed) < 0.05:
				speed = 0.0
	return speed


## Picks the free side of whatever the wheel or tub is touching and leans that way for a moment.
func _nudge_past(player: CharacterBody3D, direction: float) -> void:
	if _nudge_left > 0.12:
		return
	var side := _way_around(player, direction)
	if side != 0.0:
		_nudge_side = side
		_nudge_left = 0.4


## Slower uphill. Zero in front of anything the wheel cannot take: a bank, a drop, deep water.
func _grade_factor(player: CharacterBody3D) -> float:
	var forward := -player.global_basis.z
	var feet := player.global_position - Vector3.UP * STANDING
	var at_wheel := feet + forward * PUSHER_GAP
	var here := _ground_height(at_wheel, 1.6)
	var ahead_point := at_wheel + forward * 0.55
	var ahead := _ground_height(ahead_point, 1.6)
	if not is_finite(here) or not is_finite(ahead):
		return 0.0
	if ahead - here > STEP_LIMIT + 0.55 * tan(deg_to_rad(climb_limit)):
		return 0.0
	if _river and _river.is_in_water(Vector3(ahead_point.x, ahead + 0.30, ahead_point.z)):
		return 0.0
	var grade := rad_to_deg(atan2(ahead - feet.y, PUSHER_GAP + 0.55))
	if grade < -DROP_LIMIT:
		return 0.0
	if grade <= climb_easy:
		return 1.0
	return 0.0 if grade > climb_limit + 4.0 else lerpf(1.0, 0.42, smoothstep(climb_easy, climb_limit, grade))


## Fraction of `travel` the wheel and tub can make before touching something solid.
func _room_ahead(player: CharacterBody3D, travel: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var room := 1.0
	for part in 2:
		_place_shape(player, part, player.rotation.y)
		# Already touching another barrow: let them part again instead of locking both.
		_shape_query.collision_mask = BARROW_LAYER
		_shape_query.collision_mask = 1 | BARROW_LAYER if space.intersect_shape(_shape_query, 1).is_empty() else 1
		_shape_query.motion = travel + travel.normalized() * 0.05
		var cast := space.cast_motion(_shape_query)
		if cast[0] < 0.999:
			var reach := maxf(0.0, cast[0] * _shape_query.motion.length() - 0.05) / maxf(travel.length(), 0.0001)
			room = minf(room, clampf(reach, 0.0, 1.0))
	_shape_query.motion = Vector3.ZERO
	_shape_query.collision_mask = 1
	return room


func _fits_at(player: CharacterBody3D, yaw: float) -> bool:
	var space := get_world_3d().direct_space_state
	for part in 2:
		_place_shape(player, part, yaw)
		if not space.intersect_shape(_shape_query, 1).is_empty():
			return false
	return true


## A turn that would swing the barrow into something is refused, unless it already touches there.
func _allowed_turn(player: CharacterBody3D, turn: float) -> float:
	if absf(turn) < 0.00001:
		return 0.0
	if _fits_at(player, player.rotation.y + turn) or not _fits_at(player, player.rotation.y):
		return turn
	return 0.0


## Which way to swing round a trunk or corner that is only clipped: -1, 1, or 0 when it is met head-on.
func _way_around(player: CharacterBody3D, direction: float) -> float:
	var start := player.rotation.y
	var chosen := 0.0
	for angle: float in [0.14, 0.28, 0.42, 0.6]:
		for side: float in [1.0, -1.0]:
			var yaw := start + side * angle
			if not _fits_at(player, yaw):
				continue
			player.rotation.y = yaw
			var room := _room_ahead(player, -player.global_basis.z * direction * 0.7)
			if direction > 0.0 and _grade_factor(player) <= 0.0:
				room = 0.0
			player.rotation.y = start
			if room > 0.99:
				chosen = side
				break
		if chosen != 0.0:
			break
	return chosen


## The two swept boxes: the tub (part 0) and the wheel (part 1), carried over the slope in between.
func _place_shape(player: CharacterBody3D, part: int, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var feet := player.global_position - Vector3.UP * STANDING
	var rise := _ground - feet.y
	var along: float = PUSHER_GAP - (0.86 if part == 0 else 0.0)
	var lift: float = 0.74 if part == 0 else 0.42
	var pitch := atan2(rise, PUSHER_GAP)
	_shape_query.shape = _tub_shape if part == 0 else _wheel_shape
	_shape_query.transform = Transform3D(turn * Basis(Vector3.RIGHT, pitch),
		feet + turn * Vector3(0.0, 0.0, -along) + Vector3.UP * (rise * along / PUSHER_GAP + lift))
	_shape_query.exclude = _crew([player.get_rid(), solid.get_rid()])


func _crew(extra: Array[RID]) -> Array[RID]:
	var list := extra
	for member in [pusher, rider]:
		if is_instance_valid(member) and not list.has(member.get_rid()):
			list.append(member.get_rid())
	return list


# ---------------------------------------------------------------- pose and passengers
func _physics_process(delta: float) -> void:
	for member in [pusher, rider]:
		if is_instance_valid(member) and member.health <= 0:
			leave(member, true)
	if is_instance_valid(pusher):
		_follow_pusher(delta)
	else:
		pusher = null
		speed = move_toward(speed, 0.0, braking * delta)
		var ground := _ground_height(global_position, 1.5) if _bump != 0.0 or absf(_tilt - _parked_tilt()) > 0.002 else _ground
		if is_finite(ground):
			global_position.y = move_toward(global_position.y, ground, 3.0 * delta)
			_ground = global_position.y
		_tilt = move_toward(_tilt, _parked_tilt(), 1.6 * delta)
		_roll = move_toward(_roll, 0.0, delta)
		_last = global_position
	_shake(delta)
	_pose_body()
	if is_instance_valid(rider):
		_carry_rider()
	elif rider:
		rider = null
	for member in [pusher, rider]:
		if is_instance_valid(member):
			member.caretaker.pose_wheelbarrow(delta)
	_update_sound(delta)


func _follow_pusher(delta: float) -> void:
	var yaw := pusher.global_rotation.y
	var facing := Basis(Vector3.UP, yaw)
	var feet := pusher.global_position - Vector3.UP * STANDING
	var spot := feet - facing.z * PUSHER_GAP
	var height := _ground_height(Vector3(spot.x, maxf(feet.y, _ground), spot.z), 1.5)
	if not is_finite(height):
		height = feet.y
	_ground = lerpf(_ground, height, 1.0 - exp(-22.0 * delta)) if _last.is_finite() else height
	spot.y = _ground
	if _last.is_finite():
		var step := spot - _last
		var measured := step.slide(Vector3.UP).dot(-facing.z) / delta
		if pusher.online_replica:
			speed = lerpf(speed, clampf(measured, -10.0, 10.0), 1.0 - exp(-9.0 * delta))
		if step.length() < 1.0:
			_spin = fposmod(_spin + measured * delta / AXLE_HEIGHT, TAU)
			_travelled += absf(measured) * delta
	_last = spot
	global_transform = Transform3D(facing, spot)
	# The handles stay in the pusher's hands, so the body pitches with the ground between them.
	var hands := feet.y + handle_height - (_ground + AXLE_HEIGHT)
	var reach := GRIP.z
	var lifted := asin(clampf(hands / Vector2(reach, GRIP.y).length(), -0.9, 0.9)) - atan2(GRIP.y, reach)
	_tilt = lerp_angle(_tilt, clampf(lifted, -0.75, 0.75), 1.0 - exp(-12.0 * delta))
	var uneven := sin(_travelled * 2.3) * 0.6 + sin(_travelled * 5.1 + 1.3) * 0.4
	_roll = lerpf(_roll, uneven * 0.028 * shaking * clampf(absf(speed) / 6.0, 0.0, 1.0), 1.0 - exp(-10.0 * delta))
	if absf(speed) > 1.0 and randf() < absf(speed) * delta * 0.55:
		_bump_speed += randf_range(0.10, 0.34) * shaking * clampf(absf(speed) / 8.0, 0.2, 1.0)
		_rattle()


func _shake(delta: float) -> void:
	_bump_speed += (-_bump * 260.0 - _bump_speed * 15.0) * delta
	_bump = clampf(_bump + _bump_speed * delta, -0.05, 0.05)
	if absf(_bump) < 0.0002 and absf(_bump_speed) < 0.002:
		_bump = 0.0
		_bump_speed = 0.0


func _pose_body() -> void:
	# Positive tilt lifts the handles (+Z end) around the axle.
	body.transform = Transform3D(Basis(Vector3.BACK, _roll) * Basis(Vector3.RIGHT, -_tilt), Vector3(0.0, AXLE_HEIGHT + _bump, 0.0))
	wheel.rotation.x = -_spin


func _parked_tilt() -> float:
	var legs := global_position + global_basis.z * LEG_Z
	var height := _ground_height(legs, 1.2)
	return clampf(asin(clampf((height - _ground) / LEG_Z, -0.6, 0.6)), -0.5, 0.5) if is_finite(height) else 0.0


func _carry_rider() -> void:
	var seat := body.global_transform * SEAT
	rider.global_position = seat + Vector3.UP * STANDING
	rider.global_rotation = Vector3(0.0, global_rotation.y, 0.0)
	rider.velocity = Vector3.ZERO


## Grip or rim on one side, in world space. side: -1 left, 1 right.
func hold_point(role: StringName, side: float) -> Vector3:
	var point := GRIP if role == &"push" else RIM
	return body.global_transform * Vector3(point.x * side, point.y, point.z)


## Direction of the handle or rim at the hold, pointing forward.
func hold_axis() -> Vector3:
	return -body.global_basis.z.normalized()


func body_pitch() -> float:
	return -_tilt


func body_roll() -> float:
	return _roll + _bump * 1.5


func _ground_height(point: Vector3, reach: float) -> float:
	_ray_query.from = Vector3(point.x, point.y + reach, point.z)
	_ray_query.to = Vector3(point.x, point.y - reach - 0.6, point.z)
	_ray_query.exclude = _crew([solid.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray_query)
	if not hit.is_empty():
		return hit.position.y
	if _terrain:
		var height: float = _terrain.data.get_height(point)
		if is_finite(height) and absf(height - point.y) < reach + 0.6:
			return height
	return NAN


# ---------------------------------------------------------------- sound
func _update_sound(delta: float) -> void:
	_knock_left = maxf(0.0, _knock_left - delta)
	_rattle_left = maxf(0.0, _rattle_left - delta)
	var pace := clampf(absf(speed) / 8.0, 0.0, 1.0)
	if pace > 0.04:
		if not roll_sound.playing:
			roll_sound.play()
		roll_sound.volume_db = move_toward(roll_sound.volume_db, lerpf(-27.0, -11.0, sqrt(pace)) + sound_volume, 45.0 * delta)
		roll_sound.pitch_scale = lerpf(0.84, 1.06, pace)
		_creak_left -= delta * lerpf(0.6, 1.0, pace)
		if _creak_left <= 0.0 and creak_every > 0.0:
			_creak_left = creak_every * randf_range(0.45, 1.6)  # never in step with the wheel
			_last_creak = _play_other(creak_sound, CREAKS, _last_creak, randf_range(-25.0, -18.0))
	elif roll_sound.playing:
		roll_sound.volume_db = move_toward(roll_sound.volume_db, -50.0, 90.0 * delta)
		if roll_sound.volume_db <= -48.0:
			roll_sound.stop()


## The loose boards shift when the wheel meets something.
func _rattle() -> void:
	if _rattle_left > 0.0:
		return
	_rattle_left = randf_range(1.2, 5.0)
	_last_rattle = _play_other(rattle_sound, RATTLES, _last_rattle, rattle_volume - randf_range(0.0, 9.0) - 6.0 * (1.0 - clampf(absf(speed) / 8.0, 0.0, 1.0)))


## Plays a random clip, but never the same one twice in a row.
func _play_other(player: AudioStreamPlayer3D, clips: Array, last: int, volume: float) -> int:
	var pick := randi_range(0, clips.size() - 2)
	if pick >= last and last >= 0:
		pick += 1
	player.stream = clips[pick]
	player.volume_db = volume + sound_volume
	player.pitch_scale = randf_range(0.90, 1.10)
	player.play()
	return pick


func _knock(clip: AudioStream, volume: float) -> void:
	if _knock_left > 0.0:
		return
	_knock_left = 0.35
	knock_sound.stream = clip
	knock_sound.volume_db = volume + sound_volume
	knock_sound.pitch_scale = randf_range(0.93, 1.07)
	knock_sound.play()


# ---------------------------------------------------------------- co-op
func party_state() -> Array:
	var parked := [] if is_instance_valid(pusher) else [global_position.snappedf(0.01), snappedf(global_rotation.y, 0.01)]
	return [_member(pusher), _member(rider), parked]


func apply_party_state(state: Array) -> void:
	var new_pusher := _player(state[0])
	var new_rider := _player(state[1])
	if is_instance_valid(pusher) and pusher != new_pusher:
		_clear_pusher(false)
	if is_instance_valid(rider) and rider != new_rider:
		_clear_rider(false)
	if new_pusher and new_pusher != pusher:
		_seat_pusher(new_pusher)
	if new_rider and new_rider != rider:
		_seat_rider(new_rider)
	if state[2].size() == 2 and not is_instance_valid(pusher):
		global_transform = Transform3D(Basis(Vector3.UP, state[2][1]), state[2][0])
		_ground = global_position.y
		_last = Vector3.INF


func _member(player: CharacterBody3D) -> int:
	if not is_instance_valid(player):
		return 0
	return player.party_member_id if player.online_replica else (Party.player_id() if Party.in_game() else 1)


func _player(member: int) -> CharacterBody3D:
	if member == 0:
		return null
	var online := get_tree().current_scene.get_node_or_null("OnlineChapter")
	if not online:
		return null
	return online.local if member == Party.player_id() else online.replicas.get(member)
