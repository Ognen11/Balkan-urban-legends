@tool
extends Node3D
## Playable area of the Drekavac level (Dec 2026).
##
## The level is limited to the rectangle the designer marked on the overview. This node:
##  * builds invisible walls along that border (player and creature both collide with them),
##  * builds a cheap "picture" of the forest outside: three rings of tree-line cards and a canopy
##    skirt that follow the terrain, so nothing outside needs real trees, plants or rocks,
##  * tells the streaming systems (firs, grass, forest plants, rocks) where to stop, and hides every
##    mesh that lies completely outside the border.
## Everything is generated when the level loads (a few milliseconds) and nothing is saved into the
## scene, so moving the border only needs the RECT constant below.

const RECT := Rect2(-602.0, -1043.0, 1188.0, 1240.0)  # x/z of the north-west corner, width (x), depth (z)
## Distances outside the border (metres) at which each kind of content stops.
const KEEP_TREES := 24.0
const KEEP_SMALL_DETAIL := 10.0
const HIDE_BEYOND := 60.0
const WALL_THICKNESS := 2.0
const WALL_SEGMENT := 48.0
const RING_OFFSETS := [30.0, 46.0, 66.0]
const RING_HEIGHTS := [24.0, 28.0, 32.0]
const RING_STEP := 4.0
const RING_CHUNK := 96.0
const CANOPY_FROM := 72.0
const CANOPY_TO := 330.0
const CANOPY_HEIGHT := 17.0

const TreelineTexture := preload("res://Models/DrekavacCamp/worldbounds/textures/treeline_albedo.png")
const CanopyTexture := preload("res://Models/DrekavacCamp/worldbounds/textures/canopy_albedo.png")

## True while a WorldBounds node is in the running game. Read by the streaming scripts.
static var enabled := false

@export var build_in_editor := true:
	set(value):
		build_in_editor = value
		if is_node_ready() and Engine.is_editor_hint():
			_rebuild()
## Show the wall boxes as translucent red slabs (debug).
@export var show_walls := false:
	set(value):
		show_walls = value
		if is_node_ready():
			_rebuild()

var terrain: Node
var _generated: Array[Node] = []
var hidden_count := 0


static func signed_distance(x: float, z: float) -> float:
	## Metres outside the border (negative inside).
	var dx := maxf(RECT.position.x - x, x - RECT.end.x)
	var dz := maxf(RECT.position.y - z, z - RECT.end.y)
	if dx <= 0.0 and dz <= 0.0:
		return maxf(dx, dz)
	return Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length()


static func keeps(point: Vector3, margin: float) -> bool:
	return not enabled or signed_distance(point.x, point.z) <= margin


static func keeps_area(center: Vector2, half_size: float, margin: float) -> bool:
	## True when any part of a square cell (centre, half size) is within margin of the border.
	return not enabled or signed_distance(center.x, center.y) - half_size * 1.4143 <= margin


static func inside(point: Vector3, inset := 0.0) -> bool:
	return signed_distance(point.x, point.z) <= -inset


static func clamp_inside(point: Vector3, inset := 1.0) -> Vector3:
	point.x = clampf(point.x, RECT.position.x + inset, RECT.end.x - inset)
	point.z = clampf(point.z, RECT.position.y + inset, RECT.end.y - inset)
	return point


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		enabled = true


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		enabled = false


func _ready() -> void:
	terrain = get_node_or_null("../Terrain3D")
	if Engine.is_editor_hint() and not build_in_editor:
		return
	_rebuild.call_deferred()


func _rebuild() -> void:
	for n in _generated:
		if is_instance_valid(n):
			n.queue_free()
	_generated.clear()
	if Engine.is_editor_hint() and not build_in_editor:
		return
	# Terrain3D finishes loading its regions on its first frames.
	for i in 30:
		if not is_inside_tree():
			return  # the level was left while it loaded
		if is_finite(_height(RECT.get_center().x, RECT.get_center().y)):
			break
		await get_tree().process_frame
	if not is_inside_tree():
		return
	_build_walls()
	_build_rings()
	_build_canopy()
	if not Engine.is_editor_hint():
		# Let streaming/HLOD systems create their first nodes, then hide what lies outside.
		for i in 2:
			await get_tree().process_frame
			if not is_inside_tree():
				return
		hide_outside(get_parent())


func _height(x: float, z: float) -> float:
	if terrain == null or terrain.get("data") == null:
		return NAN
	# Past the terrain edge, continue the edge height.
	var p := Vector3(clampf(x, -749.0, 749.0), 0.0, clampf(z, -1124.0, 374.0))
	return terrain.data.get_height(p)


func _safe_height(x: float, z: float) -> float:
	var h := _height(x, z)
	return h if is_finite(h) else 0.0


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


# --- Walls -------------------------------------------------------------------------------------

