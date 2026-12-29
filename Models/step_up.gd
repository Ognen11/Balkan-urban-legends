extends RefCounted
## Lifts a walking body onto real steps (a near-vertical riser with a level top).
## Slopes and rocks are left to move_and_slide: treating them as steps made the body hop
## up steep faces in small jerks, as if they were a staircase.

## Steepest a "riser" may lean back: 0.42 is a face of about 65 degrees or steeper.
const RISER_MAX_UP := 0.42
## Flattest a tread may tilt: about 37 degrees.
const TREAD_MIN_UP := 0.80
const PROBE_OFFSETS: Array[float] = [0.0, -0.24, 0.24]

## How far past the edge the body may be set down. A capsule that only just reaches a step rests on
## the edge itself, and its rounded bottom then feels a steep slope instead of the flat tread.
const REACH_STEPS: Array[float] = [0.0, 0.03, 0.06, 0.09, 0.12, 0.16]
## Look at least this far ahead. The first frames from a standstill move only about a centimetre.
const MIN_LOOK := 0.03

## The first thing in the way in the last climb(). The Drekavac reads it for his wide body.
var obstruction := KinematicCollision3D.new()
var _beside := KinematicCollision3D.new()
var landing := KinematicCollision3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


## Raises the body onto a step in its way. Returns the height it was lifted, 0 when there is no step.
func climb(body: CharacterBody3D, motion: Vector3, max_height: float) -> float:
	if body.velocity.y > 0.01 or motion.length_squared() < 0.000001:
		return 0.0
	# Pressed against an edge the body can lose the floor for a moment. Close to the ground still counts.
	if not body.is_on_floor() and not body.test_move(body.global_transform, Vector3.DOWN * 0.1):
		return 0.0
	var walkable := cos(body.floor_max_angle)
	var heading := motion
	for attempt in 3:
		var hit := obstruction if attempt == 0 else _beside
		var look := heading.normalized() * maxf(heading.length(), MIN_LOOK)
		if not body.test_move(body.global_transform, look, hit, 0.001, false, 4):
			return 0.0
		var wall := Vector3.ZERO
		for i in hit.get_collision_count():
			var normal := hit.get_normal(i)
			if normal.y >= walkable:
				continue
			if _is_step(body, look, hit.get_position(i), max_height):
				var rise := _step_onto(body, heading, max_height, walkable)
				if rise > 0.0:
					return rise
				continue
			if wall.is_zero_approx():
				wall = normal.slide(Vector3.UP).normalized()
		# Brushing along a wall or railing hides the step ahead: look again in the direction left over.
		if wall.is_zero_approx() or heading.dot(wall) >= 0.0:
			return 0.0
		heading = heading.slide(wall)
		if heading.length_squared() < 0.000001:
			return 0.0
	return 0.0


## Lifts, moves over the edge and sets down, at the shortest reach that gives a firm stand.
func _step_onto(body: CharacterBody3D, motion: Vector3, max_height: float, walkable: float) -> float:
	var lift := Vector3.UP * max_height
	if body.test_move(body.global_transform, lift, landing):
		lift = Vector3.UP * maxf(0.0, landing.get_travel().y - 0.005)  # low ceiling above the stairs
		if lift.y < 0.03:
			return 0.0
	var raised := body.global_transform.translated(lift)
	var forward := motion.normalized()
	for extra in REACH_STEPS:
		var over := forward * (maxf(motion.length(), MIN_LOOK) + extra)
		if body.test_move(raised, over, landing):
			# A wall beside the step: go up along it, the way walking slides along it.
			var along := forward.slide(landing.get_normal().slide(Vector3.UP).normalized())
			if along.length() < 0.15:
				return 0.0  # straight into the wall
			over = along.normalized() * (maxf(motion.length() * along.length(), MIN_LOOK) + extra)
			if body.test_move(raised, over):
				return 0.0
		if not body.test_move(raised.translated(over), -lift, landing) or landing.get_normal().y < walkable:
			continue
		var rise := lift.y + landing.get_travel().y
		if rise < 0.018:
			continue
		body.global_position += Vector3.UP * (rise + 0.012) + over - motion.project(over)
		return rise + 0.012
	return 0.0


