extends Node
## Makes the finished city cheaper to draw without changing how it looks. Runs once, after
## everything in the level has been placed, so trees and props added in the editor are covered too.
##
## 1. Repeated static pieces (paving, fences, lamp posts, trees) become MultiMesh batches.
## 2. Pieces modelled with tiny bevels get a real distance LOD; the importer could not make one.
## 3. Small props stop drawing once the night fog has swallowed them.
## 4. The moon skips room interiors, which it never lights, when drawing its shadow map.
## 5. Streets and rooms hidden behind a building are not drawn.
## 6. Street clutter batched for the whole town is cut into squares, so only what is near and in view is drawn.

const WallOccluder := preload("res://Models/SerbianDancingLady/wall_occluder.gd")

const CHUNK := 20.0
const MIN_REPEATS := 24
## A batch across the whole town is worth cutting up from this many triangles.
const WIDE_BATCH_TRIANGLES := 20000
const LOD_MIN_TRIANGLES := 400
## Triangles smaller than this (m2) are bevels, bolts and joints.
const LOD_DETAIL_AREA := 0.0016
## Size of the detail that LOD drops (m); the renderer turns it into a distance.
const LOD_DETAIL_SIZE := 0.05
## A piece qualifies for that LOD only if its big triangles carry this share of its surface.
const LOD_KEPT_SURFACE := 0.95
const SMALL_PROP := 1.6
const RANGE_PER_METRE := 60.0
const MIN_RANGE := 20.0
const INDOOR_PROP := 2.6
const INDOOR_RANGE := 45.0
const SMALLEST_SHADOW := 0.22
const RANGE_MARGIN := 3.0
## The moon only casts shadows within 37 m, so this still gives about 4 cm per texel.
const MOON_SHADOW_MAP := 2048

var _ranges: Dictionary[GeometryInstance3D, float] = {}
var _emissive: Dictionary[Material, bool] = {}
var _culled_before := false


## Call from the city's _enter_tree(), before its pieces reach the renderer: the renderer loses
## track of light and mesh pairs when a mesh goes away after a nearby lamp got a new light mask.
func batch_scenery(city: Node3D, actors: Array[Node]) -> void:
	var repeats: Dictionary[Array, Array] = {}
	for root in _scenery(city, actors):
		if not root.has_node(^"Exterior"):
			_collect_repeats(root, Transform3D.IDENTITY, repeats)
	for key in repeats:
		var pieces: Array = repeats[key]
		if pieces.size() < MIN_REPEATS:
			continue
		var chunks: Dictionary[Vector2i, Array] = {}
		for piece: Array in pieces:
			var point: Vector3 = piece[1].origin / CHUNK
			chunks.get_or_add(Vector2i(floori(point.x), floori(point.z)), []).append(piece)
		for cell in chunks:
			_make_batch(chunks[cell], cell)
		for piece: Array in pieces:
			var part: MeshInstance3D = piece[0]
			if part.get_child_count() == 0:
				part.free()
			else:
				part.mesh = null
	for root in _scenery(city, actors):
		for batch: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
			_cut_wide_batch(batch)


## A batch always has its finest detail while the camera is inside its bounds.
func _cut_wide_batch(wide: MultiMeshInstance3D) -> void:
	var source := wide.multimesh
	if wide.get_script() or not source or not source.mesh is ArrayMesh:
		return
	var bounds := source.get_aabb()
	var triangles := 0
	for surface in source.mesh.get_surface_count():
		triangles += source.mesh.surface_get_array_index_len(surface) / 3
	if maxf(bounds.size.x, bounds.size.z) < CHUNK * 2.0 or triangles * source.instance_count < WIDE_BATCH_TRIANGLES:
		return
	var squares: Dictionary[Vector2i, Array] = {}
	for index in source.instance_count:
		var point := source.get_instance_transform(index).origin / CHUNK
		squares.get_or_add(Vector2i(floori(point.x), floori(point.z)), []).append(index)
	for cell in squares:
		var origin := Vector3((cell.x + 0.5) * CHUNK, 0.0, (cell.y + 0.5) * CHUNK)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = source.use_colors
		multi.use_custom_data = source.use_custom_data
		multi.mesh = source.mesh
		multi.instance_count = squares[cell].size()
		for index in multi.instance_count:
			var old: int = squares[cell][index]
			multi.set_instance_transform(index, source.get_instance_transform(old).translated(-origin))
			if source.use_colors:
				multi.set_instance_color(index, source.get_instance_color(old))
			if source.use_custom_data:
				multi.set_instance_custom_data(index, source.get_instance_custom_data(old))
		var batch := wide.duplicate() as MultiMeshInstance3D
		batch.name = "%s_%d_%d" % [wide.name, cell.x, cell.y]
		batch.multimesh = multi
		batch.transform = wide.transform * Transform3D(Basis.IDENTITY, origin)
		var size := (source.get_instance_transform(squares[cell][0]) * source.mesh.get_aabb()).size.length()
		batch.set_meta(&"piece_size", size)
		wide.add_sibling(batch)
	wide.free()


