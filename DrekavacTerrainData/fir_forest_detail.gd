@tool
extends Node3D

## Editor preview cutoff, measured from the editor camera to each grove's bounds.
@export_range(100.0, 2000.0, 10.0, "or_greater", "suffix:m") var render_distance := 300.0:
	set(value):
		render_distance = maxf(100.0, value)
		if is_node_ready():
			_apply_render_distance()

## Gameplay cutoff in metres. Zero keeps distant tree images visible across the map.
@export_range(0.0, 2000.0, 10.0, "or_greater", "suffix:m") var game_render_distance := 0.0:
	set(value):
		game_render_distance = maxf(0.0, value)
		if is_node_ready():
			_apply_render_distance()

## Distance from the active camera at which a fir switches to its detailed mesh.
@export_range(10.0, 100.0, 1.0, "suffix:m") var detail_distance := 38.0

## Distant-tree HLOD: beyond this distance the per-grove impostor MultiMeshes of a whole
## HLOD cell are replaced by one merged MultiMesh per tree variant (same meshes, same transforms,
## so nothing changes on screen, but ~16 groves cost 3 draw calls instead of 48).
@export var hlod_enabled := true
@export_range(80.0, 1000.0, 10.0, "suffix:m") var hlod_distance := 160.0
## Detailed (near) firs cast shadows (flashlight, lanterns, moon). Turned off only on Potato.
var tree_shadows := true:
	set(value):
		tree_shadows = value
		for batch in batches:
			batch.detailed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if value else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for tree in batch.trees:
				if tree.is_valid():
					RenderingServer.instance_geometry_set_cast_shadows_setting(tree, _tree_shadow_setting())

const WorldBounds := preload("res://Models/DrekavacCamp/worldbounds/scripts/world_bounds.gd")
const HLOD_CELL_SIZE := 200.0
const HLOD_STEP := 8.0
const SWITCH_MARGIN := 4.0
const CAMERA_STEP := 1.0
const CELL_SIZE := 64.0
const UPDATE_BUDGET_USEC := 1500
## Near firs never use a coarser mesh than this many pixels of error, whatever "World detail" says.
const TREE_LOD_PIXELS := 2.0

## Near firs are drawn as ONE RENDER INSTANCE PER TREE, not as a MultiMesh. The engine culls, picks
## the mesh LOD and tests occlusion per instance: a MultiMesh of a 32 m grove was drawn completely, at
## the LOD of its closest tree, as soon as a corner of it was on screen or in the flashlight cone.
## Godot still merges equal trees into instanced draw calls by itself.
## `detailed` is never shown in game: it holds the shared settings (layers, shadows) for its trees.
class TreeBatch:
	var detailed: MultiMeshInstance3D
	var distant: MultiMeshInstance3D
	var original_detailed: MultiMesh
	var original_distant: MultiMesh
	var bounds: AABB
	var transforms: Array[Transform3D] = []
	var positions := PackedVector3Array()
	var uses_detail := PackedByteArray()
	var detail_count := 0
	var trees: Array[RID] = []  # one per transform; an empty RID while the tree is a distant card
	var tree_layers := 0
	var distant_buffer: MultiMesh

var batches: Array[TreeBatch] = []
var spatial_cells := {}
var active_batches := {}
var update_queue: Array[TreeBatch] = []
var last_camera_position := Vector3.INF
var tree_pool: Array[RID] = []
var tree_lod_bias := 1.0
var editor_update_time := 0.0

class HlodCell:
	var bounds: AABB
	var batches: Array = []
	var merged: Array[MultiMeshInstance3D] = []
	var active := false

var hlod_cells: Array[HlodCell] = []
var last_hlod_position := Vector3.INF
var hlod_active_count := 0


