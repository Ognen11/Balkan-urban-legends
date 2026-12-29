extends RefCounted

const ENTRY_EXTENSION := 1.5
const TRACK_HALF_WIDTH := 0.65
## The trunks dip under the surface in the middle of the river. Wading along one is fine up to here.
const WADING_DEPTH := 0.55

var terrain: Terrain3D
var river: MeshInstance3D
var trunk: StaticBody3D
var start := Vector3.ZERO
var axis := Vector3.ZERO
var length := 0.0
var heights := PackedFloat32Array()
var bank_sides := Vector2i.ZERO


func setup(log_node: Node3D, terrain_node: Terrain3D, river_node: MeshInstance3D, exclusions: Array[RID]) -> void:
	terrain = terrain_node
	river = river_node
	if not log_node:
		return
	var mesh := log_node.get_node("Model/dead_tree_trunk") as MeshInstance3D
	var body := log_node.get_node("TrunkCollision") as StaticBody3D
	trunk = body
	var bounds := mesh.mesh.get_aabb()
	var center := bounds.get_center()
	start = mesh.to_global(Vector3(bounds.position.x, center.y, center.z))
	var end := mesh.to_global(Vector3(bounds.end.x, center.y, center.z))
	var flat := end - start
	flat.y = 0.0
	axis = flat.normalized()
	start -= axis * ENTRY_EXTENSION
	length = flat.length() + ENTRY_EXTENSION * 2.0
	bank_sides = Vector2i(river.bank_side(start), river.bank_side(end + axis * ENTRY_EXTENSION))
	if bank_sides.x == 0 or bank_sides.x != -bank_sides.y:
		return
	var space := body.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, body.collision_layer, exclusions)
	var samples := ceili(length / 0.45)
	for index in range(samples + 1):
		var point := start + axis * (length * index / samples)
		query.from = point + Vector3.UP * 8.0
		query.to = point - Vector3.UP * 8.0
		var hit := space.intersect_ray(query)
		var height: float = terrain.data.get_height(point)
		var on_trunk: bool = hit.get("collider") == body
		if on_trunk:
			var surface: Vector3 = hit.position
			height = maxf(height, surface.y) if is_finite(height) else surface.y
		point.y = height
		if not is_finite(height) or river.is_in_water(point + Vector3.UP * (WADING_DEPTH if on_trunk else 0.0), 0.015):
			heights.clear()
			return
		heights.append(height)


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
	return point_at(distance_along(point)).y if covers(point) else terrain.data.get_height(point)


func entry_index(point: Vector3) -> int:
	var side: int = river.bank_side(point)
	if side == 0:
		return -1
	return 0 if side == bank_sides.x else 1


func entry(index: int) -> Vector3:
	return point_at(0.0 if index == 0 else length)
