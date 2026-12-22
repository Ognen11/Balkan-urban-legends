extends Node3D
## The Serbian Dancing Lady throws the player off the hospital roof, shot from outside: up from
## the street, a close-up of her grin splitting open over a mouthful of teeth, side-on for the
## throw, then over her shoulder as he falls. Bones and cameras are keyed in Blender by
## tools/blender/roof_throw_cutscene.py; the meshes are the ones the game already uses.

signal skipped

const Player := preload("res://character_body_3d.gd")
const STAGE := preload("res://Models/SerbianDancingLady/LadyRoofThrow_Cutscene.glb")
const LADY := preload("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb")
const VICTIM := preload("res://Models/Player/Caretaker.glb")
const TEETH := preload("res://Models/SerbianDancingLady/LadyTeeth.glb")
const RoofGrin := preload("res://Models/SerbianDancingLady/roof_grin.gd")
const Tones := preload("res://SFX/ambience_tones.gd")
const STOMP := preload("res://SFX/Footsteps/stone.res")
const LAUGH := preload("res://SFX/SerbianDancingLadySFX/creepy_laugh_mirror.mp3")

const RELEASE := 4.86
const IMPACT := 7.73
const LENGTH := IMPACT + 0.65
const SKIP_AFTER := 0.8
## [start time, camera]
const SHOTS := [
	[0.0, "Cam_Street"],
	[1.5, "Cam_Face"],
	[4.1, "Cam_Side"],
	[5.3, "Cam_Edge"],
]
const BAR_HEIGHT := 0.12
## The game's throw origin floats 0.27 m over the roof deck, 1.6 m back from the parapet; the
## cutscene stands her on the deck at the parapet.
const STAGE_OFFSET := Vector3(0.0, -0.27, 0.9)

var player: Player
var lady: Node3D
var lady_visual: Node3D
var cameras: Array[Camera3D] = []
var elapsed := 0.0
var shot := -1
var _grin: Node3D
var _cues: Array = []
var _black: ColorRect
var _hidden_layers: Array[CanvasLayer] = []


## `real_lady` is the one in the level: her model is hidden so there is only one of her in shot.
## `origin` is city_level.roof_throw_origin(); she throws along `direction`.
func play(for_player: Player, real_lady: Node3D, origin: Vector3, direction: Vector3) -> void:
	player = for_player
	lady = real_lady
	lady_visual = real_lady.get_node_or_null(^"Visual")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var forward := direction.slide(Vector3.UP).normalized()
	global_transform = Transform3D(Basis(Vector3.UP.cross(forward).normalized(), Vector3.UP, forward),
		origin)
	global_position += global_basis * STAGE_OFFSET
	_build_stage()
	_build_overlay()
	if lady_visual:
		lady_visual.hide()
	player.hide()
	for layer: CanvasLayer in player.find_children("*", "CanvasLayer", false, false):
		if layer.visible and layer.name != &"SettingsMenu":
			layer.hide()
			_hidden_layers.append(layer)
	get_tree().call_group("world_audio", "bite_silence")
	Subtitles.clear()
	var scare: AudioStreamPlayer3D = real_lady.get_node_or_null(^"Jumpscare")
	_cues = [
		[0.02, _sound.bind(scare.stream if scare else Tones.stream(&"screech"), -4.0)],
		[0.10, _sound.bind(Tones.stream(&"wind"), -16.0)],
		[0.25, _scream.bind(-9.0)],
		[1.30, _sound.bind(Tones.stream(&"hiss"), -14.0, 0.7)],
		[2.25, _sound.bind(Tones.stream(&"rasp"), -6.0, 0.55)],
		[2.45, _sound.bind(LAUGH, -5.0, 0.85)],
		[2.95, _sound.bind(Tones.stream(&"crack"), -10.0, 0.8)],
		[3.05, _sound.bind(Tones.stream(&"screech"), -12.0, 0.6)],
		[4.45, _sound.bind(Tones.stream(&"rasp"), -9.0, 0.8)],
		[RELEASE, _sound.bind(STOMP, -1.0)],
		[RELEASE + 0.05, _scream.bind(-3.0)],
		[RELEASE + 0.1, _sound.bind(Tones.stream(&"wind"), -9.0, 1.3)],
		[IMPACT, _impact],
	]
	_show_shot(0)


## Gives the screen back, for a game that carries on after this death.
func stop() -> void:
	if is_instance_valid(lady_visual):
		lady_visual.show()
	if is_instance_valid(player):
		player.show()
		for layer in _hidden_layers:
			layer.show()
		player.camera.make_current()
	queue_free()


