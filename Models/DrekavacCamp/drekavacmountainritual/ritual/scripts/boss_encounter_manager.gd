extends Node3D
## The final encounter with the Drekavac. Uses the level's own creature (DrekavacCreature:
## its model, animations, voice and drekavac_ai.gd) and takes it over through the AI's
## `director` hook, so there is never a second Drekavac.
##
## LURE    The Last Cry calls it from its village territory. It walks to the nearest log crossing,
##         crosses on the log (the AI's own bridge route data), runs through the forest to the trail
##         mouth and climbs the mountain trail (MountainPaths/MainWindingPath/RouteCurve) to the gate.
##         If it has already followed the player over the river, or up the mountain, it comes from there.
##         Far from the player it moves along the route kinematically (Terrain3D collision only exists
##         near the player); it never touches the water and is never teleported across the river.
## HUNT    In the sanctuary it hunts the player on the navigation mesh (Navigation/ArenaNavigation):
##         chase on sight, a visible wind-up before every lunge, retreat after a hit, search when it
##         loses the player, withdraw behind the walls and come back from another side. It is slower
##         than a sprinting player, a lunge only knocks down (no instant kill), and the placed cross
##         wards the altar for a limited time. Waking a guardian is loud: it comes to interrupt.
## BIND    Once the circle is active it is drawn towards the centre; inside BindingZone it is bound.

signal creature_arrived
signal creature_bound(creature: CharacterBody3D)

enum Phase { DORMANT, LURE, ARRIVAL, HUNT, BOUND, DONE }
enum Mode { CHASE, SEARCH, STALK_OUT, STALK_HIDDEN, STALK_IN, WINDUP, LUNGE, RECOVER, WARDED, DRAWN, AWAY }

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const CRIES := [preload("res://SFX/DrekavacSFX/demon/scream_1.res"), preload("res://SFX/DrekavacSFX/demon/scream_3.res"), preload("res://SFX/DrekavacSFX/demon/laugh_1.res")]
const SCREAM := preload("res://SFX/DrekavacSFX/demon/scream_3.res")
const WARD_HUM := preload(ROOT + "audio/rt_ward_hum_loop.wav")
const WARD_FAIL := preload(ROOT + "audio/rt_ward_fail.wav")

@export_group("Anchors")
@export var trail_mouth_path: NodePath = ^"../../../../MountainPaths/ForestApproach/TrailMouth"
@export var route_curve_path: NodePath = ^"../../../../MountainPaths/MainWindingPath/RouteCurve"
@export var shelter_path: NodePath = ^"../../../../GameplayAnchors/ShelterCheckpoint"
@export var spawn_points_path: NodePath = ^"../../../../GameplayAnchors/DrekavacSpawnPoints"
@export var arena_nav_path: NodePath = ^"../../../../Navigation/ArenaNavigation"
@export var cover_root_path: NodePath = ^"../../../ArenaObstacles"
@export var circle_path: NodePath = ^"../../BindingCircle"
@export var altar_path: NodePath = ^"../../AltarRitual"
@export var audio_path: NodePath = ^"../../Audio/DrekavacAudio"

@export_group("Lure")
@export var far_speed := 12.0
@export var mid_speed := 6.5
@export var near_speed := 3.4
@export var bridge_speed := 2.25
@export var arrival_distance := 16.0

@export_group("Hunt")
## Hunting speed by guardians awake (0, 1, 2, circle). A sprinting player (7 m/s) is always faster.
@export var hunt_speeds := PackedFloat32Array([4.2, 4.6, 5.0, 5.4])
@export var stalk_speed := 2.1
@export var lunge_speed := 7.4
@export var lunge_time := 0.85
@export var windup_time := 0.6
@export var hit_damage := 20
@export var sight_range := 28.0
@export var arena_radius := 32.0
@export var ward_radius := 3.0
@export var ward_limit := 6.5
@export var ward_cooldown := 18.0
## Seconds the circle needs before its pull drags the creature in by force.
@export var full_pull_time := 24.0

var phase := Phase.DORMANT
var mode := Mode.STALK_IN
var creature: CharacterBody3D
var player: CharacterBody3D
var desperation := 0

# lure route (world space)
var _route := PackedVector3Array()
var _cum := PackedFloat32Array()
var _route_len := 0.0
var _s := 0.0
const LogRoute := preload("res://Models/DrekavacCamp/drekavacmountainritual/ritual/scripts/ritual_log_route.gd")
var _fallback_routes: Array = []
var _fallback_built := false
var _bridge_from := -1.0
var _bridge_to := -1.0
var _trail_s := -1.0
var _events_done := {}
var _pause_left := 0.0
var _silhouettes := 0
var _silhouette_cooldown := 0.0
var _cry_left := 0.0

