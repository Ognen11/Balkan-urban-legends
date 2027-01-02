extends CharacterBody3D

const Player := preload("res://character_body_3d.gd")
const Flashlight := preload("res://Models/Flashlight/flashlight.gd")
const EyeDrop := preload("res://Items/baba_roga_eye.tscn")
const EyeModel := preload("res://Items/baba_roga_eye_model.tscn")
const Cauldron := preload("res://Models/BabaRoga/cauldron.gd")
const PotCutscene := preload("res://Models/BabaRoga/pot_cutscene.gd")
const Locomotion := preload("res://Models/BabaRoga/baba_roga_locomotion.gd")
const StepUp := preload("res://Models/step_up.gd")
const BodyWeight := preload("res://Models/body_weight.gd")
const SNEAK_CUE := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")
const FIRST_SCREAM_DELAY := 10.0
const SCREAM_MIN_INTERVAL := 75.0
const SCREAM_MAX_INTERVAL := 120.0
## On the trail she sometimes stops to listen, and sometimes turns back the way she came.
const LISTEN_CHANCE := 0.35
const TURN_BACK_CHANCE := 0.22
const GRAB_RANGE := 1.75
const GRAB_TIME := 0.15
const DRAG_SPEED := 3.6
const DRAG_DISTANCE := 1.15
const DRAG_STALL_TIME := 5.0
const RETARGET_INTERVAL := 0.25
const CHASE_MEMORY_SECONDS := 5.0
const CHASE_SIGHT_BONUS := 6.0
## When she loses sight, she heads for where the player was running to, this many seconds ahead.
const LOST_SIGHT_LEAD := 1.6
const REST_DISTANCE := 72.0
const FLEE_DURATION := 3.6
const EYE_FLIGHT_TIME := 0.95
const CAULDRON_INTERVAL := 60.0
const STIR_DURATION := 12.0
const STIR_TURN := 1.0 / 0.65
const LADLE_GRIP_DISTANCE := 0.88
const BEDROOM_STAIR := [
	Vector3(12.74, 0.75, 1.08), Vector3(12.74, 0.75, -0.55),
	Vector3(7.82, 4.75, -0.55), Vector3(7.82, 4.75, 0.94),
]
const STIR_PALM_OFFSET := Vector3(0.0, 0.067, 0.0)
enum State { PATROL, INVESTIGATE, HUNT, CHASE, SEARCH, ATTACK, FLEE, COOLDOWN, DRAG, POT, BLINDED, DEFEATED, CHECK_CAULDRON, STIR, SNEAK }
var state := State.PATROL
var scream_timer := Timer.new()
var flee_time := 0.0
var search_time := 0.0
var roam_stage := 0
var navigation_ready := false
var stuck_time := 0.0
var progress_position := Vector3.ZERO
var flee_goal := Vector3.ZERO
var search_goal := Vector3.ZERO
var flee_direction := Vector3.FORWARD
# The model's default pose already adds 25 degrees of forward chest pitch.
## Extra forward bend added to the chest on top of the model's rest pose (the 2026-12 model is already hunched in its rest pose).
@export_range(0.0, 60.0, 0.5, "radians_as_degrees") var crouch_angle := deg_to_rad(37.0)
const STEP_HEIGHT := 0.45
## Pushing against something for this long without getting anywhere makes her turn around.
const PINNED_SECONDS := 1.5
const PINNED_DISTANCE := 0.4
const BACK_OFF_SECONDS := 1.3
const BACK_OFF_DISTANCE := 2.0
const TRACK_SPACING := 0.4
const TRACK_LENGTH := 12
var _steps := StepUp.new()
var _weight := BodyWeight.new()

## Base chase speed. The player walks at 4.0 and sprints at 7.0 m/s.
@export var chase_speed: float = 4.4
## Extra speed for a short lunge once she is close and can see the player.
@export var lunge_bonus: float = 0.8
@export var lunge_range: float = 6.0
@export var patrol_speed: float = 2.1
@export var sight_range: float = 16.0
@export_range(30.0, 170.0) var vision_cone_degrees: float = 120.0
@export var hearing_range: float = 27.0
@export var search_duration: float = 20.0
@export var attack_windup: float = 0.5
@export var basement: Node3D
@export var trail_patrol: Node3D

@export_group("Stealth")
@export_range(0.1, 4.0, 0.05) var sneak_speed := 1.20
@export_range(0.5, 10.0, 0.1) var peek_detection_range := 5.5
@export_range(0.0, 60.0, 0.5) var patrol_before_sneak := 11.0
@export_range(5.0, 120.0, 1.0) var sneak_duration := 48.0

@export_group("Blinding Despair")
@export_range(0.0, 1.0) var lasting_dose := 0.67
@export var weak_blind_min := 6.0
@export var weak_blind_max := 11.0
@export var potion_stagger_seconds := 0.52
@export var strong_beam_seconds := 3.0
@export var weak_beam_seconds := 4.4
var temporary_blind_left := 0.0
var potion_stagger_left := 0.0
@export_group("Capture Recoil")
@export var escape_recoil_time := 0.26
var escape_recoil_left := 0.0

@export_group("Creature Presence")
@export var hunt_speed := 2.6
@export var idle_head_tilt := 0.17
@export var mesh_distance := 42.0
@export var mesh_fade_distance := 7.0
@onready var appearance: Node3D = $CreatureAppearance
var presence_clock := 0.0

@onready var skeleton: Skeleton3D = $Model/BabaRogaRig/Skeleton3D
@onready var navigation: NavigationAgent3D = $NavigationAgent3D
@onready var roam_path_distance := navigation.path_desired_distance
@onready var chase_sound: AudioStreamPlayer3D = $ChaseSound
@onready var scream_sound: AudioStreamPlayer3D = $ScreamSound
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
var pot_time_left := 0.0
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
var house_entry_clue := Vector3.INF
var defeat_eye: Node3D
var eye_velocity := Vector3.ZERO
var eye_flight_time := 0.0
var eye_exclusions: Array[RID] = []
var observer: Player
var spawn_summit: Node3D
var tracked_player_position: Vector3:
	get:
		return observer.global_position if is_instance_valid(observer) else Vector3.INF
