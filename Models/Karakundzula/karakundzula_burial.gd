extends Node3D
## Buried alive. The Karakundzula has ridden someone into an open grave: it hangs upside down over their head and
## laughs, climbs off, shoves them in and throws the earth on them with its bare hands.
##
## Every game plays it at the grave. Only the victim's own game gets the cameras, the rest see it happen from where
## they stand. karakundzula.gd decides when, and what follows.

signal finished

const Player := preload("res://character_body_3d.gd")
const LimpBody := preload("res://Models/Karakundzula/limp_body.gd")
const EarthShader := preload("res://Models/Karakundzula/grave_earth.gdshader")
const LensShader := preload("res://Models/Karakundzula/grave_lens.gdshader")
const EARTH := preload("res://Textures/ground/excavated_soil_wall_diff_1k.jpg")
const EARTH_NORMAL := preload("res://Textures/ground/excavated_soil_wall_nor_gl_1k.jpg")
const EARTH_ARM := preload("res://Textures/ground/excavated_soil_wall_arm_1k.jpg")
const EARTH_HEIGHT := preload("res://Textures/ground/brown_mud_02_disp_2k.jpg")
const SCREAM := preload("res://SFX/KarakundzulaSFX/scream.wav")
const CRY := preload("res://SFX/KarakundzulaSFX/cry.wav")
const LAUGH := preload("res://SFX/KarakundzulaSFX/laugh.wav")
const FALL := preload("res://SFX/KarakundzulaSFX/body_fall.wav")
const SCOOP := preload("res://SFX/KarakundzulaSFX/earth_scoop.wav")
const THUDS := [preload("res://SFX/KarakundzulaSFX/earth_1.wav"), preload("res://SFX/KarakundzulaSFX/earth_2.wav"), preload("res://SFX/KarakundzulaSFX/earth_3.wav")]

## The clips Dangle, Shove and Dig, from tools/blender/karakundzula_clips.py.
const SCARE := 2.8
const SHOVE_HITS := 0.74
const DIG := 1.2
const DIG_SPEED := 1.3
const RELEASE := 0.62  # share of a dig when the earth leaves its hands
const FIRST_DIG := 4.0
const LAST_DIG := 13.6
const CLODS := 11  # in each throw
const FLIGHT := 0.42

## Seconds after the scare: when a camera takes over, and which.
const SHOTS := [[0.0, "edge"], [2.35, "above"], [4.05, "eyes"], [7.7, "side"], [11.0, "eyes"]]
const DARK_FROM := 13.3
const LENGTH := 15.0
const SKIP_AFTER := 0.8

var victim: Player
var monster: CharacterBody3D
var elapsed := 0.0
var opening := Vector2(1.1, 2.3)
var depth := 1.6

var _mine := false  # this game's own player is the victim
var _stage := 0
var _shot := -1
var _limp: LimpBody
var _camera: Camera3D
var _fill: MeshInstance3D
var _earth: ShaderMaterial
var _lens: ShaderMaterial
var _black: ColorRect
var _voice: AudioStreamPlayer
var _clods: MultiMeshInstance3D
var _heap: MultiMeshInstance3D
var _under: OmniLight3D
var _grave: Node3D
var _dug_earth: Node3D  # the heap beside the grave, which has to shrink with every armful
var _flights: Array = []  # [starts, from, to, size, spin axis]
var _mounds: Array[Vector4] = []
var _landed := 0
var _thrown := 0
var _dice := RandomNumberGenerator.new()
var _hidden_layers: Array[CanvasLayer] = []
var _dust: CPUParticles3D


## Whether feet at that point are over the hole, or already in it.
static func is_inside(grave: Node3D, feet: Vector3) -> bool:
	var at := grave.global_transform.affine_inverse() * feet
	var half: Vector2 = grave.get_meta(&"size") * 0.5
	return absf(at.x) < half.x and absf(at.z) < half.y and at.y < 0.4 and at.y > -grave.get_meta(&"depth") - 0.5