# hunt
var _mode_left := 0.0
var _last_seen := Vector3.INF
var _unseen := 0.0
var _hunt_clock := 0.0
var _next_stalk := 34.0
var _path := PackedVector3Array()
var _path_target := Vector3.INF
var _repath_left := 0.0
var _search_points: Array[Vector3] = []
var _attack_cooldown := 0.0
var _noise_left := 0.0
var _ward_pressure := 0.0
var _ward_cooldown_left := 0.0
var _ward_hum: AudioStreamPlayer3D
var _pull := 0.0
var _drawn_check := 3.0
var _inside_time := 0.0
var _scream_cooldown := 0.0
var _lunge_dir := Vector3.ZERO
var _stuck_time := 0.0
var _glided := false
var _dragged := false
var _last_pos := Vector3.ZERO

@onready var circle: Node3D = get_node(circle_path)
@onready var altar: Node3D = get_node(altar_path)


func _ready() -> void:
	add_to_group(&"ritual_boss")
	_setup.call_deferred()


func _setup() -> void:
	player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	var level := get_tree().current_scene
	creature = level.get_node_or_null("DrekavacCreature") as CharacterBody3D if level else null
	var manager := get_tree().get_first_node_in_group(&"ritual_manager")
	if manager:
		manager.channel.started.connect(_on_channel_started)
	_ward_hum = RitualFX.make_player(altar, WARD_HUM, &"SFX", -40.0, 14.0)
	_ward_hum.position = Vector3(0, 1.7, -0.3)


func creature_has_arrived() -> bool:
	return phase in [Phase.HUNT, Phase.BOUND] or (phase == Phase.ARRIVAL and _mode_left <= 0.0)


func creature_audible() -> bool:
	return phase in [Phase.LURE, Phase.ARRIVAL, Phase.HUNT]


func is_hunting() -> bool:
	return phase == Phase.HUNT


func _log(text: String) -> void:
	print("[Ritual] ", text)


# ================================================================ start / resume
func begin_lure() -> void:
	_start_lure(RitualState.lure_stage())


## Level loaded (or reloaded after a death) with the Last Cry already released.
func resume_encounter() -> void:
	await get_tree().create_timer(0.6, false).timeout
	if not RitualState.encounter_active() or phase != Phase.DORMANT:
		return
	if RitualState.get_flag(RitualState.TRAPPED):
		return
	var stage := RitualState.lure_stage()
	if stage >= 3:
		_take_creature()
		if not creature:
			return
		var spawn := _rim_point(true)
		creature.global_position = spawn
		creature.reset_physics_interpolation()
		creature.visible = true
		phase = Phase.HUNT
		desperation = RitualState.pillar_progress() + (1 if RitualState.get_flag(RitualState.CIRCLE_ACTIVE) else 0)
		_enter(Mode.STALK_HIDDEN, 4.0)
		_log("resume: creature waiting outside the walls")
	else:
		# the summons already reached it; skip the long walk it had done before the checkpoint
		_start_lure(stage)


func _take_creature() -> void:
	if not is_instance_valid(creature):
		var level := get_tree().current_scene
		creature = level.get_node_or_null("DrekavacCreature") as CharacterBody3D if level else null
	if not is_instance_valid(creature):
		push_error("Ritual: the level has no DrekavacCreature to lure.")
		return
	if player and player.captor == creature:
		player.end_capture()
	creature.set("director", self)
	creature.set("chasing", false)
	creature.set("bridge_destination", -1)
	creature._set_rage_eyes(false)
	creature.visible = true
	creature.automatic_screams = false
	_setup_navigation()


func _setup_navigation() -> void:
	var region := get_node_or_null(arena_nav_path) as NavigationRegion3D
	if not region or not region.navigation_mesh:
		return
	var map := creature.get_world_3d().navigation_map
	var nm := region.navigation_mesh
	if not is_equal_approx(NavigationServer3D.map_get_cell_size(map), nm.cell_size):
		NavigationServer3D.map_set_cell_size(map, nm.cell_size)
		NavigationServer3D.map_set_cell_height(map, nm.cell_height)
		NavigationServer3D.map_force_update(map)


# ================================================================ lure
func _start_lure(stage: int) -> void:
	_take_creature()
	if not creature:
		return
	phase = Phase.LURE
	creature.set("director_kinematic", true)
	_events_done.clear()
	_silhouettes = 0
	_build_route(stage)
	_s = 0.0
	_cry_left = 3.0 if stage == 0 else 1.0
	if stage <= 0 and _route_len < 160.0:
		# It was close behind all the time. It answers before it comes, so that the player knows.
		_pause_left = 4.5
		_silhouettes = 2
		creature.scream()
		_far_cue.call_deferred(SCREAM, 3.0)
		_cry_left = 9.0
	_place_on_route()
	_log("lure started at stage %d, route %.0f m" % [stage, _route_len])


