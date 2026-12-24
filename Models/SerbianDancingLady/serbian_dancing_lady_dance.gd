extends CharacterBody3D

enum State { PATROL, DANCING, CHASING, ROOF_CAPTURE, INDOOR_CAPTURE, NOTICING }

## What the broken gramophones have made of her. After the last one she dances again, for herself.
enum Stage { DANCES, FRENZY, WATCHES, SILENCE }

const DANCE: StringName = &"SerbianDance"
const WALK: StringName = &"StreetWalk"
## Ground speed of the StreetWalk clip (tools/blender/walk_cycles.py). Playing it at
## speed / WALK_CLIP_SPEED keeps her planted foot still on the ground.
const WALK_CLIP_SPEED := 1.2
const RUN_CLIP_SPEED := 6.45
const HURRY: StringName = &"Locomotion/StreetRun"
const RUN: StringName = &"StreetRun"
const STARE: StringName = &"Locomotion/Stare"
const ROOF_THROW: StringName = &"RoofThrow"
const RoofGrin = preload("res://Models/SerbianDancingLady/roof_grin.gd")
const RoofCutscene = preload("res://Models/SerbianDancingLady/roof_throw_cutscene.gd")
const Aura = preload("res://Models/SerbianDancingLady/lady_aura.gdshader")
const StepUp := preload("res://Models/step_up.gd")
const Stride := preload("res://Models/Player/sprint_stride.gd")
const INDOOR_ATTACK: StringName = &"GrabShakeEat"
const WORLD_SOLIDS := 1
const DANCE_UPLIGHT_LAYER := 1 << 11
const CitySightLines = preload("res://Models/SerbianDancingLady/city_sight_lines.gd")
const EYE_HEIGHT := 1.50
const TORSO_HEIGHT := 1.15
const WAYPOINT_RADIUS := 0.12
const DANCE_COOLDOWN := 10.0
const FRENZY_SPEED := 1.5
const FRENZY_COOLDOWN := 6.0
## Her corners lie outside chase_start_range, so she never starts a chase from one by herself.
const WATCH_NEAREST := 20.0
const WATCH_FARTHEST := 32.0
const WATCH_TIME := 14.0
const STARE_ARMS_IN := 14.0
const STARE_TILT := 16.0
## How long she lets the player stare back before she leaves for another corner.
const WATCH_STARED_AT := 3.0
const CHASE_CATCH_DISTANCE := 0.55
const CHASE_RELEASE_MARGIN := 8.0
const CHASE_SIGHT_GRACE := 1.8
const FOLLOW_RADIUS := 50.0
const FOLLOW_REPLAN_DISTANCE := 4.0
const FOLLOW_LEG_TIME := 8.0
## RoofThrow beats, authored in Blender (RefMatch/scripts/throw/throw_anim.py): grab in the street,
## cut to the roof at 0.35, hoist, savour, coil back over her right shoulder, shove at 2.76,
## then lean over the ledge to watch the fall. The player rides her hands until the release.
const ROOF_TELEPORT_TIME := 0.35
const ROOF_SMILE_START := 0.52
const ROOF_SMILE_END := 6.0
const ROOF_WINDUP_START := 2.0
const ROOF_WINDUP_PEAK := 2.56
const ROOF_RELEASE_TIME := 2.76
## The player's feet sit this far in front of and below her hands while she holds them, so the
## camera sits between her hands at about her eye level.
const ROOF_GRIP_FORWARD := 0.05
const ROOF_GRIP_DROP := 0.70
## The beat between "she sees me" and "she runs": she freezes, the song stops,
## her head turns to the player, then one hard step and the chase.
const NOTICE_TIME := 1.05
const NOTICE_STOMP := 0.78
const NOTICE_HEAD_TURN := 0.32
const MAX_HEAD_YAW := 1.15
const STOMP := preload("res://SFX/Footsteps/stone.res")
const Tones := preload("res://SFX/ambience_tones.gd")

@export var patrol_waypoints := PackedVector3Array()
@export var walk_speed := 1.75
@export var sight_range := 38.0
## How close the player can get (in the open, in front of her) before she notices and runs.
@export var chase_start_range := 16.0

@onready var animation_player: AnimationPlayer = $Visual/AnimationPlayer
@onready var body_shape: CollisionShape3D = $CollisionShape3D
@onready var dance_music: AudioStreamPlayer3D = $DanceMusic
@onready var jumpscare: AudioStreamPlayer3D = $Jumpscare
@onready var _skeleton := $Visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D

var stage := Stage.DANCES
var _state := State.PATROL
## Set by the chapter's scripted moments (the opening glimpse); the AI waits.
const CALL_SPEED := 4.4

