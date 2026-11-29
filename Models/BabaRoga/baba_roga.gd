extends CharacterBody3D

const Player := preload("res://character_body_3d.gd")
const Flashlight := preload("res://Models/Flashlight/flashlight.gd")
const EyeDrop := preload("res://Items/baba_roga_eye.tscn")
const EyeModel := preload("res://Items/baba_roga_eye_model.tscn")
const Cauldron := preload("res://Models/BabaRoga/cauldron.gd")
const GRAB_RANGE := 1.75
const GRAB_TIME := 0.28
const DRAG_SPEED := 2.35
const DRAG_DISTANCE := 1.15
const DRAG_STALL_TIME := 5.0
const EAT_TIME := 1.15
const ESCAPE_STAGGER_TIME := 0.7
const RETARGET_INTERVAL := 0.25
const DETECTION_RANGE := 10.0
const FLEE_DURATION := 5.0
const DEFEAT_EXPOSURE := 3.0
const EYE_FLIGHT_TIME := 0.95
const CAULDRON_INTERVAL := 90.0
const STIR_DURATION := 5.0
enum State { SEARCH, CHASE, FLEE, DRAG, EAT, BLINDED, DEFEATED, CHECK_CAULDRON, STIR }
var state := State.SEARCH
var flee_time := 0.0
var search_time := 0.0
var roam_stage := 0
var navigation_ready := false
var stuck_time := 0.0
var progress_position := Vector3.ZERO
var flee_goal := Vector3.ZERO
var detection_cooldown := 0.0
var search_goal := Vector3.ZERO
var flee_direction := Vector3.FORWARD
# The model's default pose already adds 25 degrees of forward chest pitch.
const CROUCH_ANGLE := deg_to_rad(37.0)
const BITE_OPEN_ANGLE := 0.82
const STEP_HEIGHT := 0.45

@export var chase_speed: float = 3.0
@export var basement: Node3D

@onready var skeleton: Skeleton3D = $Model/BabaRogaRig/Skeleton3D
@onready var navigation: NavigationAgent3D = $NavigationAgent3D
@onready var roam_path_distance := navigation.path_desired_distance
@onready var chase_sound: AudioStreamPlayer3D = $ChaseSound
@onready var head_bone := skeleton.find_bone("Head")
@onready var jaw_bone := skeleton.find_bone("Jaw")
@onready var chest_bone := skeleton.find_bone("Chest")
@onready var head_rest := skeleton.get_bone_global_pose(head_bone).basis.get_rotation_quaternion()
@onready var jaw_rest := skeleton.get_bone_pose_rotation(jaw_bone)
@onready var chest_rest := skeleton.get_bone_global_pose(chest_bone).basis.get_rotation_quaternion()
@onready var shoulder_bones := [skeleton.find_bone("UpperArm_L"), skeleton.find_bone("UpperArm_R")]
@onready var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var target: Player
var retarget_time := 0.0
var grab_time := 0.0
var eat_time := 0.0
var drag_route: Array[Marker3D] = []
var drag_waypoint := -1
var drag_trail := PackedVector3Array()
var dragged_feet := Vector3.ZERO
var drag_checkpoint := Vector3.ZERO
var drag_stall_time := 0.0
var grab_cooldown := 0.0
var escape_stagger := 0.0
var flashlight_exposure := 0.0
var cauldron_time := CAULDRON_INTERVAL
var stir_time := 0.0
var cauldron_checkpoint := Vector3.ZERO
var cauldron_stall_time := 0.0
var leaving_cauldron := false
var defeat_eye: Node3D
var eye_velocity := Vector3.ZERO
var eye_flight_time := 0.0
var eye_exclusions: Array[RID] = []

@onready var grab_arm := skeleton.find_bone("UpperArm_R")
@onready var grab_arm_rest := skeleton.get_bone_pose_rotation(grab_arm)
@onready var right_forearm := skeleton.find_bone("Forearm_R")
@onready var right_hand := skeleton.find_bone("Hand_R")
@onready var right_eye := skeleton.find_bone("Eye_R")
@onready var cauldron := basement.get_node_or_null("Cauldron") as Cauldron if basement else null
@onready var cauldron_spot := basement.get_node_or_null("CauldronSpot") as Marker3D if basement else null
@onready var cauldron_exit := basement.get_node_or_null("CauldronExitCorner") as Marker3D if basement else null
@onready var basement_approach := basement.get_node_or_null("DragApproach") as Marker3D if basement else null


