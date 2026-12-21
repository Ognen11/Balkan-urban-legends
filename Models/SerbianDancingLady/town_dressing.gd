extends Node3D
## Bake-time generator for the city's street dressing: power lines, rubbish,
## dumped furniture, death notices, roadside memorials, wall units, crows,
## leaves, puddles, advertising columns, ground fog and a distant skyline.
## Run tests/bake_town.tscn to turn the result into editable scenes under
## res://Models/SerbianDancingLady/Landmarks/. The level itself does not call this.
##
## Every prop is checked against the level's physics before it is placed, so
## nothing ends up in the road, inside a wall, in a doorway or inside another prop.

const POSTER := preload("res://CityAssets/Props/dancing_lady_caution_poster.png")
const NOTICES := preload("res://Models/SerbianDancingLady/Textures/obituary_notices.png")
const SEDAN := preload("res://CityAssets/Props/sedan.tscn")
const RUST := preload("res://materials/rusty_metal.tres")
const PLANKS := preload("res://materials/weathered_planks.tres")
const Flicker = preload("res://Models/SerbianDancingLady/light_flicker.gd")

const BARREL := preload("res://Models/polyhaven/wine_barrel_01/wine_barrel_01_1k.gltf")
const BUCKET := preload("res://Models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf")
const CRATE := preload("res://Models/Campsite/WoodenCrate.glb")
const SOFA := preload("res://Models/House/sofa_03.glb")
const BED := preload("res://Models/DrekavacCamp/old_bed_frame_1k.glb")
const TV := preload("res://Models/Buildings/ApartmentProps/television_01.glb")
const CHAIR := preload("res://Models/House/gallinera_chair.glb")
const STOOL := preload("res://Models/House/wooden_stool_02.glb")
const CART := preload("res://Models/House/industrial_storage_cart.glb")

const ROAD_X := [-62.0, 0.0, 43.3]
const ROAD_Z := [-64.5, 0.0, 34.0]
const ROAD_X_HALF := [6.0, 6.0, 4.5]
const ROAD_Z_HALF := [4.0, 6.0, 4.0]
const MAP_MIN := Vector2(-92.0, -92.0)
const MAP_MAX := Vector2(82.0, 59.0)
const BUILDING_BARRIER := 1 << 17
## Bake-time only: trimesh copies of the visible meshes live on this layer so wall props can be
## pressed against the wall you actually see (collision boxes often stand proud of it).
const VISUAL_LAYER := 1 << 30
const PROBE_MASK := 0xFFFFFFFF & ~BUILDING_BARRIER & ~VISUAL_LAYER
const WALKS := {
	"NorthWalk": Vector2(0, -1), "SouthWalk": Vector2(0, 1),
	"WestWalk": Vector2(-1, 0), "EastWalk": Vector2(1, 0),
}

var _terrain: Terrain3D
var _city: Node3D
var _random := RandomNumberGenerator.new()
var _space: PhysicsDirectSpaceState3D
var _taken: Array[Vector3] = []  # x, z and radius of every prop placed so far
var _keep_clear: Array[Vector3] = []  # gameplay spots: gramophones, doors, pickups
var _walks: Array[Dictionary] = []
var _bounds_cache: Dictionary = {}
var _pole_tops: Array[Vector3] = []
var _wire_points: Array[Vector3] = []
var _body: StaticBody3D
var _props: Node3D
## Set by tests/bake_town.gd when the visible-mesh probe bodies exist; 0 = probe collision only.
var visual_mask := 0


func populate(city: Node3D) -> void:
	_random.seed = 7731
	_city = city
	_terrain = city.get_node("Terrain3D")
	_space = city.get_world_3d().direct_space_state
	_body = StaticBody3D.new()
	_body.name = "PropCollision"
	_body.add_to_group(&"street_obstacle", true)
	add_child(_body)
	_props = Node3D.new()
	_props.name = "Props"
	add_child(_props)
	_collect_walks(city)
	_collect_keep_clear(city)
	_build_power_lines()
	_build_columns()
	_wreck_car()
	_build_rubbish()
	_build_dumped_furniture()
	_build_memorials()
	_build_death_notices()
	_build_wall_units()
	_build_crows()
	_build_leaves_and_paper()
	_build_puddles()
	_add_sashes(city)
	_add_ground_fog()
	_add_skyline()


# ------------------------------------------------------------ helpers

func _ground(x: float, z: float) -> float:
	var h: float = _terrain.data.get_height(Vector3(x, 0.0, z))
	return h if is_finite(h) else 0.0


func _flat(color: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _tint(base: Material, color: Color) -> Material:
	var copy := base.duplicate() as BaseMaterial3D
	copy.albedo_color = color
	return copy


func _multimesh(mesh: Mesh, mat: Material, transforms: Array[Transform3D], node_name: String, shadows := false, colors: Array[Color] = []) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = not colors.is_empty()
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
		if multi.use_colors:
			multi.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multi
	node.material_override = mat
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _in_intersection(x: float, z: float, margin: float) -> bool:
	for i in ROAD_X.size():
		for j in ROAD_Z.size():
			if absf(x - ROAD_X[i]) < ROAD_X_HALF[i] + margin and absf(z - ROAD_Z[j]) < ROAD_Z_HALF[j] + margin:
				return true
	return false


func _walk_bounds(node: CollisionShape3D) -> AABB:
	var size: Vector3 = node.shape.size
	return node.global_transform * AABB(-size * 0.5, size)


func _collect_walks(city: Node3D) -> void:
	# Each sidewalk strip around a block knows which side faces the road (its curb).
	for plot: Node in city.get_node("CitySidewalkLayout").get_children():
		if not String(plot.name).begins_with("Block_"):
			continue
		var walks := plot.get_node_or_null("WalkableSurfaces")
		if not walks:
			continue
		for walk_name: String in WALKS:
			var shape := walks.get_node_or_null(walk_name) as CollisionShape3D
			if not shape:
				continue
			var box := _walk_bounds(shape)
			var out: Vector2 = WALKS[walk_name]
			var curb := 0.0
			var faces_road := false
			if out.x != 0.0:
				curb = box.end.x if out.x > 0.0 else box.position.x
				for i in ROAD_X.size():
					if absf(absf(curb - ROAD_X[i]) - ROAD_X_HALF[i]) < 0.6:
						faces_road = true
			else:
				curb = box.end.z if out.y > 0.0 else box.position.z
				for j in ROAD_Z.size():
					if absf(absf(curb - ROAD_Z[j]) - ROAD_Z_HALF[j]) < 0.6:
						faces_road = true
			_walks.append({"box": box, "out": out, "curb": curb, "road": faces_road, "plot": plot.name, "top": box.end.y})


func _collect_keep_clear(city: Node3D) -> void:
	for group in [&"gramophone", &"interactable", &"interactable_door", &"objective_item"]:
		for node in city.get_tree().get_nodes_in_group(group):
			if node is Node3D and city.is_ancestor_of(node):
				_keep_clear.append((node as Node3D).global_position)
	for name in ["CharacterBody3D", "CharacterBody3D2"]:
		var spawn := city.get_node_or_null(name) as Node3D
		if spawn:
			_keep_clear.append(spawn.global_position)


## A point on a sidewalk: `along` runs the length of the strip, `depth` is metres in from the curb.
func _walk_point(walk: Dictionary, along: float, depth: float) -> Vector3:
	var box: AABB = walk.box
	var out: Vector2 = walk.out
	if out.x != 0.0:
		var x: float = walk.curb - out.x * depth
		return Vector3(x, walk.top, box.position.z + along)
	var z: float = walk.curb - out.y * depth
	return Vector3(box.position.x + along, walk.top, z)


func _walk_length(walk: Dictionary) -> float:
	var box: AABB = walk.box
	var out: Vector2 = walk.out
	return box.size.z if out.x != 0.0 else box.size.x


## Yaw that turns a prop's +Z to face the road.
func _face_road(walk: Dictionary) -> float:
	var out: Vector2 = walk.out
	return atan2(out.x, out.y)


## Height of the walkable surface at x, z; NAN when something stands there.
## Spots under eaves, balconies or tree crowns are probed again from just above the ground.
func _surface(x: float, z: float, from_height := 30.0) -> float:
	var ground := _ground(x, z)
	for start in [from_height, ground + 1.6]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, start, z), Vector3(x, -3.0, z), PROBE_MASK)
		var hit := _space.intersect_ray(ray)
		if hit.is_empty():
			return ground
		var normal: Vector3 = hit.normal
		var point: Vector3 = hit.position
		if normal.y >= 0.9 and point.y <= ground + 0.5:
			return point.y
	return NAN


