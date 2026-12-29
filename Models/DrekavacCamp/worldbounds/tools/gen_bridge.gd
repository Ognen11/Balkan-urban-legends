extends SceneTree
## Builds the round log bridge meshes + collision (run headless). Local frame: the log runs along X,
## centred on 0; the top of the (fully round) trunk is at y = TOP at both ends and sags by BOW.
const TOP := 0.72
const SIDES := 32
const BARK_WRAPS := 2.0   # bark texture repeats twice around the trunk (seam underneath)
const STEP := 0.22
const RAMP_LENGTH := 1.1   # invisible entry ramp at both ends (collision only)
const RAMP_DROP := 0.55
const TILE := 1.4          # bark texture repeat (m)
const OUT := "res://Models/Vegetation/DeadTreeTrunk/HewnLogBridge/"

var rng := RandomNumberGenerator.new()
var L := 42.0
var r_root := 0.55
var r_tip := 0.38
var cut := 1.0             # top of the round trunk = centre + radius (no flat cut)
var bow := 0.10
var root_at_negative := true
var noise := FastNoiseLite.new()
## Slow, single-octave noise for the trunk's bend and thickness. The detailed noise above jumped from ring to
## ring, so the trunk (and the bark on it) ran in zigzags (fixed Dec 27, 2026).
var shape_noise := FastNoiseLite.new()

func _init():
	noise.frequency = 0.9
	shape_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	shape_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	shape_noise.frequency = 1.0
	build("log_bridge_south", 42.0, 1, true)
	build("log_bridge_north", 43.0, 7, false)
	quit()

func radius(x: float) -> float:
	var t := (x + L * 0.5) / L
	if not root_at_negative:
		t = 1.0 - t
	var r := lerpf(r_root, r_tip, t) * (1.0 + 0.09 * shape_noise.get_noise_1d(x * 0.28 + 100.0))
	# Root flare over the last ~1.6 m at the root end.
	var from_root := t * L
	r *= 1.0 + 0.42 * exp(-from_root / 0.7)
	return r

func flare(x: float) -> float:
	var t := (x + L * 0.5) / L
	if not root_at_negative:
		t = 1.0 - t
	return exp(-t * L / 0.8)

func top_y(x: float) -> float:
	var u := 2.0 * x / L
	return TOP - bow * (1.0 - u * u)

func center_y(x: float) -> float:
	return top_y(x) - cut * radius(x)

func rho(x: float, th: float) -> float:
	var r := radius(x)
	var bump := shape_noise.get_noise_3d(cos(th) * 0.9, sin(th) * 0.9, x * 0.45) * 0.09 + shape_noise.get_noise_3d(cos(th) * 2.4, sin(th) * 2.4, x * 1.1 + 40.0) * 0.022
	bump *= 1.0 - 0.6 * smoothstep(0.75, 1.0, sin(th))   # keep the walking line on top smooth
	var lobes := flare(x) * 0.16 * pow(maxf(0.0, cos(5.0 * th + 0.7)), 2.0)
	return r * (1.0 + bump + lobes)

func wiggle(x: float) -> float:
	return 0.2 * shape_noise.get_noise_1d(x * 0.085 + 300.0)

func surface_point(x: float, th: float) -> Vector3:
	var p := rho(x, th)
	return Vector3(x, center_y(x) + p * sin(th), p * cos(th) + wiggle(x))

func vcolor(x: float, th: float, top: bool) -> Color:
	var s := sin(th)
	var patch := noise.get_noise_2d(x * 0.35, th * 1.3) * 0.5 + 0.5
	var patch2 := noise.get_noise_2d(x * 1.7 + 50.0, th * 3.0) * 0.5 + 0.5
	var moss := 0.0 if top else clampf(smoothstep(0.05, 0.6, s) * smoothstep(0.35, 0.8, patch) * (0.5 + 0.7 * patch2) + flare(x) * 0.5 * patch2, 0.0, 1.0)
	moss *= 1.0 - 0.85 * smoothstep(0.8, 0.97, s)   # worn path along the top where people cross
	var end_d := minf(x + L * 0.5, L * 0.5 - x)
	var damp := clampf(smoothstep(0.1, -0.8, s) * 0.85 + exp(-end_d / 2.0) * 0.6, 0.0, 1.0)
	if top:
		damp = clampf(noise.get_noise_2d(x * 0.6, 40.0) * 0.6 + exp(-end_d / 2.5) * 0.4, 0.0, 0.5)
	var occ := 1.0 - 0.55 * smoothstep(0.0, -1.0, s)
	return Color(moss, damp, occ if not top else 1.0)

