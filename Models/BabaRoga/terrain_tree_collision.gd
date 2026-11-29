extends Node3D

## Reads the same transforms Terrain3D uses for its painted tree MultiMeshes.
@export var tree_mesh_id := 0
@export var trunk_radius := 0.34
@export var trunk_height := 3.15
@export var cell_size := 24.0
@export var active_radius := 38.0
@export var refresh_seconds := 0.28

@onready var terrain: Terrain3D = $"../Terrain3D"
@onready var player: Node3D = $"../CharacterBody3D"
@onready var witch: Node3D = $"../BabaRogasHouse/BabaRoga"
var cells: Dictionary = {}
var active: Dictionary = {}
var shapes: Dictionary = {}
var time_left := 0.0


func _ready() -> void:
	var region_spacing := terrain.get_region_size() * terrain.get_vertex_spacing()
	for region: Terrain3DRegion in terrain.get_data().get_regions_active():
		var location := region.get_location()
		var offset := Vector3(location.x * region_spacing, 0, location.y * region_spacing)
		var region_trees: Dictionary = region.get_instances().get(tree_mesh_id, {})
		for entry: Array in region_trees.values():
			for tree: Transform3D in entry[0]:
				tree.origin += offset
				var cell := _cell(tree.origin)
				if not cells.has(cell):
					cells[cell] = []
				cells[cell].append(tree)
	_refresh()


func _physics_process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		time_left = refresh_seconds
		_refresh()


func _cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / cell_size), floori(point.z / cell_size))


func _refresh() -> void:
	var wanted: Dictionary = {}
	_collect_cells(wanted, player.global_position)
	if witch.is_in_group("baba_roga"):
		_collect_cells(wanted, witch.global_position)
	for cell: Vector2i in active.keys():
		if not wanted.has(cell):
			PhysicsServer3D.free_rid(active[cell])
			active.erase(cell)
	for cell: Vector2i in wanted:
		if not active.has(cell):
			active[cell] = _activate(cell)


func _collect_cells(wanted: Dictionary, center: Vector3) -> void:
	var extent := Vector3(active_radius, 0, active_radius)
	var first := _cell(center - extent)
	var last := _cell(center + extent)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, z)
			if cells.has(cell):
				wanted[cell] = true


func _activate(cell: Vector2i) -> RID:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, 1)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
	var anchor := Vector3(cell.x * cell_size, 0, cell.y * cell_size)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, anchor))
	for tree: Transform3D in cells[cell]:
		var scaled := tree.basis.get_scale().abs()
		var radius := maxi(1, roundi(trunk_radius * maxf(scaled.x, scaled.z) * 20.0))
		var height := maxi(2, roundi(trunk_height * scaled.y * 4.0))
		var key := Vector2i(radius, height)
		if not shapes.has(key):
			var cylinder := CylinderShape3D.new()
			cylinder.radius = radius / 20.0
			cylinder.height = height / 4.0
			shapes[key] = cylinder
		var shape: CylinderShape3D = shapes[key]
		var axis := tree.basis.y.normalized()
		var local_center := tree.origin - anchor + axis * (shape.height * 0.5 - 0.13)
		PhysicsServer3D.body_add_shape(body, shape.get_rid(), Transform3D(Basis(Quaternion(Vector3.UP, axis)), local_center))
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	return body


func _exit_tree() -> void:
	for body: RID in active.values():
		PhysicsServer3D.free_rid(body)
	active.clear()
