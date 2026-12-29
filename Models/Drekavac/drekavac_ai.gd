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
const PathFinder := preload("res://Models/Drekavac/drekavac_path.gd")
const Trails := preload("res://Models/Drekavac/drekavac_trails.gd")
const StepUp := preload("res://Models/step_up.gd")
const STEP_HEIGHT := 0.42
const WorldBounds := preload("res://Models/DrekavacCamp/worldbounds/scripts/world_bounds.gd")
const TerrainHeight := preload("res://DrekavacTerrainData/terrain_height.gd")
## Stay this far inside the invisible border so roaming never scrapes along it.
const BORDER_INSET := 6.0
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
## How long the burn of the cross makes him limp.
const LIMP_TIME := 75.0
# His gaits. Slow on two legs, in a hurry in long low strides, and when it is about to end, on all fours.
const TROT_FROM := 2.4
const FOURS_FROM := 4.4
const FOURS_WHEN_HUNTING := 2.2
## A child laughs somewhere behind the trees, this seldom, when he follows someone who does not see him.
# What wears out his interest besides time: a hit satisfies him, the cross drives him off faster.
const HIT_SATISFIES := 4.0
const CROSS_WEARS := 1.6
## Interest that comes back in a second of peace.
const INTEREST_RETURNS := 0.2
## So long after he has left, only someone who walks right into him wakes his anger again.
const LEFT_ALONE := 20.0
## Someone who has shaken him off is not hunted again before this. He may still follow and watch.
const ESCAPED_REST := 35.0
const BUMP_RANGE := 2.2
const BAIT_PAUSE := Vector2(70.0, 150.0)
const GRAB_RANGE := 1.7
const DRAG_DAMAGE_INTERVAL := 0.75
const DRAG_DAMAGE := 8
const DRAG_SPEED := 3.0
const DRAG_LENGTH := 1.42
## How far the player may lag behind before he waits for them.
const DRAG_SLACK := 1.05
const DRAG_FREE_TIME := 0.7
# An ordinary chase ends in a lunge the player can see coming: wind up, leap, back off.
const STRIKE_RANGE := 2.5
const STRIKE_WINDUP_TIME := 0.55
const STRIKE_TIME := 0.75
const STRIKE_SPEED := 7.4
const STRIKE_DAMAGE := 20
const STRIKE_COOLDOWN := 2.6
const STRIKE_BACKOFF := 3.2
# The wheelbarrow outruns a sprint by 15 percent. His chase speed is scaled by the same factor, so he
# keeps the ratio he has against a runner (6.8 : 7.0): he hangs on behind it but never draws level
# until it slows down. 6.8 x 1.15 = 7.82 m/s against 8.05 m/s.
## The wheel rumbles and creaks: he notices a rolling barrow from farther off, and follows it for longer.
const BARROW_HUNT_RANGE := 16.0
const BARROW_HEARING := 32.0
const BARROW_CHASE_LIMIT := 22.0
const PATH_BUDGET := 70
# How he carries himself. A big body gathers speed, leans into it and needs room to turn.
const CALM_ACCELERATION := 2.8
const CALM_BRAKING := 4.2
const CHASE_ACCELERATION := 9.0
const CHASE_BRAKING := 14.0
const CALM_TURN := 2.5
const CHASE_TURN := 5.6
# Following. Farther away than this he travels; nearer he creeps from cover to cover.
const TRACK_RANGE := 48.0
## Without a trunk or a rock to stand behind he keeps this much farther back.
const OPEN_GROUND_FACTOR := 1.65
## How long he keeps after the player once he has picked up their scent.
const TRACKING_TIME := 420.0
const SCENT_RANGE := 130.0
## The first minute belongs to the player: he does not leave his own bank to look for them before.
const SCENT_DELAY := 60.0
const SCENT_TIME := 25.0
const SEARCH_TIME := 15.0
const SEARCH_SIGHT := 11.0
const CHASE_SIGHT := 20.0
# What he notices without looking. Running is loud, sneaking is not; close by he smells people, moving or not.
const HEARS_RUNNING := 12.0
const HEARS_WALKING := 7.5
const HEARS_SNEAKING := 3.0
const SMELLS := 3.5
## In a hunt he follows running feet without seeing them.
const HEARS_IN_HUNT := 9.0
const NOTICE_RANGE := 70.0
const LEG_LENGTH := 16.0
const SURVEY_BUDGET := 650
## Terrain collision exists only this close to the player. Beyond it he walks on the height data.
const COLLISION_RANGE := 58.0

enum CrossState { NORMAL, RECOILING, ENRAGED, DRAGGING, CHARGING, RECOVERING, STRIKE_WINDUP, STRIKE, STRIKE_RECOVER }

@export var spawn_min_distance := 30.0
@export var spawn_max_distance := 55.0
@export var roam_radius := 115.0
@export var sight_distance := 8.0
@export var give_up_distance := 46.0
@export var chase_limit := 12.0
@export var chase_recovery := 14.0
@export var chase_speed := 4.0
@export var roaming_run_speed := 4.8
@export_group("Stalking")
## Once he has the player's scent he follows them anywhere: through the forest, over the logs and up the
## mountain. Until they come within his hunting range (sight_distance) he keeps this far away and watches.
@export var stalk_near := 15.0
@export var stalk_far := 25.0
@export_range(0.0, 1.0) var stalk_chance := 0.7
@export_group("Interest")
## Seconds he keeps after someone before he has had enough, whatever they do. Hiding and searching count too.
@export_range(5.0, 120.0, 1.0) var interest_time := 30.0
## Seconds he then stays away and leaves them alone.
@export_range(10.0, 600.0, 5.0) var interest_rest := 90.0
@export_group("")

@onready var terrain := get_node("../Terrain3D") as Terrain3D
@onready var river := get_node("../River") as MeshInstance3D
@onready var player := get_node("../CharacterBody3D") as CharacterBody3D
@onready var forest := get_node("../FirForest") as Node3D
@onready var log_bridge := get_node_or_null("../DeadTreeTrunkExample") as Node3D
## Every log crossing over the river (group "drekavac_log_bridge"); the creature picks the
## one that makes the shortest trip.
var log_bridges: Array[Node3D] = []
@onready var campfire := get_node_or_null("../Campside/stone_fire_pit_1k") as Node3D
@onready var cross_roar: AudioStreamPlayer3D = $CrossPainRoar
@onready var voice_levels := {$ScreamSound: $ScreamSound.volume_db, cross_roar: cross_roar.volume_db}
var voice_fade: Tween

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
var bridges: Array = []
var bridge_destination := -1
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
## Scripted control (final ritual: lure, glimpses, boss hunt). While set, the director's
## drive_creature(self, delta) runs instead of the roaming/chase logic: it fills director_motion
## (used by _horizontal_motion), or moves the creature itself when director_kinematic is true.
var director: Object = null
var director_motion := Vector3.ZERO
var director_kinematic := false
## Set by the story while the player carries the blood: he follows and shows himself, but never attacks.
var shadow_only := false
## Ledges and other places where he may show himself to someone below.
var lookouts: Array[Vector3] = []
## A slow tilt of the head while he studies someone, in radians.
var head_tilt := 0.0
## Whole-map routes: which way up the mountain, which bank, where the sanctuary lies.
var trails: RefCounted
## Set by the final ritual (AdventureInventory.world_flags) once this creature has been destroyed.
const DEFEATED_FLAG := "drekavac_ritual/drekavac_defeated"


var _path: RefCounted
var _path_goal := Vector3.INF
var _path_age := INF
var _path_index := 0
var _steps := StepUp.new()
var _stuck_time := 0.0
var _stuck_count := 0
var _stuck_from := Vector3.INF
var _trail := PackedVector3Array()
var _drag_lag := 0.0
var _drag_goal_left := 0.0
var _strike_cooldown := 0.0
var _strike_direction := Vector3.ZERO
var _watch_left := 0.0
var _stalking := false
var _log_velocity := Vector3.ZERO
var _on_trunk: StaticBody3D
var _echoed_voice := 0
var _air_time := 0.0
var _unlifted := 0.0
var _yaw_rate := 0.0
## How far ahead the point is that he is steering for.
var _aim_distance := 3.0
var _glide := Vector3.ZERO
var _carried_from := Vector3.INF
var _pace_noise := randf() * 100.0
var _listen_left := 0.0
var _scan := Vector2.ZERO
var _scan_left := 0.0
var _tilt_goal := 0.0
var _tilt_left := 4.0
var _awake_time := 0.0
var _tracking_left := 0.0
var _scent_time := 0.0
var _stared_at := 0.0
var _nerve := 1.0
var _slipping := false
var _shy_left := 0.0
var _show_left := 40.0
var _post_for := Vector3.INF
var _player_heading := Vector3.ZERO
var _last_seen := Vector3.INF
var _last_heading := Vector3.ZERO
var _search_left := 0.0
var _search_spots: Array[Vector3] = []
var _search_pause := 0.0
var _route_goal := Vector3.INF
var _route_index := 0
var _route_age := 0.0
var _route_aim := Vector3.INF
var _detour_left := 0.0
var _limp_left := 0.0
var _on_fours := false
var _trotting := false
var _bait_left := randf_range(60.0, 110.0)
var _led_from := Vector3.INF
## Seconds he has been after the player, and how long he still wants nothing from them.
var _hunt_time := 0.0
var _bored_left := 0.0
var _bored_for := 0.0
var _parting_left := 0.0
## How sure he is that someone is there though he does not see them: at 1 he knows.
var _sensed := 0.0
var _heed_left := 0.0


func _ready() -> void:
	super._ready()
	_path = PathFinder.new(self)
	if not Engine.is_editor_hint():
		player.whistled.connect(_hear_whistle)
		cross_roar.panning_strength = 0.0   # like the rest of his voice: only the distance counts
		cross_roar.set_meta(&"proximity_voice", true)


func _exit_tree() -> void:
	if trails:
		trails.finish()
	super._exit_tree()