var patrol_left := 0.0
var sneak_goal := Vector3.INF
var sneak_anchor := Vector3.INF
var sneak_retarget := 0.0
var sneak_step_left := 0.0
var sneak_pause_left := 0.0
var sneak_side := 1.0
var sneak_cue_played := false
var observer_settings: CanvasLayer
var cached_doors: Array[Node3D] = []
var patrol_markers: Array[Marker3D] = []
var patrol_marker_index := 0
var patrol_direction := 1
var listen_left := 0.0
var beam_panes: Array[RID] = []
var perception_time := 0.0
var beam_hit: Flashlight
var distance_to_observer := INF
var near_pose := true
var pose_elapsed := 0.0
var seen_player: Player
var last_known_position := Vector3.ZERO
var call_clue := Vector3.INF
var call_clue_left := 0.0
var last_seen_velocity := Vector3.ZERO
var since_seen := INF
var state_left := 0.0
var pending_noise := Vector3.INF
var pending_noise_radius := 0.0
var pending_voice := false
var room_search_points: Array[Vector3] = []
var search_index := 0
var search_move_goal := Vector3.ZERO
var search_pause := 0.0
var travel_progress := Vector3.INF
var travel_stuck := 0.0
var travel_goal := Vector3.INF
var _sight_line := preload("res://Models/sight_line.gd").new()
var _stair_direction := 0
var _stair_leg := 0
var _next_waypoint := Vector3.INF
var _track: Array[Vector3] = []
var _pinned_from := Vector3.INF
var _pinned_time := 0.0
var _back_off_left := 0.0
var _back_off_goal := Vector3.INF
var _blocked_at := Vector3.INF
var clue_goal := Vector3.INF
var door_pose_left := 0.0
@onready var model: Node3D = $Model
@onready var visibility: VisibleOnScreenNotifier3D = $Visibility
@onready var activity_timer: Timer = $ActivityTimer

@onready var grab_arm := skeleton.find_bone("UpperArm_R")
@onready var grab_arm_rest := skeleton.get_bone_pose_rotation(grab_arm)
@onready var right_forearm := skeleton.find_bone("Forearm_R")
@onready var right_hand := skeleton.find_bone("Hand_R")
@onready var right_eye := skeleton.find_bone("Eye_R")
@onready var cauldron := basement.get_node_or_null("Cauldron") as Cauldron if basement else null
@onready var cauldron_spot := basement.get_node_or_null("CauldronSpot") as Marker3D if basement else null
@onready var cauldron_exit := basement.get_node_or_null("CauldronExitCorner") as Marker3D if basement else null
@onready var basement_approach := basement.get_node_or_null("DragApproach") as Marker3D if basement else null
@onready var cellar_stair_foot := basement.get_node_or_null("DragStairBottom") as Marker3D if basement else null