## `grave` is one of the group "open_grave": a Marker3D in the middle of the hole at ground level, -Z towards the
## headstone, with the metas "size" (width and length) and "depth" in metres. Its child "Heap", if it has one, is the earth
## that came out of it.
func play(for_player: Player, by: CharacterBody3D, grave: Node3D) -> void:
	victim = for_player
	monster = by
	_grave = grave
	_mine = not victim.online_replica
	opening = grave.get_meta(&"size", opening)
	depth = grave.get_meta(&"depth", depth)
	_dug_earth = grave.get_node_or_null(^"Heap/Mesh")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = grave.global_transform.orthonormalized()
	_dice.seed = 7
	monster.show()
	monster.claw_light.show()
	if _mine:
		get_tree().call_group("world_audio", "bite_silence")
		monster.model.reparent(victim.camera, false)
		monster.model.transform = Transform3D(Basis(Vector3.UP, PI), Basis(Vector3.UP, PI) * -monster.RIDE_EYE)
		_build_overlay()
		Controller.rumble(1.0, 1.0, 0.6)
		_sound(SCREAM, -4.0)
	else:
		monster.model.reparent(self, false)
		monster.model.global_transform = Transform3D(Basis(Vector3.UP, victim.rotation.y + PI), victim.global_position + Vector3.DOWN)
	_hang_hair(1.0)
	monster.animation_player.speed_scale = 0.0
	_act(&"Dangle", 0.0)
	_sound(LAUGH, -2.0, 1.0, 0.75)


## Hands the monster, and the screen, back. Also when the victim leaves in the middle of it.
func stop() -> void:
	if is_queued_for_deletion():
		return
	if elapsed > SCARE + DARK_FROM:
		_close_grave()
	if is_instance_valid(monster) and monster.model.get_parent() != monster:
		monster.model.reparent(monster, false)
		monster.model.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	if is_instance_valid(monster):
		monster.animation_player.speed_scale = 1.0
		monster.claw_light.hide()
		_hang_hair(0.0)
	if is_instance_valid(victim) and _mine:
		victim.show()
		for layer in _hidden_layers:
			layer.show()
		victim.camera.make_current()
	queue_free()


## In a party the others play on: the grave is full now, and nobody falls into it again.
func _close_grave() -> void:
	_grave.remove_from_group(&"open_grave")
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(opening.x, depth, opening.y)
	shape.position.y = -depth * 0.5
	ground.add_child(shape)
	_grave.add_child(ground)
	_fill.reparent(_grave)
	_fill.position.y = -0.45


func _process(delta: float) -> void:
	var before := elapsed
	elapsed += delta
	if elapsed < SCARE:
		if _mine and is_instance_valid(victim):
			victim.head.rotation.x = lerp_angle(victim.head.rotation.x, 0.0, 1.0 - exp(-9.0 * delta))
			var laugh := smoothstep(0.55, 0.8, elapsed) * (1.0 - smoothstep(2.1, 2.3, elapsed))
			victim.camera.rotation.z = sin(elapsed * 29.0) * 0.008 * laugh + 0.05 * exp(-elapsed * 5.0) * sin(elapsed * 40.0)
		_act(&"Dangle", elapsed)
		return
	if _stage == 0:
		_stage = 1
		_begin_burial()
	var time := elapsed - SCARE
	if time < FIRST_DIG:
		_act(&"Shove", minf(time, 1.69))
	else:
		_act(&"Dig", fposmod((time - FIRST_DIG) * DIG_SPEED, DIG))
	if before - SCARE < SHOVE_HITS and time >= SHOVE_HITS:
		_limp.push(Vector3(0.05, 1.1, -1.1), Vector3(0.10, 0.0, -1.15))
		_sound(THUDS[0], -4.0, 1.3)
		_sound(CRY, -5.0)
	if time >= SHOVE_HITS:
		var falling := _limp.speed()
		_limp.strength = smoothstep(2.0, 2.6, time) * (1.0 - smoothstep(9.5, 12.5, time))
		_limp.advance(delta)
		if _stage == 1 and time > SHOVE_HITS + 0.25 and _limp.joint(&"hip_l").y < 0.3 - depth and falling > 1.0:
			_stage = 2
			_sound(FALL, 0.0)
			_puff(Vector3(0.0, 0.1 - depth, 0.0))
	if before - SCARE < FIRST_DIG and time >= FIRST_DIG:
		# at the foot of the grave, behind the earth it has torn up
		monster.model.position.z = opening.y * 0.5 + 0.80
		_heap.show()
		_under.show()
	_dig(time)
	_fly(time)
	_film(time, delta)
	if time >= LENGTH:
		set_process(false)
		finished.emit()


