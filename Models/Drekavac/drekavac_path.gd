extends RefCounted
## Finds a way on foot around everything solid: walls, trunks, rocks, fences, furniture, steep ground.
##
## A* over a local grid that is only looked at where the search goes. Every cell is tested with a body
## a little wider than the creature and the player it may be dragging, so a route that exists here can
## really be walked. The search is spread over physics frames.

const CELL := 0.8
const RADIUS := 0.60
const TIGHT_RADIUS := 0.47       # second try: doorways and gaps he can only just get through
const BODY_HEIGHT := 1.80
const FOOT_CLEARANCE := 0.55     # low enough to matter, high enough to ignore kerbs and roots
const MAX_RISE := 0.62           # between two cells
const REACH := 26.0              # farther goals are approached in legs
const MAX_NODES := 1500
const GOAL_NEAR := 0.9
const SCAR_TIME := 6.0

class Step:
	var key: Vector2i
	var height: float
	var cost: float
	var score: float
	var from: Step
	var closed := false

var creature: CharacterBody3D
var points := PackedVector3Array()
var searching := false
## True when the last finished route ends at the goal, false when it only gets closer.
var complete := false
var found := false

var _origin := Vector3.ZERO
var _goal := Vector3.ZERO
var _goal_key := Vector2i.ZERO
var _steps: Dictionary = {}
var _heap: Array[Step] = []
var _best: Step
var _expanded := 0
var _tight := false
var _asked := Vector3.ZERO
var _tests: Dictionary = {}
var _scars: Array = []           # [position, expires_ms]: places that turned out to be impassable
var _shape := CapsuleShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _down := PhysicsRayQueryParameters3D.new()

const NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


func _init(body: CharacterBody3D) -> void:
	creature = body
	_shape.height = BODY_HEIGHT
	_query.shape = _shape
	_query.collision_mask = 1
	_down.collision_mask = 1


func clear() -> void:
	points = PackedVector3Array()
	searching = false
	found = false
	complete = false


func scar(point: Vector3) -> void:
	_scars.append([point, Time.get_ticks_msec() + int(SCAR_TIME * 1000.0)])
	_tests.clear()


func request(goal: Vector3, tight := false) -> void:
	_tight = tight
	_shape.radius = TIGHT_RADIUS if tight else RADIUS
	_asked = goal
	_origin = creature.global_position
	var offset := goal - _origin
	offset.y = 0.0
	if offset.length() > REACH:
		goal = _origin + offset.normalized() * REACH
	_goal = goal
	_goal_key = _key(goal)
	_steps.clear()
	_heap.clear()
	_tests.clear()
	var now := Time.get_ticks_msec()
	_scars = _scars.filter(func(entry: Array) -> bool: return entry[1] > now)
	var excluded: Array[RID] = [creature.get_rid()]
	for player: CollisionObject3D in creature.get_tree().get_nodes_in_group(&"player"):
		excluded.append(player.get_rid())
	_query.exclude = excluded
	_down.exclude = excluded
	var start := Step.new()
	start.key = _key(_origin)
	start.height = _origin.y
	start.cost = 0.0
	start.score = _estimate(start.key)
	_steps[start.key] = start
	_push(start)
	_best = start
	_expanded = 0
	searching = true


## Works on the pending search. Returns true on the frame a new route is ready.
func advance(budget: int) -> bool:
	if not searching:
		return false
	while budget > 0:
		if _heap.is_empty() or _expanded >= MAX_NODES:
			return _finish(_best, false)
		var step := _pop()
		if step.closed:
			continue
		step.closed = true
		_expanded += 1
		budget -= 1
		var left := _estimate(step.key)
		if left < _estimate(_best.key):
			_best = step
		if left <= GOAL_NEAR:
			return _finish(step, true)
		for index in NEIGHBOURS.size():
			var direction := NEIGHBOURS[index]
			var key := step.key + direction
			var known: Step = _steps.get(key)
			if known and known.closed:
				continue
			var height := _stand(key, step.height)
			if not is_finite(height) or absf(height - step.height) > MAX_RISE * (1.4 if index > 3 else 1.0):
				continue
			if index > 3 and (not is_finite(_stand(step.key + Vector2i(direction.x, 0), step.height)) \
					or not is_finite(_stand(step.key + Vector2i(0, direction.y), step.height))):
				continue  # no squeezing diagonally past a corner
			var length := CELL * (1.4142 if index > 3 else 1.0)
			var cost := step.cost + length + absf(height - step.height) * 0.8
			if known and known.cost <= cost:
				continue
			var next := known if known else Step.new()
			next.key = key
			next.height = height
			next.cost = cost
			next.score = cost + _estimate(key) * 1.12
			next.from = step
			_steps[key] = next
			_push(next)
	return false