func _is_free(center: Vector3, half: Vector3, yaw: float, clearance := 0.08) -> bool:
	var flat := Vector2(center.x, center.z)
	var radius := maxf(half.x, half.z)
	for t in _taken:
		if flat.distance_to(Vector2(t.x, t.y)) < t.z + radius + clearance:
			return false
	for spot in _keep_clear:
		if flat.distance_to(Vector2(spot.x, spot.z)) < radius + 2.4:
			return false
	var shape := BoxShape3D.new()
	shape.size = Vector3(half.x * 2.0 + clearance * 2.0, half.y * 2.0, half.z * 2.0 + clearance * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = PROBE_MASK
	query.transform = Transform3D(Basis(Vector3.UP, yaw), center + Vector3(0, half.y + 0.06, 0))
	return _space.intersect_shape(query, 1).is_empty()


## Where a wall prop at `at` (sitting on a wall with this outward normal) meets the visible
## wall surface: INF when there is none within reach, e.g. over a window opening.
func _visual_wall(at: Vector3, normal: Vector3, reach := 0.45) -> Vector3:
	if visual_mask == 0:
		return at
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(at + normal * 0.3, at - normal * reach, visual_mask))
	if hit.is_empty() or absf((hit.normal as Vector3).dot(normal)) < 0.6:
		return Vector3.INF
	return hit.position


## Visible wall point behind a wall prop, checked at its centre and its corners (in `facing`
## space); INF when any part of it would hang over air.
func _visual_mount(wall: Vector3, normal: Vector3, facing: Basis, half: Vector2) -> Vector3:
	var centre := _visual_wall(wall, normal)
	if centre == Vector3.INF:
		return centre
	var misses := 0
	for corner in [Vector3(-half.x, -half.y, 0), Vector3(half.x, -half.y, 0), Vector3(-half.x, half.y, 0), Vector3(half.x, half.y, 0)]:
		var hit := _visual_wall(centre + facing * corner, normal)
		if hit == Vector3.INF or absf((hit - (centre + facing * corner)).dot(normal)) > 0.08:
			misses += 1
	# one corner over a recess or trim is fine; more than that and it hangs in the air
	return centre if misses <= 1 else Vector3.INF


## True when `node` is part of a door that opens (its leaf moves away from the wall).
func _on_door(node: Object) -> bool:
	var n := node as Node
	while n:
		if n.is_in_group(&"interactable_door"):
			return true
		n = n.get_parent()
	return false


func _take(center: Vector3, radius: float) -> void:
	_taken.append(Vector3(center.x, center.z, radius))


## Where a building wall faces this stretch of pavement: the foot of the wall, its outward
## normal and the yaw that turns a prop's front (+Z) away from it. Empty when there is no
## wall within reach, or when the wall has a doorway or gap at this spot.
func _wall_spot(walk: Dictionary, along: float, offset: float) -> Dictionary:
	var out: Vector2 = walk.out
	var inward := Vector3(-out.x, 0, -out.y)
	var p := _walk_point(walk, along, 2.6)
	var low := _space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) + inward * 6.0, PROBE_MASK))
	var high := _space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.6, 0), p + Vector3(0, 1.6, 0) + inward * 6.0, PROBE_MASK))
	if low.is_empty() or high.is_empty():
		return {}
	var normal: Vector3 = low.normal
	if absf(normal.y) > 0.2 or normal.dot(-inward) < 0.8:
		return {}
	var low_point: Vector3 = low.position
	var high_point: Vector3 = high.position
	if absf(Vector2(low_point.x, low_point.z).distance_to(Vector2(high_point.x, high_point.z))) > 0.3:
		return {}
	var base := low_point - Vector3(0, 0.5, 0) + normal * offset
	var y := _surface(base.x, base.z, base.y + 1.2)
	if is_nan(y):
		return {}
	base.y = y
	return {"pos": base, "normal": normal, "yaw": atan2(normal.x, normal.z), "wall": low_point}


func _wall_spots(spacing: float, offset: float) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	for walk in _walks:
		if walk.plot in [&"Block_A2", &"Block_A3", &"Block_A4", &"Block_C4"]:
			continue  # landmark lots are dressed by their own builders
		var length := _walk_length(walk)
		var along := _random.randf_range(2.0, spacing)
		while along < length - 2.0:
			var spot := _wall_spot(walk, along, offset)
			if not spot.is_empty():
				spot["walk"] = walk
				spots.append(spot)
			along += spacing * _random.randf_range(0.7, 1.4)
	return spots


func _add_box_collision(center: Vector3, size: Vector3, yaw: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	_body.add_child(col)


## Local-space bounds of an imported model (meshes only, at the model's own scale).
func _model_bounds(scene: PackedScene) -> AABB:
	if _bounds_cache.has(scene):
		return _bounds_cache[scene]
	var root := scene.instantiate() as Node3D
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xform := Transform3D.IDENTITY
		var node: Node = mesh
		while node != root and node is Node3D:
			xform = (node as Node3D).transform * xform
			node = node.get_parent()
		var b := xform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	root.free()
	_bounds_cache[scene] = box
	return box


## Places an imported model so it stands on `base` (a point on the ground), centred there.
func _place_model(scene: PackedScene, base: Vector3, yaw: float, scale := 1.0, collide := true, tilt := Vector3.ZERO, check := true) -> Node3D:
	var b := _model_bounds(scene)
	var half := b.size * 0.5 * scale
	if check and not _is_free(base, half, yaw):
		return null
	var model := scene.instantiate() as Node3D
	model.set_meta(&"keep_instance", true)
	var basis := Basis.from_euler(Vector3(tilt.x, yaw, tilt.z)) * Basis.from_scale(Vector3.ONE * scale)
	var centre := b.get_center()
	var offset := basis * Vector3(centre.x, b.position.y, centre.z)
	model.transform = Transform3D(basis, base - offset)
	_props.add_child(model)
	_take(base, maxf(half.x, half.z))
	if collide:
		_add_box_collision(base + Vector3(0, half.y, 0), half * 2.0, yaw)
	return model


## Spots along every sidewalk, `spacing` metres apart with jitter, `depth` metres in from the curb.
func _sidewalk_spots(spacing: float, depth_min: float, depth_max: float, road_only := true) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	for walk in _walks:
		if road_only and not walk.road:
			continue
		var length := _walk_length(walk)
		var along := _random.randf_range(1.5, spacing)
		while along < length - 1.5:
			var p := _walk_point(walk, along, _random.randf_range(depth_min, depth_max))
			if not _in_intersection(p.x, p.z, 1.0):
				spots.append({"walk": walk, "pos": p})
			along += spacing * _random.randf_range(0.7, 1.4)
	return spots


# ------------------------------------------------------------ power lines

func _build_power_lines() -> void:
	# Wooden poles stand on the sidewalk half a metre in from the curb, never in the road.
	var runs: Array = []
	for i in ROAD_X.size():
		var run: Array[Vector3] = []
		var x: float = ROAD_X[i] - ROAD_X_HALF[i] - 0.45
		var z := MAP_MIN.y + 8.0
		while z < MAP_MAX.y - 4.0:
			var p := _pole_spot(Vector3(x, 0, z), Vector3(0, 0, 1))
			if p != Vector3.INF:
				run.append(p)
			z += 20.0
		runs.append({"poles": run, "along_x": false})
	for j in ROAD_Z.size():
		var run: Array[Vector3] = []
		var z: float = ROAD_Z[j] - ROAD_Z_HALF[j] - 0.45
		var x := MAP_MIN.x + 8.0
		while x < MAP_MAX.x - 4.0:
			var p := _pole_spot(Vector3(x, 0, z), Vector3(1, 0, 0))
			if p != Vector3.INF:
				run.append(p)
			x += 20.0
		runs.append({"poles": run, "along_x": true})
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.09
	pole_mesh.bottom_radius = 0.14
	pole_mesh.height = 8.0
	pole_mesh.radial_segments = 8
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.8, 0.1, 0.1)
	var insulator := CylinderMesh.new()
	insulator.top_radius = 0.03
	insulator.bottom_radius = 0.05
	insulator.height = 0.14
	insulator.radial_segments = 6
	var wire_mesh := BoxMesh.new()
	wire_mesh.size = Vector3(0.02, 0.02, 1.0)
	var pole_t: Array[Transform3D] = []
	var arm_t: Array[Transform3D] = []
	var insulator_t: Array[Transform3D] = []
	var wire_t: Array[Transform3D] = []
	for run: Dictionary in runs:
		var poles: Array[Vector3] = run.poles
		var arm_basis := Basis(Vector3.UP, PI * 0.5) if run.along_x else Basis.IDENTITY
		for k in poles.size():
			var p := poles[k]
			pole_t.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU), p + Vector3(0, 4.0, 0)))
			arm_t.append(Transform3D(arm_basis, p + Vector3(0, 7.4, 0)))
			_pole_tops.append(p + Vector3(0, 7.45, 0))
			for w in 3:
				insulator_t.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 7.52, 0) + arm_basis * Vector3(-0.8 + w * 0.8, 0, 0)))
			_add_cylinder_collision(p + Vector3(0, 1.5, 0), 0.14, 3.0)
			if k + 1 < poles.size():
				var q := poles[k + 1]
				var across := (q - p).cross(Vector3.UP).normalized()
				for wire in 3:
					var a := p + Vector3(0, 7.58, 0) + across * (-0.8 + wire * 0.8)
					var b := q + Vector3(0, 7.58, 0) + across * (-0.8 + wire * 0.8)
					var segments := 8
					for s in segments:
						var t0 := float(s) / segments
						var t1 := float(s + 1) / segments
						var p0 := a.lerp(b, t0)
						var p1 := a.lerp(b, t1)
						p0.y -= sin(t0 * PI) * 0.9
						p1.y -= sin(t1 * PI) * 0.9
						var basis := Basis.looking_at(p1 - p0, Vector3.UP) * Basis.from_scale(Vector3(1, 1, p0.distance_to(p1)))
						wire_t.append(Transform3D(basis, (p0 + p1) * 0.5))
						if wire == 1 and s in [2, 5]:
							_wire_points.append(p0)
	_multimesh(pole_mesh, _tint(PLANKS, Color(0.22, 0.17, 0.12)), pole_t, "PowerPoles", true)
	_multimesh(arm_mesh, _tint(PLANKS, Color(0.2, 0.15, 0.1)), arm_t, "CrossArms")
	_multimesh(insulator, _flat(Color(0.32, 0.36, 0.3), 0.4), insulator_t, "Insulators")
	_multimesh(wire_mesh, _flat(Color(0.02, 0.02, 0.02), 0.5), wire_t, "PowerWires")


