extends Node
## The start of the Dancing Lady chapter, seen through the player's own eyes: the phone buzzes, comes
## up and is opened, and the view closes in on a video from an unknown number. In it she dances, turns
## to whoever is filming and runs them down, and the video ends in static. The player cannot move
## until the phone is put away. Alone, Enter skips it.
## The video is made by tests/lady_phone_video_frames.gd and tools/video/lady_phone_video.py.

signal finished

const Player := preload("res://character_body_3d.gd")
const PhoneScreen := preload("res://Models/Phone/phone_screen.gd")
const PhoneVideo := preload("res://Models/Phone/phone_video.gd")
const VIDEO := preload("res://Models/Phone/Videos/dancing_lady.ogv")
const STATIC := preload("res://SFX/Phone/static.wav")
const VIDEO_LENGTH := 9.5
const SENDER := "Unknown number"
## A video that never starts must not hold the player for good.
const VIDEO_PATIENCE := 2.0
const SKIP_AFTER := 0.8

const BUZZ := 1.3
const TAKE_OUT := 2.2
const READ := 2.9
const REACH_FOR_PLAY := 4.0
const PLAY := 4.7
const STATIC_TIME := 1.7
const LINGER := 0.45
## The picture starts to break up this long before she reaches the camera.
const BREAK_UP := 0.13
# The music and effects sliders can be turned right down; this has to be heard.
const BUS := &"Voice/Monster"

var elapsed := 0.0
var _player: Player
var _phone: Node3D
var _hidden_layers: Array[CanvasLayer] = []
var _video: PhoneVideo
var _hiss: AudioStreamPlayer
var _steps: Array = []
var _static_since := -1.0
var _done := false


func play(player: Player) -> void:
	_player = player
	_phone = player.held_phone
	for layer: CanvasLayer in player.find_children("*", "CanvasLayer", false, false):
		if layer.visible and layer.name != &"SettingsMenu":
			layer.hide()
			_hidden_layers.append(layer)
	_phone.begin_presentation()
	_phone.folded.connect(_finish)
	_hiss = AudioStreamPlayer.new()
	_hiss.stream = STATIC
	_hiss.bus = BUS
	_hiss.volume_db = -7.0
	add_child(_hiss)
	var screen: PhoneScreen = _phone.screen
	_steps = [
		[BUZZ, func() -> void:
			_phone.play_sound(&"buzz")
			Controller.rumble(0.4, 0.2, 0.5)],
		[TAKE_OUT, func() -> void:
			screen.message_sender = SENDER
			screen.show_page(PhoneScreen.Page.MESSAGE)
			_phone.take_out()],
		[READ, func() -> void: _phone.presented_reading = 1.0],
		[REACH_FOR_PLAY, func() -> void:
			var move := create_tween()
			move.tween_method(func(at: Vector2) -> void: screen.move_cursor(at - screen.cursor),
				screen.cursor, PhoneScreen.PLAY_BUTTON.get_center() + Vector2(8, 14), 0.5).set_trans(Tween.TRANS_SINE)],
		[PLAY, func() -> void:
			screen.click()
			_start_video(screen)],
	]


func _start_video(screen: PhoneScreen) -> void:
	screen.show_page(PhoneScreen.Page.VIDEO)
	_video = PhoneVideo.new()
	screen.add_child(_video)
	_video.play(VIDEO, VIDEO_LENGTH, BUS, -3.0)
	_phone.presented_zoom = 1.0


func _process(delta: float) -> void:
	if _done:
		return
	elapsed += delta
	while not _steps.is_empty() and elapsed >= _steps[0][0]:
		var step: Array = _steps.pop_front()
		step[1].call()
	if not _video:
		return
	if _static_since < 0.0:
		var at := _video.position_in_video()
		_video.noise = 0.75 * smoothstep(VIDEO_LENGTH - BREAK_UP, VIDEO_LENGTH, at)
		if not _video.is_playing() or at >= VIDEO_LENGTH - 0.02 or elapsed > PLAY + VIDEO_LENGTH + VIDEO_PATIENCE:
			_static_since = elapsed
			_video.stop()
			_video.noise = 1.0
			_hiss.play()
			Controller.rumble(0.7, 0.9, 0.4)
	elif elapsed > _static_since + STATIC_TIME + LINGER:
		_phone.put_away()
	elif elapsed > _static_since + STATIC_TIME:
		_hiss.stop()
		_video.hide()  # the display goes dark


# Comes before the player's own input. Menus still open with Escape.
func _input(event: InputEvent) -> void:
	if elapsed > SKIP_AFTER and not _done and not Party.in_game() and event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		skip()


func skip() -> void:
	if _phone.is_open:
		_phone.put_away()
	else:
		_finish()


## The phone was folded, by the cutscene or by something that grabbed the player.
func _finish() -> void:
	if _done:
		return
	_done = true
	_hiss.stop()
	if _video:
		_video.queue_free()
	_phone.end_presentation()
	for layer in _hidden_layers:
		layer.show()
	var settings: Dictionary = _player.get_node("SettingsMenu").values
	if _player.health > 0 and not settings.get("hud", true):
		_player.get_node("HealthHUD").hide()
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	_done = true
