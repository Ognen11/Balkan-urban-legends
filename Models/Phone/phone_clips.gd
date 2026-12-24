extends Node
## The videos that keep coming after the one that opens the Dancing Lady chapter. Each is filmed closer to
## the player than the last, and the final one shows their own back (clip_camera.gd). They arrive as the
## gramophones break and wait on the phone's Videos page, so the player picks a safe moment to look.
##
## They play fair: none arrives while she is near or hunting, and one that is playing breaks up into
## static as soon as she is, which is a warning in itself. In co-op everyone gets their own.

const PhoneScreen := preload("res://Models/Phone/phone_screen.gd")
const PhoneVideo := preload("res://Models/Phone/phone_video.gd")
const ClipCamera := preload("res://Models/Phone/clip_camera.gd")
const Opening := preload("res://Models/Phone/phone_video_cutscene.gd")
const SOUNDS: Array[AudioStream] = [
	preload("res://SFX/Phone/clip_far.ogg"),
	preload("res://SFX/Phone/clip_near.ogg"),
	preload("res://SFX/Phone/clip_behind.ogg"),
]
## Seconds between the gramophone and the message. The last one comes well after the music has stopped.
const DELAYS: Array[float] = [14.0, 14.0, 20.0]
## She counts as near this much farther out than she would notice the player.
const NEAR_MARGIN := 3.0
const STATIC_TIME := 1.0
const BREAK_UP := 0.35
## The view closes in a little, but the street around the phone stays in sight.
const ZOOM := 0.3
const BUS := &"Voice/Monster"

var _city: Node3D
var _player: CharacterBody3D
var _phone: Node3D
var _screen: PhoneScreen
var _checkpoint: Node
var _lady: CharacterBody3D
var _camera: ClipCamera
var _broken := 0
var _total := 0
## Videos on their way: number, and the seconds left.
var _coming: Dictionary[int, float] = {}
var _picture: PhoneVideo
var _sound: AudioStreamPlayer
var _hiss: AudioStreamPlayer
## The video on the display: 0 is the one that opened the chapter, -1 is none.
var _playing := -1
var _time := 0.0
var _length := 0.0
var _static_left := -1.0
var _cut_short := false


func setup(city: Node3D, player: CharacterBody3D, checkpoint: Node) -> void:
	_city = city
	_player = player
	_checkpoint = checkpoint
	_phone = player.held_phone
	_screen = _phone.screen
	_lady = city.get_node(^"CharacterBody3D")
	_camera = ClipCamera.new()
	_camera.name = "ClipCamera"
	add_child(_camera)
	_camera.setup(city, player)
	_sound = _speaker(null, -6.0)
	_hiss = _speaker(Opening.STATIC, -11.0)
	for gramophone: Node in get_tree().get_nodes_in_group(&"gramophone"):
		if city.is_ancestor_of(gramophone):
			_total += 1
			_broken += int(gramophone.broken)
			if not gramophone.broken:
				gramophone.instrument_broken.connect(_on_gramophone_broken)
	_add(0, true)
	for number in range(1, arrived(_broken, _total) + 1):
		_add(number, _checkpoint.marked("phone_clip/%d" % number) == true)
	_screen.video_requested.connect(play)
	_screen.video_stopped.connect(stop)
	_phone.folded.connect(stop)


