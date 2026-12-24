extends Node
## Her song while she walks the streets, so the player can place her by ear.
##
## Far away it is a thin, steady record like any gramophone's. As she comes closer it grows louder,
## sinks out of tune and starts to wobble, which no gramophone does. It stops dead when she notices
## the player (see _cut_music in serbian_dancing_lady_dance.gd).
##
## While one gramophone is left there is no music at all. Then only her footsteps give her away.

const REACH := 46.0
const CLOSE := 9.0
const FAR_VOLUME := -27.0
const CLOSE_VOLUME := -9.0
const SILENT := -60.0
const CLOSE_PITCH := 0.78
const WOBBLE := 0.07
const STEP := preload("res://SFX/Footsteps/stone.res")
const STEP_REACH := 30.0
const STRIDE := 0.75

var _lady: CharacterBody3D
var _player: CharacterBody3D
var _source: AudioStreamPlayer3D
var _time := 0.0
var _walked := 0.0
var _last_feet := Vector3.INF


func setup(lady: CharacterBody3D, player: CharacterBody3D) -> void:
	_lady = lady
	_player = player
	var stream := (lady.dance_music.stream as AudioStream).duplicate() as AudioStreamMP3
	if not stream:
		set_physics_process(false)
		return
	stream.loop = true
	_source = AudioStreamPlayer3D.new()
	_source.name = "DistantDanceMusic"
	_source.stream = stream
	_source.position = Vector3.UP * 1.1
	_source.bus = &"Music"
	_source.unit_size = 9.0
	_source.max_distance = REACH + 4.0
	_source.volume_db = SILENT
	_source.attenuation_filter_cutoff_hz = 2600.0
	# She is meant to be heard through walls and around corners.
	_source.set_meta(&"long_range_voice", true)
	lady.add_child(_source)


## 0 at the edge of hearing, 1 when she is right there.
static func nearness(distance: float) -> float:
	return 1.0 - smoothstep(CLOSE, REACH, distance)


func _is_singing() -> bool:
	if _lady.scripted or not _lady.visible or _lady.stage == _lady.Stage.SILENCE:
		return false
	# A party guest only receives her animation, not her state.
	var clip: String = _lady.animation_player.current_animation
	if clip == _lady.STARE:
		return true
	if _lady._state != _lady.State.PATROL:
		return false
	return clip == _lady.WALK or (clip == _lady.HURRY and (not Party.in_game() or Party.is_leader()))


## Measured from where she is, so a party guest hears the steps too.
func _step_in_silence() -> void:
	var feet := _lady.global_position
	var moved := feet.distance_to(_last_feet) if _last_feet.is_finite() else 0.0
	_last_feet = feet
	if _lady.stage != _lady.Stage.SILENCE or _lady.scripted or not _lady.visible or moved > 1.0:
		_walked = 0.0
		return
	_walked += moved
	if _walked < STRIDE:
		return
	_walked = 0.0
	get_tree().call_group("world_audio", "play_at", STEP, feet + Vector3.UP * 0.1, &"Voice/Monster", -4.0, STEP_REACH, 0.8)


func _physics_process(delta: float) -> void:
	_time += delta
	_step_in_silence()
	var distance := _lady.global_position.distance_to(_player.global_position)
	var audible: bool = _player.health > 0 and distance < REACH and _is_singing()
	if not audible:
		if _source.playing:
			_source.volume_db = move_toward(_source.volume_db, SILENT, delta * 60.0)
			if _source.volume_db <= SILENT:
				_source.stop()
		return
	if not _source.playing:
		_source.volume_db = SILENT
		_source.play(fmod(_time * 3.7, maxf(_source.stream.get_length() - 1.0, 1.0)))
	var near := nearness(distance)
	_source.volume_db = move_toward(_source.volume_db, lerpf(FAR_VOLUME, CLOSE_VOLUME, near), delta * 30.0)
	var warp := smoothstep(0.35, 1.0, near)
	var wobble := (sin(_time * 5.3) + 0.6 * sin(_time * 1.9)) * WOBBLE * warp
	_source.pitch_scale = lerpf(0.94, CLOSE_PITCH, warp) + wobble