## The grave, the body in it and the cameras.
func _begin_burial() -> void:
	monster.claw_light.hide()
	_hang_hair(0.0)
	if monster.model.get_parent() != self:
		monster.model.reparent(self, false)
	var edge := opening.y * 0.5
	monster.model.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, edge + 1.02))
	_limp = LimpBody.new()
	add_child(_limp)
	_limp.opening = opening
	_limp.depth = depth
	_limp.earth = height
	_limp.stand(Vector3(0.0, 0.0, edge + 0.22), PI)
	_build_earth()
	var moon := OmniLight3D.new()
	moon.light_color = Color(0.62, 0.74, 1.0)
	moon.light_energy = 2.6
	moon.omni_range = 7.0
	moon.shadow_enabled = true
	moon.light_volumetric_fog_energy = 0.0
	moon.position = Vector3(-0.35, 2.6, -0.9)
	add_child(moon)
	# What the snow around throws back into the hole.
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.66, 0.76, 1.0)
	glow.light_energy = 0.55
	glow.omni_range = 2.6
	glow.light_volumetric_fog_energy = 0.0
	glow.position = Vector3(-0.2, -0.1, -0.2)
	add_child(glow)
	# Its face over the edge, lit from below.
	_under = OmniLight3D.new()
	var under := _under
	under.hide()
	under.light_color = Color(0.72, 0.80, 1.0)
	under.light_energy = 1.1
	under.omni_range = 2.0
	under.light_volumetric_fog_energy = 0.0
	under.position = Vector3(-0.35, 0.95, edge + 0.05)
	add_child(under)
	if not _mine:
		victim.hide()
		return
	victim.camera.rotation.z = 0.0
	victim.begin_pot_cutscene(self)
	victim.hide()
	for layer: CanvasLayer in victim.find_children("*", "CanvasLayer", false, false):
		if layer.visible and layer.name != &"SettingsMenu":
			layer.hide()
			_hidden_layers.append(layer)
	_camera = Camera3D.new()
	_camera.near = 0.03
	_camera.cull_mask = victim.camera.cull_mask | 1
	add_child(_camera)
	_camera.make_current()


## Its clips are placed by hand, so that nobody else's idea of what it plays can disturb them.
func _act(clip: StringName, at: float) -> void:
	var player: AnimationPlayer = monster.animation_player
	if player.current_animation != clip:
		player.play(clip, 0.0)
	player.seek(at, true)


func _hang_hair(amount: float) -> void:
	for mesh: MeshInstance3D in monster.model.find_children("KK_Fur*", "MeshInstance3D"):
		mesh.set_instance_shader_parameter(&"hanging", amount)