func _ready() -> void:
	patrol_left = patrol_before_sneak
	_cache_scene.call_deferred()
	activity_timer.timeout.connect(_update_activity)
	scream_timer.timeout.connect(_scream_in_distance)
	scream_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	scream_timer.one_shot = true
	add_child(scream_timer)
	var locomotion := Locomotion.new()
	locomotion.actor = self
	skeleton.add_child(locomotion)
	appearance.configure(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = mesh_distance
		mesh.visibility_range_end_margin = mesh_fade_distance
		mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if AdventureInventory.baba_roga_defeated:
		_set_defeated()
		global_position = AdventureInventory.baba_roga_drop_position
		_show_defeated_model()
		_spawn_eye.call_deferred()
	elif AdventureInventory.baba_roga_blinded:
		state = State.BLINDED
	if state != State.DEFEATED:
		scream_timer.start(FIRST_SCREAM_DELAY)


func _scream_in_distance() -> void:
	if state == State.DEFEATED:
		return
	scream_sound.global_position = _head_position()
	get_tree().call_group("world_audio", "play_source", scream_sound)
	scream_timer.start(randf_range(SCREAM_MIN_INTERVAL, SCREAM_MAX_INTERVAL))


func _cache_scene() -> void:
	observer = get_tree().get_first_node_in_group("player") as Player
	var level := get_tree().current_scene
	if level:
		spawn_summit = level.get_node_or_null("SummitChest") as Node3D
	if observer:
		observer_settings = observer.get_node_or_null("SettingsMenu") as CanvasLayer
	cached_doors.assign(get_tree().get_nodes_in_group("interactable_door"))
	# She opens every door she meets, so a swinging leaf must never pin her to the wall behind it.
	for door in cached_doors:
		for leaf: PhysicsBody3D in door.find_children("*", "PhysicsBody3D", true, false):
			add_collision_exception_with(leaf)
	if trail_patrol:
		for marker: Marker3D in trail_patrol.find_children("*", "Marker3D"):
			patrol_markers.append(marker)
	for pane: CollisionObject3D in get_tree().get_nodes_in_group("flashlight_transparent"):
		beam_panes.append(pane.get_rid())


func _update_activity() -> void:
	if state == State.DEFEATED or not is_instance_valid(observer):
		return
	distance_to_observer = global_position.distance_to(observer.global_position)
	appearance.update_lighting(distance_to_observer, observer_settings != null and observer_settings.values.get("volumetric_fog", false))
	near_pose = distance_to_observer < 15.0 or visibility.is_on_screen()
	model.process_mode = Node.PROCESS_MODE_INHERIT if near_pose else Node.PROCESS_MODE_DISABLED
	var house := get_parent() as Node3D
	var crossing_house := house and global_position.distance_squared_to(house.global_position) < 20.0 * 20.0
	var can_rest := state == State.BLINDED or (state == State.PATROL and patrol_markers.is_empty() and not crossing_house and not leaving_cauldron)
	var resting := can_rest and not near_pose and distance_to_observer > REST_DISTANCE
	if resting and not is_physics_processing() and state != State.BLINDED:
		cauldron_time = maxf(0.0, cauldron_time - activity_timer.wait_time)
		resting = cauldron_time > 0.0
	set_physics_process(not resting)


func hear_noise(origin: Vector3, radius: float) -> void:
	if state in [State.BLINDED, State.DEFEATED, State.DRAG, State.POT, State.FLEE, State.ATTACK, State.COOLDOWN, State.CHECK_CAULDRON, State.STIR]:
		return
	radius = minf(radius, hearing_range)
	if global_position.distance_squared_to(origin) > radius * radius:
		return
	if pending_noise.is_finite() and (pending_voice or pending_noise_radius > radius):
		return
	pending_noise = origin
	pending_noise_radius = radius
	set_physics_process(true)


func hear_voice(origin: Vector3, radius: float) -> void:
	if state in [State.BLINDED, State.DEFEATED, State.DRAG, State.POT, State.FLEE, State.ATTACK, State.CHASE, State.COOLDOWN, State.CHECK_CAULDRON, State.STIR]:
		return
	radius = minf(radius, hearing_range)
	if global_position.distance_squared_to(origin) > radius * radius:
		return
	pending_noise = origin
	pending_noise_radius = radius
	pending_voice = true
	set_physics_process(true)


## A phone call gives the caller's exact place away at any distance. She goes there as soon as she
## has finished with anyone she is already chasing.
func hear_call(origin: Vector3) -> void:
	if state == State.DEFEATED:
		return
	call_clue = origin
	call_clue_left = 90.0
	set_physics_process(true)


func notice_house_entry(origin: Vector3) -> void:
	if state == State.DEFEATED:
		return
	house_entry_clue = origin
	set_physics_process(true)


func apply_blinding_despair(dose: float = 1.0) -> bool:
	if AdventureInventory.baba_roga_blinded or state in [State.DEFEATED, State.CHECK_CAULDRON, State.STIR, State.POT]:
		return false
	if state == State.DRAG:
		_release_player()
	leaving_cauldron = false
	var first_hit := state != State.BLINDED
	AdventureInventory.baba_roga_blinded = dose >= lasting_dose
	temporary_blind_left = maxf(temporary_blind_left, lerpf(weak_blind_min, weak_blind_max, dose))
	if first_hit:
		potion_stagger_left = potion_stagger_seconds
		get_tree().call_group("world_audio", "play_effect_at", &"screech", _head_position(), &"Voice/Monster", -11.0, 23.0)
	state = State.BLINDED
	set_physics_process(true)
	target = null
	chase_sound.stop()
	velocity.x = 0.0
	velocity.z = 0.0
	return true


func _physics_process(delta: float) -> void:
	presence_clock += delta
	door_pose_left = maxf(0.0, door_pose_left - delta)
	pose_elapsed += delta
	cauldron_time = maxf(0.0, cauldron_time - delta)
	if call_clue.is_finite():
		call_clue_left -= delta
		if call_clue_left <= 0.0:
			call_clue = Vector3.INF
	if state == State.STIR:
		if not call_clue.is_finite():
			_stir_cauldron(delta)
			return
		_stop_stirring()
		_start_patrol()
	perception_time -= delta
	var perception_tick := perception_time <= 0.0
	if perception_tick:
		perception_time = 0.06 if distance_to_observer < 22.0 else 0.25
		beam_hit = _find_illuminating_high_beam()
		seen_player = _find_nearby_player() if state != State.BLINDED else null
	var high_beam := beam_hit if _is_active_high_beam(beam_hit) else null
	if state == State.BLINDED:
		_move_body(Vector3.ZERO, delta)
		_rest_upper_body(delta)
		if potion_stagger_left > 0.0:
			potion_stagger_left -= delta
			var twitch := sin(potion_stagger_left * 38.0) * clampf(potion_stagger_left, 0.0, 0.42)
			_rotate_bone(head_bone, Quaternion(Vector3.FORWARD, twitch) * head_rest, 0.56)
		if not AdventureInventory.baba_roga_blinded:
			temporary_blind_left -= delta
			if temporary_blind_left <= 0.0:
				flashlight_exposure = 0.0
				_enter_state(State.COOLDOWN, 0.9)
				return
		if high_beam:
			flashlight_exposure += delta
			var required := strong_beam_seconds if AdventureInventory.baba_roga_blinded else weak_beam_seconds
			if flashlight_exposure >= required:
				_defeat(high_beam.caretaker.get_parent() as Player)
		else:
			flashlight_exposure = move_toward(flashlight_exposure, 0.0, delta * 2.0)
		return
	if state == State.DRAG or state == State.POT:
		_update_capture(delta)
		return
	grab_cooldown = maxf(0.0, grab_cooldown - delta)
	if escape_stagger > 0.0:
		escape_stagger -= delta
		escape_recoil_left -= delta
		_move_body(-global_basis.z * 0.58 if escape_recoil_left > 0.0 else Vector3.ZERO, delta)
		_rest_upper_body(delta)
		return
	if high_beam:
		target = high_beam.caretaker.get_parent() as Player
		flee_direction = global_position - target.global_position
		flee_direction.y = 0.0
		flee_direction = flee_direction.normalized()
		if flee_direction.is_zero_approx():
			flee_direction = global_basis.z
		if state != State.FLEE or global_position.distance_to(flee_goal) < 1.0:
			flee_goal = NavigationServer3D.map_get_closest_point(navigation.get_navigation_map(), global_position + flee_direction * 12.0)
		leaving_cauldron = false
		state = State.FLEE
		flee_time = FLEE_DURATION
		chase_sound.stop()

	if state == State.FLEE:
		flee_time -= delta
		_travel_to(flee_goal, delta)
		_rest_upper_body(delta)
		if flee_time <= 0.0:
			_enter_state(State.COOLDOWN, 1.0)
		return

	if house_entry_clue.is_finite():
		if state not in [State.CHASE, State.ATTACK, State.HUNT, State.CHECK_CAULDRON]:
			last_known_position = house_entry_clue
			_enter_state(State.INVESTIGATE, 35.0)
			target = null
			pending_noise = Vector3.INF
			pending_voice = false
			leaving_cauldron = false
		house_entry_clue = Vector3.INF

	if call_clue.is_finite() and state not in [State.CHASE, State.ATTACK]:
		last_known_position = call_clue
		call_clue = Vector3.INF
		_enter_state(State.INVESTIGATE, 25.0 + global_position.distance_to(last_known_position) * 2.0 / hunt_speed)
		target = null
		pending_noise = Vector3.INF
		pending_voice = false
		leaving_cauldron = false

	state_left -= delta
	since_seen += delta
	if perception_tick and state != State.COOLDOWN and is_instance_valid(seen_player) and seen_player.health > 0:
		last_known_position = seen_player.get_sneak_approach()
		last_seen_velocity = seen_player.velocity.slide(Vector3.UP)
		since_seen = 0.0
		if state != State.CHASE and state != State.ATTACK:
			leaving_cauldron = false
			_enter_state(State.CHASE)
			target = seen_player
			chase_sound.play()
	if pending_noise.is_finite() and perception_tick:
		_check_noise()
	if cauldron_time == 0.0 and state in [State.PATROL, State.SNEAK] and cauldron and cauldron_spot:
		_enter_state(State.CHECK_CAULDRON)
		target = null
		leaving_cauldron = false
		cauldron_checkpoint = global_position
		cauldron_stall_time = 0.0
	match state:
		State.CHECK_CAULDRON:
			_check_cauldron(delta)
		State.PATROL:
			patrol_left -= delta
			if patrol_left <= 0.0 and _can_sneak_toward_player():
				_start_sneak()
			else:
				_patrol(delta)
		State.SNEAK:
			_sneak(delta)
		State.CHASE:
			_chase(delta, perception_tick)
		State.ATTACK:
			_attack(delta)
		State.HUNT, State.INVESTIGATE:
			_follow_clue(delta)
		State.SEARCH:
			_search_rooms(delta)
		State.COOLDOWN:
			_move_body(Vector3.ZERO, delta)
			_rest_upper_body(delta)
			if state_left <= 0.0:
				_start_patrol()


func _enter_state(next: State, seconds: float = 0.0) -> void:
	state = next
	state_left = seconds
	retarget_time = 0.0
	travel_goal = Vector3.INF
	clue_goal = Vector3.INF
	travel_stuck = 0.0


func _start_patrol() -> void:
	_enter_state(State.PATROL)
	target = null
	listen_left = 0.0
	search_time = 0.0
	patrol_left = patrol_before_sneak
	chase_sound.stop()


func _check_noise() -> void:
	var origin := pending_noise
	var voice := pending_voice
	pending_noise = Vector3.INF
	pending_voice = false
	if state in [State.CHASE, State.ATTACK, State.COOLDOWN, State.CHECK_CAULDRON] or (state == State.SNEAK and not voice):
		return
	var query := PhysicsRayQueryParameters3D.create(_head_position(), origin + Vector3.UP * 0.18, 1, [get_rid(), observer.get_rid()] if is_instance_valid(observer) else [get_rid()])
	var blocked := not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var reach := pending_noise_radius * (0.66 if blocked else 1.0)
	if global_position.distance_squared_to(origin) > reach * reach:
		return
	leaving_cauldron = false
	if not voice and _can_sneak_toward_player():
		_start_sneak()
		return
	last_known_position = origin
	_enter_state(State.INVESTIGATE, 17.0)


func _chase(delta: float, perception_tick: bool) -> void:
	if not is_instance_valid(target) or target.health <= 0 or _at_spawn_summit(target):
		_start_patrol()
		return
	if (target.is_hiding() and not target.is_peeking()) or since_seen > CHASE_MEMORY_SECONDS:
		chase_sound.stop()
		_hunt_where_they_ran()
		return
	if perception_tick and grab_cooldown == 0.0 and basement and _can_grab_player():
		_enter_state(State.ATTACK, attack_windup)
		chase_sound.play()
		return
	_travel_to(last_known_position, delta)
	if travel_stuck >= 3.3 and global_position.distance_squared_to(last_known_position) > 2.2 * 2.2:
		chase_sound.stop()
		_hunt_where_they_ran()
		return
	_pose_upper_body(delta, 16.0)


## Lost sight of them: instead of stopping where they were last seen, head on to where they were running.
func _hunt_where_they_ran() -> void:
	var lead := last_seen_velocity * LOST_SIGHT_LEAD
	if lead.length_squared() > 0.25:
		var map := navigation.get_navigation_map()
		var ahead := NavigationServer3D.map_get_closest_point(map, last_known_position + lead)
		if absf(ahead.y - last_known_position.y) < 2.0:
			last_known_position = ahead
	last_seen_velocity = Vector3.ZERO
	_enter_state(State.HUNT, 15.0)


func _attack(delta: float) -> void:
	# She keeps closing in during the wind-up, so simply walking away no longer dodges the grab.
	var toward := (target.global_position - global_position).slide(Vector3.UP) if is_instance_valid(target) else Vector3.ZERO
	_move_body(toward.normalized() if toward.length() > 0.9 else Vector3.ZERO, delta)
	if not is_instance_valid(target) or target.health == 0:
		_start_patrol()
		return
	if target.is_hiding():
		chase_sound.stop()
		_enter_state(State.HUNT, 12.0)
		return
	_face_toward(target.global_position, delta)
	_pose_upper_body(delta, 12.0)
	var arm := grab_arm_rest * Quaternion(Vector3.RIGHT, deg_to_rad(-49.0))
	skeleton.set_bone_pose_rotation(grab_arm, skeleton.get_bone_pose_rotation(grab_arm).slerp(arm, minf(delta * 7.0, 1.0)))
	if state_left > 0.0:
		return
	if _can_grab_player() and _begin_drag():
		return
	skeleton.set_bone_pose_rotation(grab_arm, grab_arm_rest)
	grab_cooldown = 1.6
	if _at_spawn_summit(target):
		_start_patrol()
	elif since_seen > CHASE_MEMORY_SECONDS:
		chase_sound.stop()
		_enter_state(State.HUNT, 12.0)
	else:
		_enter_state(State.CHASE)


func _follow_clue(delta: float) -> void:
	if not clue_goal.is_finite():
		clue_goal = NavigationServer3D.map_get_closest_point(navigation.get_navigation_map(), last_known_position)
	if global_position.distance_to(clue_goal) < 0.8 or state_left <= 0.0 or travel_stuck > 4.0:
		_begin_room_search()
		return
	_travel_to(clue_goal, delta)
	_rest_upper_body(delta)
	if near_pose:
		var direction := (skeleton.to_local(last_known_position + Vector3.UP) - skeleton.get_bone_global_pose(head_bone).origin).normalized()
		var yaw := clampf(atan2(direction.x, direction.z), -0.8, 0.8)
		_rotate_bone(head_bone, Quaternion(Vector3.UP, yaw) * head_rest, 0.16)


func _begin_room_search() -> void:
	_enter_state(State.SEARCH, search_duration)
	room_search_points.clear()
	var markers := get_parent().get_node_or_null("SearchSpots")
	var map := navigation.get_navigation_map()
	if markers:
		for marker: Marker3D in markers.get_children():
			if marker.global_position.distance_to(last_known_position) < 14.0:
				room_search_points.append(marker.global_position)
	for offset: Vector3 in [Vector3(2.5, 0, 0), Vector3(0, 0, -3.0), Vector3(-3.0, 0, 1.0)]:
		room_search_points.append(NavigationServer3D.map_get_closest_point(map, last_known_position + offset))
	room_search_points.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(last_known_position) < b.distance_squared_to(last_known_position))
	search_index = 0
	search_move_goal = room_search_points[0]
	search_pause = 0.0


