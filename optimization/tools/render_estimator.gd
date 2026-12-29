
extends RefCounted
## Approximates what the Forward+ renderer submits for one camera: visible instances after
## frustum + visibility-range culling, the mesh LOD Godot would pick, triangles, and draw calls
## for the depth pre-pass, colour pass and directional shadow cascades.
## Used where GPU counters are unavailable (headless/CI). Numbers are estimates, not GPU-measured.
## Occlusion culling is not modelled, so interiors read as upper bounds.

var lod_threshold_px := 1.0
var shadow_max_distance := 100.0
var shadow_cascades := 4
var assume_directional_shadow := true
var viewport_height := 1080.0
var _lod_cache := {}

func _lod_table(mesh: Mesh) -> Array:
	var key := mesh.get_rid()
	if _lod_cache.has(key):
		return _lod_cache[key]
	var table := []  # per surface: [[edge_length, tris], ...] starting with LOD0
	if mesh is ArrayMesh:
		for s in mesh.get_surface_count():
			var surf: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
			var base_tris := 0
			var arr := mesh.surface_get_arrays(s)
			if arr.size() > 0:
				var idx = arr[Mesh.ARRAY_INDEX]
				base_tris = (idx.size() if idx != null and idx.size() > 0 else arr[Mesh.ARRAY_VERTEX].size()) / 3
			var entries := [[0.0, base_tris]]
			for lod in surf.get("lods", []):
				var index_bytes: PackedByteArray = lod.get("index_data", PackedByteArray())
				var stride := 4 if int(surf.get("vertex_count", 0)) > 65535 else 2
				entries.append([float(lod.get("edge_length", 0.0)), index_bytes.size() / stride / 3])
			table.append(entries)
	else:
		var tris := 0
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			if arr.size() > 0:
				var idx = arr[Mesh.ARRAY_INDEX]
				tris = (idx.size() if idx != null and idx.size() > 0 else arr[Mesh.ARRAY_VERTEX].size()) / 3
			table.append([[0.0, tris]])
	_lod_cache[key] = table
	return table

func _tris_at(mesh: Mesh, distance: float, lod_multiplier: float, bias: float) -> int:
	var total := 0
	var threshold := lod_threshold_px / viewport_height
	for entries in _lod_table(mesh):
		var chosen: int = entries[0][1]
		if lod_threshold_px > 0.0 and distance > 0.0:
			var d := distance * lod_multiplier / maxf(bias, 0.0001)
			for e in entries.slice(1):
				# Godot picks the coarsest LOD whose edge length stays below the pixel threshold.
				if d * threshold > e[0]:
					chosen = e[1]
		total += chosen
	return total

