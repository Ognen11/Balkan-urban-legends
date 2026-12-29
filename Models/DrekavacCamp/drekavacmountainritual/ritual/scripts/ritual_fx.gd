class_name RitualFX
extends RefCounted
## Small shared helpers for the ritual visuals and sounds (procedural blood ribbons that sit in
## the carved grooves, decals, the keystone blocks, camera shake and positional one-shots).

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const BLOOD_FLOW := preload("res://Models/DrekavacCamp/drekavacmountainritual/ritual/shaders/mr_blood_flow.gdshader")
const PILLAR_STONE := preload("res://Models/DrekavacCamp/drekavacmountainritual/materials/mr_pillar_stone.tres")


## Positional one-shot through the level's acoustic system (falls back to a plain player).
static func play(node: Node, clip: AudioStream, at: Vector3, category: StringName = &"SFX", volume := 0.0, distance := 40.0, pitch := 1.0) -> void:
	if not clip or not node.is_inside_tree():
		return
	var tree := node.get_tree()
	if tree.get_first_node_in_group(&"world_audio"):
		tree.call_group(&"world_audio", "play_at", clip, at, category, volume, distance, pitch)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = clip
	p.volume_db = volume
	p.max_distance = distance
	p.pitch_scale = pitch
	p.top_level = true
	tree.current_scene.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()


## Copy of a WAV stream that loops over its whole length (the generated loops are seamless).
static func looped(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		var s := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		return s
	return stream


## Looping or long positional source owned by `parent` (e.g. the ward hum, scraping stone).
static func make_player(parent: Node3D, clip: AudioStream, category: StringName, volume: float, distance: float, unit := 3.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = looped(clip) if clip and clip.resource_path.contains("_loop") else clip
	p.bus = category
	p.volume_db = volume
	p.max_distance = distance
	p.unit_size = unit
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(p)
	var audio := parent.get_tree().get_first_node_in_group(&"world_audio") if parent.is_inside_tree() else null
	if audio and audio.has_method("register_source"):
		audio.register_source(p)
	return p


static func shake(node: Node, duration: float, strength: float) -> void:
	var player := node.get_tree().get_first_node_in_group(&"player")
	if not player:
		return
	var camera: Camera3D = player.get("camera")
	if not camera or not bool(player.get_meta(&"camera_shake", true)):
		return
	var tween := node.create_tween()
	var steps := maxi(1, int(duration / 0.04))
	for i in steps:
		var falloff := pow(1.0 - float(i) / steps, 1.6)
		tween.tween_property(camera, "h_offset", randf_range(-1, 1) * strength * falloff, 0.04)
		tween.parallel().tween_property(camera, "v_offset", randf_range(-1, 1) * strength * falloff, 0.04)
	tween.tween_property(camera, "h_offset", 0.0, 0.1)
	tween.parallel().tween_property(camera, "v_offset", 0.0, 0.1)


## Material for liquid that flows along a ribbon (UV.x = 0 at the source, 1 at the end).
static func blood_material(fill := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BLOOD_FLOW
	m.set_shader_parameter(&"fill", fill)
	m.set_shader_parameter(&"glow", 0.0)
	m.set_shader_parameter(&"pulse_pos", -1.0)
	m.set_shader_parameter(&"dried", 0.0)
	return m


## Flat strip following `points` (local space), `width` wide, normal up. UV.x runs 0..1 along its length.
static func ribbon(points: PackedVector3Array, width: float, closed := false) -> ArrayMesh:
	var pts := points.duplicate()
	if closed and pts.size() > 2:
		pts.append(pts[0])
	var total := 0.0
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
		lengths.append(total)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size():
		var a := pts[maxi(0, i - 1)]
		var b := pts[mini(pts.size() - 1, i + 1)]
		if closed and (i == 0 or i == pts.size() - 1):
			a = pts[pts.size() - 2]
			b = pts[1]
		var dir := (b - a)
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.0001 else Vector3.FORWARD
		var side := dir.cross(Vector3.UP).normalized() * width * 0.5
		var u := lengths[i] / maxf(total, 0.0001)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(pts[i] - side)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(pts[i] + side)
	for i in range(pts.size() - 1):
		var k := i * 2
		st.add_index(k)
		st.add_index(k + 1)
		st.add_index(k + 2)
		st.add_index(k + 1)
		st.add_index(k + 3)
		st.add_index(k + 2)
	st.generate_tangents()
	return st.commit()


static func ellipse_points(center: Vector3, rx: float, rz: float, segments := 48, start_angle := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in segments:
		var a := start_angle + TAU * i / segments
		out.append(center + Vector3(sin(a) * rx, 0.0, -cos(a) * rz))
	return out


static func ribbon_node(parent: Node3D, name: String, points: PackedVector3Array, width: float, closed := false, fill := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = ribbon(points, width, closed)
	mi.material_override = blood_material(fill)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	parent.add_child(mi)
	return mi


## Makes an OmniLight3D as strong as `lumens` would be at light_energy 1. The strength goes into the colour, so
## that the tweens can keep using light_energy. Call it after setting light_color.
static func set_lumens(light: OmniLight3D, lumens: float) -> void:
	light.light_color = (light.light_color.srgb_to_linear() * (lumens * 7.764e-7)).linear_to_srgb()


static func decal(parent: Node3D, name: String, albedo: Texture2D, emission: Texture2D, size: Vector3, xform: Transform3D) -> Decal:
	var d := Decal.new()
	d.name = name
	d.texture_albedo = albedo
	d.texture_emission = emission
	d.size = size
	d.transform = xform
	d.emission_energy = 0.0
	d.albedo_mix = 1.0
	d.upper_fade = 0.2
	d.lower_fade = 0.3
	d.modulate = Color(1, 1, 1, 0)
	d.distance_fade_enabled = true
	d.distance_fade_begin = 45.0
	d.distance_fade_length = 10.0
	d.cull_mask = 1
	parent.add_child(d)
	return d


## Bevelled stone block with baked vertex masks for mr_carved_stone (R moss, G damp, B occlusion, A chalk).
static func keystone_mesh(size: Vector3, bevel := 0.012) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var faces := [
		[Vector3.FORWARD, Vector3.RIGHT, Vector3.UP], [Vector3.BACK, Vector3.LEFT, Vector3.UP],
		[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h.abs()
		var hu := (u * h).abs().length() - bevel
		var hv := (v * h).abs().length() - bevel
		var corners := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
		var damp := 0.35 if n == Vector3.DOWN else 0.12
		var moss := 0.25 if n == Vector3.UP else 0.05
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(moss, damp, 0.9, 1.0))
			st.set_normal(n)
			st.set_uv(uvs[idx])
			st.add_vertex(corners[idx])
	# the faces are inset by the bevel; a slightly smaller core box closes the edges (reads as a chamfer)
	st.generate_tangents()
	var mesh := st.commit()
	var core := BoxMesh.new()
	core.size = size - Vector3.ONE * bevel * 0.6
	var arrays := core.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	colors.fill(Color(0.05, 0.15, 0.7, 1.0))
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func stone_material() -> Material:
	return PILLAR_STONE


## Top of the tallest stub in a candle cluster mesh (local space), so flames sit on a wick.
static func highest_point(mesh: Mesh) -> Vector3:
	var best := Vector3(0, -INF, 0)
	if not mesh:
		return Vector3.ZERO
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			if v.y > best.y:
				best = v
	return best if is_finite(best.y) else Vector3.ZERO