func _search_rooms(delta: float) -> void:
	if state_left <= 0.0 or search_index >= room_search_points.size():
		_enter_state(State.COOLDOWN, 1.3)
		return
	if global_position.distance_to(search_move_goal) < 0.8 or travel_stuck > 2.7:
		search_pause += delta
		_move_body(Vector3.ZERO, delta)
		_face_toward(global_position + global_basis.z.rotated(Vector3.UP, 0.7), delta, 3.0)
		if search_pause > 0.7:
			search_pause = 0.0
			search_index += 1
			if search_index < room_search_points.size():
				search_move_goal = room_search_points[search_index]
	else:
		_travel_to(search_move_goal, delta)
	_rest_upper_body(delta)


func _check_cauldron(delta: float) -> void:
	var goal := cauldron_spot.global_position
	if global_position.distance_to(goal) < 0.14:
		state = State.STIR
		cauldron_time = CAULDRON_INTERVAL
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
		_start_patrol()


func _stir_cauldron(delta: float) -> void:
	stir_time += delta
	_move_body(Vector3.ZERO, delta)
	_face_toward(cauldron.global_position, delta)
	var blend := 1.0 - exp(-10.0 * delta)
	_rotate_bone(chest_bone, Quaternion(Vector3.RIGHT, crouch_angle + 0.12) * chest_rest, blend)
	_rotate_bone(head_bone, Quaternion(Vector3.RIGHT, 0.32) * head_rest, blend)

	var angle := stir_time * TAU / STIR_TURN
	var tip := cauldron.stir_point(angle)
	var forward := global_basis.z.normalized()
	var side := global_basis.x.normalized()
	var grip_center := cauldron.global_position
	grip_center.y = tip.y + 0.55
	grip_center -= forward * (0.59 + sin(angle) * 0.09) + side * (0.39 - cos(angle) * 0.07)
	var shaft := tip.direction_to(grip_center)
	var grip := tip + shaft * LADLE_GRIP_DISTANCE
	var hand_forward := forward.slide(shaft).normalized()
	var local_forward := (skeleton.global_basis.inverse() * hand_forward).normalized()
	var local_shaft := (skeleton.global_basis.inverse() * shaft).slide(local_forward).normalized()
	# The thumb side of the hand follows the shaft and the wrist stays behind the palm.
	var hand_basis := Basis(local_shaft, local_forward, local_shaft.cross(local_forward))
	var wrist := skeleton.to_local(grip) - hand_basis * STIR_PALM_OFFSET
	var reach_blend := smoothstep(0.0, 0.32, stir_time)
	_reach_right_arm(wrist, reach_blend)
	_rotate_bone(right_hand, hand_basis.get_rotation_quaternion(), reach_blend)
	if reach_blend >= 1.0:
		var palm := skeleton.to_global(skeleton.get_bone_global_pose(right_hand) * STIR_PALM_OFFSET)
		cauldron.stir(palm, tip)
	if stir_time >= STIR_DURATION:
		_stop_stirring()
		leaving_cauldron = is_instance_valid(cauldron_exit)
		_start_patrol()


