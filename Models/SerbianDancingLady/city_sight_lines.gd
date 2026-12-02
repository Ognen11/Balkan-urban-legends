extends RefCounted

const WALL_MASK := 1
const PANE_OFFSET := 0.32
const RAY_CLEARANCE := 0.008

class GlazedMesh:
	var transform: Transform3D
	var inverse: Transform3D
	var bounds: AABB
	var glass := PackedVector3Array()
	var frame := PackedVector3Array()

var _windows_by_building: Dictionary[Node, Array] = {}


func index_buildings(level: Node) -> void:
	for building in level.get_children():
		var facade := building.get_node_or_null(^"Exterior")
		if not facade or not building.has_node(^"Collisions"):
			continue
		var windows: Array[GlazedMesh] = []
		for node in facade.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			var window := _read_window(mesh_node)
			if window:
				windows.append(window)
		if not windows.is_empty():
			_windows_by_building[building] = windows


func can_see(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		excluded: Array[RID]) -> bool:
	var direction := from.direction_to(to)
	var start := from
	var ray := PhysicsRayQueryParameters3D.create(start, to, WALL_MASK, excluded)
	ray.hit_from_inside = true
	for pass_index in 8:
		ray.from = start
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return true
		var collider := hit.collider as StaticBody3D
		if not collider or collider.name != &"Collisions":
			return false
		var windows: Array = _windows_by_building.get(collider.get_parent(), [])
		if windows.is_empty():
			return false
		var owner_id := collider.shape_find_owner(hit.shape)
		var wall := collider.shape_owner_get_owner(owner_id) as CollisionShape3D
		if not wall or not wall.shape is BoxShape3D:
			return false
		var name_string := String(wall.name)
		if not (name_string.begins_with("Facade_") or name_string.begins_with("Storey_")):
			return false
		var half_size: Vector3 = wall.shape.size * 0.5
		var inverse := wall.global_transform.affine_inverse()
		var point_in_wall: Vector3 = inverse * hit.position
		var local_direction := inverse.basis * direction
		# Find the far face of this one facade box. Other shapes on the same
		# physics body still get tested by the next ray.
		var exit_distance := INF
		for axis in 3:
			var component := local_direction[axis]
			if absf(component) > 0.00001:
				var face := half_size[axis] * signf(component)
				exit_distance = minf(exit_distance, (face - point_in_wall[axis]) / component)
		var entry: Vector3 = hit.position
		var exit := entry + direction * maxf(exit_distance, 0.0)
		if not _has_clear_pane(windows, entry, exit, direction, wall):
			return false
		start = exit + direction * RAY_CLEARANCE
		if direction.dot(to - start) <= 0.0:
			return true
	return false


func _read_window(instance: MeshInstance3D) -> GlazedMesh:
	var mesh := instance.mesh as ArrayMesh
	if not mesh:
		return null
	var glass_surfaces := PackedInt32Array()
	for surface in mesh.get_surface_count():
		var material := instance.get_active_material(surface) as BaseMaterial3D
		if (material and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				and String(material.resource_name).to_lower().contains("glass")):
			glass_surfaces.append(surface)
	if glass_surfaces.is_empty():
		return null
	var window := GlazedMesh.new()
	window.transform = instance.global_transform
	window.inverse = window.transform.affine_inverse()
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array()
		var triangles := PackedVector3Array()
		if indices.is_empty():
			triangles = vertices
		else:
			triangles.resize(indices.size())
			for i in indices.size():
				triangles[i] = vertices[indices[i]]
		if surface in glass_surfaces:
			window.glass.append_array(triangles)
		else:
			window.frame.append_array(triangles)
	if window.glass.is_empty():
		return null
	window.bounds = AABB(window.glass[0], Vector3.ZERO)
	for point in window.glass:
		window.bounds = window.bounds.expand(point)
	window.bounds = window.bounds.grow(RAY_CLEARANCE)
	return window


func _has_clear_pane(windows: Array, entry: Vector3, exit: Vector3,
		direction: Vector3, wall: CollisionShape3D) -> bool:
	var start := entry - direction * PANE_OFFSET
	var end := exit + direction * PANE_OFFSET
	var inverse := wall.global_transform.affine_inverse()
	var shape := wall.shape as BoxShape3D
	var padding := Vector3.ONE * RAY_CLEARANCE
	var depth_axis := 0 if shape.size.x < shape.size.z else 2
	padding[depth_axis] = PANE_OFFSET
	var wall_bounds := AABB(-shape.size * 0.5 - padding, shape.size + 2.0 * padding)
	for window: GlazedMesh in windows:
		var local_start := window.inverse * start
		var local_end := window.inverse * end
		if window.bounds.intersects_segment(local_start, local_end) == null:
			continue
		var crosses_glass := false
		for i in range(0, window.glass.size() - 2, 3):
			var crossing: Variant = Geometry3D.segment_intersects_triangle(local_start, local_end,
				window.glass[i], window.glass[i + 1], window.glass[i + 2])
			if crossing != null and wall_bounds.has_point(inverse * (window.transform * crossing)):
				crosses_glass = true
				break
		if crosses_glass and not _hits_frame(window.frame, local_start, local_end):
			return true
	return false


func _hits_frame(triangles: PackedVector3Array, start: Vector3, end: Vector3) -> bool:
	for i in range(0, triangles.size() - 2, 3):
		if Geometry3D.segment_intersects_triangle(start, end,
				triangles[i], triangles[i + 1], triangles[i + 2]) != null:
			return true
	return false
