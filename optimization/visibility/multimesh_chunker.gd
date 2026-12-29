extends Node
## Splits large scattered MultiMeshes (weeds, nettles, ferns, rubble, clutter) into spatial cells
## at load time. One MultiMesh that covers a whole village or palace is always drawn complete and
## always at LOD 0, because Godot chooses frustum visibility and mesh LOD per MultiMesh. Per-cell
## MultiMeshes let the camera frustum skip cells behind the player and let distant cells use the
## mesh LODs that already exist (Godot's own 1-pixel criterion), with the same plants in the same
## places. The original nodes are only hidden, never removed or changed on disk.

@export var targets: Array[NodePath] = []
@export var cell_size := 14.0
## Only split MultiMeshes whose mesh is at least this heavy (light ones are cheaper as one draw).
@export var min_triangles := 600
@export var min_instances := 24

var _base_ranges := {}
var _detail_scale := 1.0
var created := 0

func _ready() -> void:
	add_to_group(&"detail_distance_listener")
	_split.call_deferred()

func _triangles(mesh: Mesh) -> int:
	if not mesh is ArrayMesh:
		return 1000000
	var am := mesh as ArrayMesh
	var total := 0
	for s in am.get_surface_count():
		var n: int = am.surface_get_array_index_len(s)
		total += (n if n > 0 else am.surface_get_array_len(s)) / 3
	return total

func _split() -> void:
	var t0 := Time.get_ticks_usec()
	for path in targets:
		var root := get_node_or_null(path)
		if root == null:
			continue
		var list: Array[Node] = []
		if root is MultiMeshInstance3D:
			list.append(root)
		list.append_array(root.find_children("*", "MultiMeshInstance3D", true, false))
		for node in list:
			_split_one(node as MultiMeshInstance3D)
	print_verbose("MultiMeshChunker: %d cells in %.1f ms" % [created, (Time.get_ticks_usec() - t0) / 1000.0])

func _split_one(mmi: MultiMeshInstance3D) -> void:
	var mm := mmi.multimesh
	if mm == null or mm.mesh == null or not mmi.visible or mm.transform_format != MultiMesh.TRANSFORM_3D:
		return
	var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	if count < min_instances or _triangles(mm.mesh) < min_triangles:
		return
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var buffer := mm.buffer
	if buffer.size() < count * stride:
		return
	var to_world := mmi.global_transform
	var cells := {}
	for i in count:
		var o := i * stride
		var world := to_world * Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11])
		var key := Vector2i(floori(world.x / cell_size), floori(world.z / cell_size))
		var data: PackedFloat32Array = cells.get_or_add(key, PackedFloat32Array())
		data.append_array(buffer.slice(o, o + stride))
		cells[key] = data
	if cells.size() < 2:
		return
	var parent := mmi.get_parent()
	for key: Vector2i in cells:
		var data: PackedFloat32Array = cells[key]
		var part := MultiMesh.new()
		part.transform_format = MultiMesh.TRANSFORM_3D
		part.use_colors = mm.use_colors
		part.use_custom_data = mm.use_custom_data
		part.mesh = mm.mesh
		part.instance_count = data.size() / stride
		part.buffer = data
		var cell := MultiMeshInstance3D.new()
		cell.name = "%s_cell_%d_%d" % [mmi.name, key.x, key.y]
		cell.multimesh = part
		cell.transform = mmi.transform
		cell.material_override = mmi.material_override
		cell.material_overlay = mmi.material_overlay
		cell.cast_shadow = mmi.cast_shadow
		cell.layers = mmi.layers
		cell.lod_bias = mmi.lod_bias
		cell.gi_mode = mmi.gi_mode
		cell.extra_cull_margin = mmi.extra_cull_margin
		cell.visibility_range_begin = mmi.visibility_range_begin
		cell.visibility_range_end = mmi.visibility_range_end
		cell.visibility_range_end_margin = mmi.visibility_range_end_margin
		cell.visibility_range_fade_mode = mmi.visibility_range_fade_mode
		cell.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		parent.add_child(cell, false, Node.INTERNAL_MODE_BACK)
		if mmi.visibility_range_end > 0.0:
			# Per-cell distance is measured to the cell, so plants keep their authored range.
			_base_ranges[cell] = mmi.visibility_range_end
		created += 1
	mmi.visible = false
	set_detail_scale(_detail_scale)

## Same hook the palace and village scripts use for Settings > Graphics > "Small detail distance".
func set_detail_scale(scale: float) -> void:
	_detail_scale = scale
	for cell: GeometryInstance3D in _base_ranges:
		if is_instance_valid(cell):
			cell.visibility_range_end = _base_ranges[cell] * scale
			cell.visibility_range_end_margin = cell.visibility_range_end * 0.12