func _pole_spot(start: Vector3, along: Vector3) -> Vector3:
	for shift in [0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0]:
		var p: Vector3 = start + along * shift
		if _in_intersection(p.x, p.z, 1.5):
			continue
		var y := _surface(p.x, p.z)
		if is_nan(y) or y < _ground(p.x, p.z) + 0.1:
			continue  # not on a raised sidewalk
		p.y = y
		if _is_free(p, Vector3(0.3, 1.5, 0.3), 0.0, 0.3):
			_take(p, 0.3)
			return p
	return Vector3.INF


func _add_cylinder_collision(center: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = center
	_body.add_child(col)


# ------------------------------------------------------------ rubbish

func _bag_mesh(seed_value: int) -> ArrayMesh:
	# A lumpy, knotted bin bag: a squashed noisy sphere with a flat bottom and a twisted neck.
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 2.2
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 10
	var segments := 14
	var verts: Array[Vector3] = []
	for r in rings + 1:
		var v := float(r) / rings
		var phi := v * PI
		for s in segments + 1:
			var u := float(s) / segments
			var theta := u * TAU
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var radius := 1.0 + noise.get_noise_3dv(dir * 1.3) * 0.28
			var p := dir * radius
			p.y *= 0.82
			if p.y < -0.62:
				p.y = -0.62 + (p.y + 0.62) * 0.15
			if v < 0.22:
				# pinch the top into a neck
				var pinch := 1.0 - (0.22 - v) / 0.22 * 0.85
				p.x *= pinch
				p.z *= pinch
				p.y += (0.22 - v) * 1.4
			verts.append(p * Vector3(0.3, 0.28, 0.26))
	for r in rings:
		for s in segments:
			var a := r * (segments + 1) + s
			var b := a + segments + 1
			tool.add_vertex(verts[a])
			tool.add_vertex(verts[a + 1])
			tool.add_vertex(verts[b])
			tool.add_vertex(verts[a + 1])
			tool.add_vertex(verts[b + 1])
			tool.add_vertex(verts[b])
	tool.generate_normals()
	var bag := tool.commit()
	# little knot ears on top, as a second surface: append_from() into the body tool would
	# drop the body (its vertex format differs from BoxMesh) and leave only the ears floating.
	var ear := BoxMesh.new()
	ear.size = Vector3(0.09, 0.05, 0.02)
	var knot := SurfaceTool.new()
	knot.begin(Mesh.PRIMITIVE_TRIANGLES)
	knot.append_from(ear, 0, Transform3D(Basis(Vector3.FORWARD, 0.5), Vector3(0.03, 0.3, 0)))
	knot.append_from(ear, 0, Transform3D(Basis(Vector3.FORWARD, -0.6).rotated(Vector3.UP, 1.2), Vector3(-0.02, 0.3, 0.02)))
	return knot.commit(bag)


func _dumpster_mesh() -> ArrayMesh:
	# Municipal steel bin: tapered body, lid hinged at the back and propped half open, wheels.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := BoxMesh.new()
	body.size = Vector3(1.7, 1.05, 1.0)
	tool.append_from(body, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.68, 0)))
	var rim := BoxMesh.new()
	rim.size = Vector3(1.82, 0.08, 1.1)
	tool.append_from(rim, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0)))
	var lid := BoxMesh.new()
	lid.size = Vector3(1.8, 0.05, 1.08)
	var hinge := Vector3(0, 1.25, -0.54)
	var lid_basis := Basis(Vector3.RIGHT, -0.5)
	tool.append_from(lid, 0, Transform3D(lid_basis, hinge + lid_basis * Vector3(0, 0, 0.54)))
	var rib := BoxMesh.new()
	rib.size = Vector3(0.06, 0.9, 0.04)
	for x in [-0.6, -0.2, 0.2, 0.6]:
		tool.append_from(rib, 0, Transform3D(Basis.IDENTITY, Vector3(x, 0.68, 0.52)))
		tool.append_from(rib, 0, Transform3D(Basis.IDENTITY, Vector3(x, 0.68, -0.52)))
	var handle := BoxMesh.new()
	handle.size = Vector3(0.05, 0.05, 0.7)
	for side in [-1.0, 1.0]:
		tool.append_from(handle, 0, Transform3D(Basis.IDENTITY, Vector3(side * 0.9, 0.95, 0)))
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.08
	wheel.bottom_radius = 0.08
	wheel.height = 0.06
	wheel.radial_segments = 10
	for wx in [-0.7, 0.7]:
		for wz in [-0.38, 0.38]:
			tool.append_from(wheel, 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(wx, 0.08, wz)))
	tool.generate_normals()
	return tool.commit()