var scripted := false
var _notice_time := 0.0
var _notice_stomped := false
var _gaze_rest := Quaternion.IDENTITY
var _neck_rest := Quaternion.IDENTITY
var _neck_bone := -1
var _gazing := false
var _sight := CitySightLines.new()
var _player: CharacterBody3D
var _camera: Camera3D
var _excluded: Array[RID] = []
var _waypoint := 0
var _patrol_position: Vector3
var _cooldown_left := 0.0
var _dance_was_watched := false
var _indoor_witness: Node3D
var _roof_grin: Node3D
var _roof_cutscene: Node3D
var _city: Node3D
var _prey_check_left := 0.0
var _route_point: Vector3
var _route_refresh_left := 0.0
var _last_seen_feet: Vector3
var _lost_sight_left := 0.0
var _follow_center := Vector2.INF
var _follow_target := Vector3.INF
var _voice_goal := Vector3.INF
var _voice_left := 0.0
var _call_goal := Vector3.INF
var _call_left := 0.0
var _follow_leg_left := 0.0
var _watch_spot := Vector3.INF
var _watch_left := 0.0
var _watch_search_left := 0.0
var _stared_at := 0.0
var _catch_center_distance := CHASE_CATCH_DISTANCE
var _grab_origin: Vector3
var _capture_time := 0.0
var _bite_impact := false
var _head_bone := -1
var _chest_bone := -1
var _dance_glow: Node3D
var _dance_pool: MeshInstance3D
var _mouth_offset: Vector3
var _street_step_rise := 0.0
var _steps := StepUp.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_head_bone = _skeleton.find_bone("Head")
	_neck_bone = _skeleton.find_bone("Neck")
	_chest_bone = _skeleton.find_bone("Chest")
	_mouth_offset = _skeleton.get_bone_global_rest(_head_bone).affine_inverse() * Vector3(0.0, 1.50, 0.088)
	if patrol_waypoints.is_empty():
		animation_player.get_animation(DANCE).loop_mode = Animation.LOOP_LINEAR
		animation_player.play(DANCE)
		set_physics_process(false)
		return
	_prepare_dance_glow()
	animation_player.get_animation(DANCE).loop_mode = Animation.LOOP_NONE
	animation_player.animation_finished.connect(_on_animation_finished)
	animation_player.get_animation(WALK).loop_mode = Animation.LOOP_LINEAR
	_prepare_run()
	_prepare_stare()
	animation_player.animation_started.connect(_on_animation_started)
	_city = get_parent_node_3d()
	_sight.index_buildings(get_parent())
	floor_snap_length = 0.25
	animation_player.play(WALK)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
		if _player:
			_hunt(_player)
	if scripted:
		return
	if _state == State.ROOF_CAPTURE:
		_update_roof_capture(delta)
		return
	if _state == State.INDOOR_CAPTURE:
		_update_indoor_capture(delta)
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	if Party.in_game() and _state == State.PATROL:
		_choose_prey(delta)
	if is_instance_valid(_camera) and (_camera.current or _player.online_replica):
		_update_city_encounter(delta)
	if _state == State.PATROL:
		_follow_street(delta)
	elif _state == State.DANCING or _state == State.NOTICING:
		velocity.x = 0.0
		velocity.z = 0.0
	elif _state != State.CHASING:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	move_and_slide()
	if _street_step_rise > 0.0:
		apply_floor_snap()
		_street_step_rise = 0.0


func _hunt(prey: CharacterBody3D) -> void:
	_player = prey
	var player_body: CapsuleShape3D = _player.get_node(^"CollisionShape3D").shape
	_catch_center_distance = CHASE_CATCH_DISTANCE + player_body.radius + body_shape.shape.radius
	_camera = _player.get_node_or_null(^"Head/Camera3D") as Camera3D
	_excluded.assign([get_rid()])
	for player: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
		_excluded.append(player.get_rid())


static func stage_for(broken: int, total: int) -> Stage:
	if broken >= total:
		return Stage.DANCES
	if broken == total - 1:
		return Stage.SILENCE
	if broken * 3 >= total * 2:
		return Stage.WATCHES
	return Stage.FRENZY if broken * 3 >= total else Stage.DANCES


## Every game in a party calls this for itself, because each one hears of every broken gramophone.
func set_stage(broken: int, total: int) -> void:
	stage = stage_for(broken, total)
	dance_music.pitch_scale = 1.2 if stage == Stage.FRENZY else 1.0
	if stage == Stage.SILENCE:
		_cut_music()


func _only_watches() -> bool:
	return stage in [Stage.WATCHES, Stage.SILENCE]


func _dance_speed() -> float:
	return FRENZY_SPEED if stage == Stage.FRENZY else 1.0


## The clip decides her light, so that a party guest, who is only told which clip to play, sees it too.
func _on_animation_started(clip: StringName) -> void:
	_set_dance_glow(clip in [DANCE, STARE])
	_dance_pool.visible = clip == DANCE
	if Party.in_game() and not Party.is_leader():
		animation_player.speed_scale = _dance_speed() if clip == DANCE else 1.0


## In co-op she goes for the nearest living friend. Anyone safe from her counts as far away.
func _choose_prey(delta: float) -> void:
	_prey_check_left -= delta
	if _prey_check_left > 0.0:
		return
	_prey_check_left = 0.4
	var best := _player
	var shortest := INF
	for candidate: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
		if candidate.health <= 0:
			continue
		var distance := global_position.distance_to(candidate.global_position)
		if candidate == _player:
			distance -= 4.0  # so she does not dither between two friends side by side
		if candidate.is_hiding() or _city.is_refuge(_city.building_at(candidate.global_position - Vector3.UP)):
			distance += 1000.0
		if distance < shortest:
			shortest = distance
			best = candidate
	if best != _player:
		_hunt(best)


## The car or other cover the player is in. A friend's game does not say which, so it is the nearest car.
func _hiding_spot() -> Node3D:
	if not _player.online_replica:
		return _player.hiding_spot
	for car: Node3D in get_tree().get_nodes_in_group(&"city_vehicle"):
		if car.is_in_group(&"interactable") and car.global_position.distance_squared_to(_player.global_position) < 6.25:
			return car
	return null


## Online the others play on after a kill, so she has to let go of the body.
func _capture_is_over() -> bool:
	if is_instance_valid(_player) and _player.captor == self:
		if not Party.in_game() or _player.health > 0:
			return false
		_player.end_capture()
	_resume_patrol()
	return true