func _pose_right_arm(grip: Vector3, hand_direction: Vector3, blend: float) -> void:
	_reach_right_arm(grip, blend)
	_aim_arm_bone(right_hand, hand_direction, blend)


func _reach_right_arm(grip: Vector3, blend: float) -> void:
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


func _aim_arm_bone(bone: int, direction: Vector3, blend: float) -> void:
	var rest := skeleton.get_bone_global_rest(bone).basis.orthonormalized()
	var aim := Quaternion(rest.y, direction) * rest.get_rotation_quaternion()
	_rotate_bone(bone, aim, blend)


func _stop_stirring() -> void:
	cauldron.stop_stirring()
	skeleton.set_bone_pose_rotation(grab_arm, grab_arm_rest)
	skeleton.reset_bone_pose(right_forearm)
	skeleton.reset_bone_pose(right_hand)


func _find_nearby_player() -> Player:
	if not Party.in_game():
		return _visible_player(observer)
	if state in [State.CHASE, State.ATTACK]:
		return _visible_player(target)
	var nearest: Player
	var best := INF
	for candidate: Player in get_tree().get_nodes_in_group(&"player"):
		var distance := global_position.distance_squared_to(candidate.global_position)
		if distance < best and _visible_player(candidate):
			nearest = candidate
			best = distance
	return nearest


func _visible_player(player: Player) -> Player:
	if not is_instance_valid(player) or player.health <= 0 or _at_spawn_summit(player) or (player.is_hiding() and not player.is_peeking()):
		return null
	var eye := _head_position() + Vector3.UP * 0.1
	var view_position := player.camera.global_position
	var offset := view_position - eye
	var distance := offset.length_squared()
	var tracking := target == player and state in [State.CHASE, State.ATTACK]
	var range_limit := sight_range + CHASE_SIGHT_BONUS if tracking else sight_range
	if player.is_peeking():
		range_limit = minf(range_limit, peek_detection_range)
	if distance > range_limit * range_limit or absf(offset.y) > 4.5:
		return null
	var forward := global_basis.z
	if not tracking and distance > 3.24 and forward.dot(offset.normalized()) < cos(deg_to_rad(vision_cone_degrees * 0.5)):
		return null
	return player if _sight_line.is_clear(self, player, eye, view_position, 1) else null


func _at_spawn_summit(player: Player) -> bool:
	if not is_instance_valid(spawn_summit):
		return false
	var offset := player.global_position - spawn_summit.global_position
	return offset.y > -5.0 and offset.slide(Vector3.UP).length_squared() < 22.0 * 22.0


func _can_sneak_toward_player() -> bool:
	return is_instance_valid(observer) and observer.health > 0 and not _at_spawn_summit(observer)


func _start_sneak() -> void:
	if not _can_sneak_toward_player():
		_start_patrol()
		return
	_enter_state(State.SNEAK, sneak_duration)
	target = null
	sneak_goal = Vector3.INF
	sneak_anchor = Vector3.INF
	sneak_retarget = 0.0
	sneak_step_left = 2.4
	sneak_pause_left = 0.55
	sneak_side = -sneak_side
	sneak_cue_played = false


func _sneak(delta: float) -> void:
	if not _can_sneak_toward_player() or state_left <= 0.0:
		_start_patrol()
		return
	var anchor := observer.get_sneak_approach()
	if not sneak_cue_played and global_position.distance_squared_to(tracked_player_position) < 9.0 * 9.0:
		get_tree().call_group("world_audio", "play_at", SNEAK_CUE, global_position + Vector3.UP, &"SFX", -16.0, 13.0, 0.68)
		sneak_cue_played = true
	if sneak_pause_left > 0.0:
		sneak_pause_left -= delta
		_move_body(Vector3.ZERO, delta)
		_face_toward(anchor, delta, 2.0)
		_rest_upper_body(delta)
		return
	sneak_step_left -= delta
	if sneak_step_left <= 0.0:
		sneak_step_left = 2.4
		sneak_pause_left = 0.65
	sneak_retarget -= delta
	if sneak_retarget <= 0.0:
		sneak_retarget = 0.85
		var reached_goal := sneak_goal.is_finite() and global_position.distance_to(sneak_goal) < 0.9
		if travel_stuck > 3.0:
			sneak_side = -sneak_side
		if not sneak_goal.is_finite() or sneak_anchor.distance_squared_to(anchor) > 0.75 * 0.75 or reached_goal or travel_stuck > 3.0:
			sneak_anchor = anchor
			sneak_goal = _choose_sneak_goal(anchor)
	_travel_to(sneak_goal, delta)
	_rest_upper_body(delta)