## Velocity with the part that pushes into a slope too steep to stand on removed. Without this,
## move_and_slide turns a run at a steep face into upward speed: the body lifts, loses the floor,
## drops back and starts again, hopping in place. Faces are followed sideways like a wall, and in
## a corner between a slope and a wall the body simply stops.
func hold_off_steep(body: CharacterBody3D, velocity: Vector3, delta: float) -> Vector3:
	var walkable := cos(body.floor_max_angle)
	var held := velocity
	var first_wall := Vector3.ZERO
	var steep := false
	for attempt in 3:
		var motion := held.slide(Vector3.UP) * delta
		if motion.length_squared() < 0.0000001 or not body.test_move(body.global_transform, motion, obstruction, 0.001, false, 2):
			break
		var wall := Vector3.ZERO
		for i in obstruction.get_collision_count():
			var normal := obstruction.get_normal(i)
			if normal.y < walkable and normal.y > -0.2:
				var flat := normal.slide(Vector3.UP).normalized()
				if held.dot(flat) < -0.0001:
					wall = flat
					steep = steep or normal.y > 0.05
					break
		if wall.is_zero_approx():
			break
		if first_wall.is_zero_approx():
			first_wall = wall
			# Close the last gap to the face, then press no further into it.
			var into := held.dot(wall) + maxf(0.0, -obstruction.get_travel().dot(wall)) / delta
			held -= wall * minf(into, 0.0)
			if into >= 0.0:
				break
		else:
			held = Vector3(0.0, held.y, 0.0)
			break
	return held if steep else velocity


## A step has an upright face below the contact and a level surface just behind it.
## Rays read the true faces; the rounded capsule only reports a blend of the two.
func _is_step(body: CharacterBody3D, motion: Vector3, contact: Vector3, max_height: float) -> bool:
	var space := body.get_world_3d().direct_space_state
	var forward := motion.slide(Vector3.UP).normalized()
	var side := forward.cross(Vector3.UP)
	_ray.collision_mask = body.collision_mask
	_ray.exclude = [body.get_rid()]
	var ahead := (contact - body.global_position).slide(Vector3.UP).dot(forward)
	for offset in PROBE_OFFSETS:
		# Down onto the tread, just past the edge that was touched.
		var beyond := contact + side * offset + forward * 0.05
		_ray.from = beyond + Vector3.UP * (max_height + 0.06)
		_ray.to = beyond - Vector3.UP * 0.06
		var tread := space.intersect_ray(_ray)
		if tread.is_empty() or tread.normal.y < TREAD_MIN_UP:
			continue
		# The rounded bottom of a capsule could otherwise ride up ledges higher than the limit.
		if tread.position.y - _feet_height(body) > max_height + 0.03:
			continue
		# Forward into the riser, a little below the tread.
		var level: float = tread.position.y - 0.045
		var start := Vector3(beyond.x, level, beyond.z) - forward * (maxf(ahead, 0.0) + 0.05)
		_ray.from = start
		_ray.to = start + forward * (maxf(ahead, 0.0) + 0.24)
		var riser := space.intersect_ray(_ray)
		if riser.is_empty():
			continue
		# Upright, or a walkable ramp that ends in a small lip under a flat floor (Baba Roga's cellar stairs).
		if absf(riser.normal.y) <= RISER_MAX_UP or (tread.normal.y > 0.995 and riser.normal.y >= cos(body.floor_max_angle)):
			return true
	return false


## World height of the lowest point of the body's collision shapes.
func _feet_height(body: CharacterBody3D) -> float:
	var lowest := INF
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		var origin := body.global_transform * body.shape_owner_get_transform(owner_id).origin
		for i in body.shape_owner_get_shape_count(owner_id):
			var shape := body.shape_owner_get_shape(owner_id, i)
			var half := 0.0
			if shape is CapsuleShape3D or shape is CylinderShape3D:
				half = shape.height * 0.5
			elif shape is SphereShape3D:
				half = shape.radius
			elif shape is BoxShape3D:
				half = shape.size.y * 0.5
			else:
				continue
			lowest = minf(lowest, origin.y - half * body.global_basis.get_scale().y)
	return lowest if lowest < INF else body.global_position.y
