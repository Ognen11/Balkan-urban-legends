@tool
extends "res://Models/Drekavac/drekavac_model.gd"

const DECISION_INTERVAL := 0.16
const LOST_SIGHT_TIME := 2.75
const BANK_CLEARANCE := 1.5
const SPAWN_TREE_RADIUS := 18.0
const SPAWN_TREE_CLEARANCE := 1.7
const SPAWN_PLAYER_CLEARANCE := 24.0
const NEARBY_AWARENESS := 2.0
const WHISTLE_SEARCH_TIME := 12.0
const WHISTLE_SEARCH_SPEED := 3.6
const ALERT_TURN_TIME := 0.46
const SCREAM_COOLDOWN := 12.0
const STEERING_ANGLES := [0, 25, -25, 50, -50, 80, -80, 115, -115]
const FootPlacement := preload("res://Models/Drekavac/drekavac_foot_placement.gd")
const BridgeRoute := preload("res://Models/Drekavac/drekavac_bridge_route.gd")
const BRIDGE_SPEED := 2.25
const CROSS_RANGE := 14.0
const CROSS_AIM_DOT := 0.95
const CROSS_RELEASE_GRACE := 0.25
const CROSS_GRAB_RECOIL_TIME := 1.5
const CROSS_RAGE_DELAY := 6.0
const RAGE_WARNING_TIME := 1.2
const RAGE_WINDUP := 0.55
const RAGE_CHARGE_DURATION := 3.0
const RAGE_CHARGE_SPEED := 8.8
const RAGE_IMPACT_RANGE := 1.35
const RAGE_RECOVERY := 3.0
const RECOIL_SPEED := 1.15
const GRAB_RANGE := 1.7
const DRAG_DAMAGE_INTERVAL := 0.75
const DRAG_DAMAGE := 8

enum CrossState { NORMAL, RECOILING, ENRAGED, DRAGGING, CHARGING, RECOVERING }

@export var spawn_min_distance := 30.0
@export var spawn_max_distance := 55.0
@export var roam_radius := 115.0
@export var sight_distance := 5.0
@export var give_up_distance := 46.0
@export var chase_limit := 12.0
@export var chase_recovery := 14.0
@export var chase_speed := 4.0
@export var roaming_run_speed := 4.8

@onready var terrain := get_node("../Terrain3D") as Terrain3D
@onready var river := get_node("../River") as MeshInstance3D
@onready var player := get_node("../CharacterBody3D") as CharacterBody3D
@onready var forest := get_node("../FirForest") as Node3D
@onready var log_bridge := get_node_or_null("../DeadTreeTrunkExample") as Node3D
@onready var campfire := get_node_or_null("../Campside/stone_fire_pit_1k") as Node3D
@onready var cross_roar: AudioStreamPlayer3D = $CrossPainRoar

var spawned := false
var chasing := false
var grounded := false
var home := Vector3.ZERO
var goal := Vector3.INF
var steering := Vector3.ZERO
var decision_left := 0.0
var unseen_time := 0.0
var chase_left := 0.0
var recovery_left := 0.0
var roam_event_left := 0.0
var run_left := 0.0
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
var _call_goal := Vector3.INF
var _call_left := 0.0
var alert_left := 0.0
var scream_cooldown_left := 0.0
var ground_speed := 0.0
var head_look := Vector2.ZERO
var turn_lean := 0.0
var cross_state := CrossState.NORMAL
var pain_weight := 0.0
var cross_release_left := 0.0
var cross_exposure := 0.0
var rage_phase_left := 0.0
var cross_roar_left := 0.0
var drag_damage_left := 0.0
var encounter_decision_left := 0.0
var eye_mesh: MeshInstance3D
var eye_surfaces: Dictionary = {}
var enraged_eye_material: StandardMaterial3D
var whistle_position := Vector3.INF
var whistle_left := 0.0


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		player.whistled.connect(_hear_whistle)