func _ready() -> void:
	if AdventureInventory.baba_roga_defeated:
		_set_defeated()
		$Model.hide()
		_spawn_eye.call_deferred()
	elif AdventureInventory.baba_roga_blinded:
		state = State.BLINDED


func apply_blinding_despair() -> bool:
	if state == State.BLINDED or state == State.DEFEATED:
		return false
	if state == State.DRAG or state == State.EAT:
		_release_player()
	_interrupt_cauldron_visit()
	AdventureInventory.baba_roga_blinded = true
	state = State.BLINDED
	target = null
	chase_sound.stop()
	velocity.x = 0.0
	velocity.z = 0.0
	return true


func _physics_process(delta: float) -> void:
	if state == State.BLINDED:
		_move_body(Vector3.ZERO, delta)
		_rest_upper_body(delta)
		var strong_beam := _find_illuminating_beam(true)
		if strong_beam:
			flashlight_exposure += delta
			if flashlight_exposure >= DEFEAT_EXPOSURE:
				_defeat(strong_beam.owner as Player)
		else:
			flashlight_exposure = move_toward(flashlight_exposure, 0.0, delta * 2.0)
		return
	cauldron_time = maxf(0.0, cauldron_time - delta)
	if state == State.DRAG or state == State.EAT:
		_update_capture(delta)
		return
	detection_cooldown = maxf(0.0, detection_cooldown - delta)
	grab_cooldown = maxf(0.0, grab_cooldown - delta)
	if escape_stagger > 0.0:
		escape_stagger -= delta
		_move_body(Vector3.ZERO, delta)
		_rest_upper_body(delta)
		return
	var beam := _find_illuminating_beam()
	if beam:
		target = beam.owner as Player
		flee_direction = global_position - target.global_position
		flee_direction.y = 0.0
		flee_direction = flee_direction.normalized()
		if flee_direction.is_zero_approx():
			flee_direction = global_basis.z
		if state != State.FLEE or global_position.distance_to(flee_goal) < 1.0:
			flee_goal = NavigationServer3D.map_get_closest_point(navigation.get_navigation_map(), global_position + flee_direction * 12.0)
		_interrupt_cauldron_visit()
		state = State.FLEE
		flee_time = FLEE_DURATION
		chase_sound.stop()

	if state == State.FLEE:
		flee_time -= delta
		_travel_to(flee_goal, delta)
		_rest_upper_body(delta)
		if flee_time <= 0.0:
			_start_search()
			detection_cooldown = 1.0
		return

	if state == State.CHASE and (not is_instance_valid(target) or target.health == 0):
		_start_search()

	if state == State.SEARCH or state == State.CHECK_CAULDRON or state == State.STIR:
		var nearby := _find_nearby_player()
		if nearby and detection_cooldown == 0.0:
			_interrupt_cauldron_visit()
			target = nearby
			state = State.CHASE
			retarget_time = 0.0
			chase_sound.play()
		else:
			if state == State.SEARCH and cauldron_time == 0.0 and cauldron and cauldron_spot:
				state = State.CHECK_CAULDRON
				cauldron_time = CAULDRON_INTERVAL
				cauldron_checkpoint = global_position
				cauldron_stall_time = 0.0
				retarget_time = 0.0
			match state:
				State.CHECK_CAULDRON:
					_check_cauldron(delta)
				State.STIR:
					_stir_cauldron(delta)
				_:
					_search(delta)
			return

	if grab_cooldown == 0.0 and is_instance_valid(basement) and _can_grab_player():
		if _begin_drag():
			return
	_follow_player(delta)
	_pose_upper_body(delta, 16.0)


func _start_search() -> void:
	state = State.SEARCH
	target = null
	search_time = 0.0
	retarget_time = 0.0
	chase_sound.stop()


func _check_cauldron(delta: float) -> void:
	var goal := cauldron_spot.global_position
	if global_position.distance_to(goal) < 0.14:
		state = State.STIR
		stir_time = 0.0
		_stir_cauldron(delta)
		return
	_travel_to(goal, delta)
	_rest_upper_body(delta)
	if global_position.distance_squared_to(cauldron_checkpoint) > 0.09:
		cauldron_checkpoint = global_position
		cauldron_stall_time = 0.0
	cauldron_stall_time += delta
	if cauldron_stall_time >= 5.0:
		cauldron_time = 5.0
		_start_search()


