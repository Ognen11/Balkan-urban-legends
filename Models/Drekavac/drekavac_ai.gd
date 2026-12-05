@tool
extends "res://Models/Drekavac/drekavac_model.gd"

const DECISION_INTERVAL := 0.16
const LOST_SIGHT_TIME := 5.0
const BANK_CLEARANCE := 1.5
const ROAM_RADIUS := 42.0
const STEERING_ANGLES := [0, 25, -25, 50, -50, 80, -80, 115, -115]
const FootPlacement := preload("res://Models/Drekavac/drekavac_foot_placement.gd")
const BridgeRoute := preload("res://Models/Drekavac/drekavac_bridge_route.gd")
const BRIDGE_SPEED := 2.25
const LEAP_ARC := 1.35
const PERCH_PAUSE := 0.42
const FIRST_LEAP_RANGE := 14.0
const TREE_TO_TREE_RANGE := 12.0

@export var spawn_min_distance := 28.0
@export var spawn_max_distance := 55.0
@export var sight_distance := 32.0
@export var give_up_distance := 65.0
@export var chase_speed := 4.0
@export var roaming_run_speed := 4.8

@onready var terrain := get_node("../Terrain3D") as Terrain3D
@onready var river := get_node("../River") as MeshInstance3D
@onready var player := get_node("../CharacterBody3D") as CharacterBody3D
@onready var forest := get_node("../FirForest") as Node3D
@onready var log_bridge := get_node_or_null("../DeadTreeTrunkExample") as Node3D

var spawned := false
var chasing := false
var grounded := false
var home := Vector3.ZERO
var goal := Vector3.INF
var steering := Vector3.ZERO
var decision_left := 0.0
var unseen_time := 0.0
var roam_event_left := 0.0
var run_left := 0.0
var leap_route := PackedVector3Array()
var perch_trunks := PackedVector3Array()
var leap_index := 0
var leap_start := Vector3.ZERO
var leap_time := 0.0
var leap_duration := 1.0
var perch_left := 0.0
var bridge := BridgeRoute.new()
var bridge_destination := -1
var _sight_line := preload("res://Models/sight_line.gd").new()
var _terrain_ray := PhysicsRayQueryParameters3D.new()
var _progress_position := Vector3.INF
var _blocked_time := 0.0
var _detour_left := 0.0
var _detour_direction := Vector3.ZERO
var _voice_goal := Vector3.INF
var _voice_left := 0.0


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not animation_player:
		return
	if not spawned:
		home = _find_spawn_point()
		if not home.is_finite():
			push_warning("Drekavac could not find dry, clear ground near the player.")
			queue_free()
			return
		global_position = home + Vector3.UP * 0.12
		reset_physics_interpolation()
		spawned = true
		roam_event_left = randf_range(9.0, 17.0)
		bridge.setup(log_bridge, terrain, river, [get_rid(), player.get_rid()])
		var foot_placement := FootPlacement.new()
		foot_placement.creature = self
		find_child("Skeleton3D", true, false).add_child(foot_placement)
	elif not leap_route.is_empty():
		_update_tree_leaps(delta)
		return
	decision_left -= delta
	if decision_left <= 0.0:
		_update_steering(DECISION_INTERVAL - decision_left)
		decision_left = DECISION_INTERVAL
	if not chasing and not is_screaming and grounded and bridge_destination < 0:
		_update_roam_event(delta)
		if not leap_route.is_empty():
			return
	super._physics_process(delta)
	_update_ground_contact()


func _update_ground_contact() -> void:
	grounded = is_on_floor()
	if grounded or velocity.y > 0.0:
		return
	# Terrain3D streams collision near the player. Its height data remains available
	# when the player runs far enough away to unload collision beneath the creature.
	var height := walking_surface_height(global_position)
	if is_finite(height) and global_position.y <= height + 0.025:
		global_position.y = height + 0.012
		velocity.y = 0.0
		grounded = true


func walking_surface_height(point: Vector3) -> float:
	return bridge.ground_height(point)


func _horizontal_motion(delta: float) -> Vector3:
	if steering.is_zero_approx():
		return Vector3.ZERO
	var yaw := atan2(-steering.x, -steering.z)
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-delta * 12.0))
	var speed := chase_speed if chasing else (roaming_run_speed if run_left > 0.0 else walk_speed)
	if bridge_destination >= 0:
		speed = BRIDGE_SPEED
	return steering * speed