func _build_rubbish() -> void:
	var bag_meshes: Array[ArrayMesh] = [_bag_mesh(11), _bag_mesh(23), _bag_mesh(37)]
	var bag_ts: Array = [[], [], []]
	var bag_colors: Array = [[], [], []]
	var dumpster_t: Array[Transform3D] = []
	var tire := TorusMesh.new()
	tire.inner_radius = 0.2
	tire.outer_radius = 0.36
	tire.rings = 16
	tire.ring_segments = 8
	var tire_t: Array[Transform3D] = []
	var box := BoxMesh.new()
	var box_t: Array[Transform3D] = []
	var box_colors: Array[Color] = []
	for spot in _sidewalk_spots(10.0, 0.6, 2.4):
		var walk: Dictionary = spot.walk
		var p: Vector3 = spot.pos
		var yaw := _face_road(walk)
		var kind := _random.randf()
		if kind < 0.3:
			# bin by the curb with bags heaped around it
			var bin_pos := _walk_point(walk, _along_of(walk, p), 0.75)
			bin_pos.y = _surface(bin_pos.x, bin_pos.z)
			if is_nan(bin_pos.y):
				continue
			var bin_yaw := yaw + PI * 0.5
			if not _is_free(bin_pos, Vector3(0.95, 0.65, 0.58), bin_yaw):
				continue
			dumpster_t.append(Transform3D(Basis(Vector3.UP, bin_yaw), bin_pos))
			_take(bin_pos, 0.8)
			_add_box_collision(bin_pos + Vector3(0, 0.65, 0), Vector3(1.8, 1.3, 1.1), bin_yaw)
			_heap_bags(bin_pos + Basis(Vector3.UP, bin_yaw) * Vector3(1.55, 0, 0), bin_yaw, _random.randi_range(2, 5), bag_ts, bag_colors)
		elif kind < 0.55:
			# soggy cardboard boxes, some flattened
			p.y = _surface(p.x, p.z)
			if is_nan(p.y) or not _is_free(p, Vector3(0.6, 0.3, 0.6), yaw):
				continue
			_take(p, 0.65)
			for k in _random.randi_range(2, 4):
				var flat := _random.randf() < 0.35
				var size := Vector3(_random.randf_range(0.35, 0.6), 0.02 if flat else _random.randf_range(0.25, 0.45), _random.randf_range(0.3, 0.5))
				var at := p + Vector3(_random.randf_range(-0.35, 0.35), size.y * 0.5, _random.randf_range(-0.35, 0.35))
				var sag := Basis(Vector3.UP, _random.randf() * TAU).rotated(Vector3.RIGHT, _random.randf_range(-0.04, 0.04))
				box_t.append(Transform3D(sag * Basis.from_scale(size), at))
				box_colors.append(Color(0.42, 0.31, 0.19).darkened(_random.randf_range(0.0, 0.35)))
	for spot in _wall_spots(8.0, 0.55):
		var p: Vector3 = spot.pos
		var yaw: float = spot.yaw
		if _random.randf() < 0.65:
			# a pile of bags dumped against the wall
			_heap_bags(p, yaw, _random.randi_range(3, 7), bag_ts, bag_colors)
		else:
			# stacked tyres
			if not _is_free(p, Vector3(0.38, 0.4, 0.38), 0.0):
				continue
			_take(p, 0.4)
			var count := _random.randi_range(2, 5)
			for k in count:
				var off := Vector3(_random.randf_range(-0.04, 0.04), 0.08 + k * 0.15, _random.randf_range(-0.04, 0.04))
				tire_t.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU), p + off))
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(1, 1, 1)
	plastic.vertex_color_use_as_albedo = true
	plastic.roughness = 0.38
	plastic.specular = 0.4
	for i in 3:
		var ts: Array[Transform3D] = []
		ts.assign(bag_ts[i])
		var cs: Array[Color] = []
		cs.assign(bag_colors[i])
		_multimesh(bag_meshes[i], plastic, ts, "BinBags%d" % i, true, cs)
	_multimesh(_dumpster_mesh(), _tint(RUST, Color(0.2, 0.3, 0.24)), dumpster_t, "Dumpsters", true)
	_multimesh(tire, _flat(Color(0.03, 0.03, 0.03), 0.85), tire_t, "Tyres", true)
	var cardboard := StandardMaterial3D.new()
	cardboard.vertex_color_use_as_albedo = true
	cardboard.roughness = 1.0
	_multimesh(box, cardboard, box_t, "Cardboard", true, box_colors)


func _along_of(walk: Dictionary, p: Vector3) -> float:
	var box: AABB = walk.box
	var out: Vector2 = walk.out
	return p.z - box.position.z if out.x != 0.0 else p.x - box.position.x


func _heap_bags(center: Vector3, yaw: float, count: int, bag_ts: Array, bag_colors: Array) -> void:
	var placed := 0
	var floor_bags: Array[Vector4] = []  # bags on the ground: origin xyz + scale, for stacking
	for k in count * 2:
		if placed >= count:
			break
		var local := Vector3(_random.randf_range(-0.5, 0.5), 0, _random.randf_range(-0.35, 0.35))
		var at := center + Basis(Vector3.UP, yaw) * local
		var y := _surface(at.x, at.z)
		if is_nan(y):
			continue
		at.y = y
		var stacked := placed >= 3 and _random.randf() < 0.5 and not floor_bags.is_empty()
		if not stacked and not _is_free(at, Vector3(0.28, 0.25, 0.28), 0.0, 0.0):
			continue
		var s := _random.randf_range(0.85, 1.25)
		var lean := Basis(Vector3.UP, _random.randf() * TAU).rotated(Vector3.RIGHT, _random.randf_range(-0.25, 0.25))
		var origin := at + Vector3(0, 0.17 * s, 0)
		if stacked:
			# rest on top of a bag already on the ground, sunk a little into its soft top
			# (no extra _random calls here, so the rest of the street keeps its baked layout)
			var base: Vector4 = floor_bags[k % floor_bags.size()]
			origin = Vector3(base.x + local.x * 0.15, base.y + 0.3 * base.w, base.z + local.z * 0.15)
		var i := _random.randi() % 3
		bag_ts[i].append(Transform3D(lean * Basis.from_scale(Vector3.ONE * s), origin))
		if not stacked:
			floor_bags.append(Vector4(origin.x, origin.y, origin.z, s))
		var shade := _random.randf()
		bag_colors[i].append(Color(0.025, 0.025, 0.03) if shade < 0.7 else (Color(0.12, 0.2, 0.32) if shade < 0.85 else Color(0.5, 0.5, 0.48)))
		if not stacked:
			_take(at, 0.24)
		placed += 1


# ------------------------------------------------------------ dumped furniture

func _build_dumped_furniture() -> void:
	# What people leave on the pavement when a flat is cleared: a sofa, a bed, a telly, barrels.
	var choices := [SOFA, BED, TV, CHAIR, STOOL, CART, BARREL, CRATE, BUCKET]
	for spot in _wall_spots(13.0, 0.0):
		var normal: Vector3 = spot.normal
		var yaw: float = spot.yaw
		var pick: PackedScene = choices[_random.randi() % choices.size()]
		# stand the model off the wall by half its depth
		var b := _model_bounds(pick)
		var deep := (b.size.x if pick == BED else b.size.z) * 0.5 + 0.18
		var p: Vector3 = spot.pos + normal * deep
		p.y = _surface(p.x, p.z, p.y + 1.2)
		if is_nan(p.y):
			continue
		match pick:
			SOFA:
				_place_model(SOFA, p, yaw)
			BED:
				_place_model(BED, p, yaw + PI * 0.5)
			TV:
				var tv := _place_model(TV, p, yaw + _random.randf_range(-0.6, 0.6), 1.0, false)
				if tv:
					var chair_at := p + Basis(Vector3.UP, yaw) * Vector3(0.9, 0, -0.1)
					chair_at.y = _surface(chair_at.x, chair_at.z)
					if not is_nan(chair_at.y):
						_place_model(CHAIR, chair_at, yaw + 2.2)
			CHAIR:
				_place_model(CHAIR, p, yaw + _random.randf_range(-0.5, 0.5))
			STOOL:
				_place_model(STOOL, p, _random.randf() * TAU, 1.0, false)
			CART:
				_place_model(CART, p, yaw + PI * 0.5 + _random.randf_range(-0.3, 0.3))
			BARREL:
				var first := _place_model(BARREL, p, _random.randf() * TAU)
				if first:
					var next := p + Basis(Vector3.UP, yaw) * Vector3(0.75, 0, 0)
					next.y = _surface(next.x, next.z)
					if not is_nan(next.y):
						_place_model(BARREL, next, _random.randf() * TAU)
					var pail := p + Basis(Vector3.UP, yaw) * Vector3(-0.7, 0, 0.1)
					pail.y = _surface(pail.x, pail.z)
					if not is_nan(pail.y):
						_place_model(BUCKET, pail, _random.randf() * TAU, 1.0, false)
			CRATE:
				var base := _place_model(CRATE, p, yaw + _random.randf_range(-0.2, 0.2))
				if base:
					var crate_box := _model_bounds(CRATE)
					if _random.randf() < 0.7:
						var top := base.duplicate() as Node3D
						top.set_meta(&"keep_instance", true)
						top.position += Vector3(_random.randf_range(-0.06, 0.06), crate_box.size.y, _random.randf_range(-0.06, 0.06))
						top.rotate_y(_random.randf_range(-0.3, 0.3))
						_props.add_child(top)
			BUCKET:
				_place_model(BUCKET, p, _random.randf() * TAU, 1.0, false)


