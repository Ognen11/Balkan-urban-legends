extends SceneTree
## Cliff skin: rock mesh shells over every Drekavac terrain slope steeper than ~40 degrees.
##
## Terrain3D textures the ground with a top-down projection, so near-vertical faces (cliffs,
## the narrow passage, steep river banks) show stretched streaks. This tool reads the terrain
## heightfield and builds a mesh that follows it exactly: where the slope is steep it sits
## ~0.3 m proud of the terrain (plus rock relief noise), where the slope eases it sinks 0.45 m
## below the ground, so it emerges from the terrain like natural outcrops with no blending seam.
## It is shaded by mr_cliff_skin.tres (world-space triplanar rock), which cannot stretch.
## Collision stays on the terrain. Near the walking route the skin stays nearly flush.
##
## Run after any terrain height edit on the mountain or river banks (headless or Script > Run):
##   godot --headless --path . --script res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/build_cliff_skin.gd
## Output: models/meshes/cliff_skin/cliff_skin_<x>_<z>.res (one per 64 m tile, with LODs).
## Then run build_mountain_scene.gd (it instances whatever skin tiles exist).

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/"
const OUT := ROOT + "models/meshes/cliff_skin/"
const SLOPE_START := 39.0     # degrees: skin begins to rise out of the ground
const SLOPE_FULL := 48.0      # degrees: skin fully proud of the terrain
const SINK := 0.45            # m below terrain where the slope eases
const PROUD := 0.30           # m above terrain on full cliffs
const RELIEF := 0.5           # m of broad rock bulge noise on full cliffs
const LEDGES := 0.55          # m of stratified ledge / crack relief on full cliffs
const PATH_CLEAR := 2.5       # m beyond the path half-width where the skin stays flush
const PATH_FLUSH := 0.08
const CHUNK := 44             # cells per tile (~64 m)
const SUB := 2                # each terrain cell is split SUB x SUB so rock relief has ~0.73 m resolution

func _init() -> void:
	_run()