func _build_route(stage: int) -> void:
	_route = PackedVector3Array()
	_bridge_from = -1.0
	_bridge_to = -1.0
	_trail_s = -1.0
	var trail := get_node(trail_mouth_path) as Node3D
	var curve_points := _curve_points()
	if stage <= 0 and _route_from_here(trail.global_position, curve_points[-1]):
		pass
	elif stage <= 0:
		var home: Vector3 = _creature_home()
		var start := creature.global_position
		var bridge_route = _choose_bridge(trail.global_position)
		var river: Node = creature.get("river")
		if bridge_route == null:
			push_error("Ritual: no log crossing available for the lure.")
		else:
			var near_index: int = bridge_route.entry_index(home)
			# it is called from its own territory across the river; if it stands anywhere else
			# (in the water, on the log, on the player's side) it is moved home first, far out of sight
			var off_side: bool = bridge_route.entry_index(start) != near_index
			if off_side or (river and river.call("is_over_channel", start, 1.0)):
				start = home
			var near_entry: Vector3 = bridge_route.entry(near_index)
			var far_entry: Vector3 = bridge_route.entry(1 - near_index)
			_append_ground_line(start, near_entry, 3.0)
			_bridge_from = _length_so_far()
			var steps := maxi(4, int(bridge_route.length / 0.75))
			for k in steps + 1:
				var d: float = bridge_route.length * (k / float(steps))
				_route.append(bridge_route.point_at(d if near_index == 0 else bridge_route.length - d))
			_bridge_to = _length_so_far()
			_append_ground_line(far_entry, trail.global_position, 3.0)
		_trail_s = _length_so_far()
		_route.append_array(curve_points)
	elif stage == 1:
		_trail_s = 0.0
		_route.append_array(curve_points)
	else:
		var shelter := get_node_or_null(shelter_path) as Node3D
		var from := 0
		if shelter:
			var best := INF
			for i in curve_points.size():
				var d := curve_points[i].distance_squared_to(shelter.global_position)
				if d < best:
					best = d
					from = i
		_route.append_array(curve_points.slice(from))
	_recompute_lengths()


## The creature had followed the player over the river before it was called: the way from where it
## stands, by its own map of the mountain. False when it is still on its own side.
func _route_from_here(trail_mouth: Vector3, gate: Vector3) -> bool:
	var start := creature.global_position
	var river: Node = creature.get("river")
	var trails: RefCounted = creature.get("trails")
	if not river or not trails or river.call("is_over_channel", start, 0.5) \
			or river.call("bank_side", start) != river.call("bank_side", trail_mouth):
		return false
	var way: PackedVector3Array = trails.route_now(start, gate)
	if way.size() < 2:
		return false
	var from := start
	for point in way:
		_append_ground_line(from, point, 2.0)
		from = point
	_trail_s = 0.0
	return true


func _curve_points() -> PackedVector3Array:
	var path := get_node(route_curve_path) as Path3D
	var out := PackedVector3Array()
	var baked := path.curve.get_baked_points()
	for p in baked:
		out.append(path.to_global(p))
	return out


## The log crossings, dry from bank to bank (RitualLogRoute). The AI's own routes let him wade the
## shallows to reach a log, and here he must never touch the water, so they are only a last resort.
func log_routes() -> Array:
	if not is_instance_valid(creature):
		return []
	if not _fallback_built:
		_fallback_built = true
		var nodes: Array = []
		var listed: Variant = creature.get("log_bridges")
		if listed is Array:
			nodes.append_array(listed)
		for n in get_tree().get_nodes_in_group(&"drekavac_log_bridge"):
			if not nodes.has(n):
				nodes.append(n)
		var exclusions: Array[RID] = [creature.get_rid()]
		if is_instance_valid(player):
			exclusions.append(player.get_rid())
		for n in nodes:
			if n is Node3D:
				var route = LogRoute.build(n, creature.get("terrain"), creature.get("river"), exclusions)
				if route != null:
					_fallback_routes.append(route)
		print("[Ritual] built %d log crossing routes" % _fallback_routes.size())
	if _fallback_routes.is_empty():
		return creature.get("bridges")
	return _fallback_routes


func _choose_bridge(target: Vector3):
	var bridges: Array = log_routes()
	var best = null
	var best_cost := INF
	var home: Vector3 = _creature_home()
	for route in bridges:
		var from_index: int = route.entry_index(home)
		if from_index < 0:
			continue
		var near: Vector3 = route.entry(from_index)
		var far: Vector3 = route.entry(1 - from_index)
		var cost: float = Vector2(near.x - home.x, near.z - home.z).length() + float(route.length) + Vector2(target.x - far.x, target.z - far.z).length()
		if cost < best_cost:
			best_cost = cost
			best = route
	return best


func _creature_home() -> Vector3:
	var home: Vector3 = creature.get("home")
	return home if home.is_finite() else creature.global_position


func _append_ground_line(a: Vector3, b: Vector3, step: float) -> void:
	var flat := Vector2(b.x - a.x, b.z - a.z).length()
	var n := maxi(1, int(flat / step))
	for k in n + 1:
		var p := a.lerp(b, k / float(n))
		var h: float = creature.walking_surface_height(p)
		p.y = h if is_finite(h) else p.y
		_route.append(p)


func _length_so_far() -> float:
	var total := 0.0
	for i in range(1, _route.size()):
		total += _route[i].distance_to(_route[i - 1])
	return total