func _update_city_encounter(delta: float) -> void:
	if _state == State.NOTICING:
		_update_noticing(delta)
		return
	if _state == State.DANCING and _horizontal_player_offset().length() > FOLLOW_RADIUS:
		_resume_patrol()
	if _cooldown_left > 0.0001:
		return
	if _player.is_hiding():
		var spot := _hiding_spot()
		if spot and spot.is_in_group("city_vehicle") and not spot.hides_from_dancing_lady:
			if _state == State.CHASING:
				_pursue(delta, spot.exit_point.global_position, true)
			elif _state == State.DANCING and _in_view(global_position):
				_dance_was_watched = true
		elif _state == State.CHASING:
			_resume_patrol()
		return
	if not _player.can_be_captured():
		if _state == State.CHASING:
			_resume_patrol()
		return
	var feet := _player.global_position - Vector3.UP
	var building: Node3D = _city.building_at(feet)
	if building:
		if _city.is_refuge(building):
			if _state != State.PATROL:
				_resume_patrol()
			return
		if _state == State.CHASING:
			_resume_patrol()
		_update_indoor_sighting(building)
		return
	var distance := global_position.distance_to(feet)
	if _state == State.CHASING:
		if distance <= chase_start_range + CHASE_RELEASE_MARGIN and _has_clear_street_view(feet):
			_last_seen_feet = feet
			_lost_sight_left = CHASE_SIGHT_GRACE
			_pursue(delta, feet, false)
		elif _lost_sight_left > 0.0:
			_lost_sight_left -= delta
			_run_toward(_last_seen_feet, delta)
		else:
			_resume_patrol()
		return
	if distance > chase_start_range or not _has_clear_street_view(feet):
		return
	var direction := (feet - global_position).slide(Vector3.UP).normalized()
	if distance > 3.0 and (-global_basis.z).dot(direction) < 0.34:
		return
	if distance < 2.2:
		# Too close for a warning: she is already on the player.
		_start_chase()
		_last_seen_feet = feet
		_lost_sight_left = CHASE_SIGHT_GRACE
		_pursue(delta, feet, false)
		return
	_begin_noticing()


func _begin_noticing() -> void:
	_state = State.NOTICING
	_notice_time = 0.0
	_notice_stomped = false
	velocity = Vector3.ZERO
	_set_dance_glow(false)
	_cut_music()
	animation_player.pause()
	_begin_gaze()
	get_tree().call_group("world_audio", "play_effect_at", &"hiss", global_position + Vector3.UP * EYE_HEIGHT,
		&"Voice/Monster", -9.0, 26.0)


func _update_noticing(delta: float) -> void:
	_notice_time += delta
	var feet := _player.global_position - Vector3.UP
	if _player.is_hiding() or not _player.can_be_captured() or _city.building_at(feet):
		# The player broke line of sight in time: she goes back to the street.
		_end_gaze()
		_resume_patrol()
		_cooldown_left = 2.5
		return
	var head_turn := smoothstep(0.0, NOTICE_HEAD_TURN, _notice_time)
	gaze_at(_camera.global_position, head_turn)
	if _notice_time >= NOTICE_STOMP:
		# The body squares up to the player just before the stride.
		_face(feet - global_position, 1.0 - exp(-16.0 * delta))
	if _notice_time >= NOTICE_STOMP and not _notice_stomped:
		_notice_stomped = true
		stomp()
	if _notice_time < NOTICE_TIME:
		return
	_end_gaze()
	_start_chase()
	_last_seen_feet = feet
	_lost_sight_left = CHASE_SIGHT_GRACE
	_pursue(delta, feet, false)


## One heavy footfall, the cue that she is about to run.
func stomp() -> void:
	get_tree().call_group("world_audio", "play_at", STOMP, global_position + Vector3.UP * 0.1, &"Voice/Monster", 2.0, 34.0, 0.58)
	get_tree().call_group("world_audio", "play_at", Tones.stream(&"crunch"), global_position + Vector3.UP * 0.1,
		&"Voice/Monster", -6.0, 30.0, 0.55)


func _cut_music() -> void:
	dance_music.stop()
	var distant := get_node_or_null(^"DistantDanceMusic") as AudioStreamPlayer3D
	if distant:
		distant.volume_db = -70.0
		distant.stop()


## Freeze the current pose so the head can be turned on its own.
func _begin_gaze() -> void:
	if _head_bone < 0:
		return
	_gazing = true
	_gaze_rest = _skeleton.get_bone_pose_rotation(_head_bone)
	if _neck_bone >= 0:
		_neck_rest = _skeleton.get_bone_pose_rotation(_neck_bone)


func _end_gaze() -> void:
	if not _gazing:
		return
	_gazing = false
	_skeleton.set_bone_pose_rotation(_head_bone, _gaze_rest)
	if _neck_bone >= 0:
		_skeleton.set_bone_pose_rotation(_neck_bone, _neck_rest)


## Turns her neck and head toward a point while the body holds still.
func gaze_at(point: Vector3, amount: float) -> void:
	if not _gazing:
		_begin_gaze()
		if not _gazing:
			return
	_skeleton.set_bone_pose_rotation(_head_bone, _gaze_rest)
	if _neck_bone >= 0:
		_skeleton.set_bone_pose_rotation(_neck_bone, _neck_rest)
	var forward := (-global_basis.z).slide(Vector3.UP).normalized()
	var to_point := (point - global_position).slide(Vector3.UP).normalized()
	if forward.is_zero_approx() or to_point.is_zero_approx():
		return
	var yaw := clampf(forward.signed_angle_to(to_point, Vector3.UP), -MAX_HEAD_YAW, MAX_HEAD_YAW) * amount
	var up := (_skeleton.global_basis.inverse() * Vector3.UP).normalized()
	if _neck_bone >= 0:
		_rotate_bone(_neck_bone, up, yaw * 0.4)
	_rotate_bone(_head_bone, up, yaw * (0.6 if _neck_bone >= 0 else 1.0))


