extends Node3D
## The end of Baba Roga's chapter: she stirs her pot, seen from above and then from the crate where
## the photo was taken. She turns to the crate, the camera closes in on her eyes, and it fades to
## black. Movement and cameras are keyed in Blender by tools/blender/last_look_cutscene.py.

signal finished

const STAGE := preload("res://Models/BabaRoga/BabaRoga_LastLook.glb")
const WITCH := preload("res://Models/BabaRoga/BabaRoga_RefMatch.glb")
const Appearance := preload("res://Models/BabaRoga/baba_roga_appearance.gd")
const Curtain := preload("res://UI/chapter_curtain.gd")
const Cauldron := preload("res://Models/BabaRoga/cauldron.gd")
const Tones := preload("res://SFX/ambience_tones.gd")
const SHUTTER := preload("res://SFX/BabaRogaSFX/camcorder_shutter.wav")

const FPS := 24.0
const CUT_TO_CRATE := 126.0 / FPS
const PHOTO := 184.0 / FPS
const FADE_OUT := 312.0 / FPS
const BLACK := 340.0 / FPS
const LENGTH := 354.0 / FPS
const FADE_IN := 0.9
const SKIP_AFTER := 0.8
const PALM_OFFSET := Vector3(0.0, 0.067, 0.0)
const LID_AJAR := -0.27

var elapsed := 0.0
var _level: Node3D
var _cauldron: Cauldron
var _animation: AnimationPlayer
var _skeleton: Skeleton3D
var _right_hand := -1
var _ladle_tip: Node3D
var _lens: Node3D
var _above: Camera3D
var _crate: Camera3D
var _curtain: Curtain
var _flash: ColorRect
var _cues: Array = []
var _hidden: Array[Node] = []
var _lid: Node3D
var _view_before: Camera3D
var _done := false


## Plays over `level` with the game paused. The curtain stays closed afterwards and opens by itself
## on the next scene.
func play(level: Node3D) -> void:
	_level = level
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var basement := level.get_node(^"BabaRogasHouse/Basement")
	_cauldron = basement.get_node(^"Cauldron")
	level.add_child(self)
	_view_before = get_viewport().get_camera_3d()
	global_transform = _cauldron.global_transform.orthonormalized()
	get_tree().paused = true
	_cauldron.process_mode = Node.PROCESS_MODE_ALWAYS
	Subtitles.clear()
	_clear_view()
	_lid = basement.get_node(^"PhotoCrate/Covers/Hinge")
	_lid.rotation.x = LID_AJAR
	_build_stage()
	_build_overlay()
	_sound(Tones.stream(&"cellar"), -6.0)
	_sound(Tones.stream(&"drone"), -17.0)
	_cues = [
		[CUT_TO_CRATE, _show_crate],
		[PHOTO, _take_photo],
		[204.0 / FPS, _sound.bind(Tones.stream(&"crack"), -15.0, 0.7)],
		[212.0 / FPS, _sound.bind(Tones.stream(&"rasp"), -11.0, 0.72)],
		[221.0 / FPS, _sound.bind(Tones.stream(&"crack"), -18.0, 0.8)],
	]
	for beat in [236, 257, 276, 293, 308, 321]:
		_cues.append([beat / FPS, _sound.bind(Tones.stream(&"heartbeat"), lerpf(-12.0, 0.0, inverse_lerp(236.0, 321.0, beat)))])
	_above.make_current()


## Hands the level back when the next chapter could not be opened.
func cancel() -> void:
	for node in _hidden:
		if is_instance_valid(node):
			node.show()
	_cauldron.stop_stirring()
	_cauldron.process_mode = Node.PROCESS_MODE_INHERIT
	_lid.rotation.x = 0.0
	if is_instance_valid(_view_before):
		_view_before.make_current()
	get_tree().paused = false
	_curtain.open()
	queue_free()