func is_finished() -> bool:
	return elapsed >= LENGTH


func _build_stage() -> void:
	var stage := STAGE.instantiate()
	var actor := _cast(stage, "LadyRoot", LADY)
	var victim := _cast(stage, "CaretakerRoot", VICTIM)
	for camera: Camera3D in stage.find_children("*", "Camera3D", true, false):
		camera.far = 160.0
		cameras.append(camera)
	add_child(stage)
	var skeleton := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_attach_teeth(skeleton)
	_grin = RoofGrin.new()
	_grin.configure(skeleton)
	_carry_light(victim.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	var animation := stage.get_node("AnimationPlayer") as AnimationPlayer
	animation.play(animation.get_animation_list()[0])
	# Night on the roof: a cold light on her face, a sick red one behind, a little on the facade.
	_lamp(Vector3(0.6, 2.4, 1.4), Color(0.70, 0.82, 1.0), 3.6, 7.0, true)
	_lamp(Vector3(-0.3, 2.2, -1.2), Color(1.0, 0.14, 0.10), 1.3, 2.6, false)
	_lamp(Vector3(0.0, -12.0, 6.0), Color(0.55, 0.65, 0.9), 2.0, 26.0, false)


## A faint light goes with him, so he can still be seen falling away into the dark street.
func _carry_light(skeleton: Skeleton3D) -> void:
	var holder := BoneAttachment3D.new()
	skeleton.add_child(holder)
	holder.bone_idx = skeleton.find_bone(&"root")
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.75, 0.82, 1.0)
	lamp.light_energy = 1.6
	lamp.omni_range = 3.0
	lamp.light_volumetric_fog_energy = 0.0
	lamp.position = Vector3(0.0, 0.4, 0.6)
	holder.add_child(lamp)


func _attach_teeth(skeleton: Skeleton3D) -> void:
	var teeth := TEETH.instantiate()
	for mesh: MeshInstance3D in teeth.find_children("*", "MeshInstance3D", true, false):
		var bone := skeleton.find_bone(&"Head" if String(mesh.name).contains("Upper") else &"Jaw")
		var holder := BoneAttachment3D.new()
		holder.name = "Teeth_" + skeleton.get_bone_name(bone)
		skeleton.add_child(holder)
		holder.bone_idx = bone
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		copy.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * mesh.transform
		holder.add_child(copy)
	teeth.free()


func _lamp(at: Vector3, color: Color, energy: float, reach: float, shadows: bool) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.shadow_enabled = shadows
	lamp.light_volumetric_fog_energy = 0.0
	lamp.position = at
	add_child(lamp)


## Puts the real model where the bare skeleton stood, under the same name so its tracks still fit.
func _cast(stage: Node, role: String, model: PackedScene) -> Node3D:
	var bare := stage.get_node(role)
	stage.remove_child(bare)
	bare.free()
	var actor := model.instantiate() as Node3D
	actor.name = role
	stage.add_child(actor)
	return actor


## Letterbox bars, and the black the fall ends in.
func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(bar)
		bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bar.set_anchor(SIDE_TOP, 0.0 if top else 1.0 - BAR_HEIGHT, true)
		bar.set_anchor(SIDE_BOTTOM, BAR_HEIGHT if top else 1.0, true)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.hide()


func _process(delta: float) -> void:
	elapsed += delta
	_grin.present(1.0)
	while not _cues.is_empty() and elapsed >= _cues[0][0]:
		var cue: Array = _cues.pop_front()
		cue[1].call()
	if shot + 1 < SHOTS.size() and elapsed >= SHOTS[shot + 1][0]:
		_show_shot(shot + 1)


# The caught player swallows every key, so this has to hear them first.
func _input(event: InputEvent) -> void:
	if elapsed > SKIP_AFTER and not Party.in_game() and event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_black.show()
		skipped.emit()


func _show_shot(index: int) -> void:
	shot = index
	for camera in cameras:
		if camera.name == SHOTS[index][1]:
			camera.make_current()


func _impact() -> void:
	_black.show()
	if is_instance_valid(player):
		player.capture_scream.stop()
	_sound(Tones.stream(&"crunch"), 0.0, 0.7)
	_sound(STOMP, 2.0, 0.6)


func _scream(volume: float) -> void:
	player.capture_scream.volume_db = volume
	player.capture_scream.play()


func _sound(clip: AudioStream, volume: float, pitch := 1.0) -> void:
	var source := AudioStreamPlayer.new()
	source.stream = clip
	source.volume_db = volume
	source.pitch_scale = pitch
	source.bus = &"SFX"
	add_child(source)
	source.finished.connect(source.queue_free)
	source.play()