func _stir_cauldron(delta: float) -> void:
	stir_time += delta
	_move_body(Vector3.ZERO, delta)
	_face_toward(cauldron.global_position, delta)
	var blend := 1.0 - exp(-10.0 * delta)
	_rotate_bone(chest_bone, Quaternion(Vector3.RIGHT, CROUCH_ANGLE + 0.12) * chest_rest, blend)
	_rotate_bone(head_bone, Quaternion(Vector3.RIGHT, 0.32) * head_rest, blend)

	var angle := stir_time * TAU * 0.65
	var tip := cauldron.stir_point(angle)
	var grip := tip + Vector3.UP * 0.46 - global_basis.z * 0.40 - global_basis.x * 0.16
	_pose_right_arm(skeleton.to_local(grip), Vector3(0.0, -0.34, 1.0).normalized(), blend)
	var palm := skeleton.to_global(skeleton.get_bone_global_pose(right_hand).origin)
	cauldron.stir(palm + global_basis.z * 0.06, tip)
	if stir_time >= STIR_DURATION:
		_stop_stirring()
		leaving_cauldron = is_instance_valid(cauldron_exit)
		_start_search()


func _pose_right_arm(grip: Vector3, hand_direction: Vector3, blend: float) -> void:
	var shoulder := skeleton.get_bone_global_pose(grab_arm).origin
	var upper_length := skeleton.get_bone_rest(right_forearm).origin.length()
	var forearm_length := skeleton.get_bone_rest(right_hand).origin.length()
	var toward_grip := shoulder.direction_to(grip)
	var reach := clampf(shoulder.distance_to(grip), 0.08, upper_length + forearm_length - 0.002)
	# Bend her elbow out to the side to keep her sleeve clear of her chest.
	var bend := (Vector3.LEFT + Vector3.DOWN * 0.65).slide(toward_grip).normalized()
	var along := (reach * reach + upper_length * upper_length - forearm_length * forearm_length) / (2.0 * reach)
	var elbow := shoulder + toward_grip * along + bend * sqrt(maxf(upper_length * upper_length - along * along, 0.0))
	_aim_arm_bone(grab_arm, shoulder.direction_to(elbow), blend)
	var forearm_start := skeleton.get_bone_global_pose(right_forearm).origin
	_aim_arm_bone(right_forearm, forearm_start.direction_to(shoulder + toward_grip * reach), blend)
	_aim_arm_bone(right_hand, hand_direction, blend)


func _aim_arm_bone(bone: int, direction: Vector3, blend: float) -> void:
	var rest := skeleton.get_bone_global_rest(bone).basis.orthonormalized()
	var aim := Quaternion(rest.y, direction) * rest.get_rotation_quaternion()
	_rotate_bone(bone, aim, blend)


func _stop_stirring() -> void:
	cauldron.stop_stirring()
	skeleton.set_bone_pose_rotation(grab_arm, grab_arm_rest)
	skeleton.reset_bone_pose(right_forearm)
	skeleton.reset_bone_pose(right_hand)


func _interrupt_cauldron_visit() -> void:
	leaving_cauldron = false
	if state == State.CHECK_CAULDRON:
		cauldron_time = 0.0
	elif state == State.STIR:
		_stop_stirring()