## The level's own Baba Roga, the players and everything drawn over the picture.
func _clear_view() -> void:
	var clutter := _level.find_children("*", "CanvasLayer", true, false)
	clutter.append_array(get_tree().get_nodes_in_group(&"player"))
	clutter.append(_level.get_node(^"BabaRogasHouse/BabaRoga/Model"))
	for node in clutter:
		if node.visible:
			node.hide()
			_hidden.append(node)


func _build_stage() -> void:
	var stage := STAGE.instantiate()
	# The real model takes the bare skeleton's place under the same name, so its tracks still fit.
	var bare := stage.get_node(^"BabaRogaRoot") as Node3D
	var witch := WITCH.instantiate() as Node3D
	witch.transform = bare.transform
	stage.remove_child(bare)
	bare.free()
	witch.name = "BabaRogaRoot"
	stage.add_child(witch)
	# Both hands are busy with the pot.
	witch.find_child("BabaRoga_Staff*", true, false).hide()
	add_child(stage)
	var appearance := Appearance.new()
	add_child(appearance)
	appearance.configure(witch)
	appearance.update_lighting(0.0, true)
	_skeleton = witch.find_children("*", "Skeleton3D", true, false)[0]
	_right_hand = _skeleton.find_bone("Hand_R")
	_ladle_tip = stage.get_node(^"LadleTip")
	_lens = stage.get_node(^"Lens")
	_above = stage.find_child("Cam_Above", true, false)
	_crate = stage.find_child("Cam_Crate", true, false)
	# The fire is so close to the spoon that the house's glow would make it look red hot.
	var air: Environment = _level.indoor_environment.duplicate()
	air.glow_enabled = false
	for camera: Camera3D in [_above, _crate]:
		camera.environment = air
	var animation := stage.get_node(^"AnimationPlayer") as AnimationPlayer
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.play(animation.get_animation_list()[0])
	animation.advance(0.0)
	_animation = animation
	# Firelight from the hearth only reaches her from below, so her face needs a little of its own.
	_lamp(Vector3(1.5, 2.25, -1.75), Color(1.0, 0.66, 0.38), 1.5, 3.4)
	_lamp(Vector3(-0.9, 2.5, 0.5), Color(0.62, 0.76, 1.0), 0.75, 3.6)


func _lamp(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.shadow_enabled = true
	lamp.shadow_caster_mask &= ~Cauldron.WOODS_LAYER
	lamp.position = at
	add_child(lamp)


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.97, 0.90, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain = Curtain.new()
	get_tree().root.add_child(_curtain)
	_curtain.closed = 1.0


func _process(delta: float) -> void:
	if _done:
		return
	elapsed += delta
	_animation.advance(delta)
	while not _cues.is_empty() and elapsed >= _cues[0][0]:
		_cues.pop_front()[1].call()
	_crate.fov = _lens.position.x * 10.0
	_flash.color.a = move_toward(_flash.color.a, 0.0, delta * 2.8)
	_curtain.closed = maxf(1.0 - smoothstep(0.0, FADE_IN, elapsed), smoothstep(FADE_OUT, BLACK, elapsed))
	var palm := _skeleton.to_global(_skeleton.get_bone_global_pose(_right_hand) * PALM_OFFSET)
	_cauldron.stir(palm, _ladle_tip.global_position)
	if elapsed >= LENGTH:
		_finish()


func _input(event: InputEvent) -> void:
	# Nothing behind the cutscene may react, the pause menu included.
	get_viewport().set_input_as_handled()
	# Friends online are still watching, so only a solo game can jump ahead.
	if elapsed > SKIP_AFTER and not Party.in_game() and event.is_action_pressed(&"ui_accept"):
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_curtain.closed = 1.0
	finished.emit()


func _show_crate() -> void:
	_crate.make_current()


func _take_photo() -> void:
	_flash.color.a = 0.6
	_sound(SHUTTER, -4.0)


func _sound(clip: AudioStream, volume: float, pitch := 1.0) -> void:
	var source := AudioStreamPlayer.new()
	source.stream = clip
	source.volume_db = volume
	source.pitch_scale = pitch
	source.bus = &"SFX"
	add_child(source)
	source.finished.connect(source.queue_free)
	source.play()
