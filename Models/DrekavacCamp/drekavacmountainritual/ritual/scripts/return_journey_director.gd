extends Node
## The journey back with the blood: from the palace, through the village, over the log and up the
## mountain the player should feel hunted without being ambushed every minute.
##  - the forest grows quieter (fewer distant ambience cues) and the wind rises,
##  - distant cries now and then, branches snapping and leaves falling where no one is,
##  - at the log crossing the creature comes out on the village bank, screams and watches the player
##    cross, but never follows onto the log while they are on it; then it melts back into the forest,
##  - once they are over, it comes after them. Its own mind (drekavac_ai.gd) follows the player up the
##    mountain at a distance, from cover to cover, shows itself between the trees or on a ledge and is
##    gone when looked at. With `shadow_only` set it never attacks on this stretch.
## Uses the level's own Drekavac through the AI's director hook; it is never hidden, moved or doubled here.

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const WIND := preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_wind_forest_loop.wav")
const CRIES := [preload("res://SFX/DrekavacSFX/demon/scream_1.res"), preload("res://SFX/DrekavacSFX/demon/scream_3.res"),
	preload("res://SFX/DrekavacSFX/demon/laugh_1.res")]
const SNAP := preload(ROOT + "audio/rt_branch_snap.wav")
const RUSTLE := preload(ROOT + "audio/rt_leaves_rustle.wav")
const LEAF_TEX := preload(ROOT + "textures/rt_ash_flake.png")

enum State { INACTIVE, VILLAGE_SIDE, BRIDGE, HOME_SIDE }

@export var sanctuary_centre_path: NodePath = ^"../../../BindingCircle"
@export var stalk_markers_path: NodePath = ^"../../../../../GameplayAnchors/DrekavacStalkingPoints"
@export var passage_stalker_path: NodePath = ^"../../../../../NarrowMountainPass/EncounterAnchors/StalkerAbove"

var state := State.INACTIVE
var tension := 0.0
var player: CharacterBody3D
var creature: CharacterBody3D
var river: Node
var village_side := 0
var _wind: AudioStreamPlayer
var _cry_left := 40.0
var _branch_left := 30.0
var _bridge_route = null
var _bridge_step := 0
var _bridge_time := 0.0
var _bridge_anchor := Vector3.ZERO
var _bridge_away := Vector3.ZERO
var _growl_left := 3.0
var _ended := false


func _ready() -> void:
	add_to_group(&"ritual_return_journey")
	_setup.call_deferred()


func _setup() -> void:
	player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	var level := get_tree().current_scene
	creature = level.get_node_or_null("DrekavacCreature") as CharacterBody3D
	river = level.get_node_or_null("River")
	var camp := level.get_node_or_null("Campside/stone_fire_pit_1k") as Node3D
	if river and camp:
		village_side = int(river.call("bank_side", camp.global_position))
	_wind = AudioStreamPlayer.new()
	_wind.stream = RitualFX.looped(WIND)
	_wind.bus = &"Ambience"
	_wind.volume_db = -60.0
	add_child(_wind)


func _carrying_phase() -> bool:
	return RitualState.blood_taken() and not RitualState.get_flag(RitualState.BLOOD_POURED) and not _ended


func _player_side() -> int:
	return int(river.call("bank_side", player.global_position)) if river else 0


func _owns_creature() -> bool:
	return is_instance_valid(creature) and creature.get("director") == self


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not river:
		return
	if not _carrying_phase():
		if state != State.INACTIVE:
			_release_creature()
			_hold_back(false)
			state = State.INACTIVE
		_update_tension(0.0 if _ended or not RitualState.encounter_active() else tension, delta)
		return
	var side := _player_side()
	var on_log = _bridge_under_player()
	match state:
		State.INACTIVE, State.VILLAGE_SIDE:
			state = State.VILLAGE_SIDE
			if on_log != null and not RitualState.get_flag(RitualState.BRIDGE_ENCOUNTER):
				_start_bridge(on_log)
			elif side != 0 and side != village_side:
				state = State.HOME_SIDE
				_hold_back(true)
		State.BRIDGE:
			_drive_bridge(delta)
		State.HOME_SIDE:
			if side == village_side and on_log == null:
				# went back over the river: the creature hunts in its territory as usual again
				_hold_back(false)
				state = State.VILLAGE_SIDE
	_update_tension(_target_tension(side), delta)
	_update_events(delta, side)


# ---------------------------------------------------------------- tension, wind and small events
func _target_tension(side: int) -> float:
	var t := 0.3 if PalaceState.get_flag("left_with_blood") else 0.15
	if state == State.BRIDGE or (_bridge_route != null and side == village_side):
		t = 0.65
	if side != 0 and side != village_side:
		t = 0.7
		if player.global_position.y > 45.0:
			t = 0.85
	var centre := get_node_or_null(sanctuary_centre_path) as Node3D
	if centre and player.global_position.distance_to(centre.global_position) < 140.0:
		t = 1.0
	return t


