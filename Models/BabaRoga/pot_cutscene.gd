extends Node3D
## The struggle timer ran out: hidden basement cameras watch Baba Roga tear the player apart and
## throw every piece in the pot. Movement, cameras and the player's body in pieces come from Blender
## (tools/blender/pot_cutscene.py). Her meshes are the ones the game already uses.

signal skipped

const Player := preload("res://character_body_3d.gd")
const STAGE := preload("res://Models/BabaRoga/BabaRoga_PotDeath.glb")
const WITCH := preload("res://Models/BabaRoga/BabaRoga_RefMatch.glb")
const Gore := preload("res://Models/BabaRoga/pot_gore.gd")
const Appearance := preload("res://Models/BabaRoga/baba_roga_appearance.gd")
const TapeShader := preload("res://Models/BabaRoga/hidden_camera.gdshader")
const Cauldron := preload("res://Models/BabaRoga/cauldron.gd")
const Tones := preload("res://SFX/ambience_tones.gd")
const CACKLE := preload("res://SFX/BabaRogaSFX/baba_roga_cackle.mp3")
const VOICE := preload("res://SFX/BabaRogaSFX/PotCutscene/victim_voice.wav")
const RIPS := [preload("res://SFX/BabaRogaSFX/PotCutscene/limb_rip_1.wav"), preload("res://SFX/BabaRogaSFX/PotCutscene/limb_rip_2.wav")]
const SQUELCH := preload("res://SFX/BabaRogaSFX/PotCutscene/squelch.wav")
const SPURT := preload("res://SFX/BabaRogaSFX/PotCutscene/blood_spurt.wav")
const WITCH_SCALE := 1.45

const FPS := 24.0
const CUT_TO_BLACK := 364.0 / FPS
const LENGTH := 372.0 / FPS
const SKIP_AFTER := 0.8
## [start time, camera, label]
const SHOTS := [
	[0.0, "Cam_Corner", "CAM 1   BASEMENT"],
	[46.0 / FPS, "Cam_Front", "CAM 2   WALL"],
	[94.0 / FPS, "Cam_Beam", "CAM 3   BEAM"],
	[134.0 / FPS, "Cam_Floor", "CAM 4   FLOOR"],
	[176.0 / FPS, "Cam_Front", "CAM 2   WALL"],
	[216.0 / FPS, "Cam_Hook", "CAM 5   HOOK"],
	[276.0 / FPS, "Cam_Shelf", "CAM 6   SHELF"],
	[308.0 / FPS, "Cam_Ceiling", "CAM 7   CEILING"],
]
## When a piece hits the stew: both legs, both arms, the head, and what is left of him.
const SPLASHES := [97, 138, 181, 218, 281, 301]
## The joint gives this far into the ripping sound.
const RIP_LEAD := 0.42
const STEW_SURFACE := 1.24

var player: Player
var cauldron: Node3D
var witch_model: Node3D
var gore: Gore
var cameras: Array[Camera3D] = []
var elapsed := 0.0
var shot := -1
var static_left := 0.0
var _cues: Array = []
var _tape: ShaderMaterial
var _label: Label
var _clock: Label
var _record: Label
var _black: ColorRect
var _lens_blood := 0.0
var _clock_start := 0
var _hidden_layers: Array[CanvasLayer] = []


## `real_witch` is the one in the level. Her model is hidden here so there is only one of her in shot.
func play(for_player: Player, at_cauldron: Node3D, real_witch: Node3D) -> void:
	player = for_player
	cauldron = at_cauldron
	witch_model = real_witch.get_node("Model")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = cauldron.global_transform.orthonormalized()
	_build_stage()
	_build_overlay()
	witch_model.hide()
	player.hide()
	for layer: CanvasLayer in player.find_children("*", "CanvasLayer", false, false):
		if layer.visible and layer.name != &"SettingsMenu":
			layer.hide()
			_hidden_layers.append(layer)
	_clock_start = int(Time.get_time_dict_from_system()["hour"]) * 3600 + int(Time.get_time_dict_from_system()["minute"]) * 60
	get_tree().call_group("world_audio", "bite_silence")
	Subtitles.clear()
	# The cackle from when she caught him would drown out the start.
	real_witch.scream_sound.stop()
	_loop(&"boil", -13.0)
	_cues = [
		[0.0, _gore_sound.bind(VOICE, -7.0)],
		[0.15, _sound.bind(Tones.stream(&"rasp"), -12.0)],
		[54.0 / FPS, _sound.bind(Tones.stream(&"rasp"), -8.0, 0.8)],
		[230.0 / FPS, _sound.bind(Tones.stream(&"rasp"), -6.0, 0.7)],
		[254.0 / FPS, _gore_sound.bind(SQUELCH, -11.0, 0.8)],
		[330.0 / FPS, _gore_sound.bind(CACKLE, -7.0)],
	]
	for i in Gore.TEARS.size():
		var at: float = Gore.TEARS[i][2] / FPS
		_cues.append([at - RIP_LEAD, _gore_sound.bind(RIPS[i % 2], -5.0)])
		if i < 4:
			_cues.append([at, _scream.bind(1.0 + 0.05 * i)])
		_cues.append([at + 0.05, _gore_sound.bind(SPURT, -11.0, 1.0 + 0.04 * i)])
		_cues.append([at + 0.22, _gore_sound.bind(SQUELCH, -11.0, 0.9 + 0.07 * i)])
	for i in SPLASHES.size():
		_cues.append([SPLASHES[i] / FPS, _splash.bind(1.0 if i == 5 else 0.55)])
	_cues.sort_custom(func(a, b): return a[0] < b[0])
	_show_shot(0)