# ------------------------------------------------------------ memorials and notices

func _notice_mesh(width: float, height: float, radius: float, variant: int) -> ArrayMesh:
	# A sheet of paper bent around a pole of `radius` (radius 0 = flat), using half of the notice atlas.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 6
	var u0 := 0.5 * variant
	for c in cols:
		for corner in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
			var t := float(c + corner[0]) / cols
			var y: float = (0.5 - corner[1]) * height
			var x := (t - 0.5) * width
			var p := Vector3(x, y, 0)
			var n := Vector3(0, 0, 1)
			if radius > 0.0:
				var ang := x / radius
				p = Vector3(sin(ang) * radius, y, cos(ang) * radius)
				n = Vector3(sin(ang), 0, cos(ang))
			tool.set_normal(n)
			tool.set_uv(Vector2(u0 + t * 0.5, corner[1]))
			tool.add_vertex(p)
	return tool.commit()


func _notice_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = NOTICES
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _build_death_notices() -> void:
	# Black-bordered death notices taped to poles and walls, as in every Balkan town.
	var mat := _notice_material()
	var pole_meshes := [_notice_mesh(0.2, 0.28, 0.128, 0), _notice_mesh(0.2, 0.28, 0.128, 1)]
	var flat_meshes := [_notice_mesh(0.24, 0.34, 0.0, 0), _notice_mesh(0.24, 0.34, 0.0, 1)]
	var pole_ts: Array = [[], []]
	var wall_ts: Array = [[], []]
	for top in _pole_tops:
		var base := top - Vector3(0, 7.45, 0)
		if _random.randf() < 0.35:
			continue
		var start := _random.randf() * TAU
		for k in _random.randi_range(1, 4):
			var y := _random.randf_range(1.35, 1.75)
			var ang := start + k * _random.randf_range(0.9, 1.6)
			var basis := Basis(Vector3.UP, ang).rotated(Vector3.UP, 0.0) * Basis(Vector3.FORWARD, _random.randf_range(-0.06, 0.06))
			var r := 0.128 + (0.002 if k % 2 == 0 else 0.0)
			var scale_r := (0.14 - 0.05 * y / 8.0) / 0.128 + 0.005
			pole_ts[_random.randi() % 2].append(Transform3D(basis * Basis.from_scale(Vector3(scale_r, 1, scale_r)), base + Vector3(0, y, 0)))
	# on walls beside the pavement, in little rows like on a church noticeboard
	for spot in _sidewalk_spots(18.0, 2.9, 3.0, false):
		var walk: Dictionary = spot.walk
		var out: Vector2 = walk.out
		var p: Vector3 = spot.pos
		var inward := Vector3(-out.x, 0, -out.y)
		var from := p + Vector3(0, 1.55, 0) + Vector3(out.x, 0, out.y) * 0.5
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + inward * 12.0, PROBE_MASK))
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.normal
		if absf(normal.y) > 0.2:
			continue
		var wall_point: Vector3 = hit.position
		var facing := Basis.looking_at(-normal, Vector3.UP)
		var count := _random.randi_range(1, 4)
		for k in count:
			var side := (k - (count - 1) * 0.5) * 0.28
			var at := wall_point + normal * (0.012 + k * 0.001) + facing.x * side + Vector3(0, _random.randf_range(-0.05, 0.05), 0)
			# make sure this sheet is still on the wall, not over a window or door
			var check := _space.intersect_ray(PhysicsRayQueryParameters3D.create(at + normal * 0.3, at - normal * 0.2, PROBE_MASK))
			if check.is_empty():
				continue
			var tilt := Basis(facing.z, _random.randf_range(-0.05, 0.05))
			var variant := _random.randi() % 2
			# stick the sheet to the visible wall or fence, not to its collision box
			var seen := _visual_mount(at - normal * (0.012 + k * 0.001), normal, facing, Vector2(0.1, 0.15))
			if seen == Vector3.INF:
				continue
			# never on a door leaf: the sheet would stay hanging in the air once the door opens
			if _on_door(check.collider):
				continue
			at = seen + normal * (0.006 + k * 0.001)
			wall_ts[variant].append(Transform3D(tilt * facing, at))
	for v in 2:
		var pts: Array[Transform3D] = []
		pts.assign(pole_ts[v])
		_multimesh(pole_meshes[v], mat, pts, "PoleNotices%d" % v)
		var wts: Array[Transform3D] = []
		wts.assign(wall_ts[v])
		_multimesh(flat_meshes[v], mat, wts, "WallNotices%d" % v)


func _build_memorials() -> void:
	# Roadside shrines at a few poles: grave candles in red glass, plastic flowers, a framed photo.
	var candle := CylinderMesh.new()
	candle.top_radius = 0.038
	candle.bottom_radius = 0.042
	candle.height = 0.14
	candle.radial_segments = 8
	var cap := CylinderMesh.new()
	cap.top_radius = 0.02
	cap.bottom_radius = 0.04
	cap.height = 0.03
	cap.radial_segments = 8
	var flower := SphereMesh.new()
	flower.radius = 0.045
	flower.height = 0.07
	flower.radial_segments = 6
	flower.rings = 3
	var stem := CylinderMesh.new()
	stem.top_radius = 0.004
	stem.bottom_radius = 0.004
	stem.height = 0.35
	stem.radial_segments = 4
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.45, 0.02, 0.02, 0.9)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.25, 0.08)
	glass.emission_energy_multiplier = 0.7
	glass.roughness = 0.2
	var candle_t: Array[Transform3D] = []
	var cap_t: Array[Transform3D] = []
	var flower_t: Array[Transform3D] = []
	var flower_c: Array[Color] = []
	var stem_t: Array[Transform3D] = []
	var frame := BoxMesh.new()
	frame.size = Vector3(0.26, 0.34, 0.025)
	var photo_mesh := _notice_mesh(0.22, 0.3, 0.0, 1)
	var frame_t: Array[Transform3D] = []
	var photo_t: Array[Transform3D] = []
	var shrines := 0
	var order := range(_pole_tops.size())
	for i in order.size():
		var j := _random.randi_range(i, order.size() - 1)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	for index: int in order:
		if shrines >= 5:
			break
		var base := _pole_tops[index] - Vector3(0, 7.45, 0)
		# open side of the pole: away from the curb, toward the pavement
		var road_dir := Vector3.ZERO
		for i in ROAD_X.size():
			if absf(base.x - (ROAD_X[i] - ROAD_X_HALF[i] - 0.45)) < 0.2:
				road_dir = Vector3(1, 0, 0)
		for j in ROAD_Z.size():
			if absf(base.z - (ROAD_Z[j] - ROAD_Z_HALF[j] - 0.45)) < 0.2:
				road_dir = Vector3(0, 0, 1)
		if road_dir == Vector3.ZERO:
			continue
		var front := -road_dir
		var centre := base + front * 0.62
		if not _is_free(centre, Vector3(0.28, 0.2, 0.28), 0.0, 0.0):
			continue
		_take(centre, 0.4)
		shrines += 1
		var side := front.cross(Vector3.UP)
		for k in _random.randi_range(5, 9):
			var at := centre + side * _random.randf_range(-0.32, 0.32) + front * _random.randf_range(-0.2, 0.2)
			at.y = base.y + 0.07
			if _random.randf() < 0.15:
				candle_t.append(Transform3D(Basis(side, PI * 0.5), at + Vector3(0, -0.03, 0)))
			else:
				candle_t.append(Transform3D(Basis.IDENTITY, at))
				cap_t.append(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.085, 0)))
		for k in _random.randi_range(4, 7):
			var at := base + side * _random.randf_range(-0.12, 0.12) + front * 0.16 + Vector3(0, 0.17, 0)
			var lean := Basis(side, _random.randf_range(-0.35, 0.1)).rotated(front, _random.randf_range(-0.3, 0.3))
			stem_t.append(Transform3D(lean, at))
			flower_t.append(Transform3D(lean, at + lean * Vector3(0, 0.18, 0)))
			flower_c.append([Color(0.7, 0.05, 0.08), Color(0.85, 0.8, 0.7), Color(0.6, 0.1, 0.35)][_random.randi() % 3])
		var facing := Basis.looking_at(-front, Vector3.UP).rotated(Vector3.UP, 0.0)
		var lean := Basis(side, -0.18)
		var photo_at := base + front * 0.21 + Vector3(0, 0.2, 0)
		frame_t.append(Transform3D(lean * facing, photo_at))
		photo_t.append(Transform3D(lean * facing, photo_at + lean * front * 0.014))
		var glow := OmniLight3D.new()
		glow.name = "MemorialGlow%d" % shrines
		glow.light_color = Color(1.0, 0.35, 0.15)
		glow.omni_range = 2.6
		glow.light_energy = 0.9
		glow.shadow_enabled = false
		glow.position = centre + Vector3(0, 0.25, 0)
		glow.set_script(Flicker)
		glow.set(&"base_energy", 0.9)
		add_child(glow)
	_multimesh(candle, glass, candle_t, "GraveCandles")
	_multimesh(cap, _flat(Color(0.55, 0.45, 0.2), 0.4), cap_t, "CandleCaps")
	var petals := StandardMaterial3D.new()
	petals.vertex_color_use_as_albedo = true
	petals.roughness = 0.6
	_multimesh(flower, petals, flower_t, "PlasticFlowers", false, flower_c)
	_multimesh(stem, _flat(Color(0.12, 0.3, 0.1), 0.6), stem_t, "FlowerStems")
	_multimesh(frame, _flat(Color(0.08, 0.06, 0.05), 0.5), frame_t, "PhotoFrames")
	_multimesh(photo_mesh, _notice_material(), photo_t, "MemorialPhotos")


