extends RefCounted
## The lie of the land as he knows it: a coarse map of the whole playable area, both banks and the
## mountain, with every slope he can climb and the winding trail to the sanctuary marked on it.
##
## drekavac_path.gd finds the way around the next trees and walls; this decides which side of the
## mountain to go up in the first place. The map is measured over the first seconds of the level, a
## little every frame, and routes are searched on a worker thread, so neither can cost a visible frame.

const WorldBounds := preload("res://Models/DrekavacCamp/worldbounds/scripts/world_bounds.gd")
const CELL := 5.0
## Below this the ground is too steep to stand on (the body's limit is 45 degrees, 0.707).
const MIN_UP := 0.71
const GROUND_COST := 1.35
const TRAIL_COST := 1.0
const CROWDED_COST := 3.0
const SANCTUARY_RADIUS := 36.0
const TROUBLE_COST := 14.0

var ready := false
var route := PackedVector3Array()
var searching := false
## Centre of the Forgotten Sanctuary, INF when the level has none.
var sanctuary := Vector3.INF

var _creature: CharacterBody3D
var _grid := AStarGrid2D.new()
var _size := Vector2i.ZERO
var _corner := Vector2.ZERO
var _row := 0
var _column := 0
var _pins: Dictionary = {}          # cell -> the exact point of the trail in it
var _trail := PackedVector3Array()
var _task := -1
var _found := PackedVector2Array()
var _to := Vector3.ZERO
var _troubles: Array[Vector2i] = []
var _probe := PhysicsShapeQueryParameters3D.new()


func _init(body: CharacterBody3D) -> void:
	_creature = body
	var rect: Rect2 = WorldBounds.RECT.grow(-6.0)
	_corner = rect.position
	_size = Vector2i((rect.size / CELL).floor())
	_grid.region = Rect2i(Vector2i.ZERO, _size)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	_grid.update()
	var shape := SphereShape3D.new()
	shape.radius = 0.9
	_probe.shape = shape
	_probe.collision_mask = 1
	var mountain := body.get_tree().get_first_node_in_group(&"drekavac_mountain") as Node3D
	if not mountain:
		return
	var holy := mountain.get_node_or_null("ForgottenSanctuary") as Node3D
	if holy:
		sanctuary = holy.global_position
	var path := mountain.get_node_or_null("MountainPaths/MainWindingPath/RouteCurve") as Path3D
	if path and path.curve:
		for distance in range(0, int(path.curve.get_baked_length() * 2.0)):
			_trail.append(path.to_global(path.curve.sample_baked(distance * 0.5)))


## Measures the next piece of the map. Costs about `budget` microseconds.
func survey(budget: int) -> void:
	if ready:
		return
	var until := Time.get_ticks_usec() + budget
	while Time.get_ticks_usec() < until:
		for step in 8:
			_measure(Vector2i(_column, _row))
			_column += 1
			if _column >= _size.x:
				_column = 0
				_row += 1
				if _row >= _size.y:
					_mark_trail()
					ready = true
					return


func _measure(cell: Vector2i) -> void:
	var at := centre(cell)
	var data: Terrain3DData = _creature.terrain.data
	if _creature.river.is_over_channel(at, 1.6):
		_grid.set_point_solid(cell)
		return
	var up: float = data.get_normal(at).y
	var side: float = data.get_normal(at + Vector3(1.7, 0.0, 1.7)).y
	var other: float = data.get_normal(at - Vector3(1.7, 0.0, 1.7)).y
	var steep := int(up < MIN_UP) + int(side < MIN_UP) + int(other < MIN_UP)
	if not is_finite(up) or steep >= 2:
		_grid.set_point_solid(cell)
		return
	if sanctuary.is_finite() and Vector2(at.x - sanctuary.x, at.z - sanctuary.z).length() < SANCTUARY_RADIUS:
		_grid.set_point_solid(cell)   # the trail through the gate is opened again below
		return
	var cost := GROUND_COST + (1.0 - (up + side + other) / 3.0) * 9.0 + steep * 4.0
	at.y = data.get_height(at) + 1.7
	_probe.transform.origin = at
	if not _creature.get_world_3d().direct_space_state.intersect_shape(_probe, 1).is_empty():
		cost += CROWDED_COST          # a house, a wall, a boulder: passable, but he would rather go around
	_grid.set_point_weight_scale(cell, cost)