func _update_steering(elapsed: float) -> void:
	_voice_left = maxf(0.0, _voice_left - elapsed)
	if Party.in_game() and not chasing:
		_find_party_target()
	var offset := _flat_offset(player.global_position)
	var distance := offset.length()
	var player_in_water: bool = river.is_in_water(player.global_position + Vector3.UP * 0.22)
	var in_sight := false
	if not player_in_water and player.health > 0 and distance <= (give_up_distance if chasing else sight_distance):
		var facing_target := (-global_basis.z).dot(offset.normalized()) > 0.27
		in_sight = (chasing or distance < 7.0 or facing_target) and _can_see_player()
	if in_sight:
		unseen_time = 0.0
		goal = player.global_position
		if not chasing and grounded and not is_screaming:
			chasing = true
			run_left = 0.0
			if not offset.is_zero_approx():
				rotation.y = atan2(-offset.x, -offset.z)
			animation_player.speed_scale = 1.0
			scream()
	elif chasing:
		unseen_time += elapsed
		if player_in_water or distance > give_up_distance or unseen_time >= LOST_SIGHT_TIME or player.health <= 0:
			chasing = false
			goal = Vector3.INF
			if bridge_destination >= 0:
				bridge_destination = 0 if bridge.distance_along(global_position) < bridge.length * 0.5 else 1
	if is_screaming:
		_reset_steering_progress()
		steering = Vector3.ZERO
		return

	if not chasing and (not goal.is_finite() or _flat_offset(goal).length() < 1.4 or steering.is_zero_approx()):
		goal = _find_roam_goal()
	if not chasing and _voice_left > 0.0 and _flat_offset(_voice_goal).length_squared() > 2.25:
		goal = _voice_goal
	var waypoint := _bridge_waypoint(goal)
	var desired := _flat_offset(waypoint) if waypoint.is_finite() else Vector3.ZERO
	var stopping_distance := 1.8 if chasing and waypoint == goal else 1.0
	if waypoint != goal:
		stopping_distance = 0.4
	steering = Vector3.ZERO
	if desired.length() > stopping_distance:
		steering = desired.normalized() if bridge_destination >= 0 else _steer_toward(desired.normalized())
		if grounded and bridge_destination < 0:
			_avoid_stall(desired.normalized(), elapsed)
		else:
			_reset_steering_progress()
	else:
		_reset_steering_progress()

	var moving := not steering.is_zero_approx()
	if is_walking != moving:
		is_walking = moving
		_play_locomotion()
	animation_player.speed_scale = (1.65 if chasing else 2.1) if moving and bridge_destination < 0 and (chasing or run_left > 0.0) else 1.0


func _avoid_stall(desired: Vector3, elapsed: float) -> void:
	if _detour_left > 0.0:
		_detour_left -= elapsed
		if _heading_is_clear(_detour_direction, 1.65):
			steering = _detour_direction
			return
		_detour_left = 0.0
	if _progress_position.distance_squared_to(global_position) > 0.34 * 0.34:
		_progress_position = global_position
		_blocked_time = 0.0
		return
	_blocked_time += elapsed
	if _blocked_time < 0.95:
		return
	_blocked_time = 0.0
	for angle: float in [90.0, -90.0, 135.0, -135.0]:
		var side := desired.rotated(Vector3.UP, deg_to_rad(angle))
		if _heading_is_clear(side, 1.65):
			_detour_direction = side
			_detour_left = 0.8
			steering = side
			return
	if not chasing:
		goal = Vector3.INF


func _reset_steering_progress() -> void:
	_progress_position = global_position
	_blocked_time = 0.0
	_detour_left = 0.0


func _bridge_waypoint(target: Vector3) -> Vector3:
	if bridge.heights.is_empty():
		return target
	if bridge_destination >= 0 and chasing and target.is_finite():
		var target_bank := bridge.entry_index(target)
		if target_bank >= 0:
			bridge_destination = target_bank
		elif bridge.covers(target):
			bridge_destination = 0 if bridge.distance_along(target) < bridge.distance_along(global_position) else 1
	if bridge_destination >= 0 and _flat_offset(bridge.entry(bridge_destination)).length() < 0.62:
		bridge_destination = -1
	if bridge_destination < 0 and target.is_finite():
		var from := bridge.entry_index(global_position)
		var to := bridge.entry_index(target)
		var target_on_log := to < 0 and bridge.covers(target)
		if from >= 0 and (target_on_log or (to >= 0 and from != to)):
			var approach := bridge.entry(from)
			if _flat_offset(approach).length() > 0.62:
				return approach
			bridge_destination = 1 - from
	if bridge_destination < 0:
		return target
	if chasing and target.is_finite() and bridge.covers(target) and _flat_offset(target).length() <= 1.8:
		return target
	var along := bridge.distance_along(global_position)
	var advance := 2.0 if bridge_destination == 1 else -2.0
	return bridge.point_at(along + advance)


