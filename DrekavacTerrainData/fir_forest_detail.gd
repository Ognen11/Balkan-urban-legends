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

const SWITCH_MARGIN := 4.0
const CAMERA_STEP := 1.0
const CELL_SIZE := 64.0
const UPDATE_BUDGET_USEC := 1500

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
	var detailed_buffer: MultiMesh
	var distant_buffer: MultiMesh
	var shadow_setting: GeometryInstance3D.ShadowCastingSetting

var batches: Array[TreeBatch] = []
var spatial_cells := {}
var active_batches := {}
var update_queue: Array[TreeBatch] = []
var last_camera_position := Vector3.INF
var editor_update_time := 0.0
var near_shadows := true


func _enter_tree() -> void:
	# Detail updates repack stationary trees into different MultiMesh slots each frame.
	# Interpolating a reused slot would blend between two unrelated tree positions.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	_apply_render_distance()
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
			batch.shadow_setting = child.cast_shadow
			batch.bounds = child.global_transform * batch.original_detailed.get_aabb()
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


func _apply_render_distance() -> void:
	var cutoff := render_distance if Engine.is_editor_hint() else game_render_distance
	for grove in get_children():
		for child in grove.get_children():
			if child is MultiMeshInstance3D:
				if child.name.begins_with("DistantFirs"):
					child.visibility_range_end = cutoff
				elif not Engine.is_editor_hint() and child.name.begins_with("Firs"):
					child.visibility_range_end = cutoff


func set_quality(near_distance: float, far_distance: float, shadows: bool) -> void:
	if not is_equal_approx(detail_distance, near_distance):
		detail_distance = near_distance
		last_camera_position = Vector3.INF
	if not is_equal_approx(game_render_distance, far_distance):
		game_render_distance = far_distance
	if near_shadows != shadows:
		near_shadows = shadows
		for batch in batches:
			batch.detailed.cast_shadow = batch.shadow_setting if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	if Engine.is_editor_hint():
		for batch in batches:
			if is_instance_valid(batch.detailed):
				RenderingServer.instance_set_visible(batch.detailed.get_instance(), batch.detailed.is_visible_in_tree())
			if is_instance_valid(batch.distant):
				RenderingServer.instance_set_visible(batch.distant.get_instance(), batch.distant.is_visible_in_tree())


func _cache_tree_transforms(batch: TreeBatch) -> void:
	if not batch.transforms.is_empty():
		return
	for index in batch.original_detailed.instance_count:
		var transform := batch.original_detailed.get_instance_transform(index)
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

	if not batch.detailed_buffer:
		batch.detailed_buffer = batch.original_detailed.duplicate()
		batch.distant_buffer = batch.original_distant.duplicate()
	batch.detailed.multimesh = batch.detailed_buffer
	batch.distant.multimesh = batch.distant_buffer
	var detailed_mesh := batch.detailed.multimesh
	var distant_mesh := batch.distant.multimesh
	# MultiMesh draws a prefix of its instances, so pack visible trees at the front.
	var detailed_index := 0
	var distant_index := 0
	for index in batch.transforms.size():
		if batch.uses_detail[index]:
			detailed_mesh.set_instance_transform(detailed_index, batch.transforms[index])
			detailed_index += 1
		else:
			distant_mesh.set_instance_transform(distant_index, batch.transforms[index])
			distant_index += 1
	detailed_mesh.visible_instance_count = detailed_index
	distant_mesh.visible_instance_count = distant_index
	batch.detailed.show()
	batch.distant.visible = distant_index > 0
	batch.detail_count = detail_count


func _restore_distant_batch(batch: TreeBatch) -> void:
	batch.detailed.hide()
	batch.detailed.multimesh = batch.original_detailed
	batch.distant.multimesh = batch.original_distant
	batch.distant.show()
	batch.uses_detail.fill(0)
	batch.detail_count = 0