func _find_nearby_player() -> Player:
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as Player
		if player == null or player.health == 0:
			continue
		var feet := player.global_position - Vector3.UP
		if global_position.distance_squared_to(feet) > DETECTION_RANGE * DETECTION_RANGE:
			continue
		var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, player.global_position, 1, [get_rid(), player.get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return player
	return null


func _search(delta: float) -> void:
	var map := navigation.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_regions(map).is_empty():
		_move_body(Vector3.ZERO, delta)
		return
	if not navigation_ready and NavigationServer3D.map_get_closest_point(map, global_position).distance_to(global_position) > 1.0:
		_move_body(Vector3.ZERO, delta)
		return
	navigation_ready = true
	stuck_time += delta
	if stuck_time >= 3.0:
		if global_position.distance_to(progress_position) < 0.35:
			search_time = 0.0
		progress_position = global_position
		stuck_time = 0.0
	if search_time == 0.0 or global_position.distance_to(search_goal) < 0.7:
		search_goal = _choose_roaming_goal(map)
		search_time = 1.0
	_travel_to(search_goal, delta)
	_rest_upper_body(delta)


func _choose_roaming_goal(map: RID) -> Vector3:
	if leaving_cauldron:
		var corner := cauldron_exit.global_position
		if global_position.distance_to(corner) >= 0.65:
			return corner
		leaving_cauldron = false
	# Visit the ground floor and leave the house before roaming the woods.
	if roam_stage == 0:
		if global_position.y > 1.5:
			return NavigationServer3D.map_get_closest_point(map, global_position - Vector3.UP * 4.0)
		roam_stage = 1
	if roam_stage == 1:
		for door in get_tree().get_nodes_in_group("interactable_door"):
			var exit_goal := NavigationServer3D.map_get_closest_point(map, door.to_global(Vector3(0.65, 0, 5.0)))
			if global_position.distance_to(exit_goal) > 1.5:
				return exit_goal
			roam_stage = 2
	for attempt in 20:
		var woods := get_tree().get_first_node_in_group("roaming_woods") as NavigationRegion3D
		var candidate := NavigationServer3D.region_get_random_point(woods.get_region_rid(), navigation.navigation_layers, true) if woods else NavigationServer3D.map_get_random_point(map, navigation.navigation_layers, true)
		var distance := global_position.distance_to(candidate)
		if distance < 8.0 or distance > 65.0:
			continue
		var path := NavigationServer3D.map_get_path(map, global_position, candidate, true)
		if path.size() > 1 and path[path.size() - 1].distance_to(candidate) < 0.8:
			return candidate
	return NavigationServer3D.map_get_closest_point(map, global_position)

func _rest_upper_body(delta: float) -> void:
	var blend := 1.0 - exp(-8.0 * delta)
	_rotate_bone(chest_bone, Quaternion(Vector3.RIGHT, CROUCH_ANGLE) * chest_rest, blend)
	_rotate_bone(head_bone, head_rest, blend)

func _beam_is_on(beam: SpotLight3D) -> bool:
	return is_instance_valid(beam) and beam.is_visible_in_tree() and beam.light_energy > 0.0


func _find_illuminating_beam(high_only := false) -> SpotLight3D:
	for node in get_tree().get_nodes_in_group("player_flashlight"):
		var beam := node as Flashlight
		if not _beam_is_on(beam) or (high_only and beam.mode != Flashlight.Mode.HIGH):
			continue
		var player := beam.owner as Player
		if player == null or player.health == 0 or not player.is_in_group("player"):
			continue

		var exclusions: Array[RID] = [player.get_rid(), get_rid()]
		for pane in get_tree().get_nodes_in_group("flashlight_transparent"):
			exclusions.append(pane.get_rid())
		var forward := -beam.global_basis.z.normalized()
		var cone_edge := cos(deg_to_rad(beam.spot_angle))
		var head_pose := skeleton.get_bone_global_pose(head_bone)
		var chest_pose := skeleton.get_bone_global_pose(chest_bone)
		var samples := [
			skeleton.to_global(head_pose * Vector3(0, 0.10, 0.14)),
			skeleton.to_global(chest_pose * Vector3(0, 0.08, 0.12)),
			to_global(Vector3(0, 0.82, 0)),
		]
		for bone in shoulder_bones:
			samples.append(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin))
		for sample: Vector3 in samples:
			var offset := sample - beam.global_position
			if offset.length_squared() > beam.spot_range * beam.spot_range:
				continue
			if forward.dot(offset.normalized()) < cone_edge:
				continue

			var ray := PhysicsRayQueryParameters3D.create(beam.global_position, sample)
			ray.exclude = exclusions
			ray.hit_from_inside = true
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				return beam
	return null