func _recompute_lengths() -> void:
	_cum = PackedFloat32Array()
	_cum.resize(_route.size())
	var total := 0.0
	for i in _route.size():
		if i > 0:
			total += _route[i].distance_to(_route[i - 1])
		_cum[i] = total
	_route_len = total


func _sample(s: float) -> Vector3:
	if _route.is_empty():
		return creature.global_position
	s = clampf(s, 0.0, _route_len)
	var lo := 0
	var hi := _route.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var seg := maxf(_cum[hi] - _cum[lo], 0.0001)
	return _route[lo].lerp(_route[hi], (s - _cum[lo]) / seg)


func _place_on_route() -> void:
	creature.global_position = _sample(_s)
	creature.velocity = Vector3.ZERO
	creature.reset_physics_interpolation()


## Called by drekavac_ai.gd every physics frame while this manager is its director.
func drive_creature(c: CharacterBody3D, delta: float) -> void:
	if c != creature:
		return
	match phase:
		Phase.LURE:
			_drive_lure(delta)
		Phase.ARRIVAL, Phase.HUNT:
			_drive_hunt(delta)
		_:
			c.set("director_motion", Vector3.ZERO)


func _drive_lure(delta: float) -> void:
	_silhouette_cooldown = maxf(0.0, _silhouette_cooldown - delta)
	var pos := creature.global_position
	var dist := pos.distance_to(player.global_position)
	var on_bridge := _s >= _bridge_from and _s <= _bridge_to and _bridge_from >= 0.0
	var seen := _on_screen(pos + Vector3.UP * 0.9, 320.0)
	var speed := far_speed
	if on_bridge:
		speed = bridge_speed
	elif seen and dist < 300.0:
		speed = near_speed
	elif dist < 70.0:
		speed = near_speed
	elif dist < 170.0:
		speed = mid_speed
	if _pause_left > 0.0:
		_pause_left -= delta
		speed = 0.0
	elif not creature.is_screaming:
		_s = minf(_route_len, _s + speed * delta)
	_lure_events(dist, seen)
	var target := _sample(_s)
	if dist < 110.0:
		# collision is streamed in near the player: stand on the real surface (stairs, paving)
		var hit := _ray(target + Vector3.UP * 2.0, target + Vector3.DOWN * 3.0)
		if not hit.is_empty():
			target.y = hit.position.y
	creature.global_position = target
	var ahead := _sample(_s + 1.6) - _sample(maxf(0.0, _s - 0.4))
	ahead.y = 0.0
	if _pause_left > 0.0:
		ahead = player.global_position - pos
		ahead.y = 0.0
	if ahead.length() > 0.01:
		creature.rotation.y = rotate_toward(creature.rotation.y, atan2(-ahead.x, -ahead.z), delta * 5.0)
	_animate_kinematic(speed if not creature.is_screaming else 0.0)
	if _route_len - _s <= arrival_distance:
		_arrive()


func _lure_events(dist: float, seen: bool) -> void:
	_cry_left -= get_physics_process_delta_time()
	# Stage A: the answer, faint and far away; it comes back closer every so often
	if _cry_left <= 0.0:
		var idx := 0 if _s < maxf(_bridge_to, 1.0) else (1 if _s < _trail_s + (_route_len - _trail_s) * 0.5 else 2)
		_far_cue(CRIES[idx], 2.0)
		_cry_left = randf_range(16.0, 24.0) if dist > 250.0 else randf_range(10.0, 15.0)
	if _bridge_from >= 0.0 and _s >= _bridge_from and not _events_done.has("bridge"):
		_events_done["bridge"] = true
		_log("crossing the log")
	if _bridge_to >= 0.0 and _s >= _bridge_to and not _events_done.has("crossed"):
		_events_done["crossed"] = true
		RitualState.set_flag(RitualState.LURE_STAGE, 1)
		RitualState.save_progress()
		get_tree().call_group(&"ritual_quest", "refresh")
		_log("crossed the river")
	if _trail_s >= 0.0 and _s >= _trail_s and not _events_done.has("trail"):
		_events_done["trail"] = true
		RitualState.set_flag(RitualState.LURE_STAGE, 2)
		RitualState.save_progress()
		get_tree().call_group(&"ritual_quest", "refresh")
		_far_cue(CRIES[1], 4.0)
		_cry_left = 12.0
		_log("on the mountain trail")
	# a silhouette that stops, rises and screams where the player can see it
	if seen and dist > 45.0 and dist < 260.0 and _silhouettes < 2 and _silhouette_cooldown <= 0.0 and _pause_left <= 0.0 and _s > _trail_s:
		_silhouettes += 1
		_silhouette_cooldown = 25.0
		_pause_left = 4.2
		creature.scream()
		_far_cue(SCREAM, 3.0)
		_log("silhouette at %.0f m" % dist)


func _arrive() -> void:
	phase = Phase.ARRIVAL
	creature.set("director_kinematic", false)
	creature.set("director_motion", Vector3.ZERO)
	_mode_left = 2.2
	_last_seen = player.global_position
	creature.scream()
	RitualState.set_flag(RitualState.LURE_STAGE, 3)
	RitualState.save_progress()
	creature_arrived.emit()
	_log("arrived at the sanctuary gate")
	var tracker := get_tree().get_first_node_in_group(&"ritual_quest")
	if tracker:
		tracker.refresh()


