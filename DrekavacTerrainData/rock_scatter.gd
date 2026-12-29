extends Node3D

enum Density { OFF, LOW, HIGH }

@export var density: Density = Density.LOW:
	set(value):
		if density == value:
			return
		density = value
		if is_node_ready():
			_reset()

const SOURCES := [
	preload("res://demo/assets/models/RockA.glb"),
	preload("res://demo/assets/models/RockB.glb"),
	preload("res://demo/assets/models/RockC.glb"),
]
# World-space rock (same as the mountain cliffs). The old demo material showed wasp-nest stripes up close.
const STONE := preload("res://Models/DrekavacCamp/drekavacmountainritual/materials/mr_cliff_rock.tres")
const WorldBounds := preload("res://Models/DrekavacCamp/worldbounds/scripts/world_bounds.gd")
const TerrainHeight := preload("res://DrekavacTerrainData/terrain_height.gd")
const CHUNK_SIZE := 32.0
const RADIUS := 3
const TRAIL_ID := 5
const SEED := 47819
## How much of each rock is buried on flat ground.
const SUNK := 0.36
## Steepest ground (normal.y) that still gets loose rocks.
const MIN_UP := 0.80

@onready var terrain: Terrain3D = $"../Terrain3D"
@onready var river = $"../River"
@onready var camp: CollisionShape3D = $"../Campside/CampBoundary/Shape"
@onready var player: CharacterBody3D = $"../CharacterBody3D"
@onready var trail_sign := get_node_or_null("../CityTrailExit") as Node3D

var meshes: Array[Mesh] = []
var fits: Array[Transform3D] = []
var hulls: Array[ConvexPolygonShape3D] = []
var material: Material
var bridge_a: Vector2
var bridge_b: Vector2
var spawn_point: Vector2
var chunks: Dictionary[Vector2i, Node3D] = {}
var pending: Array[Vector2i] = []
var last_cell := Vector2i.MAX

func _ready() -> void:
	var log_mesh: MeshInstance3D = $"../DeadTreeTrunkExample/Model/dead_tree_trunk"
	var bounds := log_mesh.get_aabb()
	var end := bounds.get_center()
	end.x = bounds.position.x
	bridge_a = _xz(log_mesh.to_global(end))
	end.x = bounds.end.x
	bridge_b = _xz(log_mesh.to_global(end))
	spawn_point = _xz(player.global_position)
	_reset()

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _load_meshes() -> void:
	material = STONE
	for source: PackedScene in SOURCES:
		var model := source.instantiate()
		var instance: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh := instance.mesh
		meshes.append(mesh)
		# Lay the source's long axis along the ground and give it a unit width.
		var rotation := Basis(Vector3.BACK, PI * 0.5)
		var bounds := Transform3D(rotation, Vector3.ZERO) * mesh.get_aabb()
		var scale_factor := 1.0 / maxf(bounds.size.x, bounds.size.z)
		var pivot := bounds.get_center()
		pivot.y = bounds.position.y + bounds.size.y * SUNK
		fits.append(Transform3D(rotation.scaled(Vector3.ONE * scale_factor), -pivot * scale_factor))
		hulls.append(_simple_hull(mesh))
		model.free()

func _simple_hull(mesh: Mesh) -> ConvexPolygonShape3D:
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var points := PackedVector3Array()
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var direction := Vector3(x, y, z)
				if direction == Vector3.ZERO:
					continue
				var extreme := vertices[0]
				for vertex in vertices:
					if vertex.dot(direction) > extreme.dot(direction):
						extreme = vertex
				if not points.has(extreme):
					points.append(extreme)
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull

func _reset() -> void:
	for chunk in chunks.values():
		if is_instance_valid(chunk):
			remove_child(chunk)
			chunk.queue_free()
	chunks.clear()
	pending.clear()
	last_cell = Vector2i.MAX
	if density != Density.OFF and meshes.is_empty():
		_load_meshes()
	set_physics_process(density != Density.OFF)

func _physics_process(_delta: float) -> void:
	if terrain.data == null:
		return
	var cell := Vector2i((_xz(player.global_position) / CHUNK_SIZE).floor())
	if cell != last_cell:
		last_cell = cell
		for key: Vector2i in chunks.keys():
			var offset := (key - cell).abs()
			if maxi(offset.x, offset.y) > RADIUS:
				var chunk := chunks[key]
				if is_instance_valid(chunk):
					remove_child(chunk)
					chunk.queue_free()
				chunks.erase(key)
		pending.clear()
		for z in range(-RADIUS, RADIUS + 1):
			for x in range(-RADIUS, RADIUS + 1):
				var key := cell + Vector2i(x, z)
				var middle := (Vector2(key) + Vector2(0.5, 0.5)) * CHUNK_SIZE
				if not chunks.has(key) and WorldBounds.keeps_area(middle, CHUNK_SIZE * 0.5, WorldBounds.KEEP_SMALL_DETAIL):
					pending.append(key)
		pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(cell) > b.distance_squared_to(cell))
	if not pending.is_empty():
		var key: Vector2i = pending.pop_back()
		chunks[key] = _build_chunk(key)