func _defeat(player: Player) -> void:
	eye_exclusions.assign([get_rid(), player.get_rid()])
	var floor_ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 2.5, 1, eye_exclusions)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(floor_ray)
	AdventureInventory.baba_roga_drop_position = floor_hit.get("position", global_position)
	AdventureInventory.baba_roga_defeated = true
	_set_defeated()

	var toward_player := global_position.direction_to(player.global_position)
	var face_angle := rotation.y + angle_difference(rotation.y, atan2(toward_player.x, toward_player.z))
	var defeat := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	defeat.tween_method(_reach_for_eye, 0.0, 1.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	defeat.parallel().tween_property(self, "rotation:y", face_angle, 0.32)
	defeat.tween_interval(0.12)
	defeat.tween_callback(_take_eye)
	defeat.tween_method(_pull_eye_free, 0.0, 1.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	defeat.tween_interval(0.22)
	defeat.tween_method(_swing_eye, 0.0, 1.0, 0.18)
	defeat.tween_callback(_throw_eye)
	defeat.tween_method(_advance_thrown_eye, 0.0, EYE_FLIGHT_TIME, EYE_FLIGHT_TIME)
	defeat.parallel().tween_method(_follow_through, 0.0, 1.0, 0.20)
	defeat.parallel().tween_property($Model, "rotation:z", -1.49, 0.55).set_delay(0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	defeat.tween_callback(_finish_defeat.bind(player))


func _eye_socket() -> Vector3:
	return skeleton.get_bone_global_pose(right_eye).origin + Vector3(0.0, 0.0, 0.045)


func _reach_for_eye(weight: float) -> void:
	_rotate_bone(head_bone, Quaternion(Vector3.BACK, -0.16) * head_rest, weight)
	skeleton.set_bone_pose_rotation(jaw_bone, jaw_rest * Quaternion(Vector3.RIGHT, 0.37 * weight))
	var wrist := _eye_socket() - Vector3(0.0, 0.092, 0.05)
	_pose_right_arm(wrist, Vector3(0.0, 0.88, 0.47).normalized(), weight)


func _take_eye() -> void:
	skeleton.set_bone_pose_scale(right_eye, Vector3.ONE * 0.001)
	for finger in ["Index", "Middle", "Ring", "Little"]:
		for joint in range(1, 4):
			var bone := skeleton.find_bone("%s%d_R" % [finger, joint])
			var rest := skeleton.get_bone_pose_rotation(bone)
			skeleton.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, -0.43))
	defeat_eye = EyeModel.instantiate() as Node3D
	add_child(defeat_eye)
	defeat_eye.global_position = skeleton.to_global(_eye_socket())
	defeat_eye.scale = Vector3.ONE * 0.48


func _pull_eye_free(weight: float) -> void:
	var socket_wrist := _eye_socket() - Vector3(0.0, 0.092, 0.05)
	var held_wrist := Vector3(-0.55, 1.39, 0.37)
	var hand_direction := Vector3(-0.18 * weight, 0.88, 0.47).normalized()
	_pose_right_arm(socket_wrist.lerp(held_wrist, weight), hand_direction, 1.0)
	_hold_eye_in_hand()


func _swing_eye(weight: float) -> void:
	var wrist := Vector3(-0.55, 1.39, 0.37).lerp(Vector3(-0.42, 1.04, 0.49), weight)
	_pose_right_arm(wrist, Vector3(-0.18, 0.88, 0.47).lerp(Vector3(-0.1, -0.36, 1.0), weight).normalized(), 1.0)
	_hold_eye_in_hand()


func _hold_eye_in_hand() -> void:
	var hand := skeleton.get_bone_global_pose(right_hand)
	defeat_eye.global_position = skeleton.to_global(hand * Vector3(0.0, 0.082, 0.025))


func _throw_eye() -> void:
	eye_velocity = global_basis.z * 2.9 - global_basis.x * 1.15 - Vector3.UP * 1.8
	eye_flight_time = 0.0


func _follow_through(weight: float) -> void:
	var wrist := Vector3(-0.42, 1.04, 0.49).lerp(Vector3(-0.40, 0.86, 0.23), weight)
	_pose_right_arm(wrist, Vector3(-0.1, -0.36, 1.0).lerp(Vector3.DOWN, weight).normalized(), 1.0)
	skeleton.set_bone_pose_rotation(jaw_bone, jaw_rest * Quaternion(Vector3.RIGHT, 0.37 * (1.0 - weight)))


func _advance_thrown_eye(time: float) -> void:
	if not defeat_eye or time <= eye_flight_time:
		return
	var delta := time - eye_flight_time
	eye_flight_time = time
	eye_velocity.y -= gravity * delta
	var current := defeat_eye.global_position
	var next := current + eye_velocity * delta
	var radius_offset := Vector3.DOWN * 0.07
	var sweep := PhysicsRayQueryParameters3D.create(current + radius_offset, next + radius_offset, 1, eye_exclusions)
	var hit := get_world_3d().direct_space_state.intersect_ray(sweep)
	if not hit.is_empty():
		var normal: Vector3 = hit.normal
		if normal.y > 0.55:
			AdventureInventory.baba_roga_drop_position = hit.position
			_finish_eye_drop()
			return
		eye_velocity = eye_velocity.slide(normal) * 0.45
		next = hit.position - radius_offset + normal * 0.09
	defeat_eye.global_position = next
	defeat_eye.rotate_x(delta * 15.0)
	defeat_eye.rotate_z(delta * 7.0)
	defeat_eye.scale = Vector3.ONE * lerpf(0.48, 0.94, smoothstep(0.0, 0.35, time))


func _finish_eye_drop() -> void:
	defeat_eye.queue_free()
	defeat_eye = null
	_spawn_eye()


func _finish_defeat(player: Player) -> void:
	if defeat_eye:
		_finish_eye_drop()
	$Model.hide()
	if is_instance_valid(player):
		player.show_interaction_message("Baba Roga dropped her eye.")


func _set_defeated() -> void:
	state = State.DEFEATED
	target = null
	velocity = Vector3.ZERO
	chase_sound.stop()
	remove_from_group("baba_roga")
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	set_physics_process(false)


func _spawn_eye() -> void:
	var room := get_parent() as Node3D
	if room.has_node("BabaRogasEye"):
		return
	var eye := EyeDrop.instantiate() as Area3D
	eye.position = room.to_local(AdventureInventory.baba_roga_drop_position + Vector3.UP * 0.035)
	room.add_child(eye)


func _pose_upper_body(delta: float, turn_speed: float) -> void:
	var eyes := target.get_node_or_null("Head") as Node3D
	var look_at_position := eyes.global_position if eyes else target.global_position
	var direction := skeleton.to_local(look_at_position) - skeleton.get_bone_global_pose(chest_bone).origin
	if direction.is_zero_approx():
		return

	# The rig faces +Z. Positive pitch bends the chest forward around its base.
	var yaw := clampf(atan2(direction.x, direction.z), -1.45, 1.45)
	var turn := Quaternion(Vector3.UP, yaw)
	var blend := 1.0 - exp(-turn_speed * delta)
	_rotate_bone(chest_bone, turn * Quaternion(Vector3.RIGHT, CROUCH_ANGLE) * chest_rest, blend)

	var head_origin := skeleton.get_bone_global_pose(head_bone).origin
	var head_direction := (skeleton.to_local(look_at_position) - head_origin).normalized()
	var pitch := clampf(0.26 - asin(clampf(head_direction.y, -1.0, 1.0)), 0.12, 0.75)
	_rotate_bone(head_bone, turn * Quaternion(Vector3.RIGHT, pitch) * head_rest, blend)


func _rotate_bone(bone: int, desired: Quaternion, blend: float) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var current := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, current.slerp(parent_rotation.inverse() * desired, blend))