func _hear_whistle(origin: Vector3, radius: float) -> void:
	if not spawned or global_position.distance_squared_to(origin) > radius * radius:
		return
	whistle_position = origin
	whistle_left = WHISTLE_SEARCH_TIME
	decision_left = 0.0
	encounter_decision_left = 0.0
	if chasing and cross_state in [CrossState.NORMAL, CrossState.ENRAGED]:
		goal = origin
		unseen_time = 0.0


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not animation_player:
		return
	if not spawned:
		home = _find_spawn_point()
		if not home.is_finite():
			push_warning("Drekavac could not find a clear forest spawn.")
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
	pain_weight = move_toward(pain_weight, 1.0 if cross_state == CrossState.RECOILING else 0.0, delta * 4.0)
	cross_roar_left = maxf(0.0, cross_roar_left - delta)
	if whistle_left > 0.0:
		whistle_left = maxf(0.0, whistle_left - delta)
		if whistle_left == 0.0 and not chasing and goal == whistle_position:
			goal = Vector3.INF
	if _update_cross_encounter(delta):
		super._physics_process(delta)
		_update_ground_contact()
		_update_head_look(delta)
		if cross_state == CrossState.DRAGGING:
			_drag_player(delta)
		return
	scream_cooldown_left = maxf(0.0, scream_cooldown_left - delta)
	recovery_left = maxf(0.0, recovery_left - delta)
	decision_left -= delta
	if decision_left <= 0.0:
		_update_steering(DECISION_INTERVAL - decision_left)
		decision_left = DECISION_INTERVAL
	if alert_left > 0.0:
		alert_left = maxf(0.0, alert_left - delta)
		if chasing and goal.is_finite() and alert_left < ALERT_TURN_TIME - 0.13:
			_turn_toward(_flat_offset(goal), delta, 8.0)
		if alert_left <= 0.0 and chasing and scream_cooldown_left <= 0.0:
			scream_cooldown_left = SCREAM_COOLDOWN
			scream()
	elif is_screaming and chasing and goal.is_finite():
		_turn_toward(_flat_offset(goal), delta, 4.0)
	if not chasing and whistle_left <= 0.0 and not is_screaming and grounded and bridge_destination < 0:
		_update_roam_event(delta)
	super._physics_process(delta)
	_update_ground_contact()
	_update_head_look(delta)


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
	if cross_state == CrossState.RECOILING:
		return steering * RECOIL_SPEED
	if steering.is_zero_approx() or alert_left > 0.0:
		ground_speed = 0.0
		turn_lean = move_toward(turn_lean, 0.0, delta * 2.0)
		_set_gait(0.0)
		return Vector3.ZERO

	var previous_yaw := rotation.y
	_turn_toward(steering, delta, 8.0 if chasing else 6.0)
	var forward := -global_basis.z
	var alignment := forward.dot(steering)
	var speed := chase_speed if chasing else (roaming_run_speed if run_left > 0.0 else walk_speed)
	if cross_state == CrossState.DRAGGING:
		speed = 2.6
	elif cross_state == CrossState.CHARGING:
		speed = RAGE_CHARGE_SPEED
	elif not chasing and whistle_left > 0.0:
		speed = maxf(speed, WHISTLE_SEARCH_SPEED)
	var crossing := bridge_destination >= 0
	if crossing:
		speed = BRIDGE_SPEED
		ground_speed = minf(ground_speed, speed)
	var target_speed := speed * smoothstep(0.35, 0.95, alignment)
	var acceleration := 14.0 if target_speed > ground_speed else 24.0
	ground_speed = move_toward(ground_speed, target_speed, acceleration * delta)
	var moving_speed := ground_speed if alignment > 0.35 else 0.0
	var turn_rate := angle_difference(previous_yaw, rotation.y) / maxf(delta, 0.001)
	var lean := clampf(turn_rate * moving_speed * 0.010, -0.19, 0.19)
	turn_lean = lerpf(turn_lean, lean, 1.0 - exp(-delta * 8.0))
	_set_gait(moving_speed)
	# Follow the body on land. Along the narrow log, retain the centerline correction.
	return (steering if crossing else forward) * moving_speed