func _enter_tree() -> void:
	# Detail updates repack stationary trees into different MultiMesh slots each frame.
	# Interpolating a reused slot would blend between two unrelated tree positions.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	_apply_render_distance()
	if not Engine.is_editor_hint() and WorldBounds.enabled:
		_cull_outside_world_bounds()
	for grove in get_children():
		for child in grove.get_children():
			if not child is MultiMeshInstance3D or not child.name.begins_with("Firs"):
				continue
			var distant := grove.get_node_or_null("Distant" + String(child.name)) as MultiMeshInstance3D
			if not distant or not child.multimesh or not distant.multimesh:
				continue
			var batch := TreeBatch.new()
			batch.detailed = child
			batch.distant = distant
			batch.original_detailed = child.multimesh
			batch.original_distant = distant.multimesh
			batch.bounds = child.global_transform * batch.original_detailed.get_aabb()
			if batch.bounds.size == Vector3.ZERO:
				# Some renderers (headless/server) report no MultiMesh AABB; derive it from the trees.
				batch.bounds = _bounds_from_buffer(child, batch.original_detailed)
			if Engine.is_editor_hint():
				batch.detailed.visibility_range_end = 0.0
			else:
				batch.detailed.hide()
				batch.detailed.visibility_range_end = game_render_distance
				batch.distant.show()
			batch.distant.visibility_range_begin = 0.0
			batches.append(batch)
			if not Engine.is_editor_hint():
				var first_cell := Vector2i(floori(batch.bounds.position.x/CELL_SIZE),floori(batch.bounds.position.z/CELL_SIZE))
				var last_cell := Vector2i(floori(batch.bounds.end.x/CELL_SIZE),floori(batch.bounds.end.z/CELL_SIZE))
				for z in range(first_cell.y,last_cell.y+1):
					for x in range(first_cell.x,last_cell.x+1):
						var cell := Vector2i(x,z)
						if not spatial_cells.has(cell):
							spatial_cells[cell] = []
						spatial_cells[cell].append(batch)
	if not Engine.is_editor_hint() and hlod_enabled:
		_plan_hlod_cells()
	if not Engine.is_editor_hint():
		_fix_branch_bark()


## Drops the firs that stand outside the playable area (WorldBounds) before any batching, so
## they cost nothing: no draw calls, no shadows, no HLOD cells, no detail swaps. Groves that end
## up empty are freed with their trunk collision. The forest beyond is a painted backdrop.
func _cull_outside_world_bounds() -> void:
	var keep := WorldBounds.RECT.grow(WorldBounds.KEEP_TREES)
	var freed := 0
	var dropped := 0
	for grove in get_children():
		var remaining := 0
		for child in grove.get_children():
			if not child is MultiMeshInstance3D or not child.multimesh:
				continue
			var node := child as MultiMeshInstance3D
			var multimesh := node.multimesh
			var box := node.global_transform * multimesh.get_aabb()
			var area := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			if box.size != Vector3.ZERO and keep.encloses(area):
				remaining += multimesh.instance_count
				continue
			if box.size != Vector3.ZERO and not keep.intersects(area):
				dropped += multimesh.instance_count
				node.multimesh = null
				continue
			var stride := 12 + (4 if multimesh.use_colors else 0) + (4 if multimesh.use_custom_data else 0)
			var buffer := multimesh.buffer
			if multimesh.transform_format != MultiMesh.TRANSFORM_3D or buffer.size() < multimesh.instance_count * stride:
				remaining += multimesh.instance_count
				continue
			var kept := PackedFloat32Array()
			var count := 0
			for index in multimesh.instance_count:
				var o := index * stride
				var origin := node.to_global(Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]))
				if keep.has_point(Vector2(origin.x, origin.z)):
					kept.append_array(buffer.slice(o, o + stride))
					count += 1
			dropped += multimesh.instance_count - count
			if count == multimesh.instance_count:
				remaining += count
				continue
			var trimmed := MultiMesh.new()
			trimmed.transform_format = MultiMesh.TRANSFORM_3D
			trimmed.use_colors = multimesh.use_colors
			trimmed.use_custom_data = multimesh.use_custom_data
			trimmed.mesh = multimesh.mesh
			trimmed.instance_count = count
			if count > 0:
				trimmed.buffer = kept
			node.multimesh = trimmed
			remaining += count
		if remaining == 0:
			remove_child(grove)
			grove.free()
			freed += 1
	print("FirForest: %d firs outside the playable area dropped, %d empty groves freed." % [dropped, freed])


func _apply_render_distance() -> void:
	if not hlod_cells.is_empty():
		_apply_hlod_cutoff()
		last_hlod_position = Vector3.INF
	var cutoff := render_distance if Engine.is_editor_hint() else game_render_distance
	for grove in get_children():
		for child in grove.get_children():
			if child is MultiMeshInstance3D:
				if child.name.begins_with("DistantFirs"):
					child.visibility_range_end = cutoff
				elif not Engine.is_editor_hint() and child.name.begins_with("Firs"):
					child.visibility_range_end = cutoff