func _player_feet() -> Vector3:
	return target.global_position - Vector3.UP


func _can_grab_player() -> bool:
	if global_position.distance_squared_to(_player_feet()) > GRAB_RANGE * GRAB_RANGE:
		return false
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, target.global_position)
	ray.exclude = [get_rid(), target.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _begin_drag() -> bool:
	if not target.begin_capture(self):
		return false
	add_collision_exception_with(target)
	state = State.DRAG
	chase_sound.stop()
	grab_time = GRAB_TIME
	retarget_time = 0.0
	drag_route.assign([
		basement.get_node("DragApproach"),
		basement.get_node("DragStairTop"),
		basement.get_node("DragStairBottom"),
		basement.get_node("FeedingSpot"),
	])
	drag_waypoint = 0
	var floor_box := basement.get_node("Floor") as CSGBox3D
	var floor_offset := floor_box.to_local(global_position)
	var above_basement_floor := absf(floor_offset.x) < floor_box.size.x * 0.5 and absf(floor_offset.z) < floor_box.size.z * 0.5
	if above_basement_floor and global_position.y < drag_route[0].global_position.y - 0.35:
		var at_stairs := absf(basement.to_local(global_position).z - drag_route[2].position.z) < 0.85
		drag_waypoint = 2 if at_stairs else 3
	dragged_feet = _player_feet()
	drag_trail = PackedVector3Array([dragged_feet])
	drag_checkpoint = global_position
	drag_stall_time = 0.0
	return true


func _update_capture(delta: float) -> void:
	if not is_instance_valid(target) or target.health == 0:
		_release_player()
		return
	if target.update_struggle(delta):
		_release_player()
		escape_stagger = ESCAPE_STAGGER_TIME
		return
	if state == State.EAT:
		_eat_player(delta)
		return
	var arm_pose := grab_arm_rest * Quaternion(Vector3.RIGHT, deg_to_rad(-68.0))
	skeleton.set_bone_pose_rotation(grab_arm, skeleton.get_bone_pose_rotation(grab_arm).slerp(arm_pose, minf(delta * 9.0, 1.0)))
	if grab_time > 0.0:
		grab_time -= delta
		_face_toward(target.global_position, delta)
		_pose_upper_body(delta, 16.0)
		_move_body(Vector3.ZERO, delta)
		target.follow_capture(dragged_feet, _head_position(), delta)
		return

	_rest_upper_body(delta)
	var goal := drag_route[drag_waypoint].global_position
	var arrival_radius := 0.65 if drag_waypoint == 0 else 0.24
	if global_position.distance_to(goal) < arrival_radius:
		drag_waypoint += 1
		drag_stall_time = 0.0
		if drag_waypoint == drag_route.size():
			state = State.EAT
			eat_time = 0.0
			return
		goal = drag_route[drag_waypoint].global_position

	if drag_waypoint == 0:
		_travel_to(goal, delta)
	else:
		var movement := goal - global_position
		movement.y = 0.0
		_face_toward(goal, delta)
		_move_body(movement.limit_length(DRAG_SPEED * delta) / (DRAG_SPEED * delta), delta)
	_update_drag_trail()
	target.follow_capture(dragged_feet, _head_position(), delta)

	if global_position.distance_squared_to(drag_checkpoint) > 0.0225:
		drag_checkpoint = global_position
		drag_stall_time = 0.0
	drag_stall_time += delta
	if drag_stall_time >= DRAG_STALL_TIME:
		_release_player()


func _update_drag_trail() -> void:
	# Follow the same route around corners and down the steps.
	if drag_trail[-1].distance_squared_to(global_position) > 0.0001:
		drag_trail.append(global_position)
	var remaining := DRAG_DISTANCE
	for i in range(drag_trail.size() - 1, 0, -1):
		var segment := drag_trail[i].distance_to(drag_trail[i - 1])
		if segment >= remaining:
			dragged_feet = drag_trail[i].lerp(drag_trail[i - 1], remaining / segment)
			drag_trail = drag_trail.slice(i - 1)
			return
		remaining -= segment


func _eat_player(delta: float) -> void:
	eat_time += delta
	var lunge := smoothstep(0.55, EAT_TIME, eat_time)
	var toward_player := (dragged_feet - global_position).slide(Vector3.UP).normalized()
	_move_body(toward_player * lunge * 0.65, delta)
	_face_toward(target.global_position, delta)
	var blend := 1.0 - exp(-10.0 * delta)
	_rotate_bone(chest_bone, Quaternion(Vector3.RIGHT, CROUCH_ANGLE + lunge * 0.72) * chest_rest, blend)
	_rotate_bone(head_bone, Quaternion(Vector3.RIGHT, lunge * 0.55) * head_rest, blend)
	var bite := smoothstep(0.35, 0.85, eat_time) * (1.0 - smoothstep(1.02, EAT_TIME, eat_time))
	skeleton.set_bone_pose_rotation(jaw_bone, jaw_rest * Quaternion(Vector3.RIGHT, BITE_OPEN_ANGLE * bite))
	var mouth := skeleton.to_global(skeleton.get_bone_global_pose(jaw_bone).origin)
	target.follow_capture(dragged_feet, mouth, delta)
	if eat_time >= EAT_TIME:
		target.finish_capture()


func _head_position() -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(head_bone).origin)