# ---------- the earth ----------
func _build_earth() -> void:
	_earth = ShaderMaterial.new()
	_earth.shader = EarthShader
	_give_earth(_earth)
	_earth.set_shader_parameter("earth_normal", EARTH_NORMAL)
	_earth.set_shader_parameter("earth_arm", EARTH_ARM)
	var sheet := PlaneMesh.new()
	sheet.size = opening + Vector2.ONE * 0.04
	sheet.subdivide_width = 26
	sheet.subdivide_depth = 54
	sheet.material = _earth
	_fill = MeshInstance3D.new()
	_fill.mesh = sheet
	_fill.position.y = -depth - 0.005
	_fill.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	add_child(_fill)
	for i in 128:
		_mounds.append(Vector4.ZERO)
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.mesh = _clod()
	crowd.instance_count = 128
	crowd.visible_instance_count = 0
	_clods = MultiMeshInstance3D.new()
	_clods.multimesh = crowd
	_clods.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	add_child(_clods)
	var pile := MultiMesh.new()
	pile.transform_format = MultiMesh.TRANSFORM_3D
	pile.mesh = crowd.mesh
	pile.instance_count = 46
	var lumps: Array[Transform3D] = []
	for i in 46:
		var around := Vector2.from_angle(_dice.randf() * TAU) * sqrt(_dice.randf())
		var size := _dice.randf_range(0.07, 0.17)
		var at := Vector3(around.x * 0.55, 0.20 * (1.0 - around.length_squared()), opening.y * 0.5 + 0.34 + around.y * 0.22)
		lumps.append(Transform3D(Basis(Vector3(_dice.randfn(), 1.0, _dice.randfn()).normalized(), _dice.randf() * TAU).scaled(Vector3.ONE * size), at))
	# The lowest first: what it takes away is the top of the pile.
	lumps.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.y < b.origin.y)
	for i in lumps.size():
		pile.set_instance_transform(i, lumps[i])
	_heap = MultiMeshInstance3D.new()
	_heap.multimesh = pile
	_heap.hide()
	add_child(_heap)
	_dust = CPUParticles3D.new()
	_dust.mesh = crowd.mesh
	_dust.amount = 220
	_dust.lifetime = 0.75
	_dust.explosiveness = 0.75
	_dust.one_shot = true
	_dust.emitting = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = 0.22
	_dust.direction = Vector3(0.0, 0.35, -1.0)
	_dust.spread = 32.0
	_dust.initial_velocity_min = 0.6
	_dust.initial_velocity_max = 2.4
	_dust.scale_amount_min = 0.003
	_dust.scale_amount_max = 0.016
	_dust.gravity = Vector3.DOWN * 9.8
	add_child(_dust)


func _give_earth(material: ShaderMaterial) -> void:
	material.set_shader_parameter("earth", EARTH)
	material.set_shader_parameter("earth_height", EARTH_HEIGHT)


## A lump of wet, torn earth.
func _clod() -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 8
	var noise := FastNoiseLite.new()
	noise.frequency = 0.85
	noise.fractal_octaves = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := ball.get_mesh_arrays()
	for index: int in parts[Mesh.ARRAY_INDEX]:
		var point: Vector3 = parts[Mesh.ARRAY_VERTEX][index]
		tool.add_vertex(point * (0.85 + 0.75 * noise.get_noise_3dv(point)) * Vector3(1.0, 0.72, 0.86))
	tool.index()
	tool.generate_normals()
	var skin := StandardMaterial3D.new()
	skin.albedo_texture = EARTH
	skin.albedo_color = Color(1.06, 1.16, 1.41)  # the walls of the grave (soil.tres), a little darker and wetter
	skin.normal_enabled = true
	skin.normal_texture = EARTH_NORMAL
	skin.normal_scale = 1.4
	skin.uv1_triplanar = true
	skin.uv1_scale = Vector3.ONE * 0.35
	skin.metallic_specular = 0.3
	tool.set_material(skin)
	return tool.commit()


## How high the earth has risen over the floor there. The same sum as in grave_earth.gdshader, without its lumps.
func height(at: Vector3) -> float:
	var total := 0.0
	for i in _landed:
		var mound := _mounds[i]
		var x := at.x - mound.x
		var z := at.z - mound.y
		total += mound.z * exp(-(x * x + z * z) / (mound.w * mound.w))
	return total