func trim_distant_detail(city: Node3D, actors: Array[Node], interior_layers: int) -> void:
	add_to_group(&"detail_distance_listener")
	var scenery := _scenery(city, actors)
	_add_distance_lods(scenery)
	_limit_ranges(scenery, interior_layers)
	for light: DirectionalLight3D in city.find_children("*", "DirectionalLight3D", true, false):
		light.shadow_caster_mask &= ~interior_layers
	# The town is flat, so the ground has nothing to throw a shadow on.
	var terrain: Terrain3D = city.get_node("Terrain3D")
	terrain.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	terrain.mesh_size = 32
	_set_moon_shadow_map(MOON_SHADOW_MAP)
	var outer_walls: Array[Node] = []
	for root in scenery:
		if root.has_node(^"Exterior"):
			outer_walls.append(root.get_node(^"Exterior"))
	var walls := WallOccluder.new()
	walls.name = "WallOccluder"
	add_child(walls)
	walls.build(outer_walls)
	_culled_before = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = true


func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _culled_before
	_set_moon_shadow_map(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)))


func _set_moon_shadow_map(pixels: int) -> void:
	var compact := bool(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits", true))
	RenderingServer.directional_shadow_atlas_set_size(pixels, compact)


func _scenery(city: Node3D, actors: Array[Node]) -> Array[Node]:
	var scenery: Array[Node] = []
	for child in city.get_children():
		if child is Node3D and not child is Terrain3D and child not in actors:
			scenery.append(child)
	return scenery


## Called by the settings menu when "Detail distance" changes.
## Shorter than the default would make props pop in view, so it only ever extends.
func set_detail_scale(detail_scale: float) -> void:
	_set_moon_shadow_map(MOON_SHADOW_MAP)  # the settings have just set a size of their own
	for part in _ranges:
		if is_instance_valid(part):
			part.visibility_range_end = _ranges[part] * maxf(detail_scale, 1.0)


## Gathers [node, transform in the city] by look. Nothing is inside the tree yet.
func _collect_repeats(node: Node, parent_pose: Transform3D, repeats: Dictionary[Array, Array]) -> void:
	# A scripted, animated or hidden branch may still change, so it keeps its own nodes.
	if node.get_script() or node is Skeleton3D or (node is Node3D and not node.visible):
		return
	var pose := parent_pose * (node as Node3D).transform if node is Node3D else parent_pose
	var part := node as MeshInstance3D
	if part and part.mesh and not part.skin and part.get_groups().is_empty() and not _glows(part):
		var key := [part.mesh, part.material_override, part.layers, part.cast_shadow, part.visibility_range_end]
		for surface in part.get_surface_override_material_count():
			key.append(part.get_surface_override_material(surface))
		repeats.get_or_add(key, []).append([part, pose])
	for child in node.get_children():
		_collect_repeats(child, pose, repeats)


func _make_batch(pieces: Array, cell: Vector2i) -> void:
	var first: MeshInstance3D = pieces[0][0]
	var origin := Vector3((cell.x + 0.5) * CHUNK, 0.0, (cell.y + 0.5) * CHUNK)
	var mesh := first.mesh
	for surface in first.get_surface_override_material_count():
		var override := first.get_surface_override_material(surface)
		if override:
			if mesh == first.mesh:
				mesh = first.mesh.duplicate()
			mesh.surface_set_material(surface, override)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = pieces.size()
	for index in pieces.size():
		multi.set_instance_transform(index, (pieces[index][1] as Transform3D).translated(-origin))
	var batch := MultiMeshInstance3D.new()
	batch.name = "%s_%d_%d" % [first.name, cell.x, cell.y]
	batch.multimesh = multi
	batch.material_override = first.material_override
	batch.layers = first.layers
	batch.cast_shadow = first.cast_shadow
	batch.gi_mode = first.gi_mode
	batch.visibility_range_end = first.visibility_range_end
	batch.visibility_range_end_margin = first.visibility_range_end_margin
	# One instance is enough to judge how far this kind of piece needs to be drawn.
	batch.set_meta(&"piece_size", (pieces[0][1] * mesh.get_aabb()).size.length())
	batch.position = origin
	add_child(batch)


func _add_distance_lods(scenery: Array[Node]) -> void:
	var replacements: Dictionary[Mesh, Mesh] = {}
	for root in scenery + [self]:
		for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if part is MeshInstance3D and part.mesh is ArrayMesh and not part.skin:
				part.mesh = _mesh_with_lod(part.mesh, replacements)
			elif part is MultiMeshInstance3D and part.multimesh and part.multimesh.mesh is ArrayMesh:
				part.multimesh.mesh = _mesh_with_lod(part.multimesh.mesh, replacements)


func _mesh_with_lod(source: ArrayMesh, replacements: Dictionary[Mesh, Mesh]) -> Mesh:
	if replacements.has(source):
		return replacements[source]
	replacements[source] = source
	var triangles := 0
	for surface in source.get_surface_count():
		if source.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			return source
		triangles += source.surface_get_array_index_len(surface) / 3
	if triangles < LOD_MIN_TRIANGLES or source.get_blend_shape_count() > 0:
		return source
	var coarse: Array[PackedInt32Array] = []
	var kept_triangles := 0
	var kept_area := 0.0
	var total_area := 0.0
	var surfaces: Array[Array] = []
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		surfaces.append(arrays)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array()
		var kept := PackedInt32Array()
		var largest := 0.0
		var largest_at := 0
		for corner in range(0, indices.size(), 3):
			var a := points[indices[corner]]
			var area := (points[indices[corner + 1]] - a).cross(points[indices[corner + 2]] - a).length() * 0.5
			total_area += area
			if area > largest:
				largest = area
				largest_at = corner
			if area >= LOD_DETAIL_AREA:
				kept_area += area
				kept.append_array(indices.slice(corner, corner + 3))
		if kept.is_empty() and not indices.is_empty():
			kept = indices.slice(largest_at, largest_at + 3)
		kept_triangles += kept.size() / 3
		coarse.append(kept)
	if kept_triangles > triangles * 0.6 or kept_area < total_area * LOD_KEPT_SURFACE:
		return source
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	for surface in surfaces.size():
		var lods := {}
		if not coarse[surface].is_empty() and coarse[surface].size() < surfaces[surface][Mesh.ARRAY_INDEX].size():
			lods[LOD_DETAIL_SIZE] = coarse[surface]
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[surface], [], lods)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	replacements[source] = result
	return result