func _face_toward(point: Vector3, delta: float, turn_speed: float = 9.0) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * turn_speed))


func _release_player() -> void:
	if is_instance_valid(target):
		remove_collision_exception_with(target)
		target.end_capture()
	drag_trail.clear()
	drag_route.clear()
	skeleton.set_bone_pose_rotation(grab_arm, grab_arm_rest)
	skeleton.set_bone_pose_rotation(jaw_bone, jaw_rest)
	grab_cooldown = 2.0
	_start_search()


func _current_chase_speed() -> float:
	var mental_health := target.mental_health if is_instance_valid(target) else 100.0
	if mental_health <= 20.0:
		return chase_speed + 5.0
	if mental_health < 40.0:
		return chase_speed + 3.0
	if mental_health < 60.0:
		return chase_speed + 2.0
	if mental_health < 80.0:
		return chase_speed + 1.0
	return chase_speed


func _follow_player(delta: float) -> void:
	_travel_to(_player_feet(), delta)


func _travel_to(goal: Vector3, delta: float) -> void:
	for door in get_tree().get_nodes_in_group("interactable_door"):
		var center: Vector3 = door.pivot.to_global(Vector3(0.65, 1.0, -0.1))
		if not door.is_open and not door.locked and center.distance_to(global_position + Vector3.UP) < 2.0:
			door.toggle()
	var map := navigation.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_regions(map).is_empty():
		_move_body(Vector3.ZERO, delta)
		return
	retarget_time -= delta
	var target_tolerance := 0.05 if state == State.CHECK_CAULDRON else 0.4
	# Follow the ground-floor corner closely, while allowing for height changes on the steps.
	var near_stair_corner := false
	if basement_approach and (state == State.SEARCH or state == State.CHECK_CAULDRON):
		var offset := global_position - basement_approach.global_position
		near_stair_corner = absf(offset.y) < 0.35 and offset.length_squared() < 16.0
	navigation.path_desired_distance = 0.28 if near_stair_corner else roam_path_distance
	if retarget_time <= 0.0 and navigation.target_position.distance_to(goal) > target_tolerance:
		navigation.target_position = goal
		retarget_time = RETARGET_INTERVAL
	var next := navigation.get_next_path_position()
	var movement := next - global_position
	movement.y = 0.0
	if navigation.is_navigation_finished():
		movement = Vector3.ZERO
		if state == State.CHECK_CAULDRON and global_position.distance_to(goal) < 0.65:
			movement = (goal - global_position).slide(Vector3.UP)
	var distance := movement.length()
	movement = movement.normalized() * minf(1.0, distance / maxf(_movement_speed() * delta, 0.001))
	_face_toward(global_position + movement, delta, 6.0)
	_move_body(movement, delta)