func _speaker(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var speaker := AudioStreamPlayer.new()
	speaker.stream = stream
	speaker.volume_db = volume
	speaker.bus = BUS
	add_child(speaker)
	return speaker


## How many videos have been sent once this many gramophones are broken: one after the first, one
## halfway, and the last one before the final gramophone.
static func arrived(broken: int, total: int) -> int:
	return int(broken >= 1) + int(broken >= roundi(total * 0.5)) + int(broken >= total - 1) if total > 3 else 0


func _on_gramophone_broken() -> void:
	var before := arrived(_broken, _total)
	_broken += 1
	for number in range(before + 1, arrived(_broken, _total) + 1):
		_coming[number] = DELAYS[number - 1]


func _add(number: int, seen: bool) -> void:
	_screen.videos.insert(0, {"id": number, "seen": seen})
	_screen.queue_redraw()


## She is close enough to notice the player, or already has. A party guest only knows where she is.
func is_she_near() -> bool:
	if _lady.scripted or not _lady.visible:
		return false
	if _lady._state not in [_lady.State.PATROL, _lady.State.DANCING]:
		return true
	return _lady.global_position.distance_to(_player.global_position) < _lady.chase_start_range + NEAR_MARGIN


func _process(delta: float) -> void:
	if _playing >= 0:
		_continue(delta)
	for number: int in _coming.keys():
		_coming[number] -= delta
		if _coming[number] <= 0.0 and _can_deliver():
			_coming.erase(number)
			_add(number, false)
			_phone.announce("New video")
			Controller.rumble(0.3, 0.1, 0.4)
			return


func _can_deliver() -> bool:
	return _playing < 0 and _player.health > 0 and not _phone.presenting and not _phone.ringing \
		and _screen.page < PhoneScreen.Page.DIALING and not is_instance_valid(_player.captor) and not is_she_near()


func play(number: int) -> void:
	stop()
	if is_she_near():
		_screen.show_notice("No signal.")
		return
	if number > 0 and not _camera.open(number - 1):
		_screen.show_notice("The video will not load here. Try somewhere else.")
		return
	_playing = number
	_time = 0.0
	_static_left = -1.0
	_cut_short = false
	_screen.show_page(PhoneScreen.Page.VIDEO)
	_picture = PhoneVideo.new()
	_screen.add_child(_picture)
	if number == 0:
		_length = Opening.VIDEO_LENGTH
		_picture.play(Opening.VIDEO, _length, BUS, -6.0)
	else:
		_length = ClipCamera.LENGTH[number - 1]
		_picture.show_live(_camera.picture(), _length, number == SOUNDS.size())
		_camera.film(0.0, 0.0)
		_sound.stream = SOUNDS[number - 1]
		_sound.play()
	_phone.presented_zoom = ZOOM


func _continue(delta: float) -> void:
	if _screen.page != PhoneScreen.Page.VIDEO:
		stop()  # a call came in
		return
	_time += delta
	if _static_left >= 0.0:
		_static_left -= delta
		if _static_left < 0.0:
			_finish()
		return
	_cut_short = is_she_near()
	if _time >= _length or _cut_short:
		_static_left = STATIC_TIME
		_sound.stop()
		_picture.stop()
		_picture.noise = 1.0
		_hiss.play()
		Controller.rumble(0.4, 0.6, 0.3)
		return
	_picture.noise = 0.7 * smoothstep(_length - BREAK_UP, _length, _time)
	if _playing > 0:
		_picture.seek_live(_time)
		_camera.film(_time, delta)


func _finish() -> void:
	var number := _playing
	stop()
	if _cut_short:
		_screen.show_notice("Connection lost.")
		return
	for video in _screen.videos:
		if video["id"] == number:
			video["seen"] = true
	if number > 0:
		_checkpoint.mark("phone_clip/%d" % number)
	if number == SOUNDS.size() and not _player.is_hiding():
		# There is nobody there when the player looks round.
		get_tree().call_group(&"world_audio", &"play_effect_at", &"hiss",
			_player.head.global_position + _player.global_basis.z * 0.9, BUS, -15.0, 6.0)


## Puts the phone back as it was. Also when the player folds it, clicks, or gets a call.
func stop() -> void:
	if _playing < 0:
		return
	_playing = -1
	_sound.stop()
	_hiss.stop()
	_camera.close()
	_picture.queue_free()
	_picture = null
	_phone.presented_zoom = 0.0
	if _screen.page == PhoneScreen.Page.VIDEO:
		_screen.show_page(PhoneScreen.Page.VIDEOS)


func _exit_tree() -> void:
	set_process(false)