func _dig(time: float) -> void:
	var begins := FIRST_DIG + (_thrown + RELEASE) * DIG / DIG_SPEED
	if time < begins or begins > LAST_DIG or _flights.size() + CLODS > 128:
		return
	_thrown += 1
	# Every armful leaves the pile smaller, down to a few crumbs.
	var throws := ceilf((LAST_DIG - FIRST_DIG) * DIG_SPEED / DIG - RELEASE)
	_heap.multimesh.visible_instance_count = int(lerpf(46.0, 5.0, minf(_thrown / throws, 1.0)))
	_heap.position.y = -0.06 * _thrown / throws
	if _dug_earth:
		_dug_earth.scale = Vector3(0.85, 0.3, 0.9).lerp(Vector3.ONE, 1.0 - _thrown / throws)
	var progress := clampf((time - FIRST_DIG) / (LAST_DIG - FIRST_DIG), 0.0, 1.0)
	var hands := Vector3(0.0, 0.64, opening.y * 0.5 - 0.08)
	for i in CLODS:
		# the legs first, the face last
		var middle := lerpf(0.45, -0.55, progress)
		var to := Vector3((fposmod(_flights.size() * 0.618, 1.0) - 0.5) * 0.9 * opening.x, 0.0, clampf(middle + _dice.randf_range(-0.85, 0.85), -opening.y * 0.46, opening.y * 0.46))
		var from := hands + Vector3(_dice.randf_range(-0.28, 0.28), _dice.randf_range(-0.10, 0.12), _dice.randf_range(-0.06, 0.10))
		var size := 0.045 + 0.10 * pow(_dice.randf(), 1.6)
		_flights.append([time + _dice.randf_range(0.0, 0.10), from, to, size, Vector3(_dice.randfn(), _dice.randfn(), _dice.randfn() + 0.01).normalized()])
	_sound(SCOOP, -7.0, _dice.randf_range(0.9, 1.1))
	_puff(hands)


func _fly(time: float) -> void:
	if not _clods:
		return
	var crowd := _clods.multimesh
	crowd.visible_instance_count = _flights.size()
	for i in _flights.size():
		var flight: Array = _flights[i]
		var share := clampf((time - flight[0]) / FLIGHT, 0.0, 1.0)
		var from: Vector3 = flight[1]
		var to: Vector3 = flight[2]
		var size: float = flight[3]
		if i < _landed:
			# One that lies right on their eyes would only show its inside.
			if _camera and crowd.get_instance_transform(i).origin.distance_to(_camera.position) < 0.7:
				crowd.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), to))
			continue
		to.y = height(to) - depth + size * 0.25
		var at := from.lerp(to, share)
		at.y = lerpf(from.y, to.y, share * share) + 0.22 * share * (1.0 - share) * 4.0 * 0.5
		var turned := Basis(flight[4], share * 7.0 + i).scaled(Vector3.ONE * size)
		crowd.set_instance_transform(i, Transform3D(turned, at))
	# They land in the order they were thrown, so the mounds can be counted.
	while _landed < _flights.size() and time >= _flights[_landed][0] + FLIGHT:
		var flight: Array = _flights[_landed]
		var spread: float = 0.30 + flight[3] * 1.2
		_mounds[_landed] = Vector4(flight[2].x, flight[2].z, 0.014 + flight[3] * 0.27, spread)
		_landed += 1
		_earth.set_shader_parameter("mounds", _mounds)
		_earth.set_shader_parameter("landed", _landed)
		if _landed % CLODS == 3:
			_sound(THUDS[_dice.randi() % 3], -1.0, _dice.randf_range(0.8, 1.05))
			if _mine and _shot >= 0 and SHOTS[_shot][1] == "eyes":
				Controller.rumble(0.5, 0.7, 0.18)


func _puff(at: Vector3) -> void:
	_dust.position = at
	_dust.restart()


# ---------- what the victim sees ----------
func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2  # under the try again screen
	add_child(layer)
	_lens = ShaderMaterial.new()
	_lens.shader = LensShader
	_give_earth(_lens)
	for color: Color in [Color.WHITE, Color.BLACK]:
		var rect := ColorRect.new()
		rect.color = color
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(rect)
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if color == Color.WHITE:
			rect.material = _lens
		else:
			_black = rect
	_black.color.a = 0.0