func _movement_speed() -> float:
	if state == State.DRAG or state == State.EAT:
		return DRAG_SPEED
	var speed := chase_speed * 0.65 if state == State.SEARCH or state == State.CHECK_CAULDRON else _current_chase_speed()
	if state == State.FLEE:
		speed = maxf(speed, 8.0)
	return speed


func _move_body(movement: Vector3, delta: float) -> void:
	var speed := _movement_speed()
	velocity.x = movement.x * speed
	velocity.z = movement.z * speed
	velocity.y = minf(velocity.y, 0.0) - gravity * delta
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if is_on_floor() and not motion.is_zero_approx():
		_step_up(motion)
	move_and_slide()


func _step_up(motion: Vector3) -> void:
	if not test_move(global_transform, motion):
		return
	var lift := Vector3.UP * STEP_HEIGHT
	if test_move(global_transform, lift):
		return

	var forward := motion.normalized() * 0.20
	var raised := global_transform.translated(lift)
	if test_move(raised, forward):
		return

	var landing := raised.translated(forward)
	var floor_hit := KinematicCollision3D.new()
	if not test_move(landing, -lift, floor_hit):
		return
	if floor_hit.get_normal().dot(Vector3.UP) < cos(floor_max_angle):
		return

	var step := (lift + floor_hit.get_travel()).y
	if step > 0.02:
		global_position += forward + Vector3.UP * (step + safe_margin)