func _turn_toward(direction: Vector3, delta: float, rate: float) -> void:
	if not direction.is_zero_approx():
		var yaw := atan2(-direction.x, -direction.z)
		var turn := angle_difference(rotation.y, yaw)
		if absf(turn) > deg_to_rad(175.0) and absf(head_look.x) > 0.1:
			# At the rear blind spot, follow the side the head already chose.
			rotation.y += signf(head_look.x) * rate * delta
		else:
			rotation.y = rotate_toward(rotation.y, yaw, rate * delta)


func _set_gait(speed: float) -> void:
	var moving := speed > 0.15
	if is_walking != moving:
		is_walking = moving
		_play_locomotion()
	animation_player.speed_scale = clampf(0.61 + speed * 0.33, 0.75, 2.9) if moving else 1.0


func _update_head_look(delta: float) -> void:
	var desired := Vector2.ZERO
	if (chasing or cross_state == CrossState.RECOILING) and goal.is_finite():
		var eye_height := 1.85 if is_screaming else 1.15
		var toward := global_basis.inverse() * (goal + Vector3.UP * 1.35 - global_position - Vector3.UP * eye_height)
		var yaw := atan2(-toward.x, -toward.z)
		if absf(yaw) > deg_to_rad(170.0) and absf(head_look.x) > 0.1:
			yaw = absf(yaw) * signf(head_look.x)
		desired.x = clampf(yaw, -1.4, 1.4)
		desired.y = clampf(atan2(toward.y, Vector2(toward.x, toward.z).length()), -0.40, 0.36)
	head_look = head_look.lerp(desired, 1.0 - exp(-delta * 15.0))


func _update_cross_encounter(delta: float) -> bool:
	if Party.in_game() and cross_state in [CrossState.NORMAL, CrossState.ENRAGED]:
		# Whoever aims a cross at it has its attention.
		for candidate: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
			if candidate.health > 0 and _cross_is_aimed_at_me(candidate):
				player = candidate
				break
	if player.health <= 0:
		if cross_state != CrossState.NORMAL:
			if player.captor == self:
				player.end_capture()
			_set_rage_eyes(false)
			cross_state = CrossState.NORMAL
			_stop_chase()
		return false
	if cross_state == CrossState.DRAGGING:
		if player.captor != self:
			_begin_rage()
		elif player.has_raised_drekavac_cross():
			player.end_capture()
			_begin_recoil(CROSS_GRAB_RECOIL_TIME)
		else:
			_update_encounter_route(delta)
			return true
	if cross_state == CrossState.CHARGING:
		_update_rage_charge(delta)
		return true
	if cross_state == CrossState.RECOVERING:
		rage_phase_left -= delta
		if rage_phase_left > 0.0:
			return true
		_begin_rage()
	var cross_is_aimed := _cross_is_aimed_at_me()
	if cross_is_aimed and cross_state != CrossState.RECOILING:
		_begin_recoil()
	if cross_state == CrossState.RECOILING:
		var cross_is_warding: bool = cross_is_aimed or (player.has_raised_drekavac_cross() and _player_in_grab_range() and _can_see_player())
		if cross_is_warding:
			cross_release_left = maxf(cross_release_left, CROSS_RELEASE_GRACE)
		cross_release_left -= delta
		if cross_release_left > 0.0:
			var was_warning := cross_exposure >= CROSS_RAGE_DELAY - RAGE_WARNING_TIME
			cross_exposure = cross_exposure + delta if cross_is_warding else maxf(0.0, cross_exposure - delta * 2.0)
			if cross_exposure >= CROSS_RAGE_DELAY:
				_begin_rage_charge()
				return true
			var is_warning := cross_exposure >= CROSS_RAGE_DELAY - RAGE_WARNING_TIME
			if is_warning != was_warning:
				_set_rage_eyes(is_warning)
			var toward := _flat_offset(player.global_position).normalized()
			_turn_toward(toward, delta, 7.0)
			goal = player.global_position
			encounter_decision_left -= delta
			if encounter_decision_left <= 0.0:
				encounter_decision_left = DECISION_INTERVAL
				if bridge.covers(global_position):
					var retreat := 1 if (-toward).dot(bridge.axis) > 0.0 else 0
					steering = _flat_offset(bridge.entry(retreat)).normalized()
				else:
					steering = _steer_toward(-toward)
			return true
		_begin_rage()
	if cross_state != CrossState.ENRAGED:
		return false
	var player_is_dry: bool = not river.is_in_water(player.global_position + Vector3.UP * 0.22)
	if player_is_dry and _player_in_grab_range() and _can_see_player():
		if player.has_raised_drekavac_cross():
			_begin_recoil(CROSS_GRAB_RECOIL_TIME)
			return true
		if player.begin_drekavac_drag(self):
			cross_state = CrossState.DRAGGING
			chasing = false
			goal = Vector3.INF
			drag_damage_left = DRAG_DAMAGE_INTERVAL
			encounter_decision_left = 0.0
	_update_encounter_route(delta, cross_state == CrossState.ENRAGED)
	return true