func _animate_kinematic(speed: float) -> void:
	if not creature.animation_player or creature.is_screaming:
		return
	creature.is_walking = speed > 0.05
	creature._play_locomotion()
	creature.set_pace(speed)


## A far cry heard from the creature's direction, closer and louder as it approaches.
func _far_cue(clip: AudioStream, gain := 0.0) -> void:
	var to := creature.global_position - player.global_position
	var d := to.length()
	var flat := Vector3(to.x, 0, to.z).normalized()
	var at := player.global_position + flat * clampf(d * 0.3, 24.0, 150.0) + Vector3.UP * 8.0
	var volume := gain - clampf((d - 60.0) / 900.0, 0.0, 1.0) * 14.0
	RitualFX.play(self, clip, at, &"Voice/Monster", volume, 420.0, randf_range(0.94, 1.04))


# ================================================================ hunt
func _drive_hunt(delta: float) -> void:
	var c := creature
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_noise_left = maxf(0.0, _noise_left - delta)
	_ward_cooldown_left = maxf(0.0, _ward_cooldown_left - delta)
	_scream_cooldown = maxf(0.0, _scream_cooldown - delta)
	_mode_left -= delta
	if phase == Phase.ARRIVAL:
		_move_toward(player.global_position, 0.0, delta)
		if _mode_left <= 0.0 and not c.is_screaming:
			phase = Phase.HUNT
			_enter(Mode.STALK_IN, 0.0)
		return
	if c.is_screaming:
		c.set("director_motion", Vector3.ZERO)
		return
	# --- binding circle: validated position check, never a death from anywhere else
	# (the channels have to fill first: he may well be standing in it when the third guardian wakes)
	if RitualState.get_flag(RitualState.CIRCLE_ACTIVE) and _pull > 0.28 and circle.contains(c.global_position):
		_inside_time += delta
		if _inside_time >= 0.15:
			_bind()
			return
	else:
		_inside_time = 0.0
	var p := player.global_position
	var dist := c.global_position.distance_to(p)
	var sees := _sees_player(dist)
	if sees:
		_last_seen = p
		_unseen = 0.0
	else:
		_unseen += delta
	var sprinting: bool = player.velocity.slide(Vector3.UP).length() > player.walk_speed * 1.25
	var heard := dist < 4.5 or (dist < 14.0 and sprinting) or _noise_left > 0.0
	if heard:
		_last_seen = p
	_update_pull(delta)
	_update_ward(delta, dist)
	if mode not in [Mode.STALK_OUT, Mode.STALK_HIDDEN, Mode.WINDUP, Mode.LUNGE, Mode.RECOVER, Mode.AWAY]:
		_hunt_clock += delta
	var away_from_arena := p.distance_to(circle.global_position) > arena_radius + 10.0
	match mode:
		Mode.CHASE:
			if away_from_arena and dist > 25.0:
				_enter(Mode.AWAY, 0.0)
			elif _ward_blocks(c.global_position):
				_enter(Mode.WARDED, 0.0)
			elif sees and dist < 2.5 and _attack_cooldown <= 0.0 and player.can_be_captured():
				_enter(Mode.WINDUP, windup_time - 0.04 * desperation)
			elif _unseen > 3.0 and not heard:
				_enter(Mode.SEARCH, 12.0)
			elif _hunt_clock > _next_stalk and not (sees and dist < 9.0):
				_enter(Mode.STALK_OUT, 14.0)
			else:
				_move_toward(_last_seen, hunt_speeds[clampi(desperation, 0, 3)], delta)
		Mode.WINDUP:
			c.set("director_motion", Vector3.ZERO)
			c._turn_toward(_flat(p - c.global_position).normalized(), delta, 9.0)
			if _mode_left <= 0.0:
				_lunge_dir = _flat(p + player.velocity * 0.25 - c.global_position).normalized()
				_enter(Mode.LUNGE, lunge_time)
		Mode.LUNGE:
			c._turn_toward(_lunge_dir, delta, 6.0)
			c.set("director_motion", _lunge_dir * lunge_speed)
			# Measured to the feet: to the middle of the body it was a metre too far and he never hit anyone.
			# And not before the claws have come round.
			if c.strike_clock >= c.Moves.STRIKE_REACH and c.global_position.distance_to(p - Vector3.UP) < 1.5 and _clear_between(c.global_position + Vector3.UP * 0.9, p):
				if player.hit_by_drekavac_charge(c):
					player.take_damage(hit_damage)
					var manager := get_tree().get_first_node_in_group(&"ritual_manager")
					if manager:
						manager.channel.interrupt()
					_log("hit the player (health %d)" % player.health)
					_enter(Mode.RECOVER, 3.6)
					return
			if _mode_left <= 0.0:
				_enter(Mode.RECOVER, 1.5)
		Mode.RECOVER:
			var away := _flat(c.global_position - p).normalized()
			_move_toward(c.global_position + away * 6.0, 3.0, delta)
			if _mode_left <= 0.0:
				_enter(Mode.CHASE if sees else Mode.SEARCH, 10.0)
		Mode.SEARCH:
			if sees or heard:
				_enter(Mode.CHASE, 0.0)
				_alert_scream()
			elif _search_points.is_empty():
				_enter(Mode.STALK_OUT if _mode_left <= 0.0 else Mode.STALK_IN, 14.0)
			else:
				var target := _search_points[0]
				if _flat(target - c.global_position).length() < 1.4:
					_search_points.remove_at(0)
					_pause_here(1.2)
				else:
					_move_toward(target, hunt_speeds[clampi(desperation, 0, 3)] * 0.7, delta)
		Mode.STALK_OUT:
			var target := _path_target
			if _flat(target - c.global_position).length() < 1.5 or _mode_left <= 0.0:
				_enter(Mode.STALK_HIDDEN, randf_range(5.0, 8.5) - desperation)
			else:
				_move_toward(target, hunt_speeds[0], delta)
		Mode.STALK_HIDDEN:
			c.set("director_motion", Vector3.ZERO)
			if _mode_left < 2.0 and not _events_done.has("circled") and not _on_screen(c.global_position + Vector3.UP, 80.0):
				# while unseen it circles to another gap in the walls
				_events_done["circled"] = true
				var other := _rim_point(true)
				if not _on_screen(other + Vector3.UP, 80.0):
					c.global_position = other
					c.reset_physics_interpolation()
			if _mode_left <= 0.0 or _noise_left > 0.0:
				_enter(Mode.STALK_IN, 0.0)
		Mode.STALK_IN:
			if sees:
				_enter(Mode.CHASE, 0.0)
				_alert_scream()
			else:
				_move_toward(p, stalk_speed + 0.3 * desperation, delta)
		Mode.WARDED:
			var cross: Vector3 = altar.cross_world_position()
			var to_cross := _flat(cross - c.global_position)
			c._turn_toward(_flat(p - c.global_position).normalized(), delta, 6.0)
			# pace along the edge of the ward, never inside it
			var edge: Vector3 = cross - to_cross.normalized() * (ward_radius + 1.4)
			_move_toward(edge + to_cross.normalized().cross(Vector3.UP) * sin(Time.get_ticks_msec() * 0.0012) * 2.0, 1.6, delta)
			if not _ward_blocks(c.global_position):
				_enter(Mode.CHASE, 0.0)
		Mode.DRAWN:
			var centre: Vector3 = circle.centre_position()
			var speed := 2.0 + 1.5 * (1.0 - _pull)
			if _dragged or _flat(centre - c.global_position).length() < 11.0:
				# the last metres: the circle drags it in over the raised stone rings
				_glide_toward(centre, speed, delta)
			else:
				_move_toward(centre, speed, delta)
			if _mode_left <= 0.0 and _pull < 1.0:
				_enter(Mode.CHASE, 0.0)
		Mode.AWAY:
			if not away_from_arena:
				_enter(Mode.CHASE, 0.0)
			elif dist < 55.0 and sees:
				_move_toward(p, hunt_speeds[0], delta)
			else:
				_move_toward(circle.global_position + _flat(p - circle.global_position).normalized() * 20.0, stalk_speed, delta)
	_check_stuck(delta)