## Used by the settings menu.
func set_quality(near_distance: float, far_distance: float, shadows: bool) -> void:
	if not is_equal_approx(detail_distance, near_distance):
		detail_distance = near_distance
		last_camera_position = Vector3.INF
	if not is_equal_approx(game_render_distance, far_distance):
		game_render_distance = far_distance
	if tree_shadows != shadows:
		tree_shadows = shadows


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		editor_update_time += delta
		if editor_update_time >= 0.1:
			editor_update_time = 0.0
			var editor_viewport := EditorInterface.get_editor_viewport_3d(0)
			var editor_camera := editor_viewport.get_camera_3d()
			if editor_camera:
				_update_editor_visibility(editor_camera.global_position)
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var camera_position := camera.get_global_transform_interpolated().origin
	var enter_distance_squared := detail_distance * detail_distance
	var exit_distance := detail_distance + SWITCH_MARGIN
	var exit_distance_squared := exit_distance * exit_distance
	if camera_position.distance_squared_to(last_camera_position) >= CAMERA_STEP * CAMERA_STEP:
		last_camera_position = camera_position
		_queue_nearby_batches(camera_position,exit_distance)
	_sync_tree_settings()
	if not _hlod_pending.is_empty():
		_build_pending_hlod_cells()
	if hlod_enabled and not hlod_cells.is_empty() and camera_position.distance_squared_to(last_hlod_position) >= HLOD_STEP * HLOD_STEP:
		last_hlod_position = camera_position
		_update_hlod(camera_position)
	if update_queue.is_empty():
		return
	var start := Time.get_ticks_usec()
	while not update_queue.is_empty() and Time.get_ticks_usec()-start < UPDATE_BUDGET_USEC:
		var batch := update_queue.pop_back() as TreeBatch
		_update_batch(batch, camera_position, enter_distance_squared, exit_distance_squared)
		if batch.detail_count > 0:
			active_batches[batch] = true
		else:
			active_batches.erase(batch)


func _queue_nearby_batches(camera_position: Vector3, distance: float) -> void:
	var candidates := {}
	var first_cell := Vector2i(floori((camera_position.x-distance)/CELL_SIZE),floori((camera_position.z-distance)/CELL_SIZE))
	var last_cell := Vector2i(floori((camera_position.x+distance)/CELL_SIZE),floori((camera_position.z+distance)/CELL_SIZE))
	for z in range(first_cell.y,last_cell.y+1):
		for x in range(first_cell.x,last_cell.x+1):
			for batch: TreeBatch in spatial_cells.get(Vector2i(x,z),[]):
				if batch.bounds.grow(distance).has_point(camera_position):
					candidates[batch] = true
	# Retire batches under the same budget as entering detail, including after teleports.
	candidates.merge(active_batches)
	update_queue.assign(candidates.keys())
	# Pop the closest batches first and leave the remaining work for following frames.
	update_queue.sort_custom(func(a: TreeBatch,b: TreeBatch):
		return camera_position.distance_squared_to(a.bounds.get_center()) > camera_position.distance_squared_to(b.bounds.get_center()))


## Uses the original tree transforms so perches stay put when render LOD changes.
func nearby_tree_trunks(position: Vector3, radius: float) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var seen := {}
	var first := Vector2i(floori((position.x - radius) / CELL_SIZE), floori((position.z - radius) / CELL_SIZE))
	var last := Vector2i(floori((position.x + radius) / CELL_SIZE), floori((position.z + radius) / CELL_SIZE))
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for batch: TreeBatch in spatial_cells.get(Vector2i(x, z), []):
				if seen.has(batch):
					continue
				seen[batch] = true
				_cache_tree_transforms(batch)
				for index in batch.positions.size():
					var tree_position := batch.positions[index]
					var offset := Vector2(tree_position.x - position.x, tree_position.z - position.z)
					if offset.length_squared() <= radius * radius:
						result.append(batch.detailed.global_transform * batch.transforms[index])
	return result