# ------------------------------------------------------------ wall units

func _build_wall_units() -> void:
	# Air-conditioner boxes and satellite dishes bolted to the facades, found by ray against real walls.
	var ac := BoxMesh.new()
	ac.size = Vector3(0.8, 0.55, 0.28)
	var grille := CylinderMesh.new()
	grille.top_radius = 0.19
	grille.bottom_radius = 0.19
	grille.height = 0.01
	grille.radial_segments = 14
	var dish := CylinderMesh.new()
	dish.top_radius = 0.36
	dish.bottom_radius = 0.08
	dish.height = 0.12
	dish.radial_segments = 14
	var arm := BoxMesh.new()
	arm.size = Vector3(0.03, 0.03, 0.45)
	var lnb := BoxMesh.new()
	lnb.size = Vector3(0.06, 0.06, 0.1)
	var feed := BoxMesh.new()
	feed.size = Vector3(0.02, 0.02, 1.0)
	var feed_t: Array[Transform3D] = []
	var ac_t: Array[Transform3D] = []
	var grille_t: Array[Transform3D] = []
	var dish_t: Array[Transform3D] = []
	var arm_t: Array[Transform3D] = []
	var lnb_t: Array[Transform3D] = []
	var stain_t: Array[Transform3D] = []
	var stain := QuadMesh.new()
	stain.size = Vector2(0.18, 1.0)
	for spot in _sidewalk_spots(6.0, 2.9, 3.0, false):
		var walk: Dictionary = spot.walk
		if walk.plot in [&"Block_A2", &"Block_A3", &"Block_A4", &"Block_C4"]:
			continue  # the church, kafana, market and bus station get their own details
		var out: Vector2 = walk.out
		var outward := Vector3(out.x, 0, out.y)
		var p: Vector3 = spot.pos
		var height := _random.randf_range(3.2, 14.0)
		var from := p + outward * 1.0 + Vector3(0, height, 0)
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - outward * 14.0, PROBE_MASK))
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.normal
		var wall: Vector3 = hit.position
		if absf(normal.y) > 0.15 or normal.dot(outward) < 0.7:
			continue
		var facing := Basis.looking_at(-normal, Vector3.UP)
		# the wall must be flat and solid across the unit's width and height
		var ok := true
		for probe in [Vector3(-0.45, -0.3, 0), Vector3(0.45, -0.3, 0), Vector3(-0.45, 0.3, 0), Vector3(0.45, 0.3, 0)]:
			var at: Vector3 = wall + facing * probe
			var q := _space.intersect_ray(PhysicsRayQueryParameters3D.create(at + normal * 0.5, at - normal * 0.3, PROBE_MASK))
			if q.is_empty() or absf((q.position as Vector3).distance_to(at + normal * 0.5) - 0.5) > 0.06:
				ok = false
				break
		if not ok:
			continue
		# press the unit onto the visible facade; skip it (after drawing the same random
		# numbers, so the rest of the layout stays put) when that spot is a window or a gap
		var on_wall := _visual_mount(wall, normal, facing, Vector2(0.42, 0.28))
		var mounted := on_wall != Vector3.INF
		if mounted:
			wall = on_wall
		if _random.randf() < 0.62:
			if not mounted:
				continue
			var centre := wall + normal * 0.15
			ac_t.append(Transform3D(facing, centre))
			grille_t.append(Transform3D(facing * Basis(Vector3.RIGHT, PI * 0.5), centre + normal * 0.142 + facing.x * 0.15))
			stain_t.append(Transform3D(facing, wall + normal * 0.01 - Vector3(0, 0.75, 0) + facing.x * 0.25))
		else:
			var aim := (facing * Basis(Vector3.UP, _random.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, -0.35))
			if not mounted:
				continue
			var centre := wall + normal * 0.32
			dish_t.append(Transform3D(aim * Basis(Vector3.RIGHT, PI * 0.5), centre))
			arm_t.append(Transform3D(facing, wall + normal * 0.18 + Vector3(0, -0.06, 0)))
			var head := centre + aim * Vector3(0, 0, 0.42)
			lnb_t.append(Transform3D(aim, head))
			# feed arm from the dish's lower rim up to the LNB, so the head is held, not floating
			var rim := centre + aim * Vector3(0, -0.3, 0.05)
			var span := head - rim
			feed_t.append(Transform3D(Basis.looking_at(span, aim.y) * Basis.from_scale(Vector3(1, 1, span.length())), (rim + head) * 0.5))
	var metal := _flat(Color(0.62, 0.62, 0.58), 0.55)
	var dark := _flat(Color(0.08, 0.08, 0.08), 0.6)
	_multimesh(ac, metal, ac_t, "AirConditioners", true)
	_multimesh(grille, dark, grille_t, "AirConditionerFans")
	_multimesh(dish, _flat(Color(0.72, 0.72, 0.7), 0.4), dish_t, "SatelliteDishes", true)
	_multimesh(arm, dark, arm_t, "DishArms")
	_multimesh(lnb, dark, lnb_t, "DishHeads")
	_multimesh(feed, dark, feed_t, "DishFeeds")
	var rust_streak := StandardMaterial3D.new()
	rust_streak.albedo_color = Color(0.18, 0.12, 0.07, 0.55)
	rust_streak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rust_streak.roughness = 1.0
	_multimesh(stain, rust_streak, stain_t, "DripStains")


# ------------------------------------------------------------ crows