func _mark_trail() -> void:
	for point in _trail:
		var cell := cell_at(point)
		if not _grid.is_in_boundsv(cell):
			continue
		_grid.set_point_solid(cell, false)
		_grid.set_point_weight_scale(cell, TRAIL_COST)
		var middle := centre(cell)
		if not _pins.has(cell) or _flat(point, middle) < _flat(_pins[cell], middle):
			_pins[cell] = point


func centre(cell: Vector2i) -> Vector3:
	return Vector3(_corner.x + (cell.x + 0.5) * CELL, 0.0, _corner.y + (cell.y + 0.5) * CELL)


func cell_at(point: Vector3) -> Vector2i:
	return Vector2i(floori((point.x - _corner.x) / CELL), floori((point.z - _corner.y) / CELL))


func is_open(point: Vector3) -> bool:
	var cell := cell_at(point)
	return _grid.is_in_boundsv(cell) and (not ready or not _grid.is_point_solid(cell))


func in_sanctuary(point: Vector3, margin := 0.0) -> bool:
	return sanctuary.is_finite() and _flat(point, sanctuary) < SANCTUARY_RADIUS + margin


## Starts looking for a way. Both ends must be on the same bank: the logs are crossed separately.
func search(from: Vector3, to: Vector3) -> bool:
	if not ready or searching:
		return false
	var start := _nearest_open(cell_at(from))
	var end := _nearest_open(cell_at(to))
	if start.x < 0 or end.x < 0:
		return false
	_to = to
	searching = true
	_task = WorkerThreadPool.add_task(_solve.bind(start, end), false, "Drekavac route")
	return true


func _solve(start: Vector2i, end: Vector2i) -> void:
	_found = PackedVector2Array()
	for cell in _grid.get_id_path(start, end, true):
		_found.append(Vector2(cell))


## True on the frame a finished route becomes available.
func collect() -> bool:
	if not searching or not WorkerThreadPool.is_task_completed(_task):
		return false
	finish()
	route = _points(_found)
	return true


## Never leave a search running behind a freed creature.
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	searching = false


## The same, answered at once. For the ritual, which lays out his whole way in one go.
func route_now(from: Vector3, to: Vector3) -> PackedVector3Array:
	finish()
	while not ready:
		survey(20000)
	var start := _nearest_open(cell_at(from))
	var end := _nearest_open(cell_at(to))
	if start.x < 0 or end.x < 0:
		return PackedVector3Array()
	_to = to
	_solve(start, end)
	return _points(_found)


func _points(cells: PackedVector2Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for index in cells.size():
		var cell := Vector2i(cells[index])
		var at: Vector3 = _pins.get(cell, centre(cell))
		at.y = _creature.walking_surface_height(at)
		out.append(at)
	if not out.is_empty() and _flat(out[-1], _to) < CELL * 1.5:
		out[-1] = _to
	return out


## Something the map does not show stopped him here. Remember it and prefer another way.
func trouble(point: Vector3) -> void:
	var cell := cell_at(point)
	if not ready or searching or not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell):
		return
	_grid.set_point_weight_scale(cell, _grid.get_point_weight_scale(cell) + TROUBLE_COST)
	_troubles.append(cell)
	if _troubles.size() > 40:
		var old: Vector2i = _troubles.pop_front()
		_grid.set_point_weight_scale(old, maxf(TRAIL_COST, _grid.get_point_weight_scale(old) - TROUBLE_COST))


func _nearest_open(cell: Vector2i) -> Vector2i:
	cell = cell.clamp(Vector2i.ZERO, _size - Vector2i.ONE)
	if not _grid.is_point_solid(cell):
		return cell
	for ring in range(1, 12):
		var best := Vector2i(-1, -1)
		var best_distance := INF
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var near := cell + Vector2i(x, y)
				var distance := Vector2(x, y).length()
				if _grid.is_in_boundsv(near) and not _grid.is_point_solid(near) and distance < best_distance:
					best = near
					best_distance = distance
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