func _film(time: float, delta: float) -> void:
	if not _camera:
		return
	if _shot + 1 < SHOTS.size() and time >= SHOTS[_shot + 1][0]:
		_shot += 1
		_limp.avatar.set_first_person(SHOTS[_shot][1] == "eyes")
		if _shot == 2:
			_breathe()
	var since: float = time - SHOTS[_shot][0]
	var shake := Vector3(sin(time * 1.7) + 0.5 * sin(time * 4.1), cos(time * 1.3) + 0.5 * sin(time * 3.7), 0.0) * 0.006
	var edge := opening.y * 0.5
	var cover := 0.0
	match SHOTS[_shot][1]:
		"edge":
			# from beside the headstone, low over the empty grave
			_look(Vector3(-0.50 - 0.05 * since, 0.85, -edge - 0.35), Vector3(0.05, 0.80 - 1.45 * smoothstep(0.80, 1.30, since), edge + 0.35 - 0.95 * smoothstep(0.80, 1.35, since)) + shake, 58.0)
		"above":
			_look(Vector3(-0.35, 1.75 - 0.10 * since, edge * 0.85), Vector3(0.0, -depth, -0.15) + shake, 58.0)
		"eyes":
			# their own eyes, on their back in the hole
			var head := _limp.joint(&"head")
			var eye := Vector3(head.x * 0.6, 0.30 - depth, clampf(head.z, -edge + 0.35, edge - 0.35))
			var landed_on := exp(-fposmod((time - FIRST_DIG) * DIG_SPEED - RELEASE * DIG - FLIGHT * DIG_SPEED, DIG) * 5.0)
			eye += Vector3(sin(time * 31.0), cos(time * 27.0), 0.0) * 0.012 * landed_on
			_look(eye, Vector3(0.05 * sin(time * 0.9), 0.55, edge + 0.4) + shake * 3.0, 54.0, Vector3(0.10 * sin(time * 0.7), 1.0, 0.0))
			cover = 0.05 * floorf(maxf(0.0, since)) * 1.4 if _shot == 2 else lerpf(0.42, 1.0, smoothstep(0.0, DARK_FROM + 0.9 - SHOTS[4][0], since))
		"side":
			_look(Vector3(-0.75 + 0.05 * since, 1.15 - 0.06 * since, -edge + 0.05), Vector3(0.05, -0.62, 0.55) + shake, 62.0)
	_lens.set_shader_parameter("cover", move_toward(float(_lens.get_shader_parameter("cover") if _lens.get_shader_parameter("cover") != null else 0.0), cover, delta * 2.5) if cover > 0.0 else 0.0)
	_black.color.a = smoothstep(DARK_FROM, DARK_FROM + 1.0, time)
	if _voice:
		_voice.volume_db = lerpf(-6.0, -40.0, smoothstep(9.0, 14.2, time))


func _look(from: Vector3, at: Vector3, fov: float, up := Vector3.UP) -> void:
	_camera.position = from
	_camera.basis = Basis.looking_at(at - from, up)
	_camera.fov = fov


# The caught player swallows every key, so this has to hear them first.
func _input(event: InputEvent) -> void:
	# Friends online are still watching it, so only a solo game can jump ahead.
	if _mine and elapsed > SKIP_AFTER and not Party.in_game() and event.is_action_pressed(&"ui_accept") and is_processing():
		get_viewport().set_input_as_handled()
		_black.color.a = 1.0
		set_process(false)
		finished.emit()


# ---------- sounds ----------
## Close and loud for the victim, out in the world for everyone else.
func _sound(clip: AudioStream, volume: float, pitch := 1.0, after := 0.0) -> void:
	if after > 0.0:
		await get_tree().create_timer(after, false).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if not _mine:
		get_tree().call_group("world_audio", "play_at", clip, global_position + Vector3.UP, &"Voice/Monster", volume, 40.0, pitch)
		return
	var source := AudioStreamPlayer.new()
	source.stream = clip
	source.volume_db = volume
	source.pitch_scale = pitch
	source.bus = &"Voice/Monster"
	add_child(source)
	source.finished.connect(source.queue_free)
	source.play()


## Their own breath, which the earth slowly stops.
func _breathe() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.stream = preload("res://SFX/BabaRogaSFX/breathing.mp3")
	_voice.bus = &"SFX"
	_voice.pitch_scale = 1.35
	add_child(_voice)
	_voice.finished.connect(_voice.play)
	_voice.play()