func estimate(root: Node, camera: Camera3D) -> Dictionary:
	var planes := camera.get_frustum()
	var cam := camera.global_position
	var lod_mult := 2.0 * tan(deg_to_rad(camera.fov) * 0.5)
	var r := {"instances": 0, "multimesh_instances": 0, "draw_calls": 0, "prepass_draw_calls": 0,
		"shadow_draw_calls": 0, "triangles": 0, "shadow_triangles": 0, "transparent_draws": 0,
		"by_group": {}, "by_mesh": {}, "by_shadow_mesh": {}}
	var shadow_lights := []  # [kind, position, range, passes]
	var frustum := camera.get_frustum()
	for l in root.find_children("*", "Light3D", true, false):
		var light := l as Light3D
		if not light.is_visible_in_tree() or not light.shadow_enabled or light.light_energy <= 0.0:
			continue
		if not light is DirectionalLight3D:
			if light.distance_fade_enabled and camera.global_position.distance_to(light.global_position) > light.distance_fade_begin + light.distance_fade_length:
				continue
			var reach: float = light.get("spot_range") if light is SpotLight3D else light.get("omni_range")
			var outside := false
			for pl in frustum:
				if pl.distance_to(light.global_position) > reach:
					outside = true
					break
			if outside:
				continue
		if light is DirectionalLight3D:
			shadow_lights.append(["dir", Vector3.ZERO, (light as DirectionalLight3D).directional_shadow_max_distance, 2])
		elif light is SpotLight3D:
			shadow_lights.append(["spot", light.global_position, (light as SpotLight3D).spot_range, 1])
		elif light is OmniLight3D:
			shadow_lights.append(["omni", light.global_position, (light as OmniLight3D).omni_range, 6 if (light as OmniLight3D).omni_shadow_mode == OmniLight3D.SHADOW_CUBE else 2])
	var has_dir := false
	for sl in shadow_lights:
		has_dir = has_dir or sl[0] == "dir"
	if assume_directional_shadow and not has_dir:
		# The moon light casts shadows for part of the night; count it so worst-case frames are covered.
		shadow_lights.append(["dir", Vector3.ZERO, shadow_max_distance, 2])
	r["shadow_lights"] = shadow_lights.size()
	r["shadow_light_list"] = var_to_str(shadow_lights)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		for c in n.get_children(true):
			stack.append(c)
		if not n is GeometryInstance3D:
			continue
		var g := n as GeometryInstance3D
		var mesh: Mesh = null
		var count := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			var mm := (g as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			count = mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		if mesh == null or count <= 0:
			continue
		var local_box := g.get_aabb()
		if local_box.size == Vector3.ZERO and g is MultiMeshInstance3D:
			local_box = _multimesh_box((g as MultiMeshInstance3D).multimesh, count)
		var aabb := g.global_transform * local_box
		var center := aabb.get_center()
		var dist_center := cam.distance_to(center)
		if g.visibility_range_end > 0.0 and dist_center > g.visibility_range_end + g.visibility_range_end_margin:
			continue
		if g.visibility_range_begin > 0.0 and dist_center < g.visibility_range_begin - g.visibility_range_begin_margin:
			continue
		var closest := cam.clamp(aabb.position, aabb.end)
		var lod_dist := cam.distance_to(closest)
		var surfaces := mesh.get_surface_count()
		var casts := g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var in_frustum := true
		for p in planes:
			# AABB fully outside a plane -> culled.
			var support := Vector3(aabb.end.x if p.normal.x < 0 else aabb.position.x,
				aabb.end.y if p.normal.y < 0 else aabb.position.y,
				aabb.end.z if p.normal.z < 0 else aabb.position.z)
			if p.is_point_over(support):
				in_frustum = false
				break
		var tris := _tris_at(mesh, lod_dist, lod_mult, g.lod_bias) * count
		var group := _group_name(root, n)
		var gs: Dictionary = r.by_group.get_or_add(group, {"draws": 0, "tris": 0, "shadow_draws": 0, "shadow_tris": 0})
		if in_frustum:
			r.instances += 1
			if g is MultiMeshInstance3D:
				r.multimesh_instances += count
			r.draw_calls += surfaces
			r.prepass_draw_calls += surfaces
			r.triangles += tris
			gs.draws += surfaces
			gs.tris += tris
			var mk := mesh.resource_path.get_file() if mesh.resource_path != "" else String(n.name)
			r.by_mesh[mk] = r.by_mesh.get(mk, 0) + tris
			if g.transparency > 0.0:
				r.transparent_draws += surfaces
		if casts:
			var passes := 0
			for sl in shadow_lights:
				if sl[0] == "dir":
					if lod_dist < sl[2]:
						# Casters usually land in the split that holds them and the next one out.
						passes += 2 if lod_dist < sl[2] * 0.5 else 1
				else:
					var lp: Vector3 = sl[1]
					if lp.distance_to(lp.clamp(aabb.position, aabb.end)) < sl[2]:
						passes += sl[3]
			if passes > 0:
				var stris := _tris_at(mesh, lod_dist, lod_mult, g.lod_bias) * count * passes
				r.shadow_draw_calls += surfaces * passes
				r.shadow_triangles += stris
				gs.shadow_draws += surfaces * passes
				gs.shadow_tris += stris
				var sk := mesh.resource_path.get_file() if mesh.resource_path != "" else String(n.name)
				r.by_shadow_mesh[sk] = r.by_shadow_mesh.get(sk, 0) + stris
	return r

var _mm_cache := {}
func _multimesh_box(mm: MultiMesh, count: int) -> AABB:
	var key := [mm.get_instance_id(), count]
	if _mm_cache.has(key):
		return _mm_cache[key]
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var buffer := mm.buffer
	var mesh_box := mm.mesh.get_aabb()
	var box := AABB()
	for i in mini(count, buffer.size() / stride):
		var o := i * stride
		var b := AABB(Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]) + mesh_box.position, mesh_box.size)
		box = b if i == 0 else box.merge(b)
	if box.size.x < 0.01 and box.size.z < 0.01:
		# Renderer did not keep per-instance transforms (headless); assume one 8 m scatter chunk.
		box = AABB(Vector3(0, -2, 0), Vector3(8, 4 + mesh_box.size.y, 8))
	_mm_cache[key] = box
	return box

func _group_name(root: Node, n: Node) -> String:
	var path := String(root.get_path_to(n)).split("/")
	if path.size() >= 2 and path[0] in ["PalaceRuins", "Campside", "Optimization"]:
		return path[0] + "/" + path[1]
	return path[0]