func _hear_whistle(origin: Vector3, radius: float) -> void:
	if is_instance_valid(director) or not spawned or global_position.distance_squared_to(origin) > radius * radius:
		return
	_bored_left = 0.0       # whoever calls him gets him
	whistle_position = origin
	whistle_left = WHISTLE_SEARCH_TIME
	decision_left = 0.0
	encounter_decision_left = 0.0
	if chasing and cross_state in [CrossState.NORMAL, CrossState.ENRAGED]:
		goal = origin
		unseen_time = 0.0
var _sight_line := preload("res://Models/sight_line.gd").new()
var _terrain_ray := PhysicsRayQueryParameters3D.new()
var _voice_goal := Vector3.INF
var _voice_left := 0.0
var _call_goal := Vector3.INF
var _call_left := 0.0


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not animation_player:
		return
	if AdventureInventory.world_flags.get(DEFEATED_FLAG, false):
		# destroyed in the sanctuary: it never comes back, not even after a reload
		queue_free()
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
		_carried_from = global_position
		roam_event_left = randf_range(9.0, 17.0)
		_setup_bridges()
		_stand_on_ground()
	_limp_left = maxf(0.0, _limp_left - delta)
	_strike_cooldown = maxf(0.0, _strike_cooldown - delta)
	_awake_time += delta
	if not trails:
		trails = Trails.new(self)   # not in _ready: the mountain joins the tree after him
	trails.survey(SURVEY_BUDGET)
	if is_instance_valid(director):
		var before := global_position
		director.drive_creature(self, delta)
		if director_kinematic or not is_instance_valid(director):
			_feel_carried(before, delta)
			return
		super._physics_process(delta)
		_update_ground_contact()
		_update_gait()
		_update_head_look(delta)
		return
	director = null
	pain_weight = move_toward(pain_weight, 1.0 if cross_state == CrossState.RECOILING else 0.0, delta * 4.0)
	cross_roar_left = maxf(0.0, cross_roar_left - delta)
	if whistle_left > 0.0:
		whistle_left = maxf(0.0, whistle_left - delta)
		if whistle_left == 0.0 and not chasing and goal == whistle_position:
			goal = Vector3.INF
	_update_interest(delta)
	if _update_cross_encounter(delta):
		_follow_path(delta)
		super._physics_process(delta)
		_update_ground_contact()
		_update_gait()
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
	_update_bait(delta)
	_player_heading = _player_heading.lerp(player.velocity.slide(Vector3.UP), 1.0 - exp(-delta * 1.2))
	_follow_path(delta)
	super._physics_process(delta)
	_update_ground_contact()
	_update_gait()
	_update_head_look(delta)


## Climbs kerbs and platform steps, and does not grind up faces it cannot stand on.
func _before_move(delta: float) -> void:
	_log_velocity = Vector3.ZERO
	if director_kinematic:
		return
	if bridge_destination >= 0 and not is_instance_valid(director) and bridge.covers(global_position):
		# On the round, wet trunk he keeps to its ridge. Collision with its flanks and stubs would wedge him.
		if _on_trunk != bridge.trunk:
			_leave_trunk()
			_on_trunk = bridge.trunk
			add_collision_exception_with(_on_trunk)
		var travel := velocity.dot(bridge.axis)
		var along: float = bridge.distance_along(global_position)
		var track: Vector3 = bridge.point_at(along + travel * delta)
		var here: Vector3 = bridge.point_at(along)
		var sideways := (global_position - here).slide(Vector3.UP)
		global_position = track + sideways * exp(-4.0 * delta) + Vector3.UP * 0.012
		_log_velocity = bridge.axis * travel
		velocity = Vector3.ZERO
		return
	_leave_trunk()
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	var rise: float = _steps.climb(self, motion, STEP_HEIGHT)
	if rise <= 0.0:
		rise = _climb_wide(motion)
	if rise > 0.0:
		_unlifted = minf(_unlifted + rise, 0.6)
	elif velocity.y <= 0.0:
		velocity = _steps.hold_off_steep(self, velocity, delta)
	# The body is on the step at once; what is seen of him rises with the stride.
	_unlifted = move_toward(_unlifted, 0.0, delta * maxf(1.4, _unlifted * 7.0))
	$Visual.position.y = -_unlifted / global_basis.y.length()


## step_up.gd looks one frame ahead. His body is so wide that it would then come to rest on the edge of
## the step, leaning, and slide off again. So he looks a whole foot's length ahead.
func _climb_wide(motion: Vector3) -> float:
	if not is_on_floor() or velocity.y > 0.01 or motion.length_squared() < 0.000001:
		return 0.0
	if not test_move(global_transform, motion, _steps.obstruction):
		return 0.0
	if _steps.obstruction.get_normal().y >= cos(floor_max_angle):
		return 0.0
	if not _steps._is_step(self, motion, _steps.obstruction.get_position(), STEP_HEIGHT):
		return 0.0
	var lift := Vector3.UP * STEP_HEIGHT
	var onto := motion.normalized() * 0.42
	var raised := global_transform.translated(lift)
	if test_move(global_transform, lift) or test_move(raised, onto):
		return 0.0
	if not test_move(raised.translated(onto), -lift, _steps.landing) or _steps.landing.get_normal().y < cos(floor_max_angle):
		return 0.0
	var rise: float = STEP_HEIGHT + _steps.landing.get_travel().y
	if rise < 0.05:
		return 0.0
	global_position += Vector3.UP * (rise + 0.012) + motion.normalized() * 0.05
	return rise


func _leave_trunk() -> void:
	if is_instance_valid(_on_trunk):
		remove_collision_exception_with(_on_trunk)
	_on_trunk = null


func _update_ground_contact() -> void:
	grounded = is_on_floor() or not _log_velocity.is_zero_approx()
	if grounded or velocity.y > 0.0:
		return
	# Terrain3D streams collision near the player. Its height data remains available
	# when the player runs far enough away to unload collision beneath the creature.
	var height := walking_surface_height(global_position)
	if not is_finite(height):
		return
	var above := global_position.y - height
	var carried_by_data := global_position.distance_to(player.global_position) > COLLISION_RANGE
	if above <= (0.7 if carried_by_data else 0.03):
		grounded = true
		velocity.y = 0.0
		# Near the player he must come to rest on the collision itself. Holding him a finger above it here
		# kept him off the floor for good, and a body that is not on the floor cannot climb a step: he never
		# got onto the sanctuary's platform.
		if carried_by_data or above < -0.08:
			global_position.y = height + 0.012


func walking_surface_height(point: Vector3) -> float:
	for route in bridges:
		if route.covers(point):
			return route.point_at(route.distance_along(point)).y
	# Not terrain.data.get_height(): on slopes it is up to 1.2 m off and lifted him into the air.
	return TerrainHeight.at(terrain, point)


func _setup_bridges() -> void:
	if log_bridge:
		log_bridges.append(log_bridge)
	for node in get_tree().get_nodes_in_group(&"drekavac_log_bridge"):
		if node is Node3D and not log_bridges.has(node):
			log_bridges.append(node)
	for node in log_bridges:
		var route := BridgeRoute.new()
		route.setup(node, terrain, river, [get_rid(), player.get_rid()])
		if not route.heights.is_empty():
			bridges.append(route)
	if not bridges.is_empty():
		bridge = bridges[0]


## The bridge the creature is standing on, if any.
func _bridge_under(point: Vector3):
	for route in bridges:
		if route.covers(point):
			return route
	return null


## Picks the crossing with the shortest walk: here -> near end, far end -> target.
func _choose_bridge(target: Vector3) -> void:
	if bridges.size() < 2 or bridge_destination >= 0:
		return
	var standing = _bridge_under(global_position)
	if standing:
		bridge = standing
		return
	var best_cost := INF
	for route in bridges:
		var from: int = route.entry_index(global_position)
		if from < 0:
			continue
		var near: Vector3 = route.entry(from)
		var far: Vector3 = route.entry(1 - from)
		var cost: float = Vector2(near.x - global_position.x, near.z - global_position.z).length() \
			+ route.length + Vector2(target.x - far.x, target.z - far.z).length()
		if cost < best_cost:
			best_cost = cost
			bridge = route


func _horizontal_motion(delta: float) -> Vector3:
	if is_instance_valid(director):
		# The story says where to; how fast a body can get going is not up to it.
		var gain := 26.0 if director_motion.length() > 6.5 else (14.0 if director_motion.length() < _glide.length() else 9.0)
		_glide = _glide.move_toward(director_motion, gain * delta)
		ground_speed = _glide.length()
		return _glide
	_glide = Vector3.ZERO
	if cross_state == CrossState.RECOILING:
		return steering * RECOIL_SPEED
	var previous_yaw := rotation.y
	if steering.is_zero_approx() or alert_left > 0.0 or _listen_left > 0.0:
		# He runs out of his stride instead of stopping dead.
		ground_speed = move_toward(ground_speed, 0.0, (CHASE_BRAKING if chasing else CALM_BRAKING) * delta)
		turn_lean = move_toward(turn_lean, 0.0, delta * 2.0)
		if _watch_left <= 0.0:
			_yaw_rate = move_toward(_yaw_rate, 0.0, 8.0 * delta)
		return -global_basis.z.normalized() * ground_speed if bridge_destination < 0 else Vector3.ZERO

	var urgent := chasing or cross_state != CrossState.NORMAL
	_swing_toward(steering, delta, CHASE_TURN if urgent else CALM_TURN, 42.0 if urgent else 9.0)
	# The body is scaled 1.2 times, so the raw axis would make him 20 percent faster than his settings.
	var forward := -global_basis.z.normalized()
	var alignment := forward.dot(steering)
	var speed := _pursuit_speed() if chasing else _calm_pace()
	if cross_state == CrossState.DRAGGING:
		speed = 0.0 if _drag_lag > 0.0 else DRAG_SPEED
	elif cross_state == CrossState.CHARGING:
		speed = minf(RAGE_CHARGE_SPEED, _barrow_top_speed()) if _barrow_in_play() else RAGE_CHARGE_SPEED
	elif cross_state == CrossState.STRIKE:
		speed = maxf(STRIKE_SPEED, _pursuit_speed())
	elif not chasing and whistle_left > 0.0:
		speed = maxf(speed, WHISTLE_SEARCH_SPEED)
	var crossing := bridge_destination >= 0
	if crossing:
		speed = BRIDGE_SPEED
	# He leans into turns instead of stopping to turn on the spot; only a near reversal is made standing.
	var target_speed := speed * lerpf(0.22, 1.0, smoothstep(0.0, 0.92, alignment)) if alignment > -0.25 else 0.0
	# Never so fast that the curve to that point is tighter than he can turn: he would circle it.
	var bend := sqrt(maxf(0.0, 1.0 - alignment * alignment)) if alignment > 0.0 else 1.0
	target_speed = minf(target_speed, (CHASE_TURN if urgent else CALM_TURN) * 0.8 * _aim_distance / maxf(2.0 * bend, 0.05))
	var gaining := target_speed > ground_speed
	var change := (CHASE_ACCELERATION if gaining else CHASE_BRAKING) if urgent else (CALM_ACCELERATION if gaining else CALM_BRAKING)
	if cross_state in [CrossState.STRIKE, CrossState.CHARGING] and gaining:
		change = 16.0
	ground_speed = move_toward(ground_speed, target_speed, change * delta)
	var turn_rate := angle_difference(previous_yaw, rotation.y) / maxf(delta, 0.001)
	var lean := clampf(turn_rate * ground_speed * 0.012, -0.21, 0.21)
	turn_lean = lerpf(turn_lean, lean, 1.0 - exp(-delta * 6.0))
	# Follow the body on land. Along the narrow log, retain the centerline correction.
	return (steering if crossing else forward) * ground_speed