func _rotate_bone(bone: int, skeleton_axis: Vector3, angle: float) -> void:
	var parent := _skeleton.get_bone_parent(bone)
	var parent_basis := _skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var pose := _skeleton.get_bone_global_pose(bone).basis
	var turned := Basis(skeleton_axis, angle) * pose
	_skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * turned).get_rotation_quaternion())


## Scripted beats release her back to the AI through here.
func release_to_patrol(grace: float) -> void:
	scripted = false
	_end_gaze()
	_cooldown_left = grace
	_resume_patrol()


func _start_chase() -> void:
	_state = State.CHASING
	_cooldown_left = 0.0
	_route_refresh_left = 0.0
	dance_music.stop()
	animation_player.speed_scale = 1.0
	animation_player.play(HURRY, 0.16)


func _has_clear_street_view(feet: Vector3) -> bool:
	var height := Vector3.UP * 0.9
	var ray := PhysicsRayQueryParameters3D.create(global_position + height, feet + height, 1, _excluded)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func can_be_photographed(camera: Camera3D, frame: Rect2, photo_range: float, excluded: Array[RID]) -> bool:
	if animation_player.current_animation != DANCE:
		return false
	if (not Party.in_game() or Party.is_leader()) and _state != State.DANCING:
		return false
	var origin := camera.get_camera_transform().origin
	var viewport := camera.get_viewport().get_visible_rect()
	var space := get_world_3d().direct_space_state
	var ignore: Array[RID] = excluded.duplicate()
	ignore.append(get_rid())
	for point: Vector3 in [_skeleton.to_global(_skeleton.get_bone_global_pose(_head_bone).origin),
			_sighting_focus_position()]:
		if origin.distance_squared_to(point) > photo_range * photo_range or camera.is_position_behind(point):
			continue
		if not frame.has_point((camera.unproject_position(point) - viewport.position) / viewport.size):
			continue
		if _sight.can_see(space, origin, point, ignore):
			return true
	return false


func _pursue(delta: float, target: Vector3, hiding_in_vehicle: bool) -> void:
	var offset := target - global_position
	var horizontal := offset.slide(Vector3.UP)
	var distance := horizontal.length()
	if hiding_in_vehicle and distance <= 3.4:
		_start_dance(_camera.global_position - global_position, false)
		return
	if not hiding_in_vehicle and distance <= _catch_center_distance and absf(offset.y) < 1.05:
		if _has_clear_street_view(target):
			_begin_roof_capture()
			return
	_run_toward(target, delta)


func _run_toward(target: Vector3, delta: float) -> void:
	var move := _route_toward(target, delta)
	_face(move, 1.0 - exp(-13.0 * delta))
	var speed: float = maxf(_player.sprint_speed - 0.55, 0.5)
	animation_player.speed_scale = speed / RUN_CLIP_SPEED
	_drive_street(move, speed, delta)


func _drive_street(move: Vector3, speed: float, delta: float) -> void:
	var motion := move.limit_length(speed * delta)
	velocity.x = motion.x / delta
	velocity.z = motion.z / delta
	_street_step_rise = _steps.climb(self, motion, 0.30)


func _route_toward(target: Vector3, delta: float) -> Vector3:
	_route_refresh_left -= delta
	if _route_refresh_left <= 0.0:
		_route_point = _city.street_step(global_position, target, _excluded)
		_route_refresh_left = 0.15
	return (_route_point - global_position).slide(Vector3.UP)


func _follow_street(delta: float) -> void:
	_voice_left = maxf(0.0, _voice_left - delta)
	var destination := Vector3.INF
	var speed := walk_speed
	if _call_left > 0.0:
		_call_left -= delta
		if global_position.distance_squared_to(_call_goal) < 2.25:
			_call_left = 0.0
		destination = _call_goal
		speed = CALL_SPEED
	elif _voice_left <= 0.0 and _watch_from_corner(delta):
		return
	elif is_instance_valid(_player) and _player.health > 0:
		var gap := _horizontal_player_offset()
		var distance := gap.length()
		_update_follow_target(gap, distance, delta)
		destination = _watch_spot if _watch_spot.is_finite() else _follow_target
		var catch_up_speed: float = maxf(walk_speed, _player.walk_speed + 0.75)
		speed = lerpf(walk_speed, catch_up_speed, smoothstep(27.0, FOLLOW_RADIUS, distance))
	if destination == Vector3.INF:
		destination = _city.to_global(patrol_waypoints[_waypoint])
		if (destination - global_position).slide(Vector3.UP).length_squared() < WAYPOINT_RADIUS * WAYPOINT_RADIUS:
			_waypoint = (_waypoint + 1) % patrol_waypoints.size()
			destination = _city.to_global(patrol_waypoints[_waypoint])
			_route_refresh_left = 0.0
	if _call_left <= 0.0 and _voice_left > 0.0 and global_position.distance_squared_to(_voice_goal) > 2.25:
		destination = _voice_goal
	var offset := _route_toward(destination, delta)
	# Catching up from far away is too fast for a walk, and her feet would skate.
	var hurrying := speed > (2.7 if animation_player.current_animation == HURRY else 3.1)
	var gait := HURRY if hurrying else WALK
	if animation_player.current_animation != gait:
		animation_player.play(gait, 0.25)
	animation_player.speed_scale = speed / (RUN_CLIP_SPEED if hurrying else WALK_CLIP_SPEED)
	_face(offset, 1.0 - exp(-9.0 * delta))
	_drive_street(offset, speed, delta)