func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "InvisibleWalls"
	body.collision_layer = 1
	body.collision_mask = 0
	_add(body)
	var r := RECT
	var half := WALL_THICKNESS * 0.5
	# side: start, end, outward normal
	var sides := [
		[Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(0, -1)],
		[Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(1, 0)],
		[Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y), Vector2(0, 1)],
		[Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y), Vector2(-1, 0)],
	]
	var debug_mat: StandardMaterial3D
	if show_walls:
		debug_mat = StandardMaterial3D.new()
		debug_mat.albedo_color = Color(1, 0.1, 0.1, 0.35)
		debug_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		debug_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var n: Vector2 = side[2]
		var length := a.distance_to(b)
		var count := ceili(length / WALL_SEGMENT)
		for i in count:
			var t0 := float(i) / count
			var t1 := float(i + 1) / count
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var low := INF
			var high := -INF
			for k in 9:
				var p := p0.lerp(p1, k / 8.0)
				for d in [0.0, 6.0, -6.0]:
					var h := _safe_height(p.x + n.x * d, p.y + n.y * d)
					low = minf(low, h)
					high = maxf(high, h)
			var bottom := low - 25.0
			var top := high + 45.0
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			# Extend each slab past its neighbours so corners and joints stay closed.
			box.size = Vector3(p0.distance_to(p1) + WALL_THICKNESS * 2.0, top - bottom, WALL_THICKNESS)
			shape.shape = box
			var mid := (p0 + p1) * 0.5 + n * half
			var along := (p1 - p0).normalized()
			shape.transform = Transform3D(Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(n.x, 0, n.y)), Vector3(mid.x, (top + bottom) * 0.5, mid.y))
			body.add_child(shape)
			if show_walls:
				var vis := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = box.size
				bm.material = debug_mat
				vis.mesh = bm
				vis.transform = shape.transform
				vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				body.add_child(vis)


# --- Picture of the forest outside ---------------------------------------------------------------

## Points around the border at a given outward offset (rounded corners), with their outward normals
## and the distance travelled (for texture coordinates).
func _ring_path(offset: float, step: float) -> Array:
	var r := RECT
	var corners := [Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]
	var outs := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	var pts: Array = []
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n: Vector2 = outs[i]
		var len := a.distance_to(b)
		var count := maxi(1, ceili(len / step))
		for k in count:
			var p := a.lerp(b, float(k) / count) + n * offset
			pts.append([p, n])
		# Quarter circle around the next corner.
		var n2: Vector2 = outs[(i + 1) % 4]
		var arc_steps := maxi(2, ceili(offset * PI * 0.5 / step))
		for k in arc_steps:
			var ang := lerp_angle(n.angle(), n2.angle(), float(k) / arc_steps)
			var dir := Vector2.from_angle(ang)
			pts.append([b + dir * offset, dir])
	return pts


func _noise1(t: float, seed: float) -> float:
	return sin(t * 0.021 + seed) * 0.55 + sin(t * 0.057 + seed * 2.3) * 0.3 + sin(t * 0.131 + seed * 4.1) * 0.15


