extends Node
## What his scream looks like. Rings of pressure leave his mouth and open towards whoever he screams at, the
## air in front of the mouth is wound into a whirlpool, and the view of someone who stands close blurs and
## shakes. Everything follows the sound itself (ScreamSound), so it is right for the leader, for co-op guests
## and in the final ritual alike.
## The shake moves the view and never rolls it, hits hard and dies away quickly: a long or rolling shake makes
## people sick. "Camera shake" and "Scream blur and rings" in the accessibility settings turn it off.

const RING := preload("res://Models/Drekavac/drekavac_scream_ring.gdshader")
const WHIRL := preload("res://Models/Drekavac/drekavac_scream_whirl.gdshader")
const VIEW := preload("res://Models/Drekavac/drekavac_scream_view.gdshader")

const RINGS := 11
const RING_SPEED := 10.5              # metres a second
const RING_LIFE := 1.15
const RING_START := 0.16              # radius at the lips
const RING_GROWTH := 1.9              # metres of radius a second
const FELT_NEAR := 6.0                # up to here at full strength
const FELT_FAR := 26.0
const SHAKE := 0.016                  # heights of the picture it is thrown at the height of it (0.01 is 11 px at 1080p)
## Tune here: 0 is nothing, 1 as made.
const BLUR_AMOUNT := 1.0
const RING_AMOUNT := 1.0
const FIRST_PEAK := 0.74              # seconds into the sound: he opens up
const SECOND_PEAK := 3.26
const FADES_FROM := 4.5
const FADES_TO := 6.2

var creature: CharacterBody3D
## For tests: how much of it the viewer feels just now, 0..1.
var felt := 0.0
var thrown := Vector2.ZERO
var _voice: AudioStreamPlayer3D
var _skeleton: Skeleton3D
var _jaw := -1
var _mouth := Vector3.ZERO
var _rings: Array[MeshInstance3D] = []
var _flight: Array[Dictionary] = []
var _next_ring := 0.0
var _whirl: MeshInstance3D
var _whirl_strength := 0.0
var _layer: CanvasLayer
var _screen: ShaderMaterial
var _clock := 0.0
var _noise := FastNoiseLite.new()
var _shaking := 0.0


func _ready() -> void:
	_voice = creature.get_node("ScreamSound")
	_skeleton = creature.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton:
		_jaw = _skeleton.find_bone("Jaw")
		_skeleton.skeleton_updated.connect(_keep_mouth)
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var card := QuadMesh.new()
	card.size = Vector2(2.0, 2.0)
	for index in RINGS:
		var ring := _card(card, RING)
		(ring.material_override as ShaderMaterial).set_shader_parameter(&"seed", index * 2.4)
		_rings.append(ring)
		_flight.append({age = -1.0})
	_whirl = _card(card, WHIRL)
	_layer = CanvasLayer.new()
	_layer.layer = 2          # over the world and the other effects, under the HUD
	_layer.visible = false
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_layer.add_child(copy)
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen = ShaderMaterial.new()
	_screen.shader = VIEW
	sheet.material = _screen
	_layer.add_child(sheet)
	add_child(_layer)