func _update_editor_visibility(camera_position: Vector3) -> void:
	for batch in batches:
		var distance := camera_position.distance_to(batch.bounds.get_center())
		# Only change renderer visibility, so saving the scene keeps the node properties.
		RenderingServer.instance_set_visible(batch.detailed.get_instance(),
			batch.detailed.is_visible_in_tree() and distance <= detail_distance)
		RenderingServer.instance_set_visible(batch.distant.get_instance(),
			batch.distant.is_visible_in_tree() and distance > detail_distance and distance <= render_distance)


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_free_trees()
	else:
		for batch in batches:
			if is_instance_valid(batch.detailed):
				RenderingServer.instance_set_visible(batch.detailed.get_instance(), batch.detailed.is_visible_in_tree())
			if is_instance_valid(batch.distant):
				RenderingServer.instance_set_visible(batch.distant.get_instance(), batch.distant.is_visible_in_tree())


func _cache_tree_transforms(batch: TreeBatch) -> void:
	if not batch.transforms.is_empty():
		return
	# One bulk read of the instance buffer (works on every renderer, including headless) instead
	# of one renderer query per tree.
	var multimesh := batch.original_detailed
	var buffer := multimesh.buffer
	var stride := 12 + (4 if multimesh.use_colors else 0) + (4 if multimesh.use_custom_data else 0)
	var use_buffer := multimesh.transform_format == MultiMesh.TRANSFORM_3D and buffer.size() >= multimesh.instance_count * stride
	for index in multimesh.instance_count:
		var transform: Transform3D
		if use_buffer:
			var o := index * stride
			transform = Transform3D(
				Vector3(buffer[o], buffer[o + 4], buffer[o + 8]),
				Vector3(buffer[o + 1], buffer[o + 5], buffer[o + 9]),
				Vector3(buffer[o + 2], buffer[o + 6], buffer[o + 10]),
				Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]))
		else:
			transform = multimesh.get_instance_transform(index)
		batch.transforms.append(transform)
		batch.positions.append(batch.detailed.to_global(transform.origin))
	batch.uses_detail.resize(batch.transforms.size())


func _update_batch(batch: TreeBatch, camera_position: Vector3, enter_distance_squared: float, exit_distance_squared: float) -> void:
	_cache_tree_transforms(batch)

	var changed := false
	var detail_count := 0
	for index in batch.transforms.size():
		var was_detailed := batch.uses_detail[index] != 0
		var threshold := exit_distance_squared if was_detailed else enter_distance_squared
		var use_detail := camera_position.distance_squared_to(batch.positions[index]) <= threshold
		changed = changed or use_detail != was_detailed
		batch.uses_detail[index] = int(use_detail)
		detail_count += int(use_detail)
	if not changed:
		return
	if detail_count == 0:
		_restore_distant_batch(batch)
		return

	if not batch.distant_buffer:
		batch.distant_buffer = batch.original_distant.duplicate()
	batch.distant.multimesh = batch.distant_buffer
	var distant_mesh := batch.distant.multimesh
	# MultiMesh draws a prefix of its instances, so pack visible trees at the front.
	var distant_index := 0
	for index in batch.transforms.size():
		if batch.uses_detail[index]:
			_show_tree(batch, index)
		else:
			_hide_tree(batch, index)
			distant_mesh.set_instance_transform(distant_index, batch.transforms[index])
			distant_index += 1
	distant_mesh.visible_instance_count = distant_index
	batch.distant.visible = distant_index > 0
	batch.detail_count = detail_count


func _restore_distant_batch(batch: TreeBatch) -> void:
	for index in batch.trees.size():
		_hide_tree(batch, index)
	batch.distant.multimesh = batch.original_distant
	batch.distant.show()
	batch.uses_detail.fill(0)
	batch.detail_count = 0


func _tree_shadow_setting() -> RenderingServer.ShadowCastingSetting:
	return RenderingServer.SHADOW_CASTING_SETTING_ON if tree_shadows else RenderingServer.SHADOW_CASTING_SETTING_OFF