## Picks a corner that overlooks the player. True while she stands there and stares.
func _watch_from_corner(delta: float) -> bool:
	if not _only_watches() or not is_instance_valid(_player) or not is_instance_valid(_camera) or not _player.can_be_captured():
		_watch_spot = Vector3.INF
		return false
	_watch_search_left -= delta
	var gap := _horizontal_player_offset().length()
	var standing := _watch_spot.is_finite() and (_watch_spot - global_position).slide(Vector3.UP).length_squared() < 0.36
	if standing:
		_watch_left -= delta
		if _visible_to_player(global_position):
			_stared_at += delta
		if _watch_left > 0.0 and _stared_at < WATCH_STARED_AT and gap < WATCH_FARTHEST + 4.0 \
				and _has_clear_street_view(_player.global_position - Vector3.UP):
			velocity.x = 0.0
			velocity.z = 0.0
			_face(_horizontal_player_offset(), 1.0 - exp(-6.0 * delta))
			if animation_player.current_animation != STARE:
				animation_player.speed_scale = 1.0
				animation_player.play(STARE, 0.3)
			return true
	if standing or _watch_search_left <= 0.0:
		_watch_search_left = 1.5
		if not standing and _watch_spot.is_finite() and _city.can_watch(_watch_spot, _camera.global_position, chase_start_range, WATCH_FARTHEST + 4.0, _excluded):
			return false
		var here := global_position if standing else Vector3.INF
		_watch_spot = _city.watching_corner(_camera.global_position, global_position, WATCH_NEAREST, WATCH_FARTHEST, here, _excluded)
		_watch_left = WATCH_TIME
		_stared_at = 0.0
		_route_refresh_left = 0.0
	return false


func hear_voice(origin: Vector3, radius: float) -> void:
	if scripted or _state != State.PATROL or global_position.distance_squared_to(origin) > radius * radius:
		return
	var center := Vector2(origin.x, origin.z)
	var from := Vector2(global_position.x, global_position.z)
	_voice_goal = _city.nearby_street_point(center, (from - center).normalized(), global_position.y)
	_voice_left = 4.0 if _voice_goal.is_finite() else 0.0
	_route_refresh_left = 0.0


## A phone call gives the caller's exact place away at any distance. She goes to that spot, or to the
## street outside it, once she is back on patrol.
func hear_call(origin: Vector3) -> void:
	var spot: Vector3 = _city.closest_street_point(origin)
	if not spot.is_finite():
		return
	_call_goal = Vector3(spot.x, global_position.y, spot.z)
	_call_left = 30.0 + global_position.distance_to(_call_goal) * 2.0 / CALL_SPEED
	_route_refresh_left = 0.0


func _horizontal_player_offset() -> Vector3:
	return (_player.global_position - global_position).slide(Vector3.UP)


func _update_follow_target(gap: Vector3, distance: float, delta: float) -> void:
	_follow_leg_left -= delta
	var center := Vector2(_player.global_position.x, _player.global_position.z)
	var reached := (_follow_target != Vector3.INF
		and (_follow_target - global_position).slide(Vector3.UP).length_squared() < 2.25)
	if (center.distance_squared_to(_follow_center) < FOLLOW_REPLAN_DISTANCE * FOLLOW_REPLAN_DISTANCE
			and _follow_leg_left > 0.0 and not reached):
		return
	_follow_center = center
	_follow_leg_left = FOLLOW_LEG_TIME
	_route_refresh_left = 0.0
	var direction := -Vector2(gap.x, gap.z).normalized() if distance > 0.01 else Vector2.DOWN
	if distance < 24.0:
		direction = direction.rotated(PI / 3.0)
	_follow_target = _city.nearby_street_point(center, direction, global_position.y)
	if distance > FOLLOW_RADIUS and is_instance_valid(_camera) and not _visible_to_player(global_position):
		for angle in [PI, PI * 0.6, -PI * 0.6, 0.0]:
			var candidate: Vector3 = _city.nearby_street_point(center, direction.rotated(angle), global_position.y)
			if candidate == Vector3.INF or _visible_to_player(candidate):
				continue
			var ground := _find_floor(get_world_3d().direct_space_state, candidate + Vector3.UP)
			if not ground.is_empty():
				global_position = ground.position + Vector3.UP * 0.05
				velocity = Vector3.ZERO
				reset_physics_interpolation()
				_follow_target = candidate
				return
	if _follow_target == Vector3.INF:
		var point := center + direction * 31.0
		_follow_target = Vector3(point.x, global_position.y, point.y)


func _visible_to_player(feet: Vector3) -> bool:
	var point := feet + Vector3.UP * TORSO_HEIGHT
	if not _camera.is_position_in_frustum(point):
		return false
	var ray := PhysicsRayQueryParameters3D.create(_camera.global_position, point, WORLD_SOLIDS, _excluded)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Points each side of the skirt at that calf, so the running legs stay under the dress.
func _drape_skirt(clip: Animation, rig_path: NodePath, suffix: String) -> void:
	var track := clip.find_track(NodePath("%s:Skirt%s" % [rig_path, suffix]), Animation.TYPE_ROTATION_3D)
	if track == -1:
		return
	var skirt := _skeleton.get_bone_rest(_skeleton.find_bone("Skirt" + suffix))
	for key in range(clip.track_get_key_count(track) - 1, -1, -1):
		clip.track_remove_key(track, key)
	var back := _skeleton.get_bone_global_rest(_skeleton.find_bone("Pelvis")).basis.inverse() * Vector3.FORWARD
	for sample in 19:
		var time := float(sample) / 18.0 * clip.length
		var leg: Array[Transform3D] = []
		for bone_name: String in ["Thigh", "Shin", "Foot"]:
			var rest := _skeleton.get_bone_rest(_skeleton.find_bone(bone_name + suffix))
			var bone_track := clip.find_track(NodePath("%s:%s%s" % [rig_path, bone_name, suffix]), Animation.TYPE_ROTATION_3D)
			rest.basis = Basis(clip.rotation_track_interpolate(bone_track, time))
			leg.append(rest if leg.is_empty() else leg[-1] * rest)
		var calf := leg[1].origin.lerp(leg[2].origin, 0.85)
		var reach := (calf - skirt.origin).dot(back)
		# The cloth is shared between both legs, so it has to lead each calf to cover it.
		calf += back * (reach * (0.8 if reach > 0.0 else 0.24 * smoothstep(0.2, 0.42, -reach)))
		var turn := Quaternion(skirt.basis.y.normalized(), skirt.origin.direction_to(calf))
		clip.rotation_track_insert_key(track, time, turn * skirt.basis.get_rotation_quaternion())