## Walking, trotting or loping, depending on why he is going there.
func _calm_pace() -> float:
	var pace := walk_speed
	if run_left > 0.0:
		pace = roaming_run_speed * 0.62
	if _bored_left > 0.0:
		pace = 3.3 if _flat_offset(player.global_position).length() < 35.0 else walk_speed
	elif _slipping:
		pace = 6.2 if _flat_offset(player.global_position).length() < 16.0 else 4.4
	elif _search_left > 0.0:
		pace = 3.3
	elif _tracking_left > 0.0 or shadow_only or _ritual_calls():
		var gap := _flat_offset(player.global_position).length()
		var keep_up := _player_heading.length() * 1.12
		if gap > TRACK_RANGE + 20.0:
			pace = roaming_run_speed * (0.95 if gap > SCENT_RANGE else 0.8)
		elif gap > stalk_far:
			pace = clampf(keep_up + (gap - stalk_far) * 0.11, walk_speed * 1.25, roaming_run_speed * 0.92)
		else:
			pace = clampf(keep_up, walk_speed * 0.85, roaming_run_speed * 0.75)
	# Nobody walks like a metronome.
	pace *= 1.0 + 0.10 * sin(_awake_time * 0.9 + _pace_noise) + 0.05 * sin(_awake_time * 2.3)
	var ahead := -global_basis.z.normalized()
	var grade := -get_floor_normal().dot(ahead) if is_on_floor() else 0.0
	pace *= clampf(1.0 - maxf(grade, 0.0) * 0.35 - maxf(-grade, 0.0) * 0.2, 0.7, 1.0)
	# The last steps to a hiding place are placed with care.
	if _stalking and goal.is_finite():
		var left := _flat_offset(goal).length()
		pace = minf(pace, maxf(0.9, sqrt(2.0 * 1.3 * maxf(0.0, left - 0.6))))
	return pace


## Turns like something heavy: the turn builds up, eases out and is slower the faster he runs.
func _swing_toward(direction: Vector3, delta: float, limit: float, gain: float) -> void:
	if direction.is_zero_approx():
		return
	var turn := angle_difference(rotation.y, atan2(-direction.x, -direction.z))
	if absf(turn) > deg_to_rad(165.0) and absf(_yaw_rate) > 0.2:
		turn = absf(turn) * signf(_yaw_rate)
	elif absf(turn) > deg_to_rad(175.0) and absf(head_look.x) > 0.1:
		turn = absf(turn) * signf(head_look.x)
	var wanted := clampf(turn * 5.5, -limit, limit)
	_yaw_rate = move_toward(_yaw_rate, wanted, gain * delta)
	if absf(_yaw_rate * delta) > absf(turn) and signf(_yaw_rate) == signf(turn):
		rotation.y += turn
		_yaw_rate = wanted
	else:
		rotation.y += _yaw_rate * delta


## For the story: it asks for a heading and expects him to follow at once.
func _turn_toward(direction: Vector3, delta: float, rate: float) -> void:
	_swing_toward(direction, delta, rate * 0.75, rate * 7.0)


# ---------------------------------------------------------------- his stride
## The clip for what he is doing right now. How fast it runs is set_pace()'s business.
func _choose_move() -> StringName:
	var speed := gait_velocity.length()
	if strike_clock >= 0.0:
		if strike_held:
			return &"Strike" if speed < 2.2 else _gait(speed)
		if strike_clock < Moves.STRIKE_THROUGH:
			# From a stand he strikes where he stands; once his legs run, they run on until he stops.
			if animation_player.assigned_animation == "Strike":
				return &"Run" if speed > 3.2 and strike_clock < Moves.STRIKE_REACH else &"Strike"
			return &"Run" if speed > 0.9 else &"Strike"
	match cross_state:
		CrossState.RECOILING:
			return &"Recoil"
		CrossState.DRAGGING:
			return &"Drag"
		CrossState.CHARGING:
			if rage_phase_left > RAGE_CHARGE_DURATION:
				return &"Alert"
	if is_walking:
		return _gait(speed)
	_on_fours = false
	_trotting = false
	if alert_left > 0.0:
		return &"Alert"
	if (_listen_left > 0.0 and _heed_left <= 0.0) or (_search_left > 0.0 and _search_pause > 0.0):
		return &"Search"
	if _watch_left > 0.0 or _parting_left > 0.0 or _heed_left > 0.0:
		return &"Watch"
	return &"Idle"


func _gait(speed: float) -> StringName:
	# On the round trunk he goes upright, one foot before the other.
	if not _log_velocity.is_zero_approx():
		_on_fours = false
		return _slow_walk()
	var hunting := chasing or cross_state in [CrossState.CHARGING, CrossState.ENRAGED]
	var fours_from := FOURS_WHEN_HUNTING if hunting else FOURS_FROM
	_on_fours = speed > (fours_from * 0.75 if _on_fours else fours_from)
	_trotting = speed > (TROT_FROM * 0.82 if _trotting else TROT_FROM)
	if _on_fours:
		return &"Gallop"
	return &"Trot" if _trotting else _slow_walk()


func _slow_walk() -> StringName:
	return &"Limp" if _limp_left > 0.0 else &"Walk"


## The cross has burned him: for a while he drags a leg.
func burned() -> void:
	_limp_left = LIMP_TIME


func _stand_on_ground() -> void:
	var foot_placement := FootPlacement.new()
	foot_placement.name = "FootPlacement"
	foot_placement.creature = self
	find_child("Skeleton3D", true, false).add_child(foot_placement)
	grounded_pose = true


func _update_bait(delta: float) -> void:
	_bait_left = maxf(0.0, _bait_left - delta)
	if _bait_left > 0.0 or chasing or is_screaming or _stared_at > 0.0 or not voice or not _is_following():
		return
	var gap := _flat_offset(player.global_position).length()
	if gap > 12.0 and gap < 60.0:
		_bait_left = randf_range(BAIT_PAUSE.x, BAIT_PAUSE.y)
		voice.bait()


## Moved by the story without physics: his legs still have to know how fast he goes.
func _feel_carried(before: Vector3, delta: float) -> void:
	if _carried_from.is_finite() and _carried_from.distance_squared_to(before) > 0.000001 and before == global_position:
		before = _carried_from   # moved by a tween since the last tick
	var step := (global_position - before).slide(Vector3.UP) / maxf(delta, 0.001)
	if step.length() > 16.0:
		step = Vector3.ZERO      # placed somewhere else, not walked
	gait_velocity = gait_velocity.lerp(step, 1.0 - exp(-delta * 12.0))
	_carried_from = global_position
	grounded = true
	_air_time = 0.0
	turn_lean = move_toward(turn_lean, 0.0, delta)
	_advance_strike(delta)
	_update_head_look(delta)


## Off the ground for longer than a hop: his feet are left to the clip.
func is_airborne() -> bool:
	return _air_time > 0.25


func _update_gait() -> void:
	_air_time = 0.0 if grounded else _air_time + get_physics_process_delta_time()
	if grounded:
		gait_velocity = _log_velocity if not _log_velocity.is_zero_approx() else get_real_velocity().slide(Vector3.UP)
	elif _air_time > 0.2:
		gait_velocity = Vector3.ZERO   # a hop over a hollow is not a stop
	if is_screaming:
		return
	var speed := gait_velocity.length()
	is_walking = speed > (0.10 if is_walking else 0.22)
	_play_locomotion()
	set_pace(speed)