func _show_tree(batch: TreeBatch, index: int) -> void:
	if batch.trees.is_empty():
		batch.trees.resize(batch.transforms.size())
		batch.tree_layers = batch.detailed.layers
	if batch.trees[index].is_valid():
		return
	var tree: RID
	if tree_pool.is_empty():
		tree = RenderingServer.instance_create()
		RenderingServer.instance_set_scenario(tree, get_world_3d().scenario)
		RenderingServer.instance_geometry_set_flag(tree, RenderingServer.INSTANCE_FLAG_USE_DYNAMIC_GI, false)
		RenderingServer.instance_geometry_set_flag(tree, RenderingServer.INSTANCE_FLAG_USE_BAKED_LIGHT, true)
	else:
		tree = tree_pool.pop_back()
	batch.trees[index] = tree
	RenderingServer.instance_set_base(tree, batch.original_detailed.mesh.get_rid())
	RenderingServer.instance_set_layer_mask(tree, batch.detailed.layers)
	RenderingServer.instance_geometry_set_cast_shadows_setting(tree, _tree_shadow_setting())
	RenderingServer.instance_geometry_set_lod_bias(tree, tree_lod_bias)
	RenderingServer.instance_set_transform(tree, batch.detailed.global_transform * batch.transforms[index])
	RenderingServer.instance_set_visible(tree, is_visible_in_tree())


func _hide_tree(batch: TreeBatch, index: int) -> void:
	if batch.trees.is_empty() or not batch.trees[index].is_valid():
		return
	RenderingServer.instance_set_visible(batch.trees[index], false)
	tree_pool.append(batch.trees[index])
	batch.trees[index] = RID()


## Follows render layers set on the grove node (moon shadow, river reflection) and the LOD setting.
func _sync_tree_settings() -> void:
	var bias := maxf(1.0, get_viewport().mesh_lod_threshold / TREE_LOD_PIXELS)
	var new_bias := not is_equal_approx(bias, tree_lod_bias)
	tree_lod_bias = bias
	for batch: TreeBatch in active_batches:
		var new_layers := batch.tree_layers != batch.detailed.layers
		if not new_layers and not new_bias:
			continue
		batch.tree_layers = batch.detailed.layers
		for tree in batch.trees:
			if tree.is_valid():
				RenderingServer.instance_set_layer_mask(tree, batch.tree_layers)
				RenderingServer.instance_geometry_set_lod_bias(tree, bias)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not Engine.is_editor_hint():
		for batch: TreeBatch in active_batches:
			for tree in batch.trees:
				if tree.is_valid():
					RenderingServer.instance_set_visible(tree, is_visible_in_tree())


func _free_trees() -> void:
	for batch: TreeBatch in active_batches:
		if is_instance_valid(batch.distant):
			_restore_distant_batch(batch)
	active_batches.clear()
	update_queue.clear()
	last_camera_position = Vector3.INF
	for tree in tree_pool:
		RenderingServer.free_rid(tree)
	tree_pool.clear()


func _bounds_from_buffer(node: MultiMeshInstance3D, multimesh: MultiMesh) -> AABB:
	var buffer := multimesh.buffer
	var stride := 12
	if multimesh.use_colors:
		stride += 4
	if multimesh.use_custom_data:
		stride += 4
	var mesh_box := multimesh.mesh.get_aabb() if multimesh.mesh else AABB()
	var box := AABB()
	for i in multimesh.instance_count:
		var o := i * stride
		var origin := Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11])
		var tree := AABB(origin + mesh_box.position, mesh_box.size)
		box = tree if i == 0 else box.merge(tree)
	return node.global_transform * box


## Reading a MultiMesh back from the GPU stalls briefly, so cells are built a few at a time over
## the first seconds of play (HLOD_BUILD_BUDGET_USEC per frame) instead of during loading.
const HLOD_BUILD_BUDGET_USEC := 3000
var _hlod_pending: Array = []  # [key, HlodCell]

func _plan_hlod_cells() -> void:
	var by_key := {}
	for batch in batches:
		var center := batch.bounds.get_center()
		var key := Vector2i(floori(center.x / HLOD_CELL_SIZE), floori(center.z / HLOD_CELL_SIZE))
		if not by_key.has(key):
			var cell := HlodCell.new()
			cell.bounds = batch.bounds
			by_key[key] = cell
		var c: HlodCell = by_key[key]
		c.bounds = c.bounds.merge(batch.bounds)
		c.batches.append(batch)
	for key: Vector2i in by_key:
		_hlod_pending.append([key, by_key[key]])


func _build_pending_hlod_cells() -> void:
	var start := Time.get_ticks_usec()
	while not _hlod_pending.is_empty() and Time.get_ticks_usec() - start < HLOD_BUILD_BUDGET_USEC:
		var item: Array = _hlod_pending.pop_back()
		_build_hlod_cell(item[0], item[1])
	if _hlod_pending.is_empty():
		_apply_hlod_cutoff()
		last_hlod_position = Vector3.INF