func _prepare_run() -> void:
	var clip := animation_player.get_animation(RUN).duplicate() as Animation
	clip.loop_mode = Animation.LOOP_LINEAR
	var root := animation_player.get_node(animation_player.root_node)
	var rig_path := root.get_path_to(_skeleton)
	for side in 2:
		var suffix := ".L" if side == 0 else ".R"
		var bones := ["Thigh", "Shin", "Foot", "UpperArm", "Forearm"]
		for joint in bones.size():
			var bone_name: String = bones[joint] + suffix
			var bone := _skeleton.find_bone(bone_name)
			var track := clip.find_track(NodePath("%s:%s" % [rig_path, bone_name]), Animation.TYPE_ROTATION_3D)
			if track == -1:
				continue
			for key in range(clip.track_get_key_count(track) - 1, -1, -1):
				clip.track_remove_key(track, key)
			for sample in 19:
				var t := float(sample) / 18.0
				var phase := t + side * 0.5
				var leg := Stride.leg(phase)
				var arm := Stride.arm(phase + 0.5)
				var angle: float = leg[joint] if joint < 3 else arm[joint - 3]
				# A sprinter's high knees and heel kick would throw her calves right out of the dress.
				if joint == 0:
					angle *= 0.6 if angle > 0.0 else 0.7
				elif joint == 1:
					angle *= 0.42
				var turn := Stride.pitch(_skeleton, bone, angle)
				if joint == 3:
					var parent := _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(bone)).basis
					var axis := (parent.inverse() * Vector3.BACK).normalized()
					turn = Quaternion(axis, deg_to_rad(8.0 if side == 0 else -8.0)) * turn
				clip.rotation_track_insert_key(track, t * clip.length, turn)
		_drape_skirt(clip, rig_path, suffix)
	var library := AnimationLibrary.new()
	library.add_animation(RUN, clip)
	animation_player.add_animation_library(&"Locomotion", library)


## The pose her dance begins in, but with her arms hanging as in her walk and her head tipped to one side.
func _prepare_stare() -> void:
	var dance := animation_player.get_animation(DANCE)
	var walk := animation_player.get_animation(WALK)
	var clip := dance.duplicate() as Animation
	clip.loop_mode = Animation.LOOP_NONE
	for track in clip.get_track_count():
		var bone := _skeleton.find_bone(clip.track_get_path(track).get_concatenated_subnames())
		for key in range(clip.track_get_key_count(track) - 1, 0, -1):
			clip.track_remove_key(track, key)
		if bone < 0 or clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := _skeleton.get_bone_name(bone)
		var turn: Quaternion = clip.track_get_key_value(track, 0)
		if bone_name.begins_with("UpperArm") or bone_name.begins_with("Forearm"):
			turn = walk.rotation_track_interpolate(walk.find_track(clip.track_get_path(track), Animation.TYPE_ROTATION_3D), 0.25)
		if bone_name.begins_with("UpperArm"):
			turn = _roll(bone, -STARE_ARMS_IN if bone_name.ends_with("L") else STARE_ARMS_IN) * turn
		elif bone == _head_bone:
			turn = _roll(bone, STARE_TILT) * turn
		clip.track_set_key_value(track, 0, turn)
	animation_player.get_animation_library(&"Locomotion").add_animation(&"Stare", clip)


## A turn in the plane that faces the viewer, in the space of the bone's parent.
func _roll(bone: int, degrees: float) -> Quaternion:
	var parent := _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(bone)).basis
	return Quaternion((parent.inverse() * Vector3.BACK).normalized(), deg_to_rad(degrees))


func _update_indoor_sighting(building: Node3D) -> void:
	var watching := _in_view(global_position)
	var space := get_world_3d().direct_space_state
	# Turning changes the eye ray through a doorway or window. Honor the sighting
	# already confirmed for this dance and this building.
	if _state == State.DANCING and _indoor_witness == building and not watching and not _player.is_sighting_focus_active():
		_try_indoor_capture(space, building)
		return
	if not watching:
		return
	var eye := global_position + Vector3.UP * EYE_HEIGHT
	var camera_position := _camera.global_position
	var to_player := camera_position - eye
	if to_player.length_squared() > sight_range * sight_range:
		return
	if not _sight.can_see(space, eye, camera_position, _excluded) and not _sight.can_see(
			space, global_position + Vector3.UP * TORSO_HEIGHT, camera_position, _excluded):
		return
	if _state == State.PATROL:
		_start_dance(to_player, true)
	_indoor_witness = building
	_dance_was_watched = true


func _start_dance(to_player: Vector3, watched: bool) -> void:
	_state = State.DANCING
	_indoor_witness = null
	_dance_was_watched = watched
	_face(to_player, 1.0)
	animation_player.speed_scale = _dance_speed()
	animation_player.play(STARE if _only_watches() else DANCE, 0.12)
	if not _only_watches():
		dance_music.play()
	_player.begin_sighting_focus(_sighting_focus_position)