func _card(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var card := MeshInstance3D.new()
	card.mesh = mesh
	card.top_level = true
	card.visible = false
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	card.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	card.material_override = material
	creature.add_child(card)
	return card


func _keep_mouth() -> void:
	if _jaw >= 0 and creature.is_inside_tree():
		# Between the lips: from the hinge of the jaw towards its tip.
		var forward := -creature.global_basis.z.normalized()
		_mouth = _skeleton.get_global_transform_interpolated() * _skeleton.get_bone_global_pose(_jaw).origin + forward * 0.20


## How hard he screams at this moment of the sound, 0..1.
static func force(at: float) -> float:
	if at < FIRST_PEAK - 0.16 or at > FADES_TO:
		return 0.0
	var opening := smoothstep(FIRST_PEAK - 0.16, FIRST_PEAK + 0.06, at)
	var held := 0.52 + 0.48 * exp(-maxf(0.0, at - FIRST_PEAK) * 1.3) + 0.36 * exp(-pow((at - SECOND_PEAK) * 2.4, 2.0))
	return opening * minf(held, 1.0) * (1.0 - smoothstep(FADES_FROM, FADES_TO, at))


func _process(delta: float) -> void:
	var at := _voice.get_playback_position() if _voice.playing else INF
	var now := force(at) if creature.visible and at < INF else 0.0
	_clock = fmod(_clock + delta, 600.0)
	var camera := creature.get_viewport().get_camera_3d()
	var wanted: bool = _allowed(&"scream_effect")
	_send_rings(now if wanted else 0.0, camera, delta)
	_wind_whirl(now if wanted else 0.0, camera, delta)
	_strike_view(now, camera, wanted, at, delta)


func _allowed(setting: StringName) -> bool:
	var player := creature.get("player") as Node
	return not is_instance_valid(player) or bool(player.get_meta(setting, true))


# ---------------------------------------------------------------- rings
func _send_rings(now: float, camera: Camera3D, delta: float) -> void:
	_next_ring -= delta
	if now > 0.05 and _next_ring <= 0.0 and camera:
		_next_ring = lerpf(0.30, 0.13, now)
		for index in RINGS:
			if _flight[index].age < 0.0:
				var ahead := -creature.global_basis.z.normalized()
				var to_viewer := (camera.global_position - _mouth).normalized()
				# He throws it at them, as far as his neck turns.
				if ahead.dot(to_viewer) > 0.0:
					ahead = ahead.lerp(to_viewer, 0.75).normalized()
				ahead = (ahead + Vector3(randf_range(-0.05, 0.05), randf_range(-0.03, 0.05), randf_range(-0.05, 0.05))).normalized()
				_flight[index] = {age = 0.0, from = _mouth, way = ahead, power = now, roll = randf() * TAU}
				break
	for index in RINGS:
		var flight := _flight[index]
		var ring := _rings[index]
		if flight.age < 0.0:
			continue
		flight.age += delta
		var part: float = flight.age / RING_LIFE
		if part >= 1.0:
			flight.age = -1.0
			ring.visible = false
			continue
		var radius: float = (RING_START + RING_GROWTH * flight.age) / 0.80
		var at: Vector3 = flight.from + flight.way * RING_SPEED * flight.age
		var side := Vector3.UP if absf(flight.way.y) < 0.95 else Vector3.RIGHT
		ring.global_transform = Transform3D(Basis.looking_at(flight.way, side).rotated(flight.way, flight.roll).scaled_local(Vector3(radius, radius, 1.0)), at)
		ring.visible = true
		var material := ring.material_override as ShaderMaterial
		material.set_shader_parameter(&"strength", flight.power * RING_AMOUNT * smoothstep(0.0, 0.08, part) * pow(1.0 - part, 1.2))
		material.set_shader_parameter(&"width", lerpf(0.20, 0.10, part))
		material.set_shader_parameter(&"age", flight.age)


# ---------------------------------------------------------------- the whirlpool at his mouth
func _wind_whirl(now: float, camera: Camera3D, delta: float) -> void:
	_whirl_strength = move_toward(_whirl_strength, now * RING_AMOUNT, delta * (6.0 if now > _whirl_strength else 2.5))
	_whirl.visible = _whirl_strength > 0.01 and camera != null
	if not _whirl.visible:
		return
	var to_viewer := (camera.global_position - _mouth)
	if to_viewer.length() < 0.2:
		_whirl.visible = false
		return
	var size := 0.42 + 0.34 * _whirl_strength + 0.03 * sin(_clock * 17.0)
	_whirl.global_transform = Transform3D(camera.global_basis.orthonormalized().scaled_local(Vector3(size, size, 1.0)), _mouth + to_viewer.normalized() * minf(0.28, to_viewer.length() * 0.3))
	var material := _whirl.material_override as ShaderMaterial
	material.set_shader_parameter(&"strength", _whirl_strength)
	material.set_shader_parameter(&"spin", _clock * 13.0)


# ---------------------------------------------------------------- the eyes of whoever stands in it
func _strike_view(now: float, camera: Camera3D, wanted: bool, at: float, delta: float) -> void:
	var reach := 0.0
	var player := creature.get("player") as Node
	# Only the player's own eyes: not the camera of a cutscene, not the preview.
	if camera and is_instance_valid(player) and camera.get_parent() and _is_players(camera):
		reach = 1.0 - smoothstep(FELT_NEAR, FELT_FAR, camera.global_position.distance_to(_mouth))
	var target := now * reach
	# It comes with the sound and leaves the eyes a little later than the ears.
	felt = move_toward(felt, target, delta * (9.0 if target > felt else 0.75))
	# Hard when it lands, then only a tremble under it. The picture is moved, not the camera: the same at every
	# distance, and nothing of the player is left crooked when he is gone.
	var throw := 0.0
	if target > 0.0 and _shake_allowed(camera):
		var blow := exp(-maxf(0.0, at - FIRST_PEAK) * 2.6) + 0.55 * exp(-pow((at - SECOND_PEAK) * 3.0, 2.0)) + 0.16
		throw = SHAKE * target * minf(blow, 1.0)
	_shaking = move_toward(_shaking, throw, delta * SHAKE * (12.0 if throw > _shaking else 3.0))
	_layer.visible = (felt > 0.004 and wanted) or _shaking > 0.0001
	if _layer.visible:
		_screen.set_shader_parameter(&"power", felt * BLUR_AMOUNT if wanted else 0.0)
		_screen.set_shader_parameter(&"clock", _clock)
		_screen.set_shader_parameter(&"mouth", _on_screen(camera) if camera else Vector2(0.5, 0.5))
		thrown = (Vector2(_noise.get_noise_2d(_clock * 11.0, 3.0), _noise.get_noise_2d(_clock * 11.0, 71.0)) * 1.5).limit_length(1.0) * _shaking
		_screen.set_shader_parameter(&"thrown", thrown)
		_screen.set_shader_parameter(&"margin", _shaking)
	else:
		thrown = Vector2.ZERO


func _is_players(camera: Camera3D) -> bool:
	for player in creature.get_tree().get_nodes_in_group(&"player"):
		if player.is_ancestor_of(camera) or player.get("camera") == camera:
			return true
	return false


func _shake_allowed(camera: Camera3D) -> bool:
	if not camera:
		return false
	for player in creature.get_tree().get_nodes_in_group(&"player"):
		if player.is_ancestor_of(camera) or player.get("camera") == camera:
			return bool(player.get_meta(&"camera_shake", true))
	return false


## Where his mouth is in the picture. Behind them it comes from the edge on his side.
func _on_screen(camera: Camera3D) -> Vector2:
	var local := camera.global_transform.affine_inverse() * _mouth
	var size := camera.get_viewport().get_visible_rect().size
	if local.z < -0.1:
		return (camera.unproject_position(_mouth) / size).clamp(Vector2(-0.4, -0.4), Vector2(1.4, 1.4))
	return Vector2(1.25 if local.x > 0.0 else -0.25, 0.5)