func _update_head_look(delta: float) -> void:
	var staring := (_watch_left > 0.0 or _parting_left > 0.0 or _heed_left > 0.0) and cross_state == CrossState.NORMAL
	if staring and (_search_left <= 0.0 or _heed_left > 0.0):
		var offset := _flat_offset(player.global_position).normalized()
		# The eyes and the head find them first; the body follows only when the neck no longer can.
		if absf(head_look.x) > 0.75 or absf(_yaw_rate) > 0.15:
			_swing_toward(offset, delta, 1.5, 4.0)
		else:
			_yaw_rate = move_toward(_yaw_rate, 0.0, 4.0 * delta)
	var hunting := chasing or cross_state in [CrossState.RECOILING, CrossState.STRIKE_WINDUP]
	var focus := Vector3.INF
	if hunting and goal.is_finite():
		focus = goal
	elif staring and (_search_left <= 0.0 or _heed_left > 0.0):
		focus = player.global_position
	elif is_instance_valid(director) and goal.is_finite() and not director_kinematic and _flat_offset(goal).length() < 60.0:
		focus = goal
	elif _tracking_left > 0.0 and _slipping and _stared_at > 0.2:
		focus = player.global_position   # he glances back while he slips away
	var desired := Vector2.ZERO
	var rate := 5.0
	var limit := 3.2
	if focus.is_finite():
		var eye_height := 1.3 if _on_fours else 2.25
		var toward := global_basis.inverse() * (focus + Vector3.UP * 1.35 - global_position - Vector3.UP * eye_height)
		var yaw := atan2(-toward.x, -toward.z)
		if absf(yaw) > deg_to_rad(170.0) and absf(head_look.x) > 0.1:
			yaw = absf(yaw) * signf(head_look.x)
		desired.x = clampf(yaw, -1.4, 1.4)
		desired.y = clampf(atan2(toward.y, Vector2(toward.x, toward.z).length()), -0.40, 0.36)
		if hunting:
			rate = 13.0
			limit = 9.0
	else:
		# Nobody to look at: into the turn he is about to make, or about him when he stands and listens.
		_scan_left -= delta
		if _scan_left <= 0.0:
			_scan_left = randf_range(0.7, 2.6)
			var wide := 1.25 if ground_speed < 0.4 else 0.42
			_scan = Vector2(randf_range(-wide, wide), randf_range(-0.16, 0.12))
		desired = _scan
		var heading := director_motion if is_instance_valid(director) else steering
		if heading.length() > 0.1 and ground_speed > 0.3:
			var bearing := angle_difference(rotation.y, atan2(-heading.x, -heading.z))
			desired.x = clampf(bearing * 0.9 + _scan.x * 0.6, -1.3, 1.3)
	var step := (desired - head_look) * (1.0 - exp(-delta * rate))
	head_look += step.limit_length(limit * delta)
	_tilt_left -= delta
	if _tilt_left <= 0.0:
		var studying := staring and randf() < 0.6
		_tilt_goal = randf_range(0.16, 0.34) * (1.0 if randf() < 0.5 else -1.0) if studying else 0.0
		_tilt_left = randf_range(1.2, 3.2) if studying else randf_range(2.0, 5.0)
	head_tilt = move_toward(head_tilt, _tilt_goal if staring else 0.0, delta * 0.7)


# ---------------------------------------------------------------- his interest
func _update_interest(delta: float) -> void:
	_bored_left = maxf(0.0, _bored_left - delta)
	_parting_left = maxf(0.0, _parting_left - delta)
	if cross_state == CrossState.RECOILING:
		_hunt_time += delta * CROSS_WEARS
	elif chasing or _search_left > 0.0 or cross_state != CrossState.NORMAL:
		_hunt_time += delta
	else:
		_hunt_time = maxf(0.0, _hunt_time - delta * INTEREST_RETURNS)
	if _hunt_time < interest_time:
		return
	# Not in the middle of a blow, a scream or a log, and not while the cross holds him or he has someone.
	if is_screaming or bridge_destination >= 0 or not cross_state in [CrossState.NORMAL, CrossState.ENRAGED, CrossState.RECOVERING, CrossState.STRIKE_RECOVER]:
		return
	if chasing or _search_left > 0.0 or cross_state != CrossState.NORMAL:
		_lose_interest()


## He has had enough: stops, looks at them once more, turns and walks off into the trees.
func _lose_interest() -> void:
	_set_rage_eyes(false)
	cross_state = CrossState.NORMAL
	_stop_chase()
	_hunt_time = 0.0
	_bored_for = interest_rest * randf_range(0.8, 1.3)
	_bored_left = _bored_for
	_parting_left = randf_range(1.0, 1.8)
	_tracking_left = 0.0
	_scent_time = 0.0
	_watch_left = 0.0
	_listen_left = 0.0
	whistle_left = 0.0
	decision_left = 0.0
	if voice:
		voice.growl(-2.0)


func is_bored() -> bool:
	return _bored_left > 0.0


## Somewhere well away from the player.
func _way_out() -> Vector3:
	var away := -_flat_offset(player.global_position).normalized()
	for attempt in 24:
		var direction := away.rotated(Vector3.UP, randf_range(-0.4, 0.4) * (1.0 + attempt * 0.25))
		var point := _dry_ground(global_position + direction * randf_range(22.0, 45.0))
		if point.is_finite() and _is_allowed(point) and _keeps_clear(point, 20.0) \
				and river.bank_side(point) == river.bank_side(global_position):
			return point
	return Vector3.INF


## Whether the way to a place leads him past the player, or ends near them. Turning his back on them is fine.
func _keeps_clear(point: Vector3, berth: float) -> bool:
	var at := player.global_position
	var gap := _flat_offset(at).length()
	if (point - at).slide(Vector3.UP).length() < berth:
		return false
	var nearest := Geometry3D.get_closest_point_to_segment(at, global_position, point)
	return (nearest - at).slide(Vector3.UP).length() > minf(berth, gap * 0.85)


## While he wants nothing from them: away first, then about his own business, never toward them.
func _mind_his_own() -> bool:
	if _parting_left > 0.0:
		_clear_path()
		steering = Vector3.ZERO
		return false
	var arrived: bool = goal.is_finite() and _flat_offset(goal).length() < 1.4
	var dead_end: bool = _path_age < INF and not _path.searching and not _path.found and steering.is_zero_approx()
	if not goal.is_finite() or arrived or dead_end or not _keeps_clear(goal, 18.0):
		_clear_path()
		goal = _way_out() if _flat_offset(player.global_position).length() < 60.0 else _find_roam_goal(false)
		if goal.is_finite() and not _keeps_clear(goal, 18.0):
			goal = _way_out()
	if not goal.is_finite():
		steering = Vector3.ZERO
		return false
	return true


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
			cancel_strike()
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
			_update_drag_route(delta)
			return true
	if cross_state in [CrossState.STRIKE_WINDUP, CrossState.STRIKE, CrossState.STRIKE_RECOVER]:
		if _cross_is_aimed_at_me():
			_begin_recoil()
		else:
			_update_strike(delta)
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
				var on_log = _bridge_under(global_position)
				if on_log:
					var retreat := 1 if (-toward).dot(on_log.axis) > 0.0 else 0
					steering = _flat_offset(on_log.entry(retreat)).normalized()
				else:
					steering = _steer_toward(-toward)
			return true
		_begin_rage()
	if cross_state != CrossState.ENRAGED:
		return _wants_to_strike()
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
			_start_drag()
			return true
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
	var hit := _ray(from, target, holder.aim_exclusions())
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
	cancel_strike()
	burned()
	steering = Vector3.ZERO
	ground_speed = 0.0
	turn_lean = 0.0
	if cross_roar_left <= 0.0:
		_choose_pain_cry()
	_switch_voice($ScreamSound, cross_roar, cross_roar_left <= 0.0)
	_set_rage_eyes(false)
	if cross_roar_left <= 0.0:
		cross_roar_left = cross_roar.stream.get_length()


## Another of his cries at the cross than the last time.
func _choose_pain_cry() -> void:
	var cry: AudioStream = voice.take(&"burn") if voice else null
	if cry and not cross_roar.playing:
		cross_roar.stream = cry
		cross_roar.pitch_scale = randf_range(0.95, 1.05)


func _begin_rage() -> void:
	if _bored_left > 0.0 or _hunt_time >= interest_time:
		_lose_interest()
		return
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
	_switch_voice(cross_roar, $ScreamSound, scream_sound_enabled)
	cross_roar_left = 0.0


func _switch_voice(outgoing: AudioStreamPlayer3D, incoming: AudioStreamPlayer3D, start_incoming: bool) -> void:
	if voice_fade:
		voice_fade.kill()
	var overlap := outgoing.playing
	if start_incoming and not incoming.playing:
		incoming.volume_db = -48.0 if overlap else voice_levels[incoming]
		incoming.play()
	if not overlap:
		incoming.volume_db = voice_levels[incoming]
		return
	voice_fade = create_tween().set_parallel(true)
	voice_fade.tween_property(outgoing, "volume_db", -60.0, 0.10)
	if incoming.playing:
		voice_fade.tween_property(incoming, "volume_db", voice_levels[incoming], 0.08)
	voice_fade.chain().tween_callback(outgoing.stop)
	voice_fade.tween_callback(outgoing.set_volume_db.bind(voice_levels[outgoing]))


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
	_travel_to(goal, elapsed)


# ---------------------------------------------------------------- the ordinary attack
func _wants_to_strike() -> bool:
	if not chasing or is_screaming or alert_left > 0.0 or _strike_cooldown > 0.0 or not grounded or bridge_destination >= 0:
		return false
	if not player.can_be_captured() or river.is_in_water(player.global_position + Vector3.UP * 0.22):
		return false
	if _flat_offset(player.global_position).length() > STRIKE_RANGE or absf(player.global_position.y - 1.0 - global_position.y) > 1.6:
		return false
	if not _can_see_player():
		return false
	cross_state = CrossState.STRIKE_WINDUP
	# Against a moving barrow he strikes from the run: standing still would leave him behind.
	rage_phase_left = 0.18 if _barrow_in_play() else STRIKE_WINDUP_TIME
	begin_strike(rage_phase_left)
	return true