func _update_roam_event(delta: float) -> void:
	run_left = maxf(0.0, run_left - delta)
	roam_event_left -= delta
	if roam_event_left > 0.0:
		return
	roam_event_left = randf_range(12.0, 24.0)
	if randf() < 0.55 and _start_tree_leaps():
		return
	run_left = randf_range(2.6, 4.2)


func _start_tree_leaps() -> bool:
	var trees: Array[Transform3D] = forest.nearby_tree_trunks(global_position, FIRST_LEAP_RANGE + TREE_TO_TREE_RANGE)
	trees.shuffle()
	for first in trees:
		var first_distance := _flat_offset(first.origin).length()
		if first_distance < 3.0 or first_distance > FIRST_LEAP_RANGE:
			continue
		var first_perch := _perch_on(first, global_position)
		if not _leap_is_clear(global_position, first_perch):
			continue
		for second in trees:
			var gap := Vector2(second.origin.x - first.origin.x, second.origin.z - first.origin.z).length()
			if gap < 3.5 or gap > TREE_TO_TREE_RANGE:
				continue
			var second_perch := _perch_on(second, first_perch)
			if not _leap_is_clear(first_perch, second_perch):
				continue
			var landing := _tree_landing(second_perch)
			if not landing.is_finite():
				continue
			leap_route = PackedVector3Array([first_perch, second_perch, landing])
			perch_trunks = PackedVector3Array([first.origin, second.origin])
			leap_index = 0
			perch_left = 0.0
			run_left = 0.0
			velocity = Vector3.ZERO
			grounded = false
			is_walking = false
			animation_player.speed_scale = 1.0
			_play_locomotion()
			_begin_leap()
			return true
	return false


func _perch_on(tree: Transform3D, approach: Vector3) -> Vector3:
	var side := approach - tree.origin
	side.y = 0.0
	var reach := 1.13 + tree.basis.x.length() * 0.24
	var height := clampf(tree.basis.y.length() * 2.6, 2.15, 4.1)
	return tree.origin + side.normalized() * reach + Vector3.UP * height


func _tree_landing(perch: Vector3) -> Vector3:
	var direction := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	for index in range(10):
		var heading := direction.rotated(Vector3.UP, TAU * index / 10.0)
		var ground := _dry_ground(perch + heading * randf_range(3.5, 6.0))
		if ground.is_finite() and _leap_is_clear(perch, ground + Vector3.UP * 0.13):
			return ground + Vector3.UP * 0.13
	return Vector3.INF


func _leap_point(from: Vector3, to: Vector3, progress: float) -> Vector3:
	return from.lerp(to, progress) + Vector3.UP * sin(PI * progress) * LEAP_ARC


func _leap_is_clear(from: Vector3, to: Vector3) -> bool:
	var last := from
	var exclusions: Array[RID] = [get_rid(), player.get_rid()]
	for step in range(1, 9):
		var point := _leap_point(from, to, step / 8.0)
		var floor_height: float = terrain.data.get_height(point)
		if not is_finite(floor_height) or point.y < floor_height or river.is_over_channel(point, BANK_CLEARANCE):
			return false
		if not _ray(last + Vector3.UP * 0.75, point + Vector3.UP * 0.75, exclusions).is_empty():
			return false
		last = point
	return true


func _begin_leap() -> void:
	leap_start = global_position
	leap_time = 0.0
	leap_duration = clampf(leap_start.distance_to(leap_route[leap_index]) / 8.25, 0.48, 1.6)
	_face_position(leap_route[leap_index])


func _update_tree_leaps(delta: float) -> void:
	if perch_left > 0.0:
		perch_left -= delta
		if perch_left <= 0.0:
			leap_index += 1
			_begin_leap()
		return
	leap_time = minf(leap_duration, leap_time + delta)
	var next := _leap_point(leap_start, leap_route[leap_index], leap_time / leap_duration)
	if move_and_collide(next - global_position):
		_finish_tree_leaps()
		return
	if leap_time >= leap_duration:
		if leap_index == leap_route.size() - 1:
			_finish_tree_leaps()
		else:
			_face_position(perch_trunks[leap_index])
			perch_left = PERCH_PAUSE


func _face_position(point: Vector3) -> void:
	var offset := _flat_offset(point)
	if not offset.is_zero_approx():
		rotation.y = atan2(-offset.x, -offset.z)


