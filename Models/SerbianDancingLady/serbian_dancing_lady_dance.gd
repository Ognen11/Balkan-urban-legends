extends CharacterBody3D

enum State { PATROL, DANCING }

const DANCE: StringName = &"SerbianDance"
const WALK: StringName = &"StreetWalk"
const CitySightLines = preload("res://Models/SerbianDancingLady/city_sight_lines.gd")
const EYE_HEIGHT := 1.50
const TORSO_HEIGHT := 1.15
const WAYPOINT_RADIUS := 0.12
const RESET_DELAY := 6.0

@export var patrol_waypoints := PackedVector3Array()
@export var walk_speed := 0.83
@export var sight_range := 38.0

@onready var animation_player: AnimationPlayer = $Visual/AnimationPlayer
@onready var body_shape: CollisionShape3D = $CollisionShape3D

var _state := State.PATROL
var _sight := CitySightLines.new()
var _player: CharacterBody3D
var _camera: Camera3D
var _excluded: Array[RID] = []
var _waypoint := 0
var _patrol_position: Vector3
var _watched := false
var _teleported := false
var _unseen_time := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	animation_player.get_animation(DANCE).loop_mode = Animation.LOOP_LINEAR
	if patrol_waypoints.is_empty():
		animation_player.play(DANCE)
		set_physics_process(false)
		return
	animation_player.get_animation(WALK).loop_mode = Animation.LOOP_LINEAR
	_sight.index_buildings(get_parent())
	floor_snap_length = 0.25
	animation_player.play(WALK)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
		if _player:
			_camera = _player.get_node_or_null(^"Head/Camera3D") as Camera3D
			_excluded.assign([get_rid(), _player.get_rid()])
	if _camera and _camera.current:
		_update_encounter(delta)
	if _state == State.PATROL:
		_follow_street(delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= _gravity * delta
	move_and_slide()


func _follow_street(delta: float) -> void:
	var destination := get_parent_node_3d().to_global(patrol_waypoints[_waypoint])
	var offset := (destination - global_position).slide(Vector3.UP)
	if offset.length_squared() < WAYPOINT_RADIUS * WAYPOINT_RADIUS:
		_waypoint = (_waypoint + 1) % patrol_waypoints.size()
		destination = get_parent_node_3d().to_global(patrol_waypoints[_waypoint])
		offset = (destination - global_position).slide(Vector3.UP)
	var direction := offset.normalized()
	_face(direction, 1.0 - exp(-9.0 * delta))
	var speed := minf(walk_speed, offset.length() / delta)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed


func _update_encounter(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var camera_position := _camera.global_position
	var to_player := camera_position - (global_position + Vector3.UP * EYE_HEIGHT)
	var in_range := to_player.length_squared() <= sight_range * sight_range
	var watching_direction := _in_view(global_position)
	var seeing_player := false
	if in_range and (_state == State.DANCING or watching_direction
			or (-global_basis.z).dot(to_player.normalized()) >= 0.18
			or to_player.length_squared() < 2.25):
		seeing_player = _sight.can_see(space, global_position + Vector3.UP * EYE_HEIGHT,
			camera_position, _excluded)
		if (_state == State.DANCING or watching_direction) and not seeing_player:
			seeing_player = _sight.can_see(space, global_position + Vector3.UP * TORSO_HEIGHT,
				camera_position, _excluded)
	var seen := watching_direction and seeing_player
	if _state == State.PATROL:
		if not seeing_player:
			return
		_patrol_position = global_position
		_state = State.DANCING
		_watched = false
		_unseen_time = 0.0
		_face(to_player, 1.0)
		animation_player.play(DANCE, 0.12)

	if seen:
		_watched = true
		_unseen_time = 0.0
	elif _watched and not watching_direction and seeing_player:
		if _teleport_to_player(space):
			_watched = false
			_teleported = true
			_unseen_time = 0.0
	elif not seeing_player:
		_unseen_time += delta
		if _unseen_time >= RESET_DELAY:
			_resume_patrol(space)


func _in_view(position: Vector3) -> bool:
	return (_camera.is_position_in_frustum(position + Vector3.UP * EYE_HEIGHT)
		or _camera.is_position_in_frustum(position + Vector3.UP * TORSO_HEIGHT))


func _face(direction: Vector3, weight: float) -> void:
	if direction.slide(Vector3.UP).length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), weight)


func _teleport_to_player(space: PhysicsDirectSpaceState3D) -> bool:
	var away := _camera.global_basis.z.slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = _player.global_basis.z.slide(Vector3.UP).normalized()
	var player_floor := _find_floor(space, _player.global_position + Vector3.UP * 0.35)
	if player_floor.is_empty():
		return false
	var player_ground: Vector3 = player_floor.position
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = body_shape.shape
	shape_query.collision_mask = collision_mask
	shape_query.exclude = [get_rid()]
	for radius in [1.55, 1.12, 0.78]:
		for angle in [0.0, 0.57, -0.57, 1.13, -1.13, 1.57, -1.57, PI]:
			var horizontal := away.rotated(Vector3.UP, angle) * float(radius)
			var floor_hit := _find_floor(space, player_ground + horizontal + Vector3.UP * 0.9)
			if floor_hit.is_empty() or absf(floor_hit.position.y - player_ground.y) > 0.42:
				continue
			var landing: Vector3 = floor_hit.position + Vector3.UP * 0.08
			var end_at_chest := landing + Vector3.UP * 0.85
			var approach := PhysicsRayQueryParameters3D.create(player_ground + Vector3.UP * 0.95,
				end_at_chest, collision_mask, _excluded)
			if not space.intersect_ray(approach).is_empty():
				continue
			shape_query.transform = Transform3D(Basis.IDENTITY, landing + body_shape.position)
			if not space.intersect_shape(shape_query, 1).is_empty():
				continue
			global_position = landing
			velocity = Vector3.ZERO
			_face(_player.global_position - landing, 1.0)
			reset_physics_interpolation()
			return true
	return false


func _find_floor(space: PhysicsDirectSpaceState3D, start: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 2.3,
		collision_mask, _excluded)
	var hit := space.intersect_ray(ray)
	return hit if not hit.is_empty() and hit.normal.y > 0.7 else {}


func _resume_patrol(space: PhysicsDirectSpaceState3D) -> void:
	if _teleported:
		if _in_view(_patrol_position) and _sight.can_see(space, _camera.global_position,
				_patrol_position + Vector3.UP * TORSO_HEIGHT, _excluded):
			return
		global_position = _patrol_position
		velocity = Vector3.ZERO
		reset_physics_interpolation()
	_state = State.PATROL
	_teleported = false
	_watched = false
	animation_player.play(WALK, 0.20)