func _prepare_dance_glow() -> void:
	for mesh: MeshInstance3D in $Visual.find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= DANCE_UPLIGHT_LAYER
	_dance_glow = Node3D.new()
	_dance_glow.name = "DanceGlow"
	_dance_glow.hide()
	add_child(_dance_glow)

	var material := ShaderMaterial.new()
	material.shader = Aura
	var disk := QuadMesh.new()
	disk.size = Vector2(2.45, 2.45)
	disk.material = material
	_dance_pool = MeshInstance3D.new()
	_dance_pool.mesh = disk
	_dance_pool.rotation.x = -PI * 0.5
	_dance_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dance_pool.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_dance_glow.add_child(_dance_pool)

	var uplight := OmniLight3D.new()
	uplight.position = Vector3(-0.18, 0.12, -0.78)
	uplight.light_color = Color(0.92, 0.96, 1, 1)
	uplight.light_energy = 1.65
	uplight.light_cull_mask = DANCE_UPLIGHT_LAYER
	uplight.light_indirect_energy = 0.0
	uplight.light_volumetric_fog_energy = 0.0
	uplight.omni_range = 2.55
	uplight.omni_attenuation = 1.3
	_dance_glow.add_child(uplight)


func _set_dance_glow(enabled: bool) -> void:
	if not _dance_glow:
		return
	if enabled:
		var ground := _find_floor(get_world_3d().direct_space_state, global_position + Vector3.UP * 0.35)
		var floor_point: Vector3 = ground.get("position", global_position)
		_dance_pool.position.y = floor_point.y - global_position.y + 0.024
	_dance_glow.visible = enabled


func _on_animation_finished(animation: StringName) -> void:
	if animation in [DANCE, STARE] and _state == State.DANCING:
		if _dance_was_watched and is_instance_valid(_player):
			_player.change_mental_health(-10.0)
		_cooldown_left = FRENZY_COOLDOWN if stage == Stage.FRENZY else DANCE_COOLDOWN
		_resume_patrol()


func _sighting_focus_position() -> Vector3:
	var chest := _skeleton.get_bone_global_pose(_chest_bone).origin
	return _skeleton.to_global(chest + Vector3.UP * 0.10)


func _in_view(position: Vector3) -> bool:
	return (_camera.is_position_in_frustum(position + Vector3.UP * EYE_HEIGHT)
		or _camera.is_position_in_frustum(position + Vector3.UP * TORSO_HEIGHT))


func _face(direction: Vector3, weight: float) -> void:
	if direction.slide(Vector3.UP).length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), weight)


func _try_indoor_capture(space: PhysicsDirectSpaceState3D, building: Node3D) -> void:
	var away := _camera.global_basis.z.slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = _player.global_basis.z.slide(Vector3.UP).normalized()
	var player_floor := _find_floor(space, _player.global_position + Vector3.UP * 0.35)
	if player_floor.is_empty():
		return
	var ground: Vector3 = player_floor.position
	# Test the actual room geometry. The building barriers only govern locomotion.
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = body_shape.shape
	clearance.collision_mask = WORLD_SOLIDS
	clearance.exclude = [get_rid()]
	# Try the rear half of the room first, then the sides if a wall blocks it.
	for angle in [0.0, 0.48, -0.48, 0.87, -0.87, 1.22, -1.22, 1.57, -1.57, 2.09, -2.09, PI]:
		for radius in [0.77, 1.03, 1.29, 1.55, 1.87, 2.20]:
			var offset := away.rotated(Vector3.UP, angle) * float(radius)
			var floor_hit := _find_floor(space, ground + offset + Vector3.UP * 0.9)
			if floor_hit.is_empty() or absf(floor_hit.position.y - ground.y) > 0.42:
				continue
			var landing: Vector3 = floor_hit.position + Vector3.UP * 0.08
			if _city.building_at(landing) != building:
				continue
			var approach := PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 0.95,
				landing + Vector3.UP * 0.85, WORLD_SOLIDS, _excluded)
			if not space.intersect_ray(approach).is_empty():
				continue
			clearance.transform = Transform3D(Basis.IDENTITY, landing + body_shape.position)
			if not space.intersect_shape(clearance, 1).is_empty():
				continue
			if not _player.begin_capture(self, false):
				return
			_patrol_position = global_position
			global_position = landing
			velocity = Vector3.ZERO
			_face(_player.global_position - landing, 1.0)
			reset_physics_interpolation()
			_grab_origin = ground
			_state = State.INDOOR_CAPTURE
			_set_dance_glow(false)
			_capture_time = 0.0
			_bite_impact = false
			dance_music.stop()
			animation_player.play(INDOOR_ATTACK)
			jumpscare.play()
			return


func _find_floor(space: PhysicsDirectSpaceState3D, start: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 2.3, WORLD_SOLIDS, _excluded)
	var hit := space.intersect_ray(ray)
	return hit if not hit.is_empty() and hit.normal.y > 0.7 else {}


func _update_indoor_capture(delta: float) -> void:
	if _capture_is_over():
		return
	_capture_time += delta
	var grip := smoothstep(0.0, 0.35, _capture_time)
	var shake := sin(TAU * 5.4 * (_capture_time - 0.35)) * smoothstep(0.35, 0.52, _capture_time)
	shake *= 1.0 - smoothstep(1.22, 1.48, _capture_time)
	var lunge := smoothstep(1.87, 2.23, _capture_time)
	var hold := to_global(Vector3(shake * 0.068, 0.0, -0.73))
	hold.y = _grab_origin.y
	var feet := _grab_origin.lerp(hold, grip) + Vector3.UP * (0.69 * grip + shake * 0.028)
	var mouth := _skeleton.to_global(_skeleton.get_bone_global_pose(_head_bone) * _mouth_offset)
	_player.struggle_time = _capture_time
	_player.capture_pressure = absf(shake)
	if lunge > 0.0:
		_player.follow_bite_capture(feet, mouth, lunge, delta)
	else:
		_player.follow_capture(feet, mouth, delta)
	if _capture_time >= 2.23 and not _bite_impact:
		_bite_impact = true
		_player.cut_to_bite_impact(false)
	if _capture_time >= animation_player.get_animation(INDOOR_ATTACK).length:
		_player.finish_capture("The Serbian Dancing Lady ate you.")