func _finish_tree_leaps() -> void:
	_reset_steering_progress()
	leap_route.clear()
	perch_trunks.clear()
	goal = Vector3.INF
	steering = Vector3.ZERO
	decision_left = 0.0


func _find_spawn_point() -> Vector3:
	var clearance := SphereShape3D.new()
	clearance.radius = 0.58
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.exclude = [get_rid()]
	for attempt in range(128):
		var minimum := spawn_min_distance if attempt < 96 else spawn_min_distance * 0.65
		var offset := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(minimum, spawn_max_distance)
		var point := _dry_ground(player.global_position + offset)
		if not point.is_finite():
			continue
		query.transform.origin = point + Vector3.UP * 0.85
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return point
	return Vector3.INF


func _find_roam_goal() -> Vector3:
	if not bridge.heights.is_empty():
		var bank := bridge.entry_index(global_position)
		if bank >= 0 and _flat_offset(bridge.entry(bank)).length() < 19.0 and randf() < 0.25:
			return bridge.entry(1 - bank)
	for attempt in range(20):
		var direction := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var point := _dry_ground(global_position + direction * randf_range(8.0, 22.0))
		if point.is_finite() and point.distance_to(home) <= ROAM_RADIUS and _heading_is_clear(direction, 4.0):
			return point
	# Lead the creature back toward its roaming area after a long chase.
	return home


func _steer_toward(desired: Vector3) -> Vector3:
	var look_ahead := 3.5 if chasing or run_left > 0.0 else 2.4
	for angle in STEERING_ANGLES:
		var direction := desired.rotated(Vector3.UP, deg_to_rad(angle))
		if _heading_is_clear(direction, look_ahead):
			return direction
	return Vector3.ZERO


func _heading_is_clear(direction: Vector3, distance: float) -> bool:
	var start := global_position
	var midway := _dry_ground(start + direction * distance * 0.5)
	var end := _dry_ground(start + direction * distance)
	if not midway.is_finite() or not end.is_finite():
		return false
	if maxf(absf(midway.y - start.y), absf(end.y - midway.y)) > distance * 0.39:
		return false
	# Cast at body height on both sides of the capsule to give tree trunks room.
	var shoulder := direction.cross(Vector3.UP) * 0.37
	var exclusions: Array[RID] = [get_rid(), player.get_rid()]
	for side in [Vector3.ZERO, shoulder, -shoulder]:
		var from: Vector3 = start + side + Vector3.UP * 0.68
		var to: Vector3 = end + side + Vector3.UP * 0.68
		if not _ray(from, to, exclusions).is_empty():
			return false
	return true


func _dry_ground(point: Vector3) -> Vector3:
	if river.is_over_channel(point, BANK_CLEARANCE):
		return Vector3.INF
	point.y = terrain.data.get_height(point)
	return point if point.is_finite() and terrain.data.get_normal(point).y >= 0.76 else Vector3.INF


func _can_see_player() -> bool:
	var eye := global_position + Vector3.UP * 0.95
	var target := player.global_position + Vector3.UP * 1.15
	return _sight_line.is_clear(self, player, eye, target)


func hear_voice(origin: Vector3, radius: float) -> void:
	if not spawned or chasing or global_position.distance_squared_to(origin) > radius * radius:
		return
	if river.is_in_water(origin + Vector3.UP * 0.22):
		return
	_voice_goal = origin
	_voice_left = 4.0


func _find_party_target() -> void:
	var nearest := sight_distance * sight_distance
	for candidate: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
		var offset := _flat_offset(candidate.global_position)
		if candidate.health <= 0 or candidate.is_hiding() or offset.length_squared() >= nearest:
			continue
		if river.is_in_water(candidate.global_position + Vector3.UP * 0.22):
			continue
		if offset.length_squared() > 49.0 and (-global_basis.z).dot(offset.normalized()) <= 0.27:
			continue
		if _sight_line.is_clear(self, candidate, global_position + Vector3.UP * 0.95, candidate.global_position + Vector3.UP * 1.15):
			nearest = offset.length_squared()
			player = candidate


func _ray(from: Vector3, to: Vector3, exclusions: Array[RID]) -> Dictionary:
	_terrain_ray.from = from
	_terrain_ray.to = to
	_terrain_ray.exclude = exclusions
	return get_world_3d().direct_space_state.intersect_ray(_terrain_ray)


func _flat_offset(point: Vector3) -> Vector3:
	var offset := point - global_position
	offset.y = 0.0
	return offset