func _crow_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := SphereMesh.new()
	body.radius = 0.09
	body.height = 0.18
	body.radial_segments = 8
	body.rings = 5
	tool.append_from(body, 0, Transform3D(Basis.from_scale(Vector3(0.85, 0.85, 1.5)).rotated(Vector3.RIGHT, 0.45), Vector3(0, 0.12, 0)))
	var head := SphereMesh.new()
	head.radius = 0.055
	head.height = 0.11
	head.radial_segments = 8
	head.rings = 4
	tool.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.24, 0.1)))
	var beak := PrismMesh.new()
	beak.size = Vector3(0.03, 0.07, 0.025)
	tool.append_from(beak, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.23, 0.18)))
	var tail := BoxMesh.new()
	tail.size = Vector3(0.07, 0.015, 0.16)
	tool.append_from(tail, 0, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 0.07, -0.17)))
	var leg := BoxMesh.new()
	leg.size = Vector3(0.012, 0.06, 0.012)
	tool.append_from(leg, 0, Transform3D(Basis.IDENTITY, Vector3(0.03, 0.02, 0.01)))
	tool.append_from(leg, 0, Transform3D(Basis.IDENTITY, Vector3(-0.03, 0.02, 0.01)))
	tool.generate_normals()
	return tool.commit()


func _build_crows() -> void:
	var spots: Array[Vector3] = []
	for top in _pole_tops:
		if _random.randf() < 0.3:
			spots.append(top + Vector3(_random.randf_range(-0.7, 0.7), 0.05, 0) * (1.0 if _random.randf() < 0.5 else 0.0))
	for point in _wire_points:
		if _random.randf() < 0.18:
			spots.append(point + Vector3(0, 0.01, 0))
	var crows: Array[Transform3D] = []
	for p in spots:
		var s := _random.randf_range(0.9, 1.15)
		crows.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU) * Basis.from_scale(Vector3.ONE * s), p))
	var feathers := _flat(Color(0.02, 0.02, 0.025), 0.45)
	_multimesh(_crow_mesh(), feathers, crows, "Crows", true)


# ------------------------------------------------------------ leaves, paper, puddles

func _build_leaves_and_paper() -> void:
	var leaf := _leaf_mesh()
	var paper := QuadMesh.new()
	paper.size = Vector2(0.3, 0.22)
	paper.orientation = PlaneMesh.FACE_Y
	var leaf_t: Array[Transform3D] = []
	var leaf_c: Array[Color] = []
	var paper_t: Array[Transform3D] = []
	var paper_c: Array[Color] = []
	var leaf_tones := [Color(0.22, 0.12, 0.04), Color(0.3, 0.18, 0.05), Color(0.16, 0.1, 0.04), Color(0.26, 0.09, 0.03), Color(0.2, 0.17, 0.06)]
	for walk in _walks:
		var length := _walk_length(walk)
		# leaves pile up against the curb and the walls; drifts of them, not an even sprinkle
		for drift in int(length / 6.0):
			var along := _random.randf_range(0.5, length - 0.5)
			var depth := _random.randf_range(0.1, 0.5) if _random.randf() < 0.6 else _random.randf_range(2.4, 2.9)
			for k in _random.randi_range(6, 18):
				var p := _walk_point(walk, along + _random.randfn(0.0, 0.7), clampf(depth + _random.randfn(0.0, 0.2), 0.05, 2.95))
				var y := _surface(p.x, p.z)
				if is_nan(y):
					continue
				leaf_t.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).rotated(Vector3.RIGHT, _random.randf_range(-0.12, 0.12)), Vector3(p.x, y + 0.006 + k * 0.0004, p.z)))
				leaf_c.append(leaf_tones[_random.randi() % leaf_tones.size()].darkened(_random.randf_range(0.0, 0.3)))
		# leaves washed into the gutter on the road side of the curb
		if walk.road:
			for k in int(length * 1.5):
				var p := _walk_point(walk, _random.randf_range(0.3, length - 0.3), _random.randf_range(-0.45, -0.05))
				if _in_intersection(p.x, p.z, 0.0):
					continue
				var y := _ground(p.x, p.z)
				leaf_t.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU), Vector3(p.x, y + 0.012, p.z)))
				leaf_c.append(leaf_tones[_random.randi() % leaf_tones.size()].darkened(_random.randf_range(0.2, 0.5)))
		for k in int(length / 9.0):
			var p := _walk_point(walk, _random.randf_range(0.5, length - 0.5), _random.randf_range(0.3, 2.8))
			var y := _surface(p.x, p.z)
			if is_nan(y):
				continue
			paper_t.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).rotated(Vector3.FORWARD, _random.randf_range(-0.08, 0.08)), Vector3(p.x, y + 0.01, p.z)))
			paper_c.append(Color(0.62, 0.6, 0.55).darkened(_random.randf_range(0.0, 0.45)))
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.roughness = 0.55
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_multimesh(leaf, leaf_mat, leaf_t, "FallenLeaves", false, leaf_c)
	var paper_mat := StandardMaterial3D.new()
	paper_mat.vertex_color_use_as_albedo = true
	paper_mat.roughness = 0.9
	paper_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_multimesh(paper, paper_mat, paper_t, "WetPaper", false, paper_c)


func _leaf_mesh() -> ArrayMesh:
	# a small pointed leaf with its edges curled up, so it reads as a leaf and not a square
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0, 0.0, 0.065)
	var stem := Vector3(0, 0.0, -0.05)
	var left := Vector3(-0.034, 0.012, 0.0)
	var right := Vector3(0.034, 0.012, 0.0)
	var mid := Vector3(0, -0.002, 0.005)
	for tri in [[mid, tip, left], [mid, right, tip], [mid, left, stem], [mid, stem, right]]:
		for v: Vector3 in tri:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(v)
	return tool.commit()


func _puddle_mesh(seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.4
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 28
	for s in segments:
		var a0 := float(s) / segments * TAU
		var a1 := float(s + 1) / segments * TAU
		var r0 := 1.0 + noise.get_noise_2d(cos(a0) * 2.0, sin(a0) * 2.0) * 0.6
		var r1 := 1.0 + noise.get_noise_2d(cos(a1) * 2.0, sin(a1) * 2.0) * 0.6
		for v in [Vector3.ZERO, Vector3(cos(a1) * r1, 0, sin(a1) * r1), Vector3(cos(a0) * r0, 0, sin(a0) * r0)]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(v)
	return tool.commit()


func _build_puddles() -> void:
	# Long shallow puddles along the gutters, where rain actually collects.
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.05, 0.06, 0.07, 0.5)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.02
	water.metallic = 0.3
	water.metallic_specular = 1.0
	var meshes := [_puddle_mesh(3), _puddle_mesh(9)]
	var ts: Array = [[], []]
	for walk in _walks:
		if not walk.road:
			continue
		var out: Vector2 = walk.out
		var length := _walk_length(walk)
		for k in int(length / 14.0):
			var along := _random.randf_range(1.0, length - 1.0)
			var p := _walk_point(walk, along, -_random.randf_range(0.5, 0.9))
			if _in_intersection(p.x, p.z, 0.5):
				continue
			var stretch := Vector3(0.5, 1.0, _random.randf_range(1.0, 2.2)) if out.x != 0.0 else Vector3(_random.randf_range(1.0, 2.2), 1.0, 0.5)
			ts[k % 2].append(Transform3D(Basis.from_scale(stretch), Vector3(p.x, _ground(p.x, p.z) + 0.018, p.z)))
	for i in 2:
		var arr: Array[Transform3D] = []
		arr.assign(ts[i])
		_multimesh(meshes[i], water, arr, "GutterPuddles%d" % i)


# ------------------------------------------------------------ posters