func _enter(next: Mode, duration: float) -> void:
	var previous := mode
	if _glided and next != Mode.DRAWN:
		_glided = false
		creature.set("director_kinematic", false)
	if next != Mode.DRAWN:
		_dragged = false
	mode = next
	_mode_left = duration
	_path = PackedVector3Array()
	_repath_left = 0.0
	var c := creature
	match next:
		Mode.CHASE:
			c.set("chasing", true)
			c._set_rage_eyes(desperation >= 2)
		Mode.WINDUP:
			c.set("chasing", true)
			c._set_rage_eyes(true)
			c.begin_strike(duration)
		Mode.LUNGE:
			_attack_cooldown = 2.4
			c.release_strike()
		Mode.RECOVER:
			c.set("chasing", false)
			c._set_rage_eyes(false)
			_hunt_clock = 0.0
		Mode.SEARCH:
			c.set("chasing", false)
			_search_points = _nearest_covers(_last_seen, 2)
			_search_points.push_front(_last_seen)
		Mode.STALK_OUT:
			c.set("chasing", false)
			c._set_rage_eyes(false)
			_hunt_clock = 0.0
			_next_stalk = randf_range(28.0, 40.0) - desperation * 4.0
			_path_target = _rim_point(false)
			_events_done.erase("circled")
		Mode.STALK_HIDDEN:
			get_node(audio_path).call("growl", -6.0)
		Mode.WARDED:
			c.burned()
			get_node(audio_path).call("growl", 0.0)
		Mode.DRAWN:
			c.set("chasing", false)
			c.burned()
			get_node(audio_path).call("growl", 0.0)
	if next != previous:
		_log("mode %s" % Mode.keys()[next])