func _choose_sneak_goal(anchor: Vector3) -> Vector3:
	var map := navigation.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return global_position
	var radial := (global_position - anchor).slide(Vector3.UP).normalized()
	if radial.is_zero_approx():
		radial = -global_basis.z
	var distance := 3.5 if observer.is_hiding() else 2.5
	for angle in [0.95 * sneak_side, -0.95 * sneak_side, 0.0]:
		var flank: Vector3 = anchor + radial.rotated(Vector3.UP, angle) * distance
		var point := NavigationServer3D.map_get_closest_point(map, flank)
		if absf(point.y - anchor.y) > 2.0:
			continue
		var path := NavigationServer3D.map_get_path(map, global_position, point, true, navigation.navigation_layers)
		if not path.is_empty() and path[-1].distance_to(point) < 0.7:
			return point
	return NavigationServer3D.map_get_closest_point(map, anchor)


func _patrol(delta: float) -> void:
	var map := navigation.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_regions(map).is_empty():
		_move_body(Vector3.ZERO, delta)
		return
	if not navigation_ready and NavigationServer3D.map_get_closest_point(map, global_position).distance_to(global_position) > 1.0:
		_move_body(Vector3.ZERO, delta)
		return
	navigation_ready = true
	if listen_left > 0.0:
		listen_left -= delta
		_move_body(Vector3.ZERO, delta)
		_face_toward(global_position + global_basis.z.rotated(Vector3.UP, sin(presence_clock * 0.9) * 0.8), delta, 2.0)
		_rest_upper_body(delta)
		return
	stuck_time += delta
	if stuck_time >= 3.0:
		if global_position.distance_to(progress_position) < 0.35:
			search_time = 0.0
		progress_position = global_position
		stuck_time = 0.0
	var on_trail := not patrol_markers.is_empty() and roam_stage == 2 and not leaving_cauldron
	var distance_to_goal := (search_goal - global_position).slide(Vector3.UP).length() if on_trail else global_position.distance_to(search_goal)
	if search_time == 0.0 or distance_to_goal < 0.85:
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
		var house := get_parent() as Node3D
		if house.to_local(global_position).y > 1.5:
			return NavigationServer3D.map_get_closest_point(map, house.to_global(Vector3(12.8, 0.85, 1.3)))
		roam_stage = 1
	if roam_stage == 1:
		for door: Node3D in cached_doors:
			var exit_goal := NavigationServer3D.map_get_closest_point(map, door.to_global(Vector3(0.65, 0, 5.0)))
			if global_position.distance_to(exit_goal) > 1.5:
				return exit_goal
			roam_stage = 2
	if not patrol_markers.is_empty():
		return _next_trail_goal(map)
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


func _next_trail_goal(map: RID) -> Vector3:
	var goal := NavigationServer3D.map_get_closest_point(map, patrol_markers[patrol_marker_index].global_position)
	if (goal - global_position).slide(Vector3.UP).length() < 0.9 and patrol_markers.size() > 1:
		if randf() < LISTEN_CHANCE:
			listen_left = randf_range(1.5, 3.5)
		if randf() < TURN_BACK_CHANCE:
			patrol_direction = -patrol_direction
		_advance_trail_marker()
		goal = NavigationServer3D.map_get_closest_point(map, patrol_markers[patrol_marker_index].global_position)
	return goal


func _advance_trail_marker() -> void:
	var next := patrol_marker_index + patrol_direction
	if next < 0 or next >= patrol_markers.size():
		patrol_direction = -patrol_direction
	patrol_marker_index += patrol_direction


func _rest_upper_body(delta: float) -> void:
	if not near_pose or pose_elapsed < delta:
		return
	var blend := 1.0 - exp(-8.0 * minf(pose_elapsed, 0.15))
	pose_elapsed = 0.0
	_rotate_bone(chest_bone, Quaternion(Vector3.RIGHT, crouch_angle) * chest_rest, blend)
	var tilt := idle_head_tilt * (0.76 + cos(floorf(presence_clock * 1.4) * 1.73) * 0.24)
	_rotate_bone(head_bone, Quaternion(Vector3.BACK, tilt) * head_rest, blend * 0.55)

func _is_active_high_beam(beam: Flashlight) -> bool:
	return is_instance_valid(beam) and beam.mode == Flashlight.Mode.HIGH and beam.is_visible_in_tree() and beam.light_energy > 0.0


func _find_illuminating_high_beam() -> Flashlight:
	for node in get_tree().get_nodes_in_group("player_flashlight"):
		var beam := node as Flashlight
		if not _is_active_high_beam(beam):
			continue
		var player := beam.caretaker.get_parent() as Player
		if player == null or player.health == 0 or player.is_hiding() or not player.is_in_group("player"):
			continue

		var exclusions: Array[RID] = [player.get_rid(), get_rid()]
		exclusions.append_array(beam_panes)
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
	_show_defeated_model()
	if is_instance_valid(player):
		player.show_interaction_message("Baba Roga dropped her eye.")


func _show_defeated_model() -> void:
	model.rotation.z = -1.49
	model.visible = not AdventureInventory.quest_complete(AdventureInventory.PHOTO_QUEST)


func photo_subject_points() -> PackedVector3Array:
	if state != State.STIR or not model.is_visible_in_tree():
		return PackedVector3Array()
	return PackedVector3Array([_head_position(), skeleton.to_global(skeleton.get_bone_global_pose(chest_bone).origin), cauldron.stir_point(0.0) + Vector3.UP * 0.25])


func _set_defeated() -> void:
	state = State.DEFEATED
	target = null
	velocity = Vector3.ZERO
	scream_timer.stop()
	scream_sound.stop()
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
	var look_at_position := target.camera.global_position
	var direction := skeleton.to_local(look_at_position) - skeleton.get_bone_global_pose(chest_bone).origin
	if direction.is_zero_approx():
		return

	# The rig faces +Z. Positive pitch bends the chest forward around its base.
	var yaw := clampf(atan2(direction.x, direction.z), -1.45, 1.45)
	var turn := Quaternion(Vector3.UP, yaw)
	var blend := 1.0 - exp(-turn_speed * delta)
	_rotate_bone(chest_bone, turn * Quaternion(Vector3.RIGHT, crouch_angle) * chest_rest, blend)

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
	if not is_instance_valid(target) or target.is_hiding():
		return false
	if global_position.distance_squared_to(_player_feet()) > GRAB_RANGE * GRAB_RANGE:
		return false
	return _sight_line.is_clear(self, target, global_position + Vector3.UP, target.global_position)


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
	if state == State.POT:
		_finish_in_pot(delta)
		return
	if target.update_struggle(delta):
		var stun: float = target.capture_escape_stun
		target.escape_capture(self)
		_release_player()
		escape_stagger = stun
		escape_recoil_left = escape_recoil_time
		grab_cooldown = maxf(grab_cooldown, stun)
		return
	if target.struggle_expired:
		_throw_in_pot()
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
	if drag_waypoint >= drag_route.size():
		_move_body(Vector3.ZERO, delta)
		target.follow_capture(dragged_feet, _head_position(), delta)
		return
	var goal := drag_route[drag_waypoint].global_position
	var arrival_radius := 0.65 if drag_waypoint == 0 else 0.24
	if global_position.distance_to(goal) < arrival_radius:
		drag_waypoint += 1
		drag_stall_time = 0.0
		if drag_waypoint == drag_route.size():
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