func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = 1.4648438
	root.add_child(terrain)
	terrain.data_directory = "res://DrekavacTerrainData"
	await process_frame
	await process_frame
	var vs: float = terrain.vertex_spacing
	var rs: int = terrain.region_size
	var locs: Array = terrain.data.get_region_locations()
	var minx := 1 << 30
	var minz := 1 << 30
	var maxx := -(1 << 30)
	var maxz := -(1 << 30)
	for l: Vector2i in locs:
		minx = mini(minx, l.x); minz = mini(minz, l.y); maxx = maxi(maxx, l.x); maxz = maxi(maxz, l.y)
	var W := (maxx - minx + 1) * rs
	var Hn := (maxz - minz + 1) * rs
	var x0 := minx * rs * vs
	var z0 := minz * rs * vs
	var h := PackedFloat32Array()
	h.resize(W * Hn)
	h.fill(NAN)
	for l: Vector2i in locs:
		var img: Image = terrain.data.get_region(l).get_height_map()
		var data := img.get_data().to_float32_array()
		var ox := (l.x - minx) * rs
		var oz := (l.y - minz) * rs
		for z in rs:
			for x in rs:
				h[(oz + z) * W + ox + x] = data[z * rs + x]
	# per-cell slope (steepest of its two triangles) -> per-vertex slope (max of adjacent cells)
	var vslope := PackedFloat32Array()
	vslope.resize(W * Hn)
	for z in Hn - 1:
		for x in W - 1:
			var i := z * W + x
			var a := h[i]; var b := h[i + 1]; var c := h[i + W]; var d := h[i + W + 1]
			if is_nan(a) or is_nan(b) or is_nan(c) or is_nan(d): continue
			var g1 := Vector2(b - a, c - a).length() / vs
			var g2 := Vector2(d - c, d - b).length() / vs
			var s := rad_to_deg(atan(maxf(g1, g2)))
			for j in [i, i + 1, i + W, i + W + 1]:
				vslope[j] = maxf(vslope[j], s)
	# walking route (spatial hash) so the skin stays flush beside the path
	var route_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "terrain/route.json"))
	var pts: Array = route_json.route
	var half: Array = route_json.half
	var grid := {}
	for k in pts.size():
		var key := Vector2i(floori(pts[k][0] / 8.0), floori(pts[k][1] / 8.0))
		if not grid.has(key): grid[key] = []
		grid[key].append(k)
	var relief := FastNoiseLite.new()
	relief.seed = 71
	relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	relief.frequency = 1.0 / 9.0
	relief.fractal_octaves = 3
	var ledges := FastNoiseLite.new()
	ledges.seed = 913
	ledges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ledges.frequency = 1.0 / 6.0
	ledges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ledges.fractal_octaves = 3
	var mossn := FastNoiseLite.new()
	mossn.seed = 5
	mossn.frequency = 1.0 / 23.0
	mossn.fractal_octaves = 2
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for f in DirAccess.get_files_at(OUT):
		if f.begins_with("cliff_skin_"): DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT + f))
	var tiles := 0
	var tris := 0
	for cz in range(0, Hn - 1, CHUNK):
		for cx in range(0, W - 1, CHUNK):
			var vmap := {}
			var verts := PackedVector3Array()
			var cols := PackedColorArray()
			var idx := PackedInt32Array()
			for z in range(cz, mini(cz + CHUNK, Hn - 1)):
				for x in range(cx, mini(cx + CHUNK, W - 1)):
					var i := z * W + x
					var any := false
					for j: int in [i, i + W, i + 1, i + W + 1]:
						if vslope[j] > SLOPE_START: any = true
					if not any: continue
					# SUB x SUB sub-quads on a shared half-resolution lattice (no T-junctions)
					for sz in SUB:
						for sx in SUB:
							var ids: Array[int] = []
							for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
								var gx: int = x * SUB + sx + corner.x
								var gz: int = z * SUB + sz + corner.y
								var key: int = gz * (W * SUB + 1) + gx
								if not vmap.has(key):
									vmap[key] = verts.size()
									verts.append(_vertex(float(gx) / SUB, float(gz) / SUB, W, Hn, h, vs, x0, z0, relief, ledges, mossn, grid, pts, half, cols))
								ids.append(vmap[key])
							# clockwise (Godot front face) seen from above / from outside the slope
							idx.append_array([ids[0], ids[2], ids[1], ids[2], ids[3], ids[1]])
			if idx.is_empty(): continue
			var arrays := _shade(verts, cols, idx)
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
			im.generate_lods(25.0, 60.0, [])
			var mesh := im.get_mesh()
			var name := "cliff_skin_%d_%d" % [cx / CHUNK, cz / CHUNK]
			mesh.resource_name = name
			ResourceSaver.save(mesh, OUT + name + ".res", ResourceSaver.FLAG_COMPRESS)
			tiles += 1
			tris += idx.size() / 3
	print("CLIFF SKIN DONE tiles=%d tris=%d in %.1fs" % [tiles, tris, (Time.get_ticks_msec() - t0) / 1000.0])
	quit()