func _pause_here(seconds: float) -> void:
	_mode_left = maxf(_mode_left, seconds)
	creature.set("director_motion", Vector3.ZERO)
	get_node(audio_path).call("breathe")


func _alert_scream() -> void:
	if _scream_cooldown > 0.0:
		return
	_scream_cooldown = 16.0
	creature.scream()


## Move along the navigation mesh towards `target`.
func _move_toward(target: Vector3, speed: float, delta: float) -> void:
	var c := creature
	if _glided:
		_glided = false
		c.set("director_kinematic", false)
	c.set("goal", target)
	if speed <= 0.0:
		c.set("director_motion", Vector3.ZERO)
		c._turn_toward(_flat(target - c.global_position).normalized(), delta, 6.0)
		return
	_repath_left -= delta
	if _repath_left <= 0.0 or _path_target.distance_squared_to(target) > 1.0:
		_repath_left = 0.3
		_path_target = target
		_path = NavigationServer3D.map_get_path(c.get_world_3d().navigation_map, c.global_position, target, true)
	var dir := Vector3.ZERO
	for point in _path:
		var off := _flat(point - c.global_position)
		if off.length() > 0.7:
			dir = off.normalized()
			break
	if dir == Vector3.ZERO:
		dir = _flat(target - c.global_position)
		if dir.length() < 0.5:
			c.set("director_motion", Vector3.ZERO)
			return
		dir = dir.normalized()
		var steered: Vector3 = c._steer_toward(dir)
		if steered != Vector3.ZERO:
			dir = steered
	c._turn_toward(dir, delta, 8.0)
	var fwd := -c.global_basis.z
	fwd.y = 0.0
	var align := fwd.normalized().dot(dir)
	c.set("director_motion", dir * speed * smoothstep(0.15, 0.8, align))


## Kinematic slide over the paving (no collision step-up needed), used while the circle pulls.
func _glide_toward(target: Vector3, speed: float, delta: float) -> void:
	var c := creature
	c.set("director_kinematic", true)
	c.set("director_motion", Vector3.ZERO)
	var to := _flat(target - c.global_position)
	if to.length() < 0.05:
		_animate_kinematic(0.0)
		return
	var dir := to.normalized()
	c._turn_toward(dir, delta, 6.0)
	var step := minf(to.length(), speed * delta)
	var next := c.global_position + dir * step
	var hit := _ray(next + Vector3.UP * 1.2, next + Vector3.DOWN * 2.0)
	if not hit.is_empty():
		next.y = lerpf(c.global_position.y, (hit.position as Vector3).y, minf(1.0, delta * 12.0))
	c.global_position = next
	_animate_kinematic(speed)
	_glided = true


func _check_stuck(delta: float) -> void:
	if _glided:
		_stuck_time = 0.0
		_last_pos = creature.global_position
		return
	var motion: Vector3 = creature.get("director_motion")
	if motion.length() < 0.5:
		_stuck_time = 0.0
		_last_pos = creature.global_position
		return
	# Stuck means making a fraction of the way he is trying to make. (The old limit was 0.15 m a frame,
	# 9 m/s, so he always counted as stuck and broke off every hunt after 2.5 s.)
	var made := _flat(creature.global_position - _last_pos).length()
	if made < motion.length() * delta * 0.25:
		_stuck_time += delta
	else:
		_stuck_time = maxf(0.0, _stuck_time - delta * 2.0)
	_last_pos = creature.global_position
	if mode == Mode.DRAWN and _stuck_time > 0.8:
		# The circle does not let go because of a step or a column in the way: it drags him the rest.
		_stuck_time = 0.0
		_dragged = true
	if _stuck_time > 2.5:
		_stuck_time = 0.0
		_path = PackedVector3Array()
		_log("stuck in mode %s, re-planning" % Mode.keys()[mode])
		if mode in [Mode.CHASE, Mode.STALK_IN, Mode.SEARCH]:
			_enter(Mode.STALK_OUT, 12.0)


func _sees_player(dist: float) -> bool:
	if dist > sight_range or player.is_hiding() or player.health <= 0:
		return false
	var eye := creature.global_position + Vector3.UP * 0.95
	var hit := _ray(eye, player.camera.global_position, [creature.get_rid()])
	return hit.is_empty() or hit.get("collider") == player


func _clear_between(a: Vector3, b: Vector3) -> bool:
	var hit := _ray(a, b, [creature.get_rid(), player.get_rid()])
	return hit.is_empty()


func _on_screen(point: Vector3, max_dist: float) -> bool:
	var cam: Camera3D = player.camera
	if not cam or cam.global_position.distance_to(point) > max_dist or not cam.is_position_in_frustum(point):
		return false
	var hit := _ray(cam.global_position, point, [player.get_rid(), creature.get_rid()])
	return hit.is_empty()