func _update_strike(delta: float) -> void:
	rage_phase_left -= delta
	var toward := _flat_offset(player.global_position)
	goal = player.global_position
	match cross_state:
		CrossState.STRIKE_WINDUP:
			_clear_path()
			steering = toward.normalized() if _barrow_in_play() else Vector3.ZERO
			_turn_toward(toward.normalized(), delta, 9.0)
			if rage_phase_left <= 0.0:
				cross_state = CrossState.STRIKE
				rage_phase_left = STRIKE_TIME
				release_strike()
				var lead: Vector3 = player.velocity.slide(Vector3.UP) * 0.2
				_strike_direction = (toward + lead).normalized()
				_strike_cooldown = STRIKE_COOLDOWN
				ground_speed = maxf(ground_speed, STRIKE_SPEED * 0.7)
		CrossState.STRIKE:
			steering = _strike_direction
			# Not before the claws have come round.
			if strike_clock >= Moves.STRIKE_REACH and global_position.distance_to(player.global_position - Vector3.UP) <= RAGE_IMPACT_RANGE + 0.25:
				var hit := _ray(global_position + Vector3.UP * 0.88, player.global_position, [get_rid()])
				if (hit.is_empty() or hit.get("collider") == player) and player.hit_by_drekavac_charge(self, false):
					if player.health <= STRIKE_DAMAGE:
						player.death_subtitle.text = "Drekavac caught you."
					player.take_damage(STRIKE_DAMAGE)
					_hunt_time += HIT_SATISFIES
					_end_strike(STRIKE_BACKOFF)
					return
			if rage_phase_left <= 0.0:
				_end_strike(0.9)
		CrossState.STRIKE_RECOVER:
			# He gives ground and circles before he comes again.
			steering = Vector3.ZERO
			if rage_phase_left > 0.4 and rage_phase_left < STRIKE_BACKOFF - 0.4:
				encounter_decision_left -= delta
				if encounter_decision_left <= 0.0:
					encounter_decision_left = DECISION_INTERVAL
					_strike_direction = _steer_toward(-toward.normalized())
				steering = _strike_direction
			else:
				_turn_toward(toward.normalized(), delta, 5.0)
			if rage_phase_left <= 0.0:
				cross_state = CrossState.NORMAL
				chasing = player.health > 0
				chase_left = maxf(chase_left, chase_limit * 0.5)
				unseen_time = 0.0
				decision_left = 0.0


func _end_strike(rest: float) -> void:
	cross_state = CrossState.STRIKE_RECOVER
	rage_phase_left = rest
	chasing = false
	encounter_decision_left = 0.0
	steering = Vector3.ZERO
	_strike_direction = Vector3.ZERO


# ---------------------------------------------------------------- dragging
func _start_drag() -> void:
	_clear_path()
	_drag_lag = 0.0
	_drag_goal_left = 0.0
	# The player is pulled along the line he has walked: where his body went, theirs fits too.
	_trail = PackedVector3Array([player.global_position - Vector3.UP, global_position])


func _update_drag_route(delta: float) -> void:
	_drag_goal_left -= delta
	encounter_decision_left -= delta
	if encounter_decision_left > 0.0:
		return
	var elapsed := DECISION_INTERVAL - encounter_decision_left
	encounter_decision_left = DECISION_INTERVAL
	var arrived: bool = goal.is_finite() and _flat_offset(goal).length() < 1.6
	var dead_end: bool = not _path.searching and not _path.found and _path_age < INF and steering.is_zero_approx()
	if not goal.is_finite() or arrived or (dead_end and _drag_goal_left < 7.0) or _drag_goal_left <= 0.0:
		goal = _find_roam_goal(false)
		_drag_goal_left = 8.0
		_clear_path()
	_travel_to(goal, elapsed)


func _drag_player(delta: float) -> void:
	if _trail.is_empty() or _trail[-1].distance_squared_to(global_position) > 0.09:
		_trail.append(global_position)
	var feet := _trail_point(DRAG_LENGTH)
	var before: Vector3 = player.global_position - Vector3.UP
	var gap := (feet - before).slide(Vector3.UP).length()
	# He waits while they catch on something, then the snag gives way: the spot on his own trail is
	# known to be clear, so they are drawn to it even if a corner is in between.
	_drag_lag = _drag_lag + delta if gap > DRAG_SLACK else 0.0
	player.follow_drekavac_drag(feet, global_position + Vector3.UP * 1.0, delta, _drag_lag > DRAG_FREE_TIME)
	drag_damage_left -= delta
	if drag_damage_left <= 0.0:
		drag_damage_left += DRAG_DAMAGE_INTERVAL
		if player.health <= DRAG_DAMAGE:
			player.end_capture()
			player.finish_capture("Drekavac dragged you into the forest.")
		else:
			player.take_damage(DRAG_DAMAGE)


## Point on the walked trail, `length` metres behind him.
func _trail_point(length: float) -> Vector3:
	var point := global_position
	var left := length
	for index in range(_trail.size() - 1, -1, -1):
		var next := _trail[index]
		var span := point.distance_to(next)
		if span >= left and span > 0.001:
			if index > 1:
				_trail = _trail.slice(index - 1)
			return point.lerp(next, left / span)
		left -= span
		point = next
	return point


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
	_shy_left = maxf(0.0, _shy_left - elapsed)
	_show_left = maxf(0.0, _show_left - elapsed)
	_tracking_left = maxf(0.0, _tracking_left - elapsed)
	_detour_left = maxf(0.0, _detour_left - elapsed)
	_heed_left = maxf(0.0, _heed_left - elapsed)
	if Party.in_game() and not chasing:
		_find_party_target()
	if chasing and not is_screaming and alert_left <= 0.0:
		chase_left -= elapsed
	var offset := _flat_offset(player.global_position)
	var distance := offset.length()
	var player_in_water: bool = river.is_in_water(player.global_position + Vector3.UP * 0.22)
	var in_sight := false
	var hunt_range := _hunt_range()
	# The sanctuary is closed to him until the Last Cry calls him in, and the story can hold him back.
	var off_limits: bool = shadow_only or trails.in_sanctuary(player.global_position)
	var left_alone: bool = _bored_left > 0.0 and (distance > BUMP_RANGE or _bored_left > _bored_for - LEFT_ALONE)
	var may_hunt: bool = not left_alone and (enraged or recovery_left <= 0.0 or _search_left > 0.0) and not player_in_water and player.health > 0 and not off_limits
	# Someone he is already running after he does not lose just because they are a few steps ahead.
	if may_hunt and not player.is_hiding():
		in_sight = _perceives(offset, distance, hunt_range, elapsed)
	else:
		_sensed = 0.0
	# A rolling barrow squeals. In range he needs no line of sight, and in a chase he follows it by ear.
	if _barrow_in_play() and may_hunt:
		in_sight = in_sight or distance <= (BARROW_HEARING if chasing else hunt_range)
	if chasing and (chase_left <= 0.0 or player_in_water or distance > give_up_distance or player.health <= 0 or off_limits):
		_stop_chase()
	elif in_sight:
		unseen_time = 0.0
		goal = _cut_off(distance)
		_last_seen = player.global_position
		_last_heading = player.velocity.slide(Vector3.UP)
		if not chasing and grounded and not is_screaming:
			var resumed := _search_left > 0.0
			chasing = true
			_watch_left = 0.0
			_heed_left = 0.0
			_sensed = 0.0
			_stalking = false
			_slipping = false
			_search_left = 0.0
			_listen_left = 0.0
			recovery_left = 0.0
			_bored_left = 0.0
			_tracking_left = TRACKING_TIME
			chase_left = BARROW_CHASE_LIMIT if _barrow_in_play() else (chase_limit * 0.6 if resumed else chase_limit)
			run_left = 0.0
			alert_left = ALERT_TURN_TIME if distance > 2.4 and not enraged and scream_cooldown_left <= 0.0 and not _barrow_in_play() else 0.0
			if _barrow_in_play() and scream_cooldown_left <= 0.0:
				# Stopping to scream would cost him the barrow. He screams on the run, from behind.
				scream_cooldown_left = SCREAM_COOLDOWN
				_cry_out()
			whistle_left = 0.0
	elif chasing:
		unseen_time += elapsed
		if unseen_time < 1.0 and _last_seen.is_finite():
			# Round the corner he expects them to have run on the way they were going.
			goal = _last_seen + _last_heading * unseen_time
		if unseen_time >= LOST_SIGHT_TIME:
			_begin_search()
	if is_screaming or alert_left > 0.0:
		_reset_steering_progress()
		steering = Vector3.ZERO
		return

	if not chasing and _heed_left > 0.0:
		# Something is there. He stops dead and turns his head to it before he knows.
		_clear_path()
		steering = Vector3.ZERO
		return
	if not chasing and _answers_call(elapsed):
		_travel_to(_call_goal, elapsed)
		return
	if not chasing and not _go_about(elapsed, distance, hunt_range):
		return
	if not chasing and _voice_left > 0.0 and _flat_offset(_voice_goal).length_squared() > 2.25:
		goal = _voice_goal
	_travel_to(goal, elapsed)


# ---------------------------------------------------------------- his senses
## Whether he knows where the player is. What he sees in front of him he knows at once. Steps and smell reach
## him from every side, also from behind, but it takes a moment until he is sure.
func _perceives(offset: Vector3, distance: float, hunt_range: float, elapsed: float) -> bool:
	if distance > maxf(maxf(hunt_range, CHASE_SIGHT), HEARS_RUNNING):
		_sensed = 0.0
		return false
	var clear := _can_see_player()
	if chasing:
		return (clear and distance <= maxf(hunt_range, CHASE_SIGHT)) or (distance <= HEARS_IN_HUNT and _step_reach() >= HEARS_RUNNING)
	var facing := (-global_basis.z.normalized()).dot(offset.normalized())
	if clear and ((facing > 0.27 and distance <= hunt_range) or distance < NEARBY_AWARENESS):
		return true
	var signs := 0.0
	var reach := _step_reach()
	if distance < reach:
		signs = lerpf(0.7, 2.2, 1.0 - distance / reach)
	if distance < SMELLS:
		signs = maxf(signs, lerpf(0.4, 1.0, 1.0 - distance / SMELLS))
	if not clear:
		signs *= 0.5
	if signs <= 0.0:
		_sensed = maxf(0.0, _sensed - elapsed * 0.4)
		return false
	_sensed = minf(1.0, _sensed + signs * elapsed)
	if _sensed > 0.25 and bridge_destination < 0:
		_heed_left = 0.45
	if _sensed < 1.0:
		return false
	if clear:
		return true
	# Behind a wall or a trunk: he does not know, he goes to see.
	_sensed = 0.4
	_heed_left = 0.0
	whistle_position = player.global_position
	whistle_left = 5.0
	return false