func _limit_ranges(scenery: Array[Node], interior_layers: int) -> void:
	for root in scenery + [self]:
		for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if part is GPUParticles3D or part.visibility_range_end > 0.0 or part.visibility_range_begin > 0.0 or _glows(part):
				continue
			if part is MultiMeshInstance3D and not part.has_meta(&"piece_size"):
				continue
			var size: float = part.get_meta(&"piece_size", (part.global_transform * part.get_aabb()).size.length())
			var reach := 0.0
			if size < SMALL_PROP:
				reach = maxf(size * RANGE_PER_METRE, MIN_RANGE)
			if part.layers & interior_layers and size < INDOOR_PROP:
				reach = INDOOR_RANGE if reach == 0.0 else minf(reach, INDOOR_RANGE)
			if size < SMALLEST_SHADOW:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if reach == 0.0:
				continue
			if part is MultiMeshInstance3D:
				# Ranges are measured from the middle of the batch.
				reach += CHUNK * 0.71
			_ranges[part] = reach
			part.visibility_range_end = reach
			part.visibility_range_end_margin = RANGE_MARGIN


## Lamps, lit windows and signs carry through the fog, so they are always drawn.
func _glows(part: GeometryInstance3D) -> bool:
	if part is Label3D or part is SpriteBase3D:
		return true
	if part.material_override:
		return _is_emissive(part.material_override)
	var mesh: Mesh = null
	if part is MeshInstance3D:
		mesh = part.mesh
	elif part is MultiMeshInstance3D and part.multimesh:
		mesh = part.multimesh.mesh
	if mesh:
		for surface in mesh.get_surface_count():
			var material: Material = part.get_active_material(surface) if part is MeshInstance3D else mesh.surface_get_material(surface)
			if _is_emissive(material):
				return true
	return false


func _is_emissive(material: Material) -> bool:
	if not material:
		return false
	if not _emissive.has(material):
		var base := material as BaseMaterial3D
		_emissive[material] = material is ShaderMaterial or (base != null
				and (base.emission_enabled or base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED))
	return _emissive[material]