## Gives the screen back to the player, for the online game carrying on after this death.
func stop() -> void:
	if is_instance_valid(witch_model):
		witch_model.show()
	if is_instance_valid(player):
		player.show()
		for layer in _hidden_layers:
			layer.show()
		player.camera.make_current()
	queue_free()


func _build_stage() -> void:
	var stage := STAGE.instantiate()
	var witch := _cast(stage, "BabaRogaRoot", WITCH)
	witch.scale = Vector3.ONE * WITCH_SCALE
	_drop_staff(stage, witch)
	for camera: Camera3D in stage.find_children("*", "Camera3D", true, false):
		cameras.append(camera)
	add_child(stage)
	var appearance := Appearance.new()
	add_child(appearance)
	appearance.configure(witch)
	gore = Gore.new()
	add_child(gore)
	gore.setup(stage, witch, STEW_SURFACE)
	var animation := stage.get_node("AnimationPlayer") as AnimationPlayer
	animation.play(animation.get_animation_list()[0])
	_lamp(Vector3(-2.1, 2.3, -1.9), Color(0.72, 0.84, 1.0), 4.4, 7.5, true)
	_lamp(Vector3(0.5, 2.2, 0.5), Color(1.0, 0.60, 0.30), 1.9, 3.8, false)


## The cellar is nearly black, so the cameras bring a little light of their own.
func _lamp(at: Vector3, color: Color, energy: float, reach: float, shadows: bool) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.shadow_enabled = shadows
	lamp.shadow_caster_mask &= ~Cauldron.WOODS_LAYER
	lamp.light_volumetric_fog_energy = 0.0
	lamp.position = at
	add_child(lamp)


## She needs both hands, so her staff lies on the boards beside her.
func _drop_staff(stage: Node, witch: Node3D) -> void:
	var held := witch.find_child("BabaRoga_Staff", true, false) as MeshInstance3D
	held.hide()
	var staff := MeshInstance3D.new()
	staff.mesh = held.mesh
	stage.add_child(staff)
	var middle := staff.get_aabb().get_center()
	var lying := Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * WITCH_SCALE)
	staff.transform = Transform3D(lying, Vector3(1.15, 0.06, -1.95) - lying * middle)


## Puts the real model where the bare skeleton stood, under the same name so its tracks still fit.
func _cast(stage: Node, role: String, model: PackedScene) -> Node3D:
	var bare := stage.get_node(role)
	stage.remove_child(bare)
	bare.free()
	var actor := model.instantiate() as Node3D
	actor.name = role
	stage.add_child(actor)
	return actor


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_tape = ShaderMaterial.new()
	_tape.shader = TapeShader
	var picture := _fill(layer, Color.WHITE)
	picture.material = _tape
	_label = _caption(layer, Control.PRESET_BOTTOM_LEFT)
	_clock = _caption(layer, Control.PRESET_BOTTOM_RIGHT)
	_record = _caption(layer, Control.PRESET_TOP_LEFT)
	_record.text = "● REC"
	_record.add_theme_color_override("font_color", Color(0.86, 0.16, 0.12, 0.9))
	_black = _fill(layer, Color.BLACK)
	_black.hide()