func _update_tension(target: float, delta: float) -> void:
	tension = move_toward(tension, target, delta * 0.05)
	var audio := get_tree().get_first_node_in_group(&"world_audio")
	if audio and "ambience_scarcity" in audio:
		audio.set("ambience_scarcity", tension)
	var wind_db := lerpf(-40.0, -19.0, tension) if tension > 0.02 else -60.0
	_wind.volume_db = move_toward(_wind.volume_db, wind_db, delta * 4.0)
	if _wind.volume_db > -59.0 and not _wind.playing:
		_wind.play()
	elif _wind.volume_db <= -59.5 and _wind.playing:
		_wind.stop()


## Called by the ending: the night is over.
func end_tension() -> void:
	_ended = true
	tension = 0.0


func _update_events(delta: float, side: int) -> void:
	if tension < 0.2:
		return
	_cry_left -= delta
	if _cry_left <= 0.0:
		_cry_left = randf_range(lerpf(80.0, 38.0, tension), lerpf(120.0, 60.0, tension))
		var forward := -player.global_basis.z
		var behind := -forward.rotated(Vector3.UP, randf_range(-0.8, 0.8))
		if is_instance_valid(creature) and creature.global_position.distance_to(player.global_position) > 30.0:
			# from where it really is
			behind = (creature.global_position - player.global_position).slide(Vector3.UP).normalized()
		var at := player.global_position + behind * randf_range(90.0, 160.0) + Vector3.UP * 12.0
		RitualFX.play(self, CRIES.pick_random(), at, &"Voice/Monster", randf_range(-6.0, -1.0), 360.0, randf_range(0.9, 1.05))
	_branch_left -= delta
	if _branch_left <= 0.0:
		_branch_left = randf_range(lerpf(60.0, 26.0, tension), lerpf(90.0, 45.0, tension))
		_branch_event()


func _branch_event() -> void:
	var cam: Camera3D = player.camera
	var forward := -cam.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var dir := forward.rotated(Vector3.UP, randf_range(-0.9, 0.9))
	var at := player.global_position + dir * randf_range(9.0, 18.0)
	if is_instance_valid(creature):
		var h: float = creature.walking_surface_height(at)
		if is_finite(h):
			at.y = h
	RitualFX.play(self, SNAP, at + Vector3.UP * 2.5, &"SFX", -6.0, 40.0, randf_range(0.85, 1.1))
	RitualFX.play(self, RUSTLE, at + Vector3.UP * 4.0, &"Ambience", -8.0, 40.0)
	var leaves := GPUParticles3D.new()
	leaves.one_shot = true
	leaves.amount = 26
	leaves.lifetime = 4.0
	leaves.explosiveness = 0.6
	leaves.top_level = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.8, 0.6, 1.8)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0.2, -0.9, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -200.0
	pm.angular_velocity_max = 200.0
	pm.color = Color(0.32, 0.25, 0.14)
	leaves.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.albedo_texture = LEAF_TEX
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	leaves.draw_pass_1 = quad
	add_child(leaves)
	leaves.global_position = at + Vector3.UP * 5.0
	leaves.emitting = true
	get_tree().create_timer(6.0, false).timeout.connect(leaves.queue_free)


# ---------------------------------------------------------------- creature control
func _take_creature() -> bool:
	if not is_instance_valid(creature):
		return false
	var current = creature.get("director")
	if current != null and current != self:
		return false
	if player.captor == creature or int(creature.get("cross_state")) != 0:
		return false
	creature.set("director", self)
	creature.set("chasing", false)
	creature.set("bridge_destination", -1)
	creature._set_rage_eyes(false)
	return true


func _release_creature() -> void:
	if not _owns_creature():
		return
	creature.visible = true
	creature.set("director", null)
	creature.set("director_kinematic", false)
	creature.set("director_motion", Vector3.ZERO)
	creature.set("goal", Vector3.INF)


## On the way up with the blood it only follows. The ledges along the trail are places to show itself.
func _hold_back(enabled: bool) -> void:
	if not is_instance_valid(creature):
		return
	creature.set("shadow_only", enabled)
	var ledges: Array[Vector3] = []
	if enabled:
		for path in [stalk_markers_path, passage_stalker_path]:
			var node := get_node_or_null(path)
			if not node:
				continue
			for marker in (node.get_children() if node.get_child_count() > 0 else [node]):
				if marker is Node3D:
					ledges.append((marker as Node3D).global_position)
	creature.set("lookouts", ledges)