## Angle-limited smooth normals: a corner only averages the faces around its vertex that are
## within SMOOTH_ANGLE of its own face. Plain smoothing fails in one-cell-wide slots (the narrow
## passage): the two facing walls cancel out and the walls would be shaded and textured as floor.
const SMOOTH_ANGLE := 55.0
func _shade(verts: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> Array:
	# Each triangle corner belongs to the smoothing group of faces around its vertex that lie
	# within SMOOTH_ANGLE of its own face. The group decides the corner's normal AND how far it
	# rises out of the terrain (from the group's mean slope), so in the narrow passage the walls
	# stand proud while the floor faces sink below the ground and the stairs stay visible, and
	# on continuous slopes neighbouring corners share one group: no cracks.
	var fn := PackedVector3Array()
	fn.resize(idx.size() / 3)
	var around := {}
	for t in idx.size() / 3:
		var p0 := verts[idx[t * 3]]; var p1 := verts[idx[t * 3 + 1]]; var p2 := verts[idx[t * 3 + 2]]
		fn[t] = (p2 - p0).cross(p1 - p0)   # area-weighted, points out of the slope (clockwise front faces)
		for c in 3:
			var v := idx[t * 3 + c]
			if not around.has(v): around[v] = PackedInt32Array()
			around[v].append(t)
	var limit := cos(deg_to_rad(SMOOTH_ANGLE))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in idx.size() / 3:
		var own := fn[t].normalized()
		for c in 3:
			var v := idx[t * 3 + c]
			var n := Vector3.ZERO
			for o: int in around[v]:
				if fn[o].normalized().dot(own) >= limit: n += fn[o]
			n = n.normalized() if n.length() > 1e-6 else own
			var slope := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
			var f := _smooth(SLOPE_START, SLOPE_FULL, slope)
			var aux := cols[v]
			var off := -SINK + (SINK + PROUD) * f + f * aux.b
			if aux.a > 0.5: off = minf(off, PATH_FLUSH)
			var moss := clampf(_smooth(0.55, 0.85, n.y) * 0.8 + aux.r, 0.0, 1.0)
			st.set_normal(n)
			st.set_color(Color(moss, aux.g, f, 1.0))
			st.add_vertex(verts[v] + n * off)
	st.index()
	return st.commit_to_arrays()


func _vertex(fx: float, fz: float, W: int, Hn: int, h: PackedFloat32Array, vs: float, x0: float, z0: float, relief: FastNoiseLite, ledges: FastNoiseLite, mossn: FastNoiseLite, grid: Dictionary, pts: Array, half: Array, cols: PackedColorArray) -> Vector3:
	# Terrain point at fractional grid coordinates (bilinear, like the terrain mesh itself).
	# Per-vertex inputs for _shade go in cols:
	# r = moss noise, g = cavity/AO, b = rock relief (m), a = 1 beside the walking route
	var y := _h(h, W, Hn, fx, fz)
	var wx := x0 + fx * vs
	var wz := z0 + fz * vs
	# relief: broad bulges + ridged noise stretched horizontally (stratified ledges and cracks)
	var bulge := (relief.get_noise_3d(wx, y * 0.6, wz) * 0.5 + 0.5) * RELIEF
	bulge += ledges.get_noise_3d(wx * 0.45, y * 1.7, wz * 0.45) * 0.5 * LEDGES
	var best := INF
	var gk := Vector2i(floori(wx / 8.0), floori(wz / 8.0))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := gk + Vector2i(dx, dz)
			if not grid.has(key): continue
			for k: int in grid[key]:
				best = minf(best, Vector2(wx - pts[k][0], wz - pts[k][1]).length() - float(half[k]))
	var lap := (_h(h, W, Hn, fx - 1, fz) + _h(h, W, Hn, fx + 1, fz) + _h(h, W, Hn, fx, fz - 1) + _h(h, W, Hn, fx, fz + 1) - 4.0 * y) / (vs * vs)
	var ao := clampf(1.0 - maxf(lap, 0.0) * 0.35, 0.45, 1.0)
	cols.append(Color(0.25 * (mossn.get_noise_2d(wx, wz) + 0.3), ao, maxf(bulge, 0.0), 1.0 if best < PATH_CLEAR else 0.0))
	return Vector3(wx, y, wz)


func _h(h: PackedFloat32Array, W: int, Hn: int, fx: float, fz: float) -> float:
	var x := clampf(fx, 0.0, W - 1.001)
	var z := clampf(fz, 0.0, Hn - 1.001)
	var ix := int(x); var iz := int(z)
	var tx := x - ix; var tz := z - iz
	var i := iz * W + ix
	return lerpf(lerpf(h[i], h[i + 1], tx), lerpf(h[i + W], h[i + W + 1], tx), tz)