func _build_hlod_cell(key: Vector2i, cell: HlodCell) -> void:
	var origin := Vector3(key.x * HLOD_CELL_SIZE, 0.0, key.y * HLOD_CELL_SIZE)
	var groups := {}  # distant mesh -> [template node, PackedFloat32Array]
	for batch in cell.batches:
		var src: MultiMesh = batch.original_distant
		if src.use_colors or src.use_custom_data or src.transform_format != MultiMesh.TRANSFORM_3D:
			continue
		var entry: Array = groups.get_or_add(src.mesh, [batch.distant, PackedFloat32Array(), 0])
		var to_cell: Transform3D = Transform3D(Basis(), -origin) * batch.distant.global_transform
		var buffer := src.buffer
		var data: PackedFloat32Array = entry[1]
		for i in src.instance_count:
			var o := i * 12
			var t := Transform3D(
				Vector3(buffer[o], buffer[o + 4], buffer[o + 8]),
				Vector3(buffer[o + 1], buffer[o + 5], buffer[o + 9]),
				Vector3(buffer[o + 2], buffer[o + 6], buffer[o + 10]),
				Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]))
			t = to_cell * t
			data.append_array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
				t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
				t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
		entry[1] = data
		entry[2] += src.instance_count
	for mesh: Mesh in groups:
		var entry: Array = groups[mesh]
		var template: MultiMeshInstance3D = entry[0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = entry[2]
		mm.buffer = entry[1]
		var node := MultiMeshInstance3D.new()
		node.name = "HlodFirs_%d_%d_%d" % [key.x, key.y, cell.merged.size()]
		node.multimesh = mm
		node.cast_shadow = template.cast_shadow
		node.layers = template.layers
		node.material_override = template.material_override
		node.gi_mode = template.gi_mode
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		node.visible = false
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(node, false, Node.INTERNAL_MODE_BACK)
		node.global_position = origin
		cell.merged.append(node)
	if not cell.merged.is_empty():
		hlod_cells.append(cell)


func _apply_hlod_cutoff() -> void:
	# Merged cells end at the same gameplay cutoff, measured to the cell centre, with a short
	# dissolve instead of a pop (the cut-off is deep inside the fog).
	for cell in hlod_cells:
		for node in cell.merged:
			node.visibility_range_end = 0.0 if game_render_distance <= 0.0 else game_render_distance + HLOD_CELL_SIZE * 0.25
			node.visibility_range_end_margin = 0.0 if game_render_distance <= 0.0 else 40.0


func _update_hlod(camera_position: Vector3) -> void:
	var camera_xz := Vector2(camera_position.x, camera_position.z)
	hlod_active_count = 0
	for cell in hlod_cells:
		var lo := Vector2(cell.bounds.position.x, cell.bounds.position.z)
		var hi := Vector2(cell.bounds.end.x, cell.bounds.end.z)
		var nearest := camera_xz.distance_to(camera_xz.clamp(lo, hi))
		var want := nearest > hlod_distance
		if want:
			for batch in cell.batches:
				if batch.detail_count > 0:
					want = false
					break
		if want == cell.active:
			hlod_active_count += int(want)
			continue
		cell.active = want
		hlod_active_count += int(want)
		for node in cell.merged:
			node.visible = want
		for batch in cell.batches:
			batch.distant.visible = not want


## The fir branch surfaces use the bark texture through UVs that stretch it along every branch.
## In game, give them the same object-space triplanar bark mapping the trunks already use
## (fir_trunk_bark.tres), so branches show normal bark. Runtime only: the mesh files and the
## editor view are unchanged.
func _fix_branch_bark() -> void:
	var fixed := {}
	for batch in batches:
		var mesh := batch.original_detailed.mesh
		if mesh == null or fixed.has(mesh):
			continue
		fixed[mesh] = true
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or mat.uv1_triplanar or mat.albedo_texture == null:
				continue
			if not "bark" in mat.albedo_texture.resource_path:
				continue
			var tri := mat.duplicate() as StandardMaterial3D
			tri.uv1_triplanar = true
			tri.uv1_triplanar_sharpness = 4.0
			tri.uv1_scale = Vector3(1.0, 1.0, 1.367)
			tri.uv1_offset = Vector3.ZERO
			mesh.surface_set_material(s, tri)