func _ray(from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var ex: Array[RID] = exclude.duplicate()
	if ex.is_empty():
		if is_instance_valid(creature):
			ex.append(creature.get_rid())
		if is_instance_valid(player):
			ex.append(player.get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, ex)
	return get_world_3d().direct_space_state.intersect_ray(q)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _nearest_covers(around: Vector3, count: int) -> Array[Vector3]:
	var root := get_node_or_null(cover_root_path)
	var list: Array = []
	if root:
		for m in root.get_children():
			if m is Node3D:
				list.append((m as Node3D).global_position)
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(around) < b.distance_squared_to(around))
	var out: Array[Vector3] = []
	for i in mini(count, list.size()):
		# search the far side of the cover, where someone would hide
		var cover: Vector3 = list[i]
		var away := _flat(cover - circle.global_position).normalized()
		out.append(cover + away * 1.6)
	return out


## A point outside the colonnade: farthest from the player (or a random different one).
func _rim_point(random_pick: bool) -> Vector3:
	var root := get_node_or_null(spawn_points_path)
	var points: Array[Vector3] = []
	if root:
		for m in root.get_children():
			if m is Node3D:
				points.append((m as Node3D).global_position)
	if points.is_empty():
		return circle.global_position + Vector3(0, 0, 26)
	if random_pick:
		points.shuffle()
		for pt in points:
			if pt.distance_to(creature.global_position) > 8.0 and pt.distance_to(player.global_position) > 16.0:
				return pt
		return points[0]
	points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(player.global_position) > b.distance_squared_to(player.global_position))
	return points[0]


# ================================================================ ward, ritual pressure, binding
func _ward_blocks(at: Vector3) -> bool:
	if _ward_cooldown_left > 0.0 or not RitualState.get_flag(RitualState.CROSS_PLACED):
		return false
	var cross: Vector3 = altar.cross_world_position()
	var player_in := _flat(player.global_position - cross).length() < ward_radius
	return player_in and _flat(at - cross).length() < ward_radius + 3.0


func _update_ward(delta: float, _dist: float) -> void:
	var pressing := mode == Mode.WARDED
	_ward_hum.volume_db = move_toward(_ward_hum.volume_db, -10.0 if pressing else -40.0, delta * 30.0)
	if pressing and not _ward_hum.playing:
		_ward_hum.play()
	elif not pressing and _ward_hum.volume_db <= -39.0 and _ward_hum.playing:
		_ward_hum.stop()
	if pressing:
		_ward_pressure += delta
		altar.cross_light.light_energy = 0.35 + 0.15 * sin(Time.get_ticks_msec() * 0.02) if altar.cross_light.light_energy < 1.0 else altar.cross_light.light_energy
		if _ward_pressure >= ward_limit:
			_ward_pressure = 0.0
			_ward_cooldown_left = ward_cooldown
			RitualFX.play(self, WARD_FAIL, altar.cross_world_position(), &"SFX", -2.0, 30.0)
			var t := altar.create_tween()
			for i in 4:
				t.tween_property(altar.cross_light, "light_energy", 0.8, 0.05)
				t.tween_property(altar.cross_light, "light_energy", 0.0, 0.12)
			player.show_interaction_message("The cross flickers. Its protection is failing.")
			_log("ward failed")
			_enter(Mode.CHASE, 0.0)
	else:
		_ward_pressure = maxf(0.0, _ward_pressure - delta * 0.5)


func _on_channel_started(_target: Node) -> void:
	# grinding stone carries: it knows where the player is and comes to stop them
	if phase == Phase.HUNT:
		_noise_left = 1.5
		_last_seen = player.global_position
		if mode in [Mode.STALK_HIDDEN, Mode.STALK_OUT, Mode.SEARCH, Mode.STALK_IN]:
			_enter(Mode.CHASE, 0.0)
			get_node(audio_path).call("growl", 3.0)


func on_ritual_progress(count: int) -> void:
	desperation = clampi(count, 0, 3)
	if count > 0 and phase == Phase.HUNT:
		get_node(audio_path).call("growl", 4.0)
		_noise_left = 2.0


func on_circle_active() -> void:
	desperation = 3
	_pull = 0.0


func _update_pull(delta: float) -> void:
	if not RitualState.get_flag(RitualState.CIRCLE_ACTIVE):
		return
	_pull = minf(1.0, _pull + delta / full_pull_time)
	if _pull >= 1.0 and mode != Mode.DRAWN:
		_enter(Mode.DRAWN, 999.0)
		return
	_drawn_check -= delta
	if _drawn_check <= 0.0:
		_drawn_check = 3.0
		if mode in [Mode.CHASE, Mode.SEARCH, Mode.STALK_IN] and randf() < _pull * 0.6:
			_enter(Mode.DRAWN, 2.6)


func _bind() -> void:
	phase = Phase.BOUND
	var c := creature
	c.set("director_motion", Vector3.ZERO)
	c.set("chasing", false)
	c.cancel_strike()
	_log("creature bound inside the circle")
	creature_bound.emit(c)
	var manager := get_tree().get_first_node_in_group(&"ritual_manager")
	if manager:
		manager.on_creature_bound(c)


## Used by the binding/death cinematics once they own the creature.
func finish() -> void:
	phase = Phase.DONE
	if is_instance_valid(_ward_hum):
		_ward_hum.stop()