## drekavac_ai.gd calls this every physics frame while this node is its director.
func drive_creature(_c: CharacterBody3D, _delta: float) -> void:
	pass  # _drive_bridge moves it


# ---------------------------------------------------------------- the log crossing
func _bridge_under_player():
	if not is_instance_valid(creature):
		return null
	var boss := get_tree().get_first_node_in_group(&"ritual_boss")
	var routes: Array = boss.call("log_routes") if boss else creature.get("bridges")
	for route in routes:
		if route.covers(player.global_position):
			return route
	return null


func _start_bridge(route) -> void:
	if not _take_creature():
		return
	state = State.BRIDGE
	_bridge_route = route
	_bridge_step = 0
	_bridge_time = 0.0
	RitualState.set_flag(RitualState.BRIDGE_ENCOUNTER)
	var vi: int = route.entry_index(creature.get("home"))
	if vi < 0:
		vi = 0
	var entry: Vector3 = route.entry(vi)
	var other: Vector3 = route.entry(1 - vi)
	_bridge_away = Vector3(entry.x - other.x, 0, entry.z - other.z).normalized()
	_bridge_anchor = entry + _bridge_away * 5.0
	var spawn := entry + _bridge_away * 22.0 + _bridge_away.cross(Vector3.UP) * randf_range(-6.0, 6.0)
	var dry: Vector3 = creature._dry_ground(spawn)
	if dry.is_finite():
		spawn = dry
	else:
		var h: float = creature.walking_surface_height(spawn)
		spawn.y = h if is_finite(h) else entry.y
	creature.visible = true
	creature.set("director_kinematic", false)
	var place := creature.global_position
	var gap := Vector2(place.x - entry.x, place.z - entry.z).length()
	if int(river.call("bank_side", place)) != village_side or gap < 7.0 or gap > 45.0 or route.covers(place):
		# not already close behind the player: it comes out of the trees here
		creature.global_position = spawn + Vector3.UP * 0.1
		creature.reset_physics_interpolation()
	print("[Ritual] bridge encounter: the creature comes out on the village bank")


func _drive_bridge(delta: float) -> void:
	if not _owns_creature():
		state = State.VILLAGE_SIDE
		return
	_bridge_time += delta
	var c := creature
	var to_player := player.global_position - c.global_position
	var flat := Vector3(to_player.x, 0, to_player.z)
	c.set("goal", player.global_position)
	match _bridge_step:
		0:  # emerge, face the player, scream
			c.set("director_motion", Vector3.ZERO)
			c._turn_toward(flat.normalized(), delta, 6.0)
			if _bridge_time > 0.7:
				c.scream()
				player.change_mental_health(-5.0)
				_bridge_step = 1
				_bridge_time = 0.0
		1:  # stalk down to the bank, stop short of the log
			if c.is_screaming:
				c.set("director_motion", Vector3.ZERO)
				return
			var to_anchor := Vector3(_bridge_anchor.x - c.global_position.x, 0, _bridge_anchor.z - c.global_position.z)
			if to_anchor.length() < 0.8 or _bridge_time > 9.0:
				c.set("director_motion", Vector3.ZERO)
				_bridge_step = 2
				_bridge_time = 0.0
			else:
				_walk(c, to_anchor.normalized(), 2.0, delta)
		2:  # watch the player cross; back off if they come back
			c._turn_toward(flat.normalized(), delta, 5.0)
			_growl_left -= delta
			if _growl_left <= 0.0:
				_growl_left = randf_range(4.0, 7.0)
				if c.voice:
					c.voice.growl(2.0)
			if flat.length() < 9.0:
				c.scream()
				_walk(c, -flat.normalized(), 2.4, delta)
			else:
				c.set("director_motion", Vector3.ZERO)
			var side := _player_side()
			var crossed: bool = side != 0 and side != village_side and _bridge_under_player() == null
			if (crossed and flat.length() > 30.0) or flat.length() > 60.0 or _bridge_time > 40.0:
				_bridge_step = 3
				_bridge_time = 0.0
		3:  # turn away into the forest
			_walk(c, _bridge_away, 2.6, delta)
			if _bridge_time > 6.0:
				_bridge_route = null
				state = State.HOME_SIDE if _player_side() != village_side else State.VILLAGE_SIDE
				_release_creature()
				_hold_back(state == State.HOME_SIDE)


func _walk(c: CharacterBody3D, dir: Vector3, speed: float, delta: float) -> void:
	var steered: Vector3 = c._steer_toward(dir)
	if steered == Vector3.ZERO:
		steered = dir
	c._turn_toward(steered, delta, 6.0)
	c.set("director_motion", steered * speed)