func _can_place(point: Vector3, radius: float) -> bool:
	var pos := _xz(point)
	for node in get_tree().get_nodes_in_group("terrain_scatter_exclusion"):
		if node is CollisionShape3D and node.shape is BoxShape3D:
			var excl_local: Vector3 = node.to_local(point)
			var excl_half: Vector3 = node.shape.size * 0.5
			if absf(excl_local.x) <= excl_half.x + radius and absf(excl_local.z) <= excl_half.z + radius:
				return false
	var local := camp.to_local(point)
	var half_size := (camp.shape as BoxShape3D).size * 0.5
	if absf(local.x) <= half_size.x + radius + 3.0 and absf(local.z) <= half_size.z + radius + 3.0:
		return false
	var bridge := Geometry2D.get_closest_point_to_segment(pos, bridge_a, bridge_b)
	if pos.distance_to(bridge) <= 5.0 + radius or pos.distance_to(spawn_point) <= 4.0 + radius:
		return false
	if is_instance_valid(trail_sign) and pos.distance_to(_xz(trail_sign.global_position)) <= 4.0 + radius:
		return false
	for dz in [-radius, 0.0, radius]:
		if river.is_over_channel(point + Vector3(0, 0, dz), radius + 1.0):
			return false
	# Include every terrain paint sample that can contribute to this footprint.
	var spacing := terrain.vertex_spacing
	var reach := Vector2.ONE * (radius + spacing)
	var first := Vector2i(((pos - reach) / spacing).ceil())
	var last := Vector2i(((pos + reach) / spacing).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var sample_point := Vector3(x * spacing, 0, z * spacing)
			var ids := terrain.data.get_texture_id(sample_point)
			if not ids.is_finite() or not is_finite(terrain.data.get_height(sample_point)):
				return false
			if (ids.x == TRAIL_ID and ids.z < 1.0) or (ids.y == TRAIL_ID and ids.z > 0.0):
				return false
	return true

func _gap_below(centre: Vector3, up: Vector3, radius: float) -> float:
	var gap := 0.0
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0) * radius
		var on_plane := centre.y - (up.x * way.x + up.z * way.y) / up.y
		var ground := TerrainHeight.at(terrain, centre + Vector3(way.x, 0.0, way.y))
		if not is_finite(ground):
			return INF
		gap = maxf(gap, on_plane - ground)
	return gap

func _build_chunk(key: Vector2i) -> Node3D:
	var origin := Vector3(key.x, 0.0, key.y) * CHUNK_SIZE
	var chunk := Node3D.new()
	var body := StaticBody3D.new()
	var batches := [[], [], []]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ SEED
	# Diagonal quadrants are used on Low. High fills the other two as well.
	for quadrant: Vector2i in [Vector2i.ZERO, Vector2i.ONE, Vector2i.RIGHT, Vector2i.DOWN]:
		if density == Density.LOW and quadrant.x != quadrant.y:
			continue
		var center := origin + Vector3(quadrant.x * 16 + rng.randf_range(4, 12), 0, quadrant.y * 16 + rng.randf_range(4, 12))
		var has_boulder := rng.randf() < 0.47
		var count := rng.randi_range(3, 6)
		for i in count:
			var large := i == 0 and has_boulder
			var model := rng.randi_range(0, meshes.size() - 1)
			var size := rng.randf_range(1.35, 2.35) if large else rng.randf_range(0.24, 0.60)
			var angle := rng.randf() * TAU
			var stone := center
			if i != 0:
				var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.6, 3.4)
				stone += Vector3(offset.x, 0, offset.y)
			stone.y = TerrainHeight.at(terrain, stone)
			if not is_finite(stone.y) or not _can_place(stone, size):
				continue
			var up := terrain.data.get_normal(stone)
			if not up.is_finite() or up.y < MIN_UP:
				continue
			# The ground may drop away next to the centre point: bury the rock by the deepest gap under
			# its rim so that no side floats, and leave it out where the edge is too sharp.
			var gap := _gap_below(stone, up, size * 0.5)
			if gap > size * 0.22:
				continue
			stone -= up * gap
			var right := up.cross(Vector3.BACK).normalized()
			var basis := Basis(right, up, right.cross(up)).rotated(up, angle).scaled(Vector3.ONE * size)
			var placement := Transform3D(basis, stone - origin) * fits[model]
			batches[model].append(placement)
			if large:
				var collider := CollisionShape3D.new()
				collider.shape = hulls[model]
				collider.transform = placement
				body.add_child(collider)
	for i in meshes.size():
		var placements: Array = batches[i]
		if placements.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = meshes[i]
		batch.instance_count = placements.size()
		for j in placements.size():
			batch.set_instance_transform(j, placements[j])
		var rocks := MultiMeshInstance3D.new()
		rocks.multimesh = batch
		rocks.material_override = material
		rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rocks.visibility_range_end = 89.0
		chunk.add_child(rocks)
	if body.get_child_count() > 0:
		chunk.add_child(body)
	else:
		body.free()
	if chunk.get_child_count() == 0:
		chunk.free()
		return null
	chunk.position = to_local(origin)
	chunk.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(chunk)
	return chunk