## The player is lost. Whoever was caught watches it from the hidden cameras; for everyone else she
## is down at her cauldron until it is over.
func _throw_in_pot() -> void:
	state = State.POT
	pot_time_left = PotCutscene.LENGTH
	stir_time = 0.0
	skeleton.set_bone_pose_rotation(grab_arm, grab_arm_rest)
	velocity = Vector3.ZERO
	global_position = cauldron_spot.global_position
	reset_physics_interpolation()
	if target.online_replica:
		# Leave room for the message to arrive, so her friend sees the whole scene.
		pot_time_left += 0.6
		target.hide()
		Party.send_game("battle", [target.party_member_id, ["pot"]])
	else:
		play_pot_cutscene(target)
		target.pot_cutscene.skipped.connect(func(): pot_time_left = 0.0)


func play_pot_cutscene(player: Player) -> void:
	var cutscene := PotCutscene.new()
	get_tree().current_scene.add_child(cutscene)
	player.begin_pot_cutscene(cutscene)
	cutscene.play(player, cauldron, self)


func _finish_in_pot(delta: float) -> void:
	pot_time_left -= delta
	# Keep her on the same turn of the ladle instead of walking off when a normal stir would end.
	if stir_time > 2.0:
		stir_time -= STIR_TURN
	_stir_cauldron(delta)
	if pot_time_left <= 0.0:
		target.finish_capture("Baba Roga tore you apart for her pot.")


func _head_position() -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(head_bone).origin)


## Turns her body into the way she is going and brings her up to speed. `movement` is at most one long.
func _walk(movement: Vector3, goal: Vector3, delta: float) -> void:
	var hurried := state in [State.CHASE, State.FLEE]
	_weight.turn_limit = 8.0 if hurried else 4.8
	_weight.turn_gain = 60.0 if hurried else 32.0
	_weight.gain = 11.0 if hurried else 5.0
	var cruise := _movement_speed()
	if movement.length_squared() < 0.000001:
		_move_body(Vector3.ZERO, delta)
		return
	var heading := atan2(movement.x, movement.z)
	rotation.y = _weight.turn(rotation.y, heading, delta)
	if not hurried:
		# She comes to rest where she is going instead of freezing there in full stride.
		cruise = minf(cruise, 0.5 + sqrt(2.0 * 4.0 * (goal - global_position).slide(Vector3.UP).length()))
	var speed := _weight.pace(cruise, angle_difference(rotation.y, heading), delta)
	# Close to a corner or on the stairs she has to keep to her line.
	var precise := _stair_direction != 0 or (goal - global_position).slide(Vector3.UP).length() < 1.0
	var way := heading if precise else _weight.lead(rotation.y, heading)
	_move_body(Vector3(sin(way), 0.0, cos(way)) * minf(speed / _movement_speed(), movement.length()), delta)


func _face_toward(point: Vector3, delta: float, turn_speed: float = 9.0) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * turn_speed))


func _release_player() -> void:
	if is_instance_valid(target):
		remove_collision_exception_with(target)
		target.end_capture()
		target.show()
	if state == State.POT:
		_stop_stirring()
	drag_trail.clear()
	drag_route.clear()
	skeleton.set_bone_pose_rotation(grab_arm, grab_arm_rest)
	skeleton.set_bone_pose_rotation(jaw_bone, jaw_rest)
	grab_cooldown = 2.0
	_start_patrol()


func _current_chase_speed() -> float:
	var mental_health := target.mental_health if is_instance_valid(target) else 100.0
	var speed := chase_speed
	if mental_health <= 20.0:
		speed += 1.4
	elif mental_health < 40.0:
		speed += 1.0
	elif mental_health < 60.0:
		speed += 0.6
	elif mental_health < 80.0:
		speed += 0.3
	# a short burst once she is close and still has eyes on them
	if is_instance_valid(target) and since_seen < 0.4 and global_position.distance_squared_to(target.global_position) < lunge_range * lunge_range:
		speed += lunge_bonus
	# never quite as fast as a sprint (7.0), so running is still a way out
	return minf(speed, 6.6)


func _travel_to(goal: Vector3, delta: float) -> void:
	for door: Node3D in cached_doors:
		var center: Vector3 = door.pivot.to_global(Vector3(0.65, 1.0, -0.1))
		if center.distance_to(global_position + Vector3.UP) < 2.0 and door.open_for_baba_roga(self):
			door_pose_left = 0.52
	var map := navigation.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_regions(map).is_empty():
		_move_body(Vector3.ZERO, delta)
		return
	if _back_off_left > 0.0:
		_back_off(goal, delta)
		return
	retarget_time -= delta
	var target_tolerance := 0.05 if state == State.CHECK_CAULDRON else 0.4
	# Follow the corners at both ends of the cellar stairs closely, while allowing for height changes on the steps.
	var near_stair_corner := false
	for corner in [basement_approach, cellar_stair_foot]:
		if corner:
			var offset: Vector3 = global_position - corner.global_position
			near_stair_corner = near_stair_corner or (absf(offset.y) < 0.35 and offset.length_squared() < 16.0)
	if state in [State.PATROL, State.SNEAK] and not patrol_markers.is_empty() and roam_stage == 2 and not near_stair_corner:
		navigation.path_desired_distance = 0.36
		navigation.path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_EDGECENTERED
	else:
		navigation.path_desired_distance = 0.28 if near_stair_corner else roam_path_distance
		navigation.path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_CORRIDORFUNNEL
	if retarget_time <= 0.0 and navigation.target_position.distance_to(goal) > target_tolerance:
		navigation.target_position = goal
		retarget_time = RETARGET_INTERVAL if distance_to_observer < 20.0 else 0.65
	# Retry blocked paths once without teleporting the enemy past a door or obstacle.
	var target_changed := not travel_goal.is_finite()
	if state != State.CHASE and travel_goal.distance_squared_to(goal) > 1.0:
		target_changed = true
	if target_changed or travel_progress.distance_squared_to(global_position) > 0.16:
		travel_goal = goal
		travel_progress = global_position
		travel_stuck = 0.0
	travel_stuck += delta
	if travel_stuck - delta < 2.0 and travel_stuck >= 2.0:
		navigation.target_position = goal
	# The walking map can sit well above or below the real ground. Standing over a waypoint counts as
	# reaching it, or she would hover there forever.
	var waypoint_offset := _next_waypoint - global_position
	if waypoint_offset.slide(Vector3.UP).length() < 0.2 and absf(waypoint_offset.y) < 1.2:
		navigation.path_desired_distance = maxf(navigation.path_desired_distance, waypoint_offset.length() + 0.05)
	var next := navigation.get_next_path_position()
	_next_waypoint = next
	var stair_target := _bedroom_stair_target(goal)
	if stair_target.is_finite():
		next = stair_target
	var movement := next - global_position
	movement.y = 0.0
	if not stair_target.is_finite() and navigation.is_navigation_finished():
		movement = Vector3.ZERO
		if state == State.CHECK_CAULDRON and global_position.distance_to(goal) < 0.65:
			movement = (goal - global_position).slide(Vector3.UP)
	var distance := movement.length()
	movement = movement.normalized() * minf(1.0, distance / maxf(_movement_speed() * delta, 0.001))
	_walk(movement, goal, delta)
	_watch_for_walls(movement, delta)