func _player_in_grab_range() -> bool:
	return global_position.distance_to(player.global_position - Vector3.UP) <= GRAB_RANGE


func _cross_is_aimed_at_me(holder := player) -> bool:
	if not holder.has_raised_drekavac_cross():
		return false
	var from: Vector3 = holder.camera.global_position
	var target := global_position + Vector3.UP * (0.82 if cross_state == CrossState.RECOILING else 1.1)
	var offset := target - from
	if offset.length_squared() > CROSS_RANGE * CROSS_RANGE or (-holder.camera.global_basis.z).dot(offset.normalized()) < CROSS_AIM_DOT:
		return false
	var hit := _ray(from, target, [holder.get_rid()])
	return hit.is_empty() or hit.get("collider") == self


func _begin_recoil(duration := CROSS_RELEASE_GRACE) -> void:
	cross_state = CrossState.RECOILING
	cross_release_left = duration
	cross_exposure = 0.0
	encounter_decision_left = 0.0
	chasing = false
	alert_left = 0.0
	bridge_destination = -1
	run_left = 0.0
	is_screaming = false
	is_walking = false
	steering = Vector3.ZERO
	ground_speed = 0.0
	turn_lean = 0.0
	animation_player.speed_scale = 0.75
	animation_player.play("Idle", 0.18)
	$ScreamSound.stop()
	_set_rage_eyes(false)
	if cross_roar_left <= 0.0:
		cross_roar.play()
		cross_roar_left = cross_roar.stream.get_length()


func _begin_rage() -> void:
	if cross_state == CrossState.RECOILING and goal.is_finite():
		chasing = true
		chase_left = chase_limit
		unseen_time = 0.0
	else:
		goal = Vector3.INF
	cross_state = CrossState.ENRAGED
	encounter_decision_left = 0.0
	_set_rage_eyes(true)


func _begin_rage_charge() -> void:
	cross_state = CrossState.CHARGING
	rage_phase_left = RAGE_WINDUP + RAGE_CHARGE_DURATION
	encounter_decision_left = 0.0
	chasing = true
	goal = player.global_position
	steering = Vector3.ZERO
	_set_rage_eyes(true)
	cross_roar.stop()
	cross_roar_left = 0.0
	if scream_sound_enabled:
		$ScreamSound.play()


func _update_rage_charge(delta: float) -> void:
	rage_phase_left -= delta
	if rage_phase_left <= 0.0 or not player.can_be_captured() or river.is_in_water(player.global_position + Vector3.UP * 0.22):
		_end_rage_charge()
		return
	if rage_phase_left > RAGE_CHARGE_DURATION:
		goal = player.global_position
		_turn_toward(_flat_offset(goal), delta, 9.0)
		return
	if global_position.distance_to(player.global_position - Vector3.UP) <= RAGE_IMPACT_RANGE:
		var hit := _ray(global_position + Vector3.UP * 0.88, player.global_position, [get_rid()])
		if (hit.is_empty() or hit.get("collider") == player) and player.hit_by_drekavac_charge(self):
			_end_rage_charge()
			return
	_update_encounter_route(delta)


func _end_rage_charge() -> void:
	cross_state = CrossState.RECOVERING
	rage_phase_left = RAGE_RECOVERY
	chasing = false
	goal = Vector3.INF
	steering = Vector3.ZERO