func _finish(end: Step, reached: bool) -> bool:
	if not reached and not _tight and _estimate(end.key) > _estimate(_key(_origin)) - 3.0:
		request(_asked, true)
		return false
	searching = false
	complete = reached
	var raw := PackedVector3Array()
	var step := end
	while step and step.from:
		raw.append(_point(step.key, step.height))
		step = step.from
	raw.reverse()
	if reached and raw.size() > 0 and walkable(raw[-1], _goal):
		raw.append(_goal)
	points = _straighten(raw)
	found = not points.is_empty()
	return true


## Drops corners that can be cut in a straight, clear line.
func _straighten(raw: PackedVector3Array) -> PackedVector3Array:
	if raw.size() < 2:
		return raw
	var out := PackedVector3Array()
	var anchor := creature.global_position
	var index := 0
	while index < raw.size():
		var far := index
		for ahead in range(mini(index + 9, raw.size() - 1), index, -1):
			if walkable(anchor, raw[ahead]):
				far = ahead
				break
		out.append(raw[far])
		anchor = raw[far]
		index = far + 1
	return out


## True when the body fits along the whole straight line and the ground carries it.
func walkable(from: Vector3, to: Vector3) -> bool:
	var flat := to - from
	flat.y = 0.0
	var length := flat.length()
	var count := maxi(1, ceili(length / 0.45))
	var height := from.y
	for index in range(1, count + 1):
		var point := from + flat * (float(index) / count)
		var next := _stand_at(point, height)
		if not is_finite(next) or absf(next - height) > 0.42:
			return false
		height = next
	return true


## True when the body has room at a point standing on (or near) that height.
func has_room(point: Vector3) -> bool:
	return is_finite(_stand_at(point, point.y))


func _stand(key: Vector2i, near_height: float) -> float:
	# The same column can hold a floor and the ground under it, so remember it per storey.
	var slot := Vector3i(key.x, roundi(near_height / 1.5), key.y)
	if _tests.has(slot):
		return _tests[slot]
	var height := _stand_at(_point(key, near_height), near_height)
	_tests[slot] = height
	return height


## Height a body could stand at here, or NAN when it cannot.
func _stand_at(point: Vector3, near_height: float) -> float:
	if not creature.may_walk_at(point):
		return NAN
	for entry: Array in _scars:
		var from_scar: Vector3 = entry[0] - point
		if absf(from_scar.y) < 2.0 and from_scar.x * from_scar.x + from_scar.z * from_scar.z < 0.7:
			return NAN
	var space := creature.get_world_3d().direct_space_state
	_down.from = Vector3(point.x, near_height + 1.05, point.z)
	_down.to = Vector3(point.x, near_height - 1.6, point.z)
	var hit := space.intersect_ray(_down)
	var height: float = hit.position.y if not hit.is_empty() else creature.walking_surface_height(point)
	if not hit.is_empty() and hit.normal.y < 0.62:
		return NAN
	if not is_finite(height) or absf(height - near_height) > 1.7:
		return NAN
	if hit.is_empty() and creature.ground_slope(point) < 0.70:
		return NAN
	_query.transform.origin = Vector3(point.x, height + FOOT_CLEARANCE + BODY_HEIGHT * 0.5, point.z)
	return NAN if not space.intersect_shape(_query, 1).is_empty() else height


func _key(point: Vector3) -> Vector2i:
	return Vector2i(roundi((point.x - _origin.x) / CELL), roundi((point.z - _origin.z) / CELL))


func _point(key: Vector2i, height: float) -> Vector3:
	return Vector3(_origin.x + key.x * CELL, height, _origin.z + key.y * CELL)


func _estimate(key: Vector2i) -> float:
	return Vector2(_origin.x + key.x * CELL - _goal.x, _origin.z + key.y * CELL - _goal.z).length()


# A small binary heap: the open list is popped far more often than Array.sort could keep up with.
func _push(step: Step) -> void:
	_heap.append(step)
	var index := _heap.size() - 1
	while index > 0:
		var parent := (index - 1) >> 1
		if _heap[parent].score <= _heap[index].score:
			break
		var other := _heap[parent]
		_heap[parent] = _heap[index]
		_heap[index] = other
		index = parent


func _pop() -> Step:
	var top := _heap[0]
	var last: Step = _heap.pop_back()
	if not _heap.is_empty():
		_heap[0] = last
		var index := 0
		while true:
			var child := index * 2 + 1
			if child >= _heap.size():
				break
			if child + 1 < _heap.size() and _heap[child + 1].score < _heap[child].score:
				child += 1
			if _heap[index].score <= _heap[child].score:
				break
			var other := _heap[child]
			_heap[child] = _heap[index]
			_heap[index] = other
			index = child
	return top
