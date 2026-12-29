extends RefCounted
## A walkable track over one log crossing, with the same interface as the Drekavac AI's
## BridgeRoute (start, axis, length, heights, distance_along, point_at, covers, entry_index, entry).
## Used by the final chapter when the AI could not build its own route for a log (its builder
## needs the log's collision and dry samples all the way across). Heights come from the log's
## collision where the ray finds it, otherwise from the trunk mesh, so it never fails on streaming.

const ENTRY_EXTENSION := 1.5
const MAX_EXTENSION := 6.0
const TRACK_HALF_WIDTH := 0.65

var terrain: Node
var river: Node
var start := Vector3.ZERO
var axis := Vector3.ZERO
var length := 0.0
var heights := PackedFloat32Array()
var bank_sides := Vector2i.ZERO
var log_node: Node3D


static func build(node: Node3D, terrain_node: Node, river_node: Node, exclusions: Array[RID]):
	var route = load("res://Models/DrekavacCamp/drekavacmountainritual/ritual/scripts/ritual_log_route.gd").new()
	return route if route._setup(node, terrain_node, river_node, exclusions) else null


func _terrain_height(p: Vector3) -> float:
	if terrain and terrain.get("data"):
		return terrain.data.get_height(p)
	return p.y


func _setup(node: Node3D, terrain_node: Node, river_node: Node, exclusions: Array[RID]) -> bool:
	log_node = node
	terrain = terrain_node
	river = river_node
	var mesh := node.get_node_or_null("Model/dead_tree_trunk") as MeshInstance3D
	if not mesh or not mesh.mesh or not river or not river.has_method("bank_side"):
		return false
	var body := node.get_node_or_null("TrunkCollision") as StaticBody3D
	var bounds := mesh.mesh.get_aabb()
	var center := bounds.get_center()
	# the trunk's top line in mesh space (radius from the thinner cross-section axis)
	var radius := minf(bounds.size.y, bounds.size.z) * 0.5
	var a := mesh.to_global(Vector3(bounds.position.x, center.y + radius, center.z))
	var b := mesh.to_global(Vector3(bounds.end.x, center.y + radius, center.z))
	var flat := b - a
	flat.y = 0.0
	if flat.length() < 1.0:
		return false
	axis = flat.normalized()
	# extend each end until it stands on a bank
	var ext_a := ENTRY_EXTENSION
	while ext_a < MAX_EXTENSION and int(river.bank_side(a - axis * ext_a)) == 0:
		ext_a += 0.5
	var ext_b := ENTRY_EXTENSION
	while ext_b < MAX_EXTENSION and int(river.bank_side(b + axis * ext_b)) == 0:
		ext_b += 0.5
	start = a - axis * ext_a
	var end := b + axis * ext_b
	length = flat.length() + ext_a + ext_b
	bank_sides = Vector2i(int(river.bank_side(start)), int(river.bank_side(end)))
	if bank_sides.x == 0 or bank_sides.y == 0 or bank_sides.x == bank_sides.y:
		return false
	var space := node.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, body.collision_layer if body else 1, exclusions)
	var samples := ceili(length / 0.45)
	var hits := 0
	var raised := 0
	var log_from := ext_a
	var log_to := ext_a + flat.length()
	for index in range(samples + 1):
		var d := length * index / samples
		var point := start + axis * d
		var height := _terrain_height(point)
		if d >= log_from - 0.3 and d <= log_to + 0.3:
			# on the log: collision surface if streamed in, otherwise the trunk's top line
			var t := clampf((d - log_from) / maxf(0.01, log_to - log_from), 0.0, 1.0)
			var top := lerpf(a.y, b.y, t)
			query.from = point + Vector3.UP * 6.0
			query.to = point - Vector3.UP * 6.0
			var hit := space.intersect_ray(query)
			if body and hit.get("collider") == body:
				top = (hit.position as Vector3).y
				hits += 1
			height = maxf(height, top) if is_finite(height) else top
		if not is_finite(height):
			height = lerpf(a.y, b.y, clampf((d - log_from) / maxf(0.01, log_to - log_from), 0.0, 1.0))
		# never below the water line: where the trunk dips to the surface the track rides on it
		if river.has_method("is_in_water") and river.is_in_water(Vector3(point.x, height + 0.04, point.z)):
			for k in 120:
				height += 0.02
				if not river.is_in_water(Vector3(point.x, height, point.z)):
					break
			height += 0.04
			raised += 1
		heights.append(height)
	print("[Ritual] log route %s: %.1f m, %d samples, %d on collision, %d lifted above the water" % [node.name, length, heights.size(), hits, raised])
	return true


func distance_along(point: Vector3) -> float:
	return (point - start).dot(axis)


func point_at(distance: float) -> Vector3:
	var along := clampf(distance, 0.0, length)
	var index := along / length * (heights.size() - 1)
	var first := floori(index)
	var second := mini(first + 1, heights.size() - 1)
	var point := start + axis * along
	point.y = lerpf(heights[first], heights[second], index - first)
	return point


func covers(point: Vector3) -> bool:
	if heights.is_empty():
		return false
	var along := distance_along(point)
	if along < 0.0 or along > length:
		return false
	var offset := point - (start + axis * along)
	offset.y = 0.0
	return offset.length_squared() <= TRACK_HALF_WIDTH * TRACK_HALF_WIDTH


func ground_height(point: Vector3) -> float:
	return point_at(distance_along(point)).y if covers(point) else _terrain_height(point)


func entry_index(point: Vector3) -> int:
	var side: int = int(river.bank_side(point))
	if side == 0:
		return -1
	return 0 if side == bank_sides.x else 1


func entry(index: int) -> Vector3:
	return point_at(0.0 if index == 0 else length)