func _update_encounter_route(delta: float, enraged := false) -> void:
	encounter_decision_left -= delta
	if encounter_decision_left > 0.0:
		return
	var elapsed := DECISION_INTERVAL - encounter_decision_left
	encounter_decision_left = DECISION_INTERVAL
	if enraged:
		_update_steering(elapsed, true)
		return
	if chasing:
		goal = player.global_position
	elif not goal.is_finite() or _flat_offset(goal).length() < 1.4 or steering.is_zero_approx():
		goal = _find_roam_goal()
	var waypoint := _bridge_waypoint(goal)
	var direction := _flat_offset(waypoint).normalized()
	steering = direction if bridge_destination >= 0 else _steer_toward(direction)


func _drag_player(delta: float) -> void:
	# Pull the player in the creature's wake. The player's capsule handles walls and props.
	var feet := global_position + global_basis.z.normalized() * 1.42
	var floor_height := walking_surface_height(feet)
	feet.y = minf(global_position.y + 0.24, floor_height) if is_finite(floor_height) else global_position.y
	player.follow_drekavac_drag(feet, global_position + Vector3.UP * 1.0, delta)
	drag_damage_left -= delta
	if drag_damage_left <= 0.0:
		drag_damage_left += DRAG_DAMAGE_INTERVAL
		if player.health <= DRAG_DAMAGE:
			player.end_capture()
			player.finish_capture("Drekavac dragged you into the forest.")
		else:
			player.take_damage(DRAG_DAMAGE)


func _set_rage_eyes(enabled: bool) -> void:
	if not is_instance_valid(eye_mesh):
		for mesh: MeshInstance3D in $Visual.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(i)
				var label := material.resource_name.to_lower() if material else ""
				if "deep-set eyes" in label or "pupils" in label or "clouded eye" in label:
					eye_mesh = mesh
					eye_surfaces[i] = mesh.get_surface_override_material(i)
			if is_instance_valid(eye_mesh):
				break
		if not is_instance_valid(eye_mesh):
			return
		enraged_eye_material = StandardMaterial3D.new()
		enraged_eye_material.albedo_color = Color(0.64, 0.015, 0.009)
		enraged_eye_material.roughness = 0.23
		enraged_eye_material.emission_enabled = true
		enraged_eye_material.emission = Color(1.0, 0.025, 0.011)
		enraged_eye_material.emission_energy_multiplier = 2.4
	for i: int in eye_surfaces:
		eye_mesh.set_surface_override_material(i, enraged_eye_material if enabled else eye_surfaces[i])


func _update_steering(elapsed: float, enraged := false) -> void:
	_voice_left = maxf(0.0, _voice_left - elapsed)
	if Party.in_game() and not chasing:
		_find_party_target()
	if chasing and not is_screaming and alert_left <= 0.0:
		chase_left -= elapsed
	var offset := _flat_offset(player.global_position)
	var distance := offset.length()
	var player_in_water: bool = river.is_in_water(player.global_position + Vector3.UP * 0.22)
	var in_sight := false
	if (enraged or recovery_left <= 0.0) and not player_in_water and not player.is_hiding() and player.health > 0 and distance <= sight_distance:
		var facing_target := (-global_basis.z).dot(offset.normalized()) > 0.27
		in_sight = (chasing or distance < NEARBY_AWARENESS or facing_target) and _can_see_player()
	if chasing and (chase_left <= 0.0 or player_in_water or distance > give_up_distance or player.health <= 0):
		_stop_chase()
	elif in_sight:
		unseen_time = 0.0
		goal = player.global_position
		if not chasing and grounded and not is_screaming:
			chasing = true
			chase_left = chase_limit
			run_left = 0.0
			alert_left = ALERT_TURN_TIME if not enraged and scream_cooldown_left <= 0.0 else 0.0
			whistle_left = 0.0
	elif chasing:
		unseen_time += elapsed
		if unseen_time >= LOST_SIGHT_TIME:
			_stop_chase()
	if is_screaming or alert_left > 0.0:
		_reset_steering_progress()
		steering = Vector3.ZERO
		return

	if not chasing:
		if _call_left > 0.0:
			_call_left -= elapsed
			if _flat_offset(_call_goal).length() <= 1.4:
				_call_left = 0.0
		if _call_left > 0.0:
			goal = _call_goal
			run_left = maxf(run_left, 1.0)
		elif whistle_left > 0.0 and _flat_offset(whistle_position).length() > 1.4:
			goal = whistle_position
		else:
			whistle_left = 0.0
			if _voice_left > 0.0 and _flat_offset(_voice_goal).length_squared() > 2.25:
				goal = _voice_goal
			elif not goal.is_finite() or _flat_offset(goal).length() < 1.4 or steering.is_zero_approx():
				goal = _find_roam_goal()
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