func _build_columns() -> void:
	var corners := [Vector3(0, 0, 0), Vector3(-62, 0, 34), Vector3(43.3, 0, -64.5), Vector3(0, 0, 34), Vector3(-62, 0, 0)]
	var poster_mat := StandardMaterial3D.new()
	poster_mat.albedo_texture = POSTER
	poster_mat.roughness = 0.95
	poster_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# posters are bent around the column, so their edges don't stick out
	var poster := _curved_sheet(0.7, 0.98, 0.557)
	var notice := _notice_mesh(0.22, 0.31, 0.559, 0)
	var torn := _notice_mesh(0.22, 0.31, 0.559, 1)
	for i in corners.size():
		var c: Vector3 = corners[i]
		var ix := ROAD_X.find(c.x)
		var iz := ROAD_Z.find(c.z)
		var x: float = c.x + ROAD_X_HALF[ix] + 1.4
		var z: float = c.z + ROAD_Z_HALF[iz] + 1.4
		var y := _surface(x, z)
		if is_nan(y):
			y = _ground(x, z)
		var base := Vector3(x, y, z)
		var column_root := Node3D.new()
		column_root.name = "PosterColumn%d" % i
		column_root.position = base
		add_child(column_root)
		_take(base, 0.7)
		var column := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.55
		cyl.bottom_radius = 0.55
		cyl.height = 2.8
		cyl.radial_segments = 20
		column.mesh = cyl
		column.material_override = _flat(Color(0.1, 0.13, 0.11), 0.7)
		column.position = Vector3(0, 1.4, 0)
		column_root.add_child(column)
		for k in 3:
			var sheet := MeshInstance3D.new()
			sheet.mesh = poster
			sheet.material_override = poster_mat
			sheet.position = Vector3(0, 1.6, 0)
			sheet.rotation.y = k * TAU / 3.0 + i
			column_root.add_child(sheet)
			var obit := MeshInstance3D.new()
			obit.mesh = notice if (k + i) % 2 == 0 else torn
			obit.material_override = _notice_material()
			obit.position = Vector3(0, 0.75 + 0.05 * k, 0)
			obit.rotation.y = k * TAU / 3.0 + i + 1.05
			column_root.add_child(obit)
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = 0.0
		cap_mesh.bottom_radius = 0.65
		cap_mesh.height = 0.5
		cap_mesh.radial_segments = 20
		cap.mesh = cap_mesh
		cap.material_override = _flat(Color(0.06, 0.06, 0.06), 0.6)
		cap.position = Vector3(0, 3.05, 0)
		column_root.add_child(cap)
		_add_cylinder_collision(base + Vector3(0, 1.4, 0), 0.55, 2.8)


func _curved_sheet(width: float, height: float, radius: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 10
	for c in cols:
		for corner in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
			var t := float(c + corner[0]) / cols
			var ang := (t - 0.5) * width / radius
			tool.set_normal(Vector3(sin(ang), 0, cos(ang)))
			tool.set_uv(Vector2(t, corner[1]))
			tool.add_vertex(Vector3(sin(ang) * radius, (0.5 - corner[1]) * height, cos(ang) * radius))
	return tool.commit()


# ------------------------------------------------------------ burned-out car

func _wreck_car() -> void:
	var car := SEDAN.instantiate() as Node3D
	car.name = "BurnedOutSedan"
	add_child(car)
	# nosed into the curb on the main street, two wheels up on the pavement
	car.position = Vector3(-4.6, _ground(-4.6, 22.0), 22.0)
	car.rotation = Vector3(0.0, 0.42, 0.035)
	_take(car.position, 2.6)
	var charred := _flat(Color(0.035, 0.03, 0.028), 0.95)
	for mesh: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = charred
	for light: Light3D in car.find_children("*", "Light3D", true, false):
		light.queue_free()
	car.remove_from_group("interactable")
	var ember := OmniLight3D.new()
	ember.position = Vector3(0, 0.6, 0)
	ember.light_color = Color(1.0, 0.3, 0.08)
	ember.light_energy = 0.7
	ember.omni_range = 4.0
	ember.shadow_enabled = false
	car.add_child(ember)
	# broken glass around it
	var shard := PrismMesh.new()
	shard.size = Vector3(0.05, 0.004, 0.04)
	var shards: Array[Transform3D] = []
	for k in 60:
		var at := car.position + Vector3(_random.randfn(0.0, 1.2), 0.0, _random.randfn(0.0, 1.8))
		var y := _surface(at.x, at.z)
		if is_nan(y):
			continue
		shards.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU), Vector3(at.x, y + 0.004, at.z)))
	var glass := _flat(Color(0.5, 0.6, 0.6), 0.05)
	glass.metallic_specular = 1.0
	_multimesh(shard, glass, shards, "BrokenGlass")


# ------------------------------------------------------------ lamp sashes, fog, skyline

func _add_sashes(city: Node3D) -> void:
	# red folk sashes knotted around some lamp posts
	var sash_mesh := CylinderMesh.new()
	sash_mesh.top_radius = 0.09
	sash_mesh.bottom_radius = 0.09
	sash_mesh.height = 0.2
	sash_mesh.radial_segments = 10
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(0.05, 0.7, 0.01)
	var sash_t: Array[Transform3D] = []
	var tail_t: Array[Transform3D] = []
	var index := 0
	for pole: Node3D in city.get_node("Streetlights").get_children():
		if index % 3 == 0:
			var p := pole.global_position
			sash_t.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.5, 0)))
			tail_t.append(Transform3D(Basis.from_euler(Vector3(0, 0.6, 0.15)), p + Vector3(0.09, 1.15, 0.06)))
		index += 1
	var sash_mat := _flat(Color(0.45, 0.03, 0.04), 1.0)
	_multimesh(sash_mesh, sash_mat, sash_t, "LampSashes")
	_multimesh(tail_mesh, sash_mat, tail_t, "LampSashTails")


func _add_ground_fog() -> void:
	# One low mist layer over the whole town. It thins out with height and fades at its far
	# edges, so it never shows up as a box: separate small boxes looked like dark slabs
	# floating over the streets.
	var fog := FogVolume.new()
	fog.name = "GroundMist"
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fog.size = Vector3(240.0, 4.0, 210.0)
	var mat := FogMaterial.new()
	mat.density = 0.035
	mat.albedo = Color(0.55, 0.6, 0.72)
	mat.height_falloff = 1.4
	mat.edge_fade = 4.0
	fog.material = mat
	fog.position = Vector3(-5.0, _ground(-5.0, -16.0) - 1.4, -16.0)
	add_child(fog)


func _add_skyline() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.015, 0.02, 0.03)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_fog = true
	var window := StandardMaterial3D.new()
	window.albedo_color = Color(1.0, 0.7, 0.35)
	window.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	window.disable_fog = true
	var center := Vector3(-5, 0, -20)
	var hills: Array[Transform3D] = []
	var blocks: Array[Transform3D] = []
	var lit: Array[Transform3D] = []
	for i in 40:
		var ang := i * TAU / 40.0 + _random.randf_range(-0.05, 0.05)
		var r := _random.randf_range(210.0, 250.0)
		var p := center + Vector3(cos(ang) * r, 0, sin(ang) * r)
		var h := _random.randf_range(20.0, 55.0)
		hills.append(Transform3D(Basis.from_scale(Vector3(_random.randf_range(40, 70), h, _random.randf_range(30, 50))), Vector3(p.x, -4, p.z)))
		if i % 5 == 0:
			for k in 3:
				var bw := _random.randf_range(10, 16)
				var bh := _random.randf_range(28, 50)
				var bp := p + Vector3(_random.randf_range(-14, 14), 0, _random.randf_range(-14, 14))
				blocks.append(Transform3D(Basis.from_scale(Vector3(bw, bh, bw * 0.6)), Vector3(bp.x, bh * 0.5, bp.z)))
				for w in 4:
					if _random.randf() < 0.5:
						var lateral := _random.randf_range(-0.4, 0.4)
						var wy := _random.randf_range(4, bh - 3)
						# put the lit window on the block face that looks at the town
						var toward := (center - bp).normalized()
						var normal := Vector3(signf(toward.x), 0, 0)
						var wp := Vector3(bp.x + normal.x * (bw * 0.5 + 0.01), wy, bp.z + lateral * bw * 0.6 * 0.8)
						if absf(toward.z) / 0.3 > absf(toward.x) / 0.5:
							normal = Vector3(0, 0, signf(toward.z))
							wp = Vector3(bp.x + lateral * bw, wy, bp.z + normal.z * (bw * 0.3 + 0.01))
						lit.append(Transform3D(Basis.looking_at(-normal, Vector3.UP) * Basis.from_scale(Vector3(1.2, 1.6, 1)), wp))
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var box := BoxMesh.new()
	var quad := QuadMesh.new()
	_multimesh(sphere, mat, hills, "DistantHills")
	_multimesh(box, mat, blocks, "DistantBlocks")
	_multimesh(quad, window, lit, "DistantWindows")