func build(name: String, log_length: float, seed: int, root_neg: bool) -> void:
	L = log_length
	root_at_negative = root_neg
	rng.seed = seed
	noise.seed = seed
	shape_noise.seed = seed + 11
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hewn := SurfaceTool.new()
	hewn.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := int(ceil(L / STEP))
	var xs := PackedFloat32Array()
	for i in rings + 1:
		xs.append(-L * 0.5 + L * i / rings)
	# Broken tip: jagged x per angle at the tip ring.
	var tip_x := L * 0.5 if root_at_negative else -L * 0.5
	var tip_jag := PackedFloat32Array()
	for k in SIDES + 1:
		tip_jag.append(rng.randf_range(0.0, 0.35))
	tip_jag[SIDES] = tip_jag[0]
	# ---- bark all the way round; the UV seam runs along the underside
	var th0 := -PI * 0.5
	var th1 := PI * 1.5
	var grid := []
	for i in rings + 1:
		var row := []
		for k in SIDES + 1:
			var th := lerpf(th0, th1, float(k) / SIDES)
			var x := xs[i]
			if i == (rings if root_at_negative else 0):
				x += (-tip_jag[k] if root_at_negative else tip_jag[k])
			var p := surface_point(x, th0 if k == SIDES else th)   # close the ring exactly
			row.append([p, Vector2((th - th0) / TAU * BARK_WRAPS, x / TILE), vcolor(x, th, false)])
		grid.append(row)
	for i in rings:
		for k in SIDES:
			var q: Array = [grid[i][k], grid[i + 1][k], grid[i + 1][k + 1], grid[i][k + 1]]
			for idx in [0, 2, 1, 0, 3, 2]:
				bark.set_color(q[idx][2]); bark.set_uv(q[idx][1]); bark.add_vertex(q[idx][0])
	# ---- end caps (sawn root end flat; broken tip recessed fan) in bare wood
	for end in [0, rings]:
		var is_tip: bool = (end == rings) == root_at_negative
		var x := xs[end]
		var ring_pts := []
		for k in SIDES + 1:
			ring_pts.append(grid[end][k][0])
		var cen: Vector3 = Vector3(x + (0.0 if not is_tip else (-0.25 if root_at_negative else 0.25)), center_y(x), wiggle(x))
		var outward := 1.0 if end == rings else -1.0
		var pts: Array = ring_pts
		var cap_r := 0.0
		for q in pts:
			cap_r = maxf(cap_r, Vector2(q.z - cen.z, q.y - cen.y).length())
		for k in pts.size() - 1:
			var p0: Vector3 = pts[k]
			var p1: Vector3 = pts[k + 1]
			var tri: Array = [cen, p0, p1] if outward > 0.0 else [cen, p1, p0]
			for p in tri:
				# radial UVs so the growth rings of the end-grain texture are centred on the trunk
				var uv := Vector2(0.5, 0.5) + Vector2(p.z - cen.z, -(p.y - cen.y)) / (2.0 * cap_r) * 0.92
				hewn.set_color(Color(0.1, 0.35, 0.9)); hewn.set_uv(uv); hewn.add_vertex(p)
	# ---- broken branch stubs on the sides / underside
	var stub_count := int(L / 4.5)
	for s in stub_count:
		var x := rng.randf_range(-L * 0.45, L * 0.45)
		var side := rng.randf() < 0.5
		var th := rng.randf_range(-0.6, 0.25) if side else rng.randf_range(PI - 0.25, PI + 0.6)
		var base := surface_point(x, th)
		var dir := Vector3(rng.randf_range(-0.6, 0.6), sin(th) * 0.8, cos(th)).normalized()
		var stub_len := rng.randf_range(0.18, 0.5)
		var r0 := rng.randf_range(0.05, 0.09)
		var r1 := r0 * 0.35
		var tip := base + dir * stub_len
		var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
		for k in 8:
			var a0 := TAU * k / 8.0
			var a1 := TAU * (k + 1) / 8.0
			var o0 := basis * Vector3(cos(a0), sin(a0), 0.0)
			var o1 := basis * Vector3(cos(a1), sin(a1), 0.0)
			var quad: Array = [base - dir * 0.05 + o0 * r0, tip + o0 * r1, tip + o1 * r1, base - dir * 0.05 + o1 * r0]
			var uvs: Array = [Vector2(k / 8.0 * 0.3, 0), Vector2(k / 8.0 * 0.3, stub_len / TILE), Vector2((k + 1) / 8.0 * 0.3, stub_len / TILE), Vector2((k + 1) / 8.0 * 0.3, 0)]
			for idx in [0, 1, 2, 0, 2, 3]:
				bark.set_color(Color(0.5, 0.3, 0.8)); bark.set_uv(uvs[idx] + Vector2(x, 0.0)); bark.add_vertex(quad[idx])
			var fan_uv: Array = [Vector2(0.5, 0.5), Vector2(0.5 + 0.1 * cos(a1), 0.5 + 0.1 * sin(a1)), Vector2(0.5 + 0.1 * cos(a0), 0.5 + 0.1 * sin(a0))]
			var fan: Array = [tip, tip + o1 * r1, tip + o0 * r1]
			for f in 3:
				hewn.set_color(Color(0.0, 0.3, 0.9)); hewn.set_uv(fan_uv[f]); hewn.add_vertex(fan[f])
	bark.generate_normals()
	bark.generate_tangents()
	bark.index()
	hewn.generate_normals()
	hewn.generate_tangents()
	hewn.index()
	var mesh := bark.commit()
	hewn.commit(mesh)
	mesh.surface_set_name(0, "bark")
	mesh.surface_set_name(1, "end_grain")
	# LODs via ImporterMesh
	var im := ImporterMesh.new()
	for s in mesh.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s), [], {}, null, mesh.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	var final := im.get_mesh()
	var err := ResourceSaver.save(final, OUT + name + "_mesh.res", ResourceSaver.FLAG_COMPRESS)
	# ---- collision: low-res round hull (12 sides, 0.5 m rings). A flat facet sits on top, pushed out so it
	# touches the visible top, so walking along the log is steady.
	# Godot's front faces are clockwise. Until Dec 28, 2026 these faces pointed inwards, so Jolt let the player
	# drop through the top and stand inside the trunk. Keep them outward, and solid from both sides.
	var faces := PackedVector3Array()
	var cr := int(ceil(L / 0.5))
	var csides := 12
	var cgrid := []
	for i in cr + 1:
		var x := -L * 0.5 + L * i / cr
		var row := []
		for k in csides:
			var th := TAU * k / csides + PI * 0.5 + PI / csides
			var cr_r := radius(x) / cos(PI / csides)
			# the top facet follows the bark's own crown, the rest the plain trunk
			var crown := (rho(x, PI * 0.5) - radius(x)) * smoothstep(0.3, 0.9, sin(th))
			var p := Vector3(x, center_y(x) + cr_r * sin(th) + crown, cr_r * cos(th) + wiggle(x))
			row.append(p)
		cgrid.append(row)
	for i in cr:
		for k in csides:
			var a0: Vector3 = cgrid[i][k]; var a1: Vector3 = cgrid[i][(k + 1) % csides]
			var b0: Vector3 = cgrid[i + 1][k]; var b1: Vector3 = cgrid[i + 1][(k + 1) % csides]
			faces.append_array([a0, b1, b0, a0, a1, b1])
	for end in [0, cr]:
		var c := Vector3(cgrid[end][0].x, center_y(cgrid[end][0].x), wiggle(cgrid[end][0].x))
		for k in csides:
			var p0: Vector3 = cgrid[end][k]; var p1: Vector3 = cgrid[end][(k + 1) % csides]
			faces.append_array([c, p0, p1] if end == 0 else [c, p1, p0])
	# ---- a small fan-shaped ramp at each end, so the lip where the ground is lower than the trunk's top does not
	# stop the player. It is mostly buried in the bank.
	for end in [0, cr]:
		var outward := -1.0 if end == 0 else 1.0
		var upper := []
		for k in csides:
			var q: Vector3 = cgrid[end][k]
			if q.y >= center_y(q.x) - 0.01:
				upper.append(q)
		upper.sort_custom(func(m: Vector3, n: Vector3) -> bool: return m.z < n.z)
		var foot := []
		for k in upper.size():
			var phi := lerpf(-1.35, 1.35, float(k) / (upper.size() - 1))
			foot.append(Vector3(upper[0].x + outward * RAMP_LENGTH * cos(phi), TOP - RAMP_DROP, wiggle(upper[0].x) + (0.35 + RAMP_LENGTH * 0.5) * sin(phi)))
		for k in upper.size() - 1:
			var tri := [upper[k], upper[k + 1], foot[k + 1], upper[k], foot[k + 1], foot[k]]
			if outward < 0.0:
				tri = [upper[k], foot[k + 1], upper[k + 1], upper[k], foot[k], foot[k + 1]]
			faces.append_array(tri)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	ResourceSaver.save(shape, OUT + name + "_collision.res", ResourceSaver.FLAG_COMPRESS)
	print(name, " saved err=", err, " tris bark=", mesh.surface_get_array_index_len(0) / 3 if mesh.surface_get_array_index_len(0) > 0 else mesh.surface_get_array_len(0) / 3, " aabb=", final.get_aabb(), " lods=", final.get_surface_count())