func _stop_chase() -> void:
	chasing = false
	recovery_left = chase_recovery
	goal = Vector3.INF
	alert_left = 0.0
	if bridge_destination >= 0:
		bridge_destination = 0 if bridge.distance_along(global_position) < bridge.length * 0.5 else 1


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
	run_left = randf_range(2.6, 4.2)


func _find_spawn_point() -> Vector3:
	var clearance := SphereShape3D.new()
	clearance.radius = 0.58
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.exclude = [get_rid()]
	var center := campfire.global_position if campfire else player.global_position
	var best_point := Vector3.INF
	var best_cover := 0
	for attempt in range(128):
		var offset := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(spawn_min_distance, spawn_max_distance)
		var point := _dry_ground(center + offset)
		if not point.is_finite():
			continue
		var player_offset := Vector2(point.x - player.global_position.x, point.z - player.global_position.z)
		if player_offset.length_squared() < SPAWN_PLAYER_CLEARANCE * SPAWN_PLAYER_CLEARANCE:
			continue
		query.transform.origin = point + Vector3.UP * 0.85
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			continue
		# Tree transforms remain available past streamed trunk collision.
		if not forest.nearby_tree_trunks(point, SPAWN_TREE_CLEARANCE).is_empty():
			continue
		var cover: int = forest.nearby_tree_trunks(point, SPAWN_TREE_RADIUS).size()
		if cover >= 8:
			return point
		if cover > best_cover:
			best_cover = cover
			best_point = point
	return best_point


func _find_roam_goal() -> Vector3:
	if _flat_offset(home).length() > roam_radius:
		return home
	if not bridge.heights.is_empty():
		var bank := bridge.entry_index(global_position)
		if bank >= 0 and _flat_offset(bridge.entry(bank)).length() < 19.0 and randf() < 0.25:
			var other_bank := bridge.entry(1 - bank)
			if _within_roam_area(other_bank):
				return other_bank
	for attempt in range(20):
		var direction := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var point := _dry_ground(global_position + direction * randf_range(16.0, 42.0))
		if point.is_finite() and _within_roam_area(point) and _heading_is_clear(direction, 4.0):
			return point
	# Lead the creature back toward its roaming area after a long chase.
	return home


func _within_roam_area(point: Vector3) -> bool:
	return Vector2(point.x - home.x, point.z - home.z).length_squared() <= roam_radius * roam_radius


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
	# Aim at the eyes so crouching behind cover hides the player.
	var target: Vector3 = player.camera.global_position
	return _sight_line.is_clear(self, player, eye, target)


func hear_voice(origin: Vector3, radius: float) -> void:
	if not spawned or chasing or global_position.distance_squared_to(origin) > radius * radius:
		return
	if river.is_in_water(origin + Vector3.UP * 0.22):
		return
	_voice_goal = origin
	_voice_left = 4.0


## A phone call gives the caller's exact place away at any distance. It runs there once it is not
## chasing anyone.
func hear_call(origin: Vector3) -> void:
	if not spawned:
		return
	var spot := _dry_ground(origin)
	for radius in range(2, 40, 2):
		if spot.is_finite():
			break
		for step in 12:
			var near := _dry_ground(origin + Vector3.FORWARD.rotated(Vector3.UP, step * TAU / 12.0) * radius)
			if near.is_finite():
				spot = near
				break
	if not spot.is_finite():
		return
	_call_goal = spot
	_call_left = 30.0 + _flat_offset(spot).length() * 2.5 / roaming_run_speed
	decision_left = 0.0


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
