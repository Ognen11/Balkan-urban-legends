class_name SnowFootprints
extends Node3D
## Footprints that stay in the snow for the whole night.
##
## Everyone in the group "player" leaves them. Anything else can call press(). The Karakundzula reads them:
##   var snow := get_tree().get_first_node_in_group(&"snow_footprints") as SnowFootprints
##   snow.trail(player)               every print of that walker, oldest first
##   snow.newest_near(point, 12.0)    the freshest print within 12 m, or an empty dictionary
##   snow.next_after(a_print, point)  where that walker went next, or an empty dictionary
##   snow.set_weight(player, 1.8)     deeper prints, for a player who carries the monster
## A print is {position, forward, walker, weight, time}; time is on snow.clock, in seconds of play, walker is an instance id.

signal pressed(print_made: Dictionary)

const STRIDE := 0.72
const CELL := 16.0
const PER_BATCH := 128
const SEEN_FROM := 34.0
const LIFT := 0.014  # keeps the card above the ground's small bumps

@export var print_mesh: Mesh
@export var terrain: Terrain3D

var prints: Array[Dictionary] = []
var clock := 0.0  # stands still while the game is paused
var _batches := {}  # cell -> the MultiMesh being filled
var _walkers := {}  # instance id -> {from, left, weight}


func _ready() -> void:
	add_to_group(&"snow_footprints")


func _physics_process(delta: float) -> void:
	clock += delta
	for walker: Node3D in get_tree().get_nodes_in_group(&"player"):
		var state: Dictionary = _walkers.get_or_add(walker.get_instance_id(), {"from": walker.global_position, "left": false, "weight": 1.0})
		var step: Vector3 = (walker.global_position - state.from).slide(Vector3.UP)
		if step.length() < STRIDE:
			continue
		state.from = walker.global_position
		if step.length() > STRIDE * 3.0:  # a respawn, not a step
			continue
		state.left = not state.left
		press(walker, walker.global_position, step.normalized(), state.left, state.weight)


func set_weight(walker: Node3D, weight: float) -> void:
	_walkers.get_or_add(walker.get_instance_id(), {"from": walker.global_position, "left": false, "weight": 1.0}).weight = weight


## Leaves a print under point if that is snow. Floors, steps and the air are skipped.
func press(walker: Node3D, point: Vector3, forward: Vector3, left: bool, weight := 1.0) -> bool:
	var spot := point + forward.cross(Vector3.UP) * (-0.11 if left else 0.11)
	var ground := terrain.data.get_surface_height(spot)
	var feet := point.y
	var body := walker as CharacterBody3D
	if body:
		if not body.get(&"online_replica") and not body.is_on_floor():  # a friend's figure has no physics
			return false
		var shape := body.find_children("*", "CollisionShape3D", false, false)
		if shape and shape[0].shape is CapsuleShape3D:
			feet = shape[0].global_position.y - shape[0].shape.height * 0.5
	if is_nan(ground) or absf(feet - ground) > 0.22:
		return false
	# A house floor or a step lies just above the snow: feet on it leave nothing below.
	var under := PhysicsRayQueryParameters3D.create(Vector3(spot.x, feet + 0.3, spot.z), Vector3(spot.x, feet - 0.4, spot.z), 1)
	if body:
		under.exclude = [body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(under)
	if hit and not hit.collider is Terrain3D:
		return false
	spot.y = ground
	var up := terrain.data.get_normal(spot)
	var pose := Basis.looking_at(forward.slide(up).normalized(), up)
	_draw(Transform3D(pose, spot + up * LIFT), Color(weight, 1.0 if left else 0.0, 0))
	var made := {"position": spot, "forward": forward, "walker": walker.get_instance_id(), "weight": weight, "time": clock}
	prints.append(made)
	pressed.emit(made)
	return true


func trail(walker: Node3D) -> Array[Dictionary]:
	var id := walker.get_instance_id()
	return prints.filter(func(p: Dictionary) -> bool: return p.walker == id)


## Only prints made after `since` count.
func newest_near(point: Vector3, radius: float, since := -1.0) -> Dictionary:
	for i in range(prints.size() - 1, -1, -1):
		if prints[i].time <= since:
			break
		if prints[i].position.distance_to(point) <= radius:
			return prints[i]
	return {}


## The same walker's next print. Where their trail comes back past `point`, the freshest one there, to skip the loop.
func next_after(made: Dictionary, point: Vector3) -> Dictionary:
	var next := {}
	for i in range(prints.size() - 1, -1, -1):
		if prints[i].time <= made.time:
			break
		if prints[i].walker == made.walker:
			next = prints[i]
			if next.position.distance_to(point) < 1.5:
				break
	return next


## One draw call per 16 m square and 128 prints, and nothing for squares that are far away.
func _draw(where: Transform3D, look: Color) -> void:
	var cell := Vector2i((Vector2(where.origin.x, where.origin.z) / CELL).floor())
	var batch: MultiMesh = _batches.get(cell)
	if not batch or batch.visible_instance_count == PER_BATCH:
		batch = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = print_mesh
		batch.instance_count = PER_BATCH
		batch.visible_instance_count = 0
		_batches[cell] = batch
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = batch
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.position = Vector3((cell.x + 0.5) * CELL, where.origin.y, (cell.y + 0.5) * CELL)
		shown.custom_aabb = AABB(Vector3(-CELL, -CELL, -CELL) * 0.6, Vector3.ONE * CELL * 1.2)
		shown.visibility_range_end = SEEN_FROM
		add_child(shown)
		batch.set_meta(&"origin", shown.position)
	batch.set_instance_transform(batch.visible_instance_count, where.translated(-batch.get_meta(&"origin")))
	batch.set_instance_custom_data(batch.visible_instance_count, look)
	batch.visible_instance_count += 1
