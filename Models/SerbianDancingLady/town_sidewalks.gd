extends RefCounted
## Rebuilds the town's sidewalks: photo-scanned paving that differs from block to block, and worn
## kerb stones a metre long. Only the look changes: the collision stays as it is.

const PAVING := preload("res://CityAssets/Streets/town_walk.tres")
const KERB := preload("res://CityAssets/Streets/town_kerb.tres")


## Runs after city_optimizer.gd, which has merged the pieces by then.
func build(city: Node3D) -> void:
	var straight := _straight()
	var corner_paving := _slab(Rect2(-1.384, -1.384, 2.768, 2.768), true, -0.26)
	var corner_kerb := ArrayMesh.new()
	_kerb(corner_kerb, [[Vector2(-1.5, -1.5), Vector2(0, 1), 3], [Vector2(1.5, -1.5), Vector2(-1, 0), 3]])
	for part: GeometryInstance3D in city.find_children("*", "GeometryInstance3D", true, false):
		var batch := part as MultiMeshInstance3D
		var mesh: Mesh = batch.multimesh.mesh if batch and batch.multimesh else part.mesh if part is MeshInstance3D else null
		if not mesh:
			continue
		var names := range(mesh.get_surface_count()).map(func(surface: int) -> String:
			var material := mesh.surface_get_material(surface)
			return material.resource_name if material else "")
		var walk := "Broom-finished sidewalk concrete" in names
		var kerb := "Cast concrete curb" in names
		var fresh: Mesh
		if walk and kerb:
			fresh = straight
		elif kerb:
			fresh = corner_kerb
		elif walk and mesh.get_aabb().size.x < 2.9:
			fresh = corner_paving
		elif walk or "Foundation concrete" in names:
			mesh.material = PAVING
			if not walk:
				mesh.size.x = 2.9 # out of sight behind the kerb stones
				mesh.size.z = 2.9
			continue
		else:
			continue
		if batch:
			batch.multimesh.mesh = fresh
		else:
			part.mesh = fresh


## The 5 metre piece: kerb along its -x side, paving behind it.
func _straight() -> ArrayMesh:
	var mesh := _slab(Rect2(-1.26, -2.5, 2.76, 5.0), false, 0.0)
	_kerb(mesh, [[Vector2(-1.5, -2.5), Vector2(0, 1), 5]])
	return mesh


## Paving fine enough to sag. Vertex colour: metres to the kerb and to the far edge.
func _slab(area: Rect2, corner: bool, height: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs := _steps(area.position.x, area.end.x)
	var zs := _steps(area.position.y, area.end.y)
	var point := func(x: float, y: float, z: float, normal: Vector3) -> void:
		var kerb := x - area.position.x
		tool.set_color(Color(minf(kerb, z - area.position.y) if corner else kerb, 1.0 if corner else area.end.x - x, 0.0))
		tool.set_normal(normal)
		tool.add_vertex(Vector3(x, y + height, z))
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			for at: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				point.call(xs[i + at.x], 0.272, zs[j + at.y], Vector3.UP)
	# Sides down to the ground, seen where a walk ends or the plot behind it lies lower.
	var a := area.position
	var b := area.end
	for wall: Array in [[Vector2(b.x, b.y), Vector2(b.x, a.y), Vector3.RIGHT], [Vector2(a.x, b.y), Vector2(b.x, b.y), Vector3.BACK], [Vector2(b.x, a.y), Vector2(a.x, a.y), Vector3.FORWARD]]:
		for at: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
			var flat: Vector2 = wall[at.x]
			point.call(flat.x, 0.262 * at.y - 0.02, flat.y, wall[2])
	tool.set_material(PAVING)
	return tool.commit()


func _steps(from: float, to: float) -> PackedFloat32Array:
	var steps: PackedFloat32Array = []
	var count := ceili((to - from) / 0.35)
	for step in count + 1:
		steps.append(lerpf(from, to, float(step) / count))
	return steps


## Runs of kerb stones: [start of the outer edge, direction, count]. Vertex colour: metres to the
## stone's end, 1, how worn; UV2: the middle of the stone.
func _kerb(mesh: ArrayMesh, runs: Array) -> void:
	# Across the stone from the road: [in, up, worn]. The road corner is rounded by wheels.
	var shape: Array[Vector3] = [Vector3(0.0, -0.03, 0), Vector3(0.0, 0.14, 0), Vector3(0.002, 0.255, 0.5), Vector3(0.012, 0.282, 1),
		Vector3(0.034, 0.294, 1), Vector3(0.065, 0.297, 0.4), Vector3(0.15, 0.296, 0), Vector3(0.225, 0.294, 0.2), Vector3(0.24, 0.282, 0.4), Vector3(0.242, 0.2, 0)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ends: PackedFloat32Array = [0.004, 0.016, 0.07, 0.14, 0.21, 0.28, 0.35, 0.42, 0.5, 0.58, 0.65, 0.72, 0.79, 0.86, 0.93, 0.984, 0.996]
	for run: Array in runs:
		var along: Vector2 = run[1]
		var inward := Vector2(1, 0) if along.x == 0.0 else Vector2(0, 1)
		var turned := along.y * inward.x - along.x * inward.y < 0.0
		for index: int in run[2]:
			var middle: Vector2 = run[0] + along * (index + 0.5) + inward * 0.12
			var ring := func(i: int, j: int) -> void:
				var tip := i == 0 or i == ends.size() - 1
				var at: Vector2 = run[0] + along * (index + ends[i]) + inward * clampf(shape[j].x, 0.012 if tip else 0.0, 0.228 if tip else 1.0)
				var before := shape[maxi(j - 1, 0)]
				var after := shape[mini(j + 1, shape.size() - 1)]
				var normal := Vector2(before.y - after.y, after.x - before.x).normalized()
				tool.set_color(Color(minf(ends[i], 1.0 - ends[i]), 1.0, shape[j].z))
				tool.set_uv2(middle)
				tool.set_normal(Vector3(inward.x * normal.x, normal.y, inward.y * normal.x))
				tool.add_vertex(Vector3(at.x, shape[j].y - (0.012 if tip else 0.0), at.y))
			for i in ends.size() - 1:
				for j in shape.size() - 1:
					var order: Array = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]
					if turned:
						order.reverse()
					for at: Vector2i in order:
						ring.call(i + at.x, j + at.y)
			# Closed at both ends, so no light shows through the joints.
			for i: int in [0, ends.size() - 1]:
				for j in range(1, shape.size() - 1):
					var fan := [0, j, j + 1] if (i > 0) != turned else [0, j + 1, j]
					for corner: int in fan:
						ring.call(i, corner)
	tool.index()
	tool.set_material(KERB)
	tool.commit(mesh)