## How far the player's steps carry just now.
func _step_reach() -> float:
	var speed := player.velocity.slide(Vector3.UP).length()
	if speed < 0.4:
		return 0.0
	if player.is_crouched:
		return HEARS_SNEAKING
	return HEARS_RUNNING if player.is_sprinting or speed > player.walk_speed * 1.25 else HEARS_WALKING


## Where the player will be, not where they are, when the way there is clear.
func _cut_off(distance: float) -> Vector3:
	var at := player.global_position
	if distance < 3.0 or _barrow_in_play():
		return at
	var ahead := at + player.velocity.slide(Vector3.UP) * clampf(distance / 9.0, 0.0, 0.8)
	return ahead if not river.is_over_channel(ahead, BANK_CLEARANCE) else at


# ---------------------------------------------------------------- what he does when he is not hunting
## Decides where to go next. Returns false when he stands still for now.
func _go_about(elapsed: float, distance: float, hunt_range: float) -> bool:
	if whistle_left > 0.0 and not shadow_only and _flat_offset(whistle_position).length() > 1.4:
		goal = whistle_position
		_watch_left = 0.0
		_slipping = false
		_tracking_left = TRACKING_TIME
		return true
	whistle_left = 0.0
	if _search_left > 0.0:
		return _keep_searching(elapsed)
	if _bored_left > 0.0 and not shadow_only and not _ritual_calls():
		return _mind_his_own()
	_pick_up_scent(elapsed, distance)
	var following := _is_following()
	if following and distance < TRACK_RANGE:
		_tracking_left = maxf(_tracking_left, TRACKING_TIME * 0.5)
	_notice_stare(elapsed, distance)
	if following and not _slipping and _would_rather_leave(distance, hunt_range):
		_slip_away()
	var arrived: bool = goal.is_finite() and _flat_offset(goal).length() < 1.4
	var dead_end: bool = _path_age < INF and not _path.searching and not _path.found and steering.is_zero_approx()
	if _slipping and (arrived or not goal.is_finite()):
		_slipping = false
		_stalking = true
	if _stalking and _watch_left <= 0.0 and arrived:
		# In place: stand among the trees and watch for a while.
		# Longer when they stay put: he has all night.
		_watch_left = randf_range(3.5, 9.0) if _player_heading.length() > 0.6 else randf_range(8.0, 20.0)
		_stalking = false
		goal = Vector3.INF
	if _watch_left > 0.0:
		_watch_left -= elapsed
		_clear_path()
		steering = Vector3.ZERO
		# They have walked on: he does not wait for the clock to follow.
		if distance > _stalk_band().y + 7.0 or not following:
			_watch_left = 0.0
		if _watch_left <= 0.0:
			_watch_left = 0.0
			goal = Vector3.INF
		return false
	# A hiding place is only good for where the player was when he chose it.
	var stale: bool = not _slipping and following and _post_for.is_finite() and _post_for.distance_to(player.global_position) > maxf(9.0, distance * 0.3)
	if not goal.is_finite() or arrived or dead_end or stale:
		goal = _find_roam_goal()
		_clear_path()
	return true


func _is_following() -> bool:
	return player.health > 0 and (_tracking_left > 0.0 or shadow_only or _ritual_calls())


## The cross stands in the altar: something on the mountain has begun, and he is drawn to it.
func _ritual_calls() -> bool:
	return trails.sanctuary.is_finite() and RitualState.get_flag(RitualState.CROSS_PLACED) and not RitualState.defeated()


## Counts how long the player has been looking straight at him.
func _notice_stare(elapsed: float, distance: float) -> void:
	var seen := false
	if distance < NOTICE_RANGE and visible:
		var camera: Camera3D = player.camera
		var chest := global_position + Vector3.UP * 1.9
		var toward := (chest - camera.global_position).normalized()
		if (-camera.global_basis.z).dot(toward) > 0.93:
			var hit := _ray(camera.global_position, chest, [player.get_rid(), get_rid()])
			seen = hit.is_empty()
	_stared_at = minf(_stared_at + elapsed, 4.0) if seen else maxf(0.0, _stared_at - elapsed * 0.6)


## Found out, or crowded: a stalker gives ground. Inside his hunting range he attacks instead.
func _would_rather_leave(distance: float, hunt_range: float) -> bool:
	if _stared_at > _nerve:
		return true
	if shadow_only:
		return distance < 13.0
	# Come too near on a winding path: he turns aside before it becomes a meeting.
	if distance < stalk_near - 4.0 and distance > hunt_range and ground_speed > 0.5 and steering.dot(_flat_offset(player.global_position).normalized()) > 0.3:
		return true
	var closing := _player_heading.dot(-_flat_offset(player.global_position).normalized()) > 1.2
	return closing and distance < stalk_near - 2.0 and distance > hunt_range + 2.0 and _stared_at > 0.25


func _slip_away() -> void:
	var refuge := _find_cover(true)
	_stared_at = 0.0
	_nerve = randf_range(0.7, 2.4)
	_shy_left = randf_range(9.0, 18.0)
	if not refuge.is_finite():
		return
	_watch_left = 0.0
	_listen_left = 0.0
	_stalking = false
	_slipping = true
	goal = refuge
	_clear_path()


# ---------------------------------------------------------------- looking for someone he has lost
func _begin_search() -> void:
	chasing = false
	alert_left = 0.0
	recovery_left = 0.0
	_search_left = SEARCH_TIME
	_search_pause = 0.0
	_clear_path()
	_search_spots.clear()
	var from := _last_seen if _last_seen.is_finite() else player.global_position
	_search_spots.append(from)
	var heading := _last_heading.normalized()
	if not heading.is_zero_approx():
		_search_spots.append(from + heading * 6.5)
	# Behind the trunks someone could have ducked behind, the ones along their way first.
	var near := from + heading * 5.0
	var trunks: Array[Transform3D] = forest.nearby_tree_trunks(near, 9.0)
	trunks.sort_custom(func(a: Transform3D, b: Transform3D) -> bool:
		return a.origin.distance_squared_to(near) < b.origin.distance_squared_to(near))
	for index in mini(2, trunks.size()):
		var trunk := trunks[index].origin
		_search_spots.append(trunk + (trunk - from).slide(Vector3.UP).normalized() * 1.5)
	goal = _search_spots[0]
	if bridge_destination >= 0:
		_stop_chase()


func _keep_searching(elapsed: float) -> bool:
	_search_left -= elapsed
	if _search_left <= 0.0 or _search_spots.is_empty():
		_search_left = 0.0
		recovery_left = maxf(chase_recovery, ESCAPED_REST)
		_shy_left = 8.0
		goal = Vector3.INF
		_clear_path()
		return false
	if _search_pause > 0.0:
		_search_pause -= elapsed
		steering = Vector3.ZERO
		_clear_path()
		return false
	var dead_end: bool = _path_age < INF and not _path.searching and not _path.found and steering.is_zero_approx()
	if _flat_offset(_search_spots[0]).length() < 1.5 or dead_end:
		_search_spots.pop_front()
		_search_pause = randf_range(1.4, 2.4)     # long enough to put his nose to the ground
		_scan_left = 0.0
		return false
	goal = _search_spots[0]
	return true


## Sets the heading toward a place: over the log if it lies across the river, else along a walkable route.
func _travel_to(target: Vector3, elapsed: float) -> void:
	if not target.is_finite():
		steering = Vector3.ZERO
		return
	var waypoint := _bridge_waypoint(target)
	var desired := _flat_offset(waypoint) if waypoint.is_finite() else Vector3.ZERO
	var stopping_distance := 1.5 if chasing and waypoint == target else 1.0
	if waypoint != target:
		stopping_distance = 0.4
	if desired.length() <= stopping_distance:
		steering = Vector3.ZERO
		_clear_path()
		_reset_steering_progress()
		return
	if bridge_destination >= 0:
		_clear_path()
		steering = desired.normalized()
		_reset_steering_progress()
		return
	# Far away, or with a cliff in between: the next stretch of the way he knows.
	waypoint = _next_leg(waypoint, elapsed)
	desired = _flat_offset(waypoint)
	_path_age += elapsed
	var moved := _path_goal.distance_squared_to(waypoint) if _path_goal.is_finite() else INF
	var patience := clampf(desired.length() * 0.06, 0.25, 1.5) if chasing else 4.0
	var near_end: bool = _path.found and _path_index >= _path.points.size()
	if not _path.searching and (moved > maxf(0.6, desired.length() * 0.12) ** 2 or _path_age > patience or near_end):
		_path_goal = waypoint
		_path_age = 0.0
		_path.request(waypoint)


## Splits a long way into stretches that the close-range path finder can handle.
func _next_leg(target: Vector3, elapsed: float) -> Vector3:
	var distance := _flat_offset(target).length()
	trails.collect()
	if distance < (30.0 if chasing else 20.0) and _detour_left <= 0.0:
		_route_goal = Vector3.INF
		return target
	_route_age += elapsed
	var shifted := _route_goal.distance_to(target) if _route_goal.is_finite() else INF
	if (shifted > maxf(5.0, distance * 0.15) or _route_age > 25.0) and trails.search(global_position, target):
		_route_goal = target
		_route_age = 0.0
		_route_index = -1
		_route_aim = Vector3.INF
	var way: PackedVector3Array = trails.route
	if trails.searching or way.is_empty() or not _route_goal.is_finite():
		return _route_aim if _route_aim.is_finite() else target
	if _route_index < 0 or not _route_aim.is_finite():
		# Join it at the nearest point.
		var best := INF
		for index in way.size():
			var near := _flat_offset(way[index]).length()
			if near < best:
				best = near
				_route_index = index
		_route_aim = way[_route_index]
	if _flat_offset(_route_aim).length() < 6.5:
		var walked := 0.0
		while _route_index < way.size() - 1 and walked < LEG_LENGTH:
			walked += way[_route_index].distance_to(way[_route_index + 1])
			_route_index += 1
		_route_aim = way[_route_index]
	return target if _route_index >= way.size() - 1 else _route_aim