func _fill(layer: CanvasLayer, color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


func _caption(layer: CanvasLayer, corner: Control.LayoutPreset) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.84, 0.82))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	label.custom_minimum_size = Vector2(340, 34)
	if corner == Control.PRESET_BOTTOM_RIGHT:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(label)
	label.set_anchors_and_offsets_preset(corner, Control.PRESET_MODE_MINSIZE, 44)
	return label


func _process(delta: float) -> void:
	elapsed += delta
	if is_instance_valid(cauldron):
		cauldron.spoon.hide()
	while not _cues.is_empty() and elapsed >= _cues[0][0]:
		var cue: Array = _cues.pop_front()
		cue[1].call()
	if shot + 1 < SHOTS.size() and elapsed >= SHOTS[shot + 1][0]:
		_show_shot(shot + 1)
	var limb := gore.advance(elapsed, delta)
	if not limb.is_empty():
		_lens_blood = 1.0 if limb == "Head" else 0.55
		static_left = maxf(static_left, 0.07)
	static_left = maxf(0.0, static_left - delta)
	_tape.set_shader_parameter("blood", _lens_blood)
	var closing := smoothstep(CUT_TO_BLACK - 0.35, CUT_TO_BLACK, elapsed)
	_tape.set_shader_parameter("interference", maxf(static_left / 0.22, closing))
	_record.visible = fmod(elapsed, 1.0) < 0.6
	var seconds := _clock_start + int(elapsed)
	_clock.text = "%02d:%02d:%02d" % [seconds / 3600 % 24, seconds / 60 % 60, seconds % 60]
	if elapsed >= CUT_TO_BLACK and not _black.visible:
		_black.show()


# The caught player swallows every key, so this has to hear them first.
func _input(event: InputEvent) -> void:
	# Friends online would still be waiting on her, so only a solo game can jump ahead.
	if elapsed > SKIP_AFTER and not Party.in_game() and event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_black.show()
		skipped.emit()


func _show_shot(index: int) -> void:
	shot = index
	for camera in cameras:
		if camera.name == SHOTS[index][1]:
			camera.make_current()
	_label.text = SHOTS[index][2]
	static_left = 0.22
	_lens_blood = 0.0
	_tape.set_shader_parameter("drop_seed", float(index) * 7.3)
	_sound(Tones.stream(&"hiss"), -20.0, 1.4)


func _sound(clip: AudioStream, volume: float, pitch := 1.0) -> AudioStreamPlayer:
	# The camera's own microphone: the same loudness wherever the shot is taken from.
	var source := AudioStreamPlayer.new()
	source.stream = clip
	source.volume_db = volume
	source.pitch_scale = pitch
	source.bus = &"SFX"
	add_child(source)
	source.finished.connect(source.queue_free)
	source.play()
	return source


## Screams, her voice and the tearing follow the monster volume, so quiet effects don't mute them.
func _gore_sound(clip: AudioStream, volume: float, pitch := 1.0) -> void:
	_sound(clip, volume, pitch).bus = &"Voice/Monster"


func _loop(tone: StringName, volume: float) -> void:
	var source := _sound(Tones.stream(tone), volume)
	source.finished.disconnect(source.queue_free)
	source.finished.connect(source.play)


## The old capture scream, laid under his own voice at every tear.
func _scream(pitch: float) -> void:
	_gore_sound(player.capture_scream.stream, -16.0, pitch)


func _splash(strength: float) -> void:
	gore.stain_broth()
	if strength == 1.0:
		gore.stop_bleeding()
	_gore_sound(Tones.stream(&"splash"), linear_to_db(strength) - 9.0, lerpf(1.25, 0.9, strength))
	var drops := CPUParticles3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.022
	drop.height = 0.044
	drop.radial_segments = 8
	drop.rings = 4
	var broth := StandardMaterial3D.new()
	broth.albedo_color = Color(0.50, 0.31, 0.11).lerp(Gore.BLOOD, minf(1.0, 0.3 + 0.2 * gore.torn))
	broth.roughness = 0.2
	drop.material = broth
	drops.mesh = drop
	drops.amount = int(190 * strength)
	drops.lifetime = 0.95
	drops.one_shot = true
	drops.explosiveness = 0.92
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.30
	drops.direction = Vector3.UP
	drops.spread = 38.0
	drops.initial_velocity_min = 1.4 * strength
	drops.initial_velocity_max = 4.4 * sqrt(strength)
	drops.scale_amount_min = 0.35
	drops.scale_amount_max = 1.5
	drops.gravity = Vector3.DOWN * 9.8
	drops.position = Vector3(0.0, STEW_SURFACE, -0.1)
	add_child(drops)
	drops.emitting = true