## Notices when she keeps walking into something, and turns her around to go back the way she came.
## The second time the same place stops her, she gives up on where she was going.
func _watch_for_walls(movement: Vector3, delta: float) -> void:
	if _track.is_empty() or _track[-1].distance_to(global_position) > TRACK_SPACING:
		if not _track.is_empty() and _track[-1].distance_to(global_position) > 2.0:
			_track.clear()
		_track.append(global_position)
		if _track.size() > TRACK_LENGTH:
			_track.pop_front()
	if movement.is_zero_approx() or _pinned_from.distance_to(global_position) > PINNED_DISTANCE:
		_pinned_from = global_position
		_pinned_time = 0.0
		return
	_pinned_time += delta
	if _pinned_time < PINNED_SECONDS:
		return
	_pinned_time = 0.0
	_stair_direction = 0
	_back_off_left = BACK_OFF_SECONDS
	_back_off_goal = global_position - movement.normalized() * BACK_OFF_DISTANCE
	if _blocked_at.distance_to(global_position) < 1.5:
		_blocked_at = Vector3.INF
		_give_up_goal()
	else:
		_blocked_at = global_position


func _back_off(goal: Vector3, delta: float) -> void:
	_back_off_left -= delta
	while not _track.is_empty() and _track[-1].distance_to(global_position) < 0.3:
		_track.pop_back()
	var retreat: Vector3 = _track[-1] if not _track.is_empty() else _back_off_goal
	var movement := (retreat - global_position).slide(Vector3.UP).normalized()
	_face_toward(global_position + movement, delta, 7.0)
	_move_body(movement, delta)
	if _back_off_left <= 0.0 or _pinned_from.distance_to(global_position) > BACK_OFF_DISTANCE:
		_back_off_left = 0.0
		_pinned_from = global_position
		navigation.target_position = goal


func _give_up_goal() -> void:
	match state:
		State.PATROL:
			leaving_cauldron = false
			if roam_stage == 2 and patrol_markers.size() > 1:
				_advance_trail_marker()
			search_time = 0.0
		State.SNEAK:
			sneak_side = -sneak_side
			sneak_goal = Vector3.INF
			sneak_retarget = 0.0
		State.CHASE, State.HUNT, State.INVESTIGATE, State.SEARCH:
			# Each of these moves on by itself once it has been stuck for long enough.
			travel_stuck = 10.0


func _bedroom_stair_target(goal: Vector3) -> Vector3:
	var house := get_parent() as Node3D
	var feet := house.to_local(global_position)
	# Below the ground floor she is in the cellar, underneath these stairs.
	if feet.x < 6.9 or feet.x > 13.8 or feet.z < -1.4 or feet.z > 1.9 or feet.y < 0.3:
		_stair_direction = 0
		return Vector3.INF
	if _stair_direction == 0:
		var first_height := INF
		var last_height := INF
		for point in navigation.get_current_navigation_path():
			var local := house.to_local(point)
			if local.x > 7.7 and local.x < 12.6 and absf(local.z + 0.55) < 1.08 and local.y > 1.05 and local.y < 4.7:
				if not is_finite(first_height):
					first_height = local.y
				last_height = local.y
		if not is_finite(first_height) or absf(last_height - first_height) < 0.36:
			return Vector3.INF
		var going_up := last_height > first_height
		if (feet.y < 1.18 and not going_up) or (feet.y > 4.45 and going_up):
			return Vector3.INF
		# Beside or underneath the flight, the straight line to its first step runs into the stairs
		# or the rail. Follow the walking map around to the landing first.
		var at_bottom := feet.y < 1.18
		var at_top := feet.y > 4.45
		if feet.z < 0.6 and ((at_bottom and feet.x < 12.3) or (at_top and feet.x > 8.3)):
			return Vector3.INF
		_stair_direction = 1 if going_up else -1
		_stair_leg = 0 if _stair_direction > 0 else 3
		# A route refreshed mid-flight only needs the far landing.
		if feet.y > 1.20 and feet.y < 4.48 and absf(feet.z + 0.55) < 0.73:
			_stair_leg = 2 if _stair_direction > 0 else 1
	var waypoint: Vector3 = BEDROOM_STAIR[_stair_leg]
	if (feet - waypoint).slide(Vector3.UP).length_squared() <= 0.16 * 0.16 and absf(feet.y - waypoint.y) < 0.38:
		_stair_leg += _stair_direction
		if _stair_leg < 0 or _stair_leg >= BEDROOM_STAIR.size():
			_stair_direction = 0
			navigation.target_position = goal
			return Vector3.INF
		waypoint = BEDROOM_STAIR[_stair_leg]
	# The old path follows the rail edge and measures stair progress in 3D against
	# the tread mesh. Center the capsule over the walkable ramp instead.
	return house.to_global(waypoint)


func _movement_speed() -> float:
	if state == State.DRAG or state == State.POT:
		return DRAG_SPEED
	var speed := _current_chase_speed() if state == State.CHASE else patrol_speed
	if state == State.ATTACK:
		speed = chase_speed * 0.9
	if state == State.HUNT or state == State.INVESTIGATE:
		speed = hunt_speed
	if state == State.SNEAK:
		speed = sneak_speed
	if state == State.FLEE:
		speed = maxf(speed, 8.0)
	return speed


func _move_body(movement: Vector3, delta: float) -> void:
	var speed := _movement_speed()
	velocity.x = movement.x * speed
	velocity.z = movement.z * speed
	if movement.is_zero_approx():
		_weight.stop()
	velocity.y = minf(velocity.y, 0.0) - gravity * delta
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	var stepped := _steps.climb(self, motion, STEP_HEIGHT)
	move_and_slide()
	if stepped > 0.0:
		apply_floor_snap()