## Runs every physics frame: finishes pending searches, walks the corners, and notices when he is stuck.
func _follow_path(delta: float) -> void:
	_aim_distance = 3.0
	if _path.advance(PATH_BUDGET):
		_path_index = 0
		if not _path.complete and _path_goal.is_finite() and _flat_offset(_path_goal).length() < 25.0 and bridge_destination < 0:
			# No direct way there: a cliff or a wall. Go by the map for a while.
			_detour_left = 7.0
	if bridge_destination >= 0 or cross_state in [CrossState.RECOILING, CrossState.RECOVERING, CrossState.STRIKE_WINDUP, CrossState.STRIKE, CrossState.STRIKE_RECOVER]:
		return
	if cross_state == CrossState.CHARGING and rage_phase_left > RAGE_CHARGE_DURATION:
		return
	if not _path_goal.is_finite() or is_screaming or alert_left > 0.0:
		return
	if not _path.found:
		if not _path.searching:
			steering = Vector3.ZERO
			# No way out at all: he stands in something. Step to the nearest free ground and look again.
			_stuck_time += delta
			if _stuck_time > 0.5:
				_stuck_time = 0.0
				_step_free()
				_path_goal = Vector3.INF
				_path_age = INF
		return
	var points: PackedVector3Array = _path.points
	while _path_index < points.size():
		var gap := _flat_offset(points[_path_index])
		if _path_index == points.size() - 1:
			if gap.length() < 0.3:
				_path_index += 1
			break
		# Reached, or already passed on the way to the one after it.
		var onward := (points[_path_index + 1] - points[_path_index]).slide(Vector3.UP).normalized()
		if gap.length() >= 0.55 and (gap.length() > 1.3 or gap.dot(onward) > 0.0):
			break
		_path_index += 1
	if _path_index >= points.size():
		steering = Vector3.ZERO
		return
	# He looks a stride ahead along the way and walks toward that, so corners become curves.
	var stride := 0.9 + ground_speed * 0.22
	var aim := _flat_offset(points[_path_index])
	var index := _path_index
	while aim.length() < stride and index < points.size() - 1:
		var from := _flat_offset(points[index])
		var to := _flat_offset(points[index + 1])
		if to.length() >= stride:
			aim = from.lerp(to, clampf((stride - from.length()) / maxf(from.distance_to(to), 0.01), 0.0, 1.0))
			break
		aim = to
		index += 1
	steering = aim.normalized()
	_aim_distance = maxf(aim.length(), 0.35)
	if _listen_left > 0.0:
		_reset_steering_progress()
		return
	_watch_progress(delta)


func _watch_progress(delta: float) -> void:
	if _drag_lag > 0.0 or not grounded:
		_stuck_time = 0.0
		return
	if not _stuck_from.is_finite() or _stuck_from.distance_squared_to(global_position) > 0.4 * 0.4:
		_stuck_from = global_position
		_stuck_time = 0.0
		_stuck_count = 0
		return
	_stuck_time += delta
	if _stuck_time < 0.7:
		return
	# Something the route did not know about is in the way. Remember the place and plan around it.
	_stuck_time = 0.0
	_stuck_count += 1
	_path.scar(global_position + steering * 0.95)
	if _stuck_count >= 2:
		trails.trouble(global_position + steering * 1.5)
		_route_goal = Vector3.INF
	_path_age = INF
	_path_goal = Vector3.INF
	_path.clear()
	if _stuck_count >= 2:
		_step_free()
	if _stuck_count >= 4 and not chasing:
		goal = Vector3.INF


## Wedged: shift to the nearest spot with room for the whole body.
func _step_free() -> void:
	for radius: float in [0.5, 0.9, 1.4, 2.0, 2.8, 3.8]:
		for index in 8:
			var spot := global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * index / 8.0 + 0.2) * radius
			if _path.has_room(spot):
				var height := _floor_at(spot)
				if is_finite(height):
					global_position = Vector3(spot.x, height + 0.05, spot.z)
					velocity = Vector3.ZERO
					_stuck_from = global_position
					return


func _floor_at(point: Vector3) -> float:
	var hit := _ray(point + Vector3.UP * 1.0, point - Vector3.UP * 1.6, [get_rid(), player.get_rid()])
	return hit.position.y if not hit.is_empty() else walking_surface_height(point)


func _clear_path() -> void:
	if _path:
		_path.clear()
	_path_goal = Vector3.INF
	_path_age = INF
	_path_index = 0
	_stuck_from = Vector3.INF


# ---------------------------------------------------------------- the wheelbarrow
func _barrow_in_play() -> bool:
	return player.is_on_wheelbarrow() and is_instance_valid(player.wheelbarrow.pusher) and player.wheelbarrow.speed > 2.5


func _barrow_top_speed() -> float:
	return player.sprint_speed * _barrow_factor()


## Taken from the wheelbarrow itself, so he still keeps up, and is still never faster, when its speed is edited.
func _barrow_factor() -> float:
	return player.wheelbarrow.run_factor if player.is_on_wheelbarrow() else 1.0


## Fast enough to stay on the heels of what he hunts, never faster than it can go.
func _pursuit_speed() -> float:
	return chase_speed * _barrow_factor() if _barrow_in_play() else chase_speed


func _hunt_range() -> float:
	var reach := maxf(sight_distance, SEARCH_SIGHT) if _search_left > 0.0 else sight_distance
	return maxf(reach, BARROW_HUNT_RANGE) if _barrow_in_play() else reach


## 0 silent, 1 screaming, 2 the cry at the cross, 3 the child's laugh. The co-op leader sends it to the others.
func voice_state() -> int:
	return 1 if $ScreamSound.playing else (2 if cross_roar.playing else (3 if voice and voice.is_baiting() else 0))


## Co-op guests do not run his AI, so his voice is started here.
func echo_voice(state: int) -> void:
	if state == _echoed_voice:
		return
	_echoed_voice = state
	if state == 1:
		$ScreamSound.play()
	elif state == 2:
		_choose_pain_cry()
		cross_roar.play()
	elif state == 3 and voice:
		voice.bait()


## What the others need to show him moving as he does here: pace, length of his steps, the strike.
func pose_state() -> Array:
	return [animation_player.speed_scale, stride, strike_clock] if animation_player else []


## Co-op guests: the leader's clip and how it is played.
func echo_pose(clip: String, pose: Array) -> void:
	if not animation_player or clip.is_empty():
		return
	var move := _available(StringName(clip))
	is_screaming = move == &"Scream"
	if animation_player.assigned_animation != move or not animation_player.is_playing():
		_start_clip(StringName(animation_player.assigned_animation), move)
		animation_player.advance(0.0)
	if pose.size() < 3:
		return
	animation_player.speed_scale = pose[0]
	stride = pose[1]
	if pose[2] < 0.0:
		cancel_strike()
	elif strike_clock < 0.0 or absf(strike_clock - pose[2]) > 0.25:
		if voice and strike_clock < 0.0:
			voice.strike(-0.001, pose[2])
		strike_clock = pose[2]
		strike_rate = 1.0


## Co-op guests, every frame after he was moved to where the leader has him.
func follow_leader(delta: float) -> void:
	if not animation_player:
		return
	if not find_child("FootPlacement", true, false):
		_stand_on_ground()
	_feel_carried(_led_from if _led_from.is_finite() else global_position, delta)
	_led_from = global_position


## The voice without the pose.
func _cry_out() -> void:
	if scream_sound_enabled and not $ScreamSound.playing:
		scream_started.emit()
		$ScreamSound.play()


func _stop_chase() -> void:
	chasing = false
	recovery_left = chase_recovery
	_search_left = 0.0
	_slipping = false
	_stalking = false
	_shy_left = 10.0
	goal = Vector3.INF
	alert_left = 0.0
	_clear_path()
	if bridge_destination >= 0:
		bridge_destination = 0 if bridge.distance_along(global_position) < bridge.length * 0.5 else 1


func _reset_steering_progress() -> void:
	_stuck_from = Vector3.INF
	_stuck_time = 0.0


func _bridge_waypoint(target: Vector3) -> Vector3:
	if target.is_finite():
		_choose_bridge(target)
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


## On his own he stops now and then to listen and smell the air, and sometimes breaks into a trot.
func _update_roam_event(delta: float) -> void:
	run_left = maxf(0.0, run_left - delta)
	_listen_left = maxf(0.0, _listen_left - delta)
	if _slipping or _search_left > 0.0 or _watch_left > 0.0 or (_bored_left > 0.0 and _flat_offset(player.global_position).length() < 40.0) or (_is_following() and _flat_offset(player.global_position).length() > stalk_far + 4.0):
		return
	roam_event_left -= delta
	if roam_event_left > 0.0:
		return
	roam_event_left = randf_range(11.0, 24.0)
	if randf() < 0.65:
		_listen_left = randf_range(1.6, 3.8)
		_scan_left = 0.0
	elif _flat_offset(player.global_position).length() > stalk_far:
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


func _find_roam_goal(may_stalk := true) -> Vector3:
	_stalking = false
	if may_stalk:
		_follow_from_afar()
		_post_for = Vector3.INF
		if _is_following():
			_post_for = player.global_position
			var gap := _flat_offset(player.global_position).length()
			if gap > TRACK_RANGE or river.bank_side(player.global_position) != river.bank_side(global_position):
				return _behind_the_player()
			if shadow_only or _ritual_calls() or _shy_left > 0.0 or randf() < stalk_chance:
				var post := _find_cover(false)
				if post.is_finite():
					_stalking = true
					return post
			# A break from it: a wander of his own, without losing them.
			var wander := _wander_nearby()
			return wander if wander.is_finite() else _behind_the_player()
	if _flat_offset(home).length() > roam_radius:
		return home
	if bridges.size() > 1 and bridge_destination < 0:
		var nearest := INF
		for route in bridges:
			var d := Vector2(route.start.x - global_position.x, route.start.z - global_position.z).length()
			if d < nearest:
				nearest = d
				bridge = route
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