func _treeline_material(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "worldbounds_treeline"
	m.albedo_texture = TreelineTexture
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.disable_receive_shadows = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return m


func _build_rings() -> void:
	var root := Node3D.new()
	root.name = "ForestPicture"
	_add(root)
	var tints := [Color(0.92, 0.95, 0.92), Color(0.74, 0.78, 0.76), Color(0.6, 0.64, 0.64)]
	for ring in RING_OFFSETS.size():
		var offset: float = RING_OFFSETS[ring]
		var height: float = RING_HEIGHTS[ring]
		var mat := _treeline_material(tints[ring])
		var path := _ring_path(offset, RING_STEP)
		var travelled := 0.0
		var uv_shift := 0.37 * ring
		var chunk_start := 0
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var chunk_len := 0.0
		var prev := Vector2.INF
		for i in path.size() + 1:
			var item: Array = path[i % path.size()]
			var p: Vector2 = item[0]
			var n: Vector2 = item[1]
			if prev.is_finite():
				var d := prev.distance_to(p)
				travelled += d
				chunk_len += d
			prev = p
			# Wobble the ring in and out so the tree line is not ruler-straight.
			var wobble := _noise1(travelled, 1.7 + ring) * 5.0
			var q := p + n * wobble
			var ground := _safe_height(q.x, q.y)
			# Follow the lowest ground nearby so cards never float over a dip.
			ground = minf(ground, _safe_height(q.x - n.x * 3.0, q.y - n.y * 3.0))
			var h := height * (0.9 + 0.2 * (_noise1(travelled * 1.7, 5.0 + ring) * 0.5 + 0.5))
			var u := travelled / 64.0 + uv_shift
			verts.append(Vector3(q.x, ground - 4.0, q.y))
			verts.append(Vector3(q.x, ground + h, q.y))
			var inward := Vector3(-n.x, 0.0, -n.y)
			normals.append(inward)
			normals.append(inward)
			# The texture is 64 m wide and 40 m tall, with its ground line 4 m above the bottom edge
			# (the part below sinks into the ground).
			uvs.append(Vector2(u, 1.0))
			uvs.append(Vector2(u, 1.0 - (h + 4.0) / 40.0))
			if chunk_len >= RING_CHUNK or i == path.size():
				_emit_strip(root, "Ring%d_%d" % [ring, chunk_start], verts, normals, uvs, mat)
				chunk_start = i
				chunk_len = 0.0
				# Start the next strip from this column so there is no gap.
				verts = PackedVector3Array([verts[-2], verts[-1]])
				normals = PackedVector3Array([normals[-2], normals[-1]])
				uvs = PackedVector2Array([uvs[-2], uvs[-1]])


func _emit_strip(parent: Node3D, label: String, verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, mat: Material) -> void:
	if verts.size() < 4:
		return
	var indices := PackedInt32Array()
	for c in range(0, verts.size() - 2, 2):
		indices.append_array([c, c + 1, c + 2, c + 1, c + 3, c + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)


func _grid_path(offset: float) -> Array:
	## Like _ring_path, but with a fixed number of points per side and corner, so rows at different
	## offsets line up point for point (used for the canopy grid).
	var r := RECT
	var corners := [Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]
	var outs := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	var pts: Array = []
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n: Vector2 = outs[i]
		var count := ceili(a.distance_to(b) / 16.0)
		for k in count:
			pts.append(a.lerp(b, float(k) / count) + n * offset)
		var n2: Vector2 = outs[(i + 1) % 4]
		for k in 8:
			pts.append(b + Vector2.from_angle(lerp_angle(n.angle(), n2.angle(), k / 8.0)) * offset)
	return pts


func _build_canopy() -> void:
	## A terrain-following roof of tree tops beyond the rings, seen from the mountain and hills.
	var mat := StandardMaterial3D.new()
	mat.resource_name = "worldbounds_canopy"
	mat.albedo_texture = CanopyTexture
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.disable_receive_shadows = true
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(1.0 / 48.0, 1.0 / 48.0, 1.0 / 48.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var rows := [CANOPY_FROM, 84.0, 104.0, 134.0, 180.0, 250.0, CANOPY_TO]
	var root := Node3D.new()
	root.name = "CanopySkirt"
	_add(root)
	var grid := []
	for off in rows:
		var row := []
		for p: Vector2 in _grid_path(off):
			row.append(Vector3(p.x, _safe_height(p.x, p.y) + CANOPY_HEIGHT, p.y))
		grid.append(row)
	var count: int = grid[0].size()
	# One mesh per side keeps frustum culling useful.
	var per_chunk := ceili(count / 8.0)
	for start in range(0, count, per_chunk):
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		var cols := mini(per_chunk, count - start) + 1
		for r in rows.size():
			for c in cols:
				verts.append(grid[r][(start + c) % count])
				normals.append(Vector3.UP)
		for r in rows.size() - 1:
			for c in cols - 1:
				var i0 := r * cols + c
				var i1 := i0 + 1
				var i2 := i0 + cols
				var i3 := i2 + 1
				# Front face points up, so the roof is culled from below and never shows as a
				# floating sheet over the tree line.
				indices.append_array([i0, i1, i2, i1, i3, i2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = "Canopy%d" % start
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(mi)


# --- Culling of real content outside -------------------------------------------------------------

func _aabb_outside(aabb: AABB, margin: float) -> bool:
	var grown := RECT.grow(margin)
	var r := Rect2(aabb.position.x, aabb.position.z, aabb.size.x, aabb.size.z)
	return not grown.intersects(r, true)


## Hides every mesh/multimesh under root whose bounds lie completely beyond HIDE_BEYOND metres
## outside the border. Terrain, sky, river and this node's own picture are left alone.
func hide_outside(root: Node) -> void:
	hidden_count = 0
	var skip := {}
	for path in ["Terrain3D", "River", "Sky3D", "WorldEnvironment"]:
		var n := root.get_node_or_null(path)
		if n:
			skip[n] = true
	skip[self] = true
	_hide_walk(root, skip)
	print("WorldBounds: hid %d meshes outside the playable area." % hidden_count)


func _hide_walk(node: Node, skip: Dictionary) -> void:
	if skip.has(node):
		return
	if node is GeometryInstance3D and (node as GeometryInstance3D).visible:
		var gi := node as GeometryInstance3D
		var local := gi.get_aabb()
		if local.size != Vector3.ZERO and _aabb_outside(gi.global_transform * local, HIDE_BEYOND):
			gi.visible = false
			hidden_count += 1
			return
	for child in node.get_children():
		_hide_walk(child, skip)