func _begin_roof_capture() -> void:
	if not _player.begin_capture(self, false):
		return
	_patrol_position = global_position
	_grab_origin = _player.global_position - Vector3.UP
	_state = State.ROOF_CAPTURE
	_set_dance_glow(false)
	_capture_time = 0.0
	_face(_grab_origin - global_position, 1.0)
	velocity = Vector3.ZERO
	if not is_instance_valid(_roof_grin):
		_roof_grin = RoofGrin.new()
		_roof_grin.configure(_skeleton)
	animation_player.play(ROOF_THROW)
	animation_player.pause()


func _update_roof_capture(delta: float) -> void:
	if _capture_is_over():
		return
	var last := _capture_time
	_capture_time += delta
	# The whole throw is one authored clip now; after the release she keeps leaning over the
	# ledge (the clip's follow-through) and holds its last pose.
	animation_player.seek(minf(_capture_time, animation_player.get_animation(ROOF_THROW).length), true)
	_update_roof_grin()
	if is_instance_valid(_roof_cutscene):
		if _roof_cutscene.is_finished():
			_player.finish_capture("The Serbian Dancing Lady threw you from the hospital.")
		return
	if last >= ROOF_RELEASE_TIME:
		if _player.online_replica:
			_player._update_roof_fall(delta)  # a friend's body here has no physics of its own
		return
	var forward: Vector3 = _city.roof_throw_direction()
	var teleported := last < ROOF_TELEPORT_TIME and _capture_time >= ROOF_TELEPORT_TIME
	if teleported and not Party.in_game():
		# Played alone, the rest is a cutscene shot from outside. Online it stays first person, so
		# the others watch her throw the real player.
		_play_roof_cutscene(forward)
		return
	if teleported:
		global_position = _city.roof_throw_origin()
		_face(forward, 1.0)
		reset_physics_interpolation()
		jumpscare.play()
	var feet: Vector3
	if _capture_time < ROOF_TELEPORT_TIME:
		var reach := smoothstep(0.0, ROOF_TELEPORT_TIME, _capture_time)
		feet = _grab_origin.lerp(to_global(Vector3(0, 0, -0.65)), reach) + Vector3.UP * (0.54 * reach)
	else:
		# Ride her hands: the hoist, the coil and the shove move the camera with them.
		feet = _hands_center() + forward * ROOF_GRIP_FORWARD - Vector3.UP * ROOF_GRIP_DROP
	var focus := _roof_face()
	_player.follow_capture(feet, focus, delta)
	if _capture_time >= ROOF_TELEPORT_TIME:
		var coil := smoothstep(ROOF_WINDUP_START, ROOF_WINDUP_PEAK, _capture_time)
		var shove := smoothstep(ROOF_WINDUP_PEAK, ROOF_RELEASE_TIME, _capture_time)
		# Tighten in and tilt with the wind-up, then punch wide as she throws.
		_player.aim_roof_camera(focus, _smile_weight(), -0.07 * coil * (1.0 - shove) + 0.13 * shove,
			-7.0 * coil * (1.0 - shove) + 15.0 * shove)
	if teleported:
		_player.reset_physics_interpolation()
	if _capture_time >= ROOF_RELEASE_TIME:
		stomp()
		_player.launch_roof_fall(forward, _roof_face)


func _play_roof_cutscene(forward: Vector3) -> void:
	global_position = _city.roof_throw_origin()
	_face(forward, 1.0)
	reset_physics_interpolation()
	_roof_cutscene = RoofCutscene.new()
	get_tree().current_scene.add_child(_roof_cutscene)
	_player.begin_pot_cutscene(_roof_cutscene)
	_roof_cutscene.skipped.connect(func():
		if is_instance_valid(_player) and _player.captor == self:
			_player.finish_capture("The Serbian Dancing Lady threw you from the hospital."))
	_roof_cutscene.play(_player, self, global_position, forward)


func _hands_center() -> Vector3:
	var total := Vector3.ZERO
	var count := 0
	for bone_name in [&"Hand.L", &"Hand.R", &"Hand_L", &"Hand_R"]:
		var bone := _skeleton.find_bone(bone_name)
		if bone >= 0:
			total += _skeleton.to_global(_skeleton.get_bone_global_pose(bone).origin)
			count += 1
	if count == 0:
		return to_global(Vector3(0, 1.5, -0.45))
	return total / count


func _roof_face() -> Vector3:
	return _skeleton.to_global(_skeleton.get_bone_global_pose(_head_bone) * _mouth_offset)


func _smile_weight() -> float:
	return smoothstep(ROOF_SMILE_START, ROOF_SMILE_START + 0.27, _capture_time) * (
		1.0 - smoothstep(ROOF_SMILE_END - 0.22, ROOF_SMILE_END, _capture_time))


func _update_roof_grin() -> void:
	_roof_grin.present(_smile_weight())


func _resume_patrol() -> void:
	_set_dance_glow(false)
	if is_instance_valid(_roof_grin):
		_roof_grin.hide()
	_indoor_witness = null
	if _state in [State.ROOF_CAPTURE, State.INDOOR_CAPTURE]:
		global_position = _patrol_position
		reset_physics_interpolation()
	_state = State.PATROL
	_route_refresh_left = 0.0
	dance_music.stop()
	animation_player.play(WALK, 0.20)
	animation_player.speed_scale = 1.0