## His lair moves with the player on his own side of the river, so he is never left behind. It stays on
## that side even when he follows them over the logs: the story calls him from there.
func _follow_from_afar() -> void:
	if not is_instance_valid(player) or player.health <= 0:
		return
	var away := Vector2(player.global_position.x - home.x, player.global_position.z - home.z)
	if away.length() < roam_radius * 0.75 or river.bank_side(player.global_position) != river.bank_side(home) or river.bank_side(home) == 0:
		return
	var target := home + Vector3(away.x, 0.0, away.y).normalized() * minf(60.0, away.length() - 30.0)
	for attempt in 8:
		var spot := _dry_ground(target + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.0, 14.0))
		if spot.is_finite():
			home = spot
			return


## Decides whether he knows that the player is about. Close by he soon does; from far away, or from the
## other bank, it takes him a while.
func _pick_up_scent(elapsed: float, distance: float) -> void:
	if _is_following() or player.health <= 0:
		_scent_time = 0.0
		return
	var near: bool = distance < SCENT_RANGE and river.bank_side(player.global_position) == river.bank_side(global_position)
	if near or _awake_time > SCENT_DELAY:
		_scent_time += elapsed * (4.0 if near else 1.0)
	if _scent_time > SCENT_TIME:
		_tracking_left = TRACKING_TIME
		goal = Vector3.INF


## A spot well behind the player, on their bank: where someone following at a distance would come out.
func _behind_the_player() -> Vector3:
	var at := player.global_position + _player_heading * 2.0
	var closed: bool = trails.in_sanctuary(at, 6.0)
	var back := (global_position - at).slide(Vector3.UP).normalized()
	if _player_heading.length() > 1.0 and river.bank_side(at) == river.bank_side(global_position):
		back = (back - _player_heading.normalized() * 0.8).normalized()
	for attempt in 16:
		var direction := back.rotated(Vector3.UP, randf_range(-0.3, 0.3) * (1.0 + attempt * 0.35))
		var point: Vector3 = at + direction * randf_range(22.0, 30.0)
		if closed:
			point = trails.sanctuary + direction * randf_range(Trails.SANCTUARY_RADIUS + 5.0, Trails.SANCTUARY_RADIUS + 16.0)
		point = _dry_ground(point)
		if point.is_finite() and _is_allowed(point) and river.bank_side(point) == river.bank_side(at):
			return point
	return at


func _wander_nearby() -> Vector3:
	for attempt in 12:
		var point := _dry_ground(global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(9.0, 20.0))
		if not point.is_finite() or not _is_allowed(point):
			continue
		var gap := (point - player.global_position).slide(Vector3.UP).length()
		if gap > stalk_near + 4.0 and gap < TRACK_RANGE - 4.0:
			return point
	return Vector3.INF


func _is_allowed(point: Vector3) -> bool:
	return trails.is_open(point) and not trails.in_sanctuary(point, 2.0)


## Nearest and farthest he likes to be from the player just now.
func _stalk_band() -> Vector2:
	var near := maxf(stalk_near, sight_distance + 6.0) + (8.0 if recovery_left > 0.0 else 0.0)
	return Vector2(near, maxf(near + 6.0, stalk_far + (4.0 if _shy_left > 0.0 else 0.0)))


## The best place to watch from: behind a trunk or a rock, out of the player's view, above them if the hill
## allows it, and reachable without crossing in front of them. With `retreat` a place to get out of sight.
func _find_cover(retreat: bool) -> Vector3:
	# He plans for where they will be by the time he gets there.
	var at := player.global_position + (Vector3.ZERO if retreat else _player_heading * 2.5)
	if player.health <= 0 or river.bank_side(at) != river.bank_side(global_position):
		return Vector3.INF
	var gap := _flat_offset(at).length()
	if gap > roam_radius:
		return Vector3.INF
	var band := _stalk_band()
	if retreat:
		band = Vector2(maxf(band.x, gap + 3.0), maxf(band.y, gap) + 16.0)
	var closed: bool = trails.in_sanctuary(at, 4.0)
	var view: Vector3 = (-player.global_basis.z).slide(Vector3.UP).normalized()
	var here := (global_position - at).slide(Vector3.UP).normalized()
	# Now and then he gets ahead of someone who keeps walking the same way.
	# And once in a while he lets himself be seen: in the open, up on the slope, looking back at them.
	var show := not retreat and _show_left <= 0.0 and _shy_left <= 0.0
	var ambush := not retreat and not show and _player_heading.length() > 1.5 and _shy_left <= 0.0 and randf() < 0.3
	var best := Vector3.INF
	var best_score := -INF
	for attempt in 16:
		var direction := here.rotated(Vector3.UP, randf_range(-1.0, 1.0) * (0.9 if retreat else 1.9))
		if ambush:
			direction = _player_heading.normalized().rotated(Vector3.UP, randf_range(0.5, 1.2) * (1.0 if randf() < 0.5 else -1.0))
		var point: Vector3 = at + direction * randf_range(band.x, band.y * (1.0 if attempt < 9 else OPEN_GROUND_FACTOR))
		if show:
			point = at + view.rotated(Vector3.UP, randf_range(0.2, 0.85) * (1.0 if randf() < 0.5 else -1.0)) * randf_range(28.0, 48.0)
			if not lookouts.is_empty() and attempt % 2 == 0:
				var ledge: Vector3 = lookouts.pick_random()
				if ledge.distance_to(at) < 80.0 and ledge.distance_to(at) > 22.0:
					point = ledge
		if closed:
			point = trails.sanctuary + direction * randf_range(Trails.SANCTUARY_RADIUS + 4.0, Trails.SANCTUARY_RADIUS + 14.0)
		point = _dry_ground(point)
		if not point.is_finite() or not _is_allowed(point):
			continue
		var covered := false
		for trunk: Transform3D in forest.nearby_tree_trunks(point, 4.5):
			# Behind the trunk, a shoulder's width to one side, so that he can look past it.
			var behind := (trunk.origin - at).slide(Vector3.UP).normalized()
			var spot := _dry_ground(trunk.origin + behind * 1.05 + behind.cross(Vector3.UP) * (0.62 if randf() < 0.5 else -0.62))
			if spot.is_finite() and _path.has_room(spot):
				point = spot
				covered = true
				break
		if not covered and not _path.has_room(point):
			continue
		var travel := _flat_offset(point).length()
		if travel < 2.5:
			continue
		var away := (point - at).slide(Vector3.UP)
		var distance := away.length()
		var hidden := not _ray(at + Vector3.UP * 0.6, point + Vector3.UP * 1.5, [player.get_rid(), get_rid()]).is_empty()
		if (show and hidden) or (not show and not covered and not hidden and distance < band.x * OPEN_GROUND_FACTOR):
			continue
		var score := -travel / 45.0 + randf() * 0.4
		score += 0.7 if covered else 0.0
		score += (1.8 if retreat or _shy_left > 0.0 else 0.35) if hidden else 0.0
		score += 0.8 if view.dot(away / maxf(distance, 0.1)) < 0.35 else 0.0
		score += clampf((point.y - at.y) / 10.0, -0.4, 0.6)
		# Not through their line of sight, and never past their nose.
		var pass_by := Geometry3D.get_closest_point_to_segment(at, global_position, point)
		if (pass_by - at).slide(Vector3.UP).length() < minf(gap, distance) * 0.6:
			score -= 2.0
		if score > best_score:
			best_score = score
			best = point
	if show:
		_show_left = randf_range(50.0, 95.0) if best.is_finite() else 6.0
	return best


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


## Places the route finder may use: off the river bed and inside the border.
func may_walk_at(point: Vector3) -> bool:
	return not river.is_over_channel(point, BANK_CLEARANCE * 0.6) and (not WorldBounds.enabled or WorldBounds.inside(point, BORDER_INSET))


func ground_slope(point: Vector3) -> float:
	var normal: Vector3 = terrain.data.get_normal(point)
	return normal.y if normal.is_finite() else 0.0


func _dry_ground(point: Vector3) -> Vector3:
	if river.is_over_channel(point, BANK_CLEARANCE):
		return Vector3.INF
	# Never spawn, roam or steer outside the playable area.
	if WorldBounds.enabled and not WorldBounds.inside(point, BORDER_INSET):
		return Vector3.INF
	point.y = TerrainHeight.at(terrain, point)
	return point if point.is_finite() and terrain.data.get_normal(point).y >= 0.76 else Vector3.INF


func _can_see_player() -> bool:
	var eye := global_position + Vector3.UP * 1.9  # he walks upright: a low wall does not hide anyone
	var target: Vector3 = player.camera.global_position
	var hit := _ray(eye, target, [get_rid()])
	return hit.is_empty() or hit.get("collider") == player


func hear_voice(origin: Vector3, radius: float) -> void:
	if not spawned or chasing or global_position.distance_squared_to(origin) > radius * radius:
		return
	if river.is_in_water(origin + Vector3.UP * 0.22):
		return
	_voice_goal = origin
	_voice_left = 4.0
	_tracking_left = TRACKING_TIME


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


## On the way to someone who telephoned. The call gave their place away, so nothing else holds him up.
func _answers_call(elapsed: float) -> bool:
	if _call_left <= 0.0:
		return false
	_call_left -= elapsed
	if _flat_offset(_call_goal).length() <= 1.4:
		_call_left = 0.0
		return false
	run_left = maxf(run_left, 1.0)
	return true


func _find_party_target() -> void:
	var nearest := sight_distance * sight_distance
	for candidate: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
		var offset := _flat_offset(candidate.global_position)
		if candidate.health <= 0 or candidate.is_hiding() or offset.length_squared() >= nearest:
			continue
		if river.is_in_water(candidate.global_position + Vector3.UP * 0.22):
			continue
		if offset.length_squared() > 49.0 and (-global_basis.z.normalized()).dot(offset.normalized()) <= 0.27:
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
