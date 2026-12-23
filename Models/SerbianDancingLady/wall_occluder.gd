extends OccluderInstance3D
## Stops the renderer drawing the streets and rooms that stand behind a building. It is made from
## the outer walls that are really there, so windows and doorways stay open to look through.

## Smaller triangles (m2) hide too little to be worth testing against.
const SMALLEST_TRIANGLE := 0.5
## Nor can a piece shorter than this (m) hold a wall.
const SMALLEST_WALL := 2.0

var _walls: Dictionary[Array, PackedVector3Array] = {}


func build(buildings: Array[Node]) -> void:
	var points := PackedVector3Array()
	for building in buildings:
		_collect(building, points)
	if points.is_empty():
		return
	var walls := ArrayOccluder3D.new()
	walls.set_arrays(points, PackedInt32Array(range(points.size())))
	occluder = walls
	_walls.clear()


func _collect(node: Node, points: PackedVector3Array) -> void:
	# A scripted, animated or hidden branch may still move or change, so it never hides anything.
	if node.get_script() or node is Skeleton3D or node is AnimatableBody3D or (node is Node3D and not node.visible):
		return
	var part := node as MeshInstance3D
	if part and part.mesh is ArrayMesh and part.get_aabb().get_longest_axis_size() * part.global_basis.get_scale().x >= SMALLEST_WALL:
		points.append_array(global_transform.affine_inverse() * part.global_transform * _walls_of(part))
	for child in node.get_children():
		_collect(child, points)


## The large solid triangles of a piece. Buildings share their pieces, so each is read once.
func _walls_of(part: MeshInstance3D) -> PackedVector3Array:
	var mesh := part.mesh as ArrayMesh
	var key := [mesh, part.global_basis.get_scale().snappedf(0.01)]
	var solid: Array[int] = []
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLES and _is_solid(part.get_active_material(surface)):
			solid.append(surface)
	key.append(solid)
	if _walls.has(key):
		return _walls[key]
	var sizes := Basis.from_scale(part.global_basis.get_scale())
	var walls := PackedVector3Array()
	for surface in solid:
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(vertices.size()))
		for corner in range(0, indices.size(), 3):
			var a := vertices[indices[corner]]
			var b := vertices[indices[corner + 1]]
			var c := vertices[indices[corner + 2]]
			if (sizes * (b - a)).cross(sizes * (c - a)).length() * 0.5 >= SMALLEST_TRIANGLE:
				walls.append_array(PackedVector3Array([a, b, c]))
	_walls[key] = walls
	return walls


func _is_solid(material: Material) -> bool:
	# A shader may be see-through, so only plain opaque materials count.
	var base := material as BaseMaterial3D
	return material == null or (base != null and base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
