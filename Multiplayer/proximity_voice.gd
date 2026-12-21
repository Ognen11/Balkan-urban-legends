extends Node

const RATE := 16000
const SAMPLES := 320
const BUS := &"Player Voice"
## A call: the same voice through a small phone speaker, at full volume wherever the speaker is.
const CALL_BUS := &"Phone Call"
const MIC := &"Voice Capture"

var _capture := AudioEffectCapture.new()
var _microphone: AudioStreamPlayer
var _receivers: Dictionary = {}
var _last_playback: Dictionary = {}
var _call: AudioStreamPlayer
var _source_samples := 960


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_prepare_bus(BUS)
	if AudioServer.get_bus_index(CALL_BUS) == -1:
		_prepare_bus(CALL_BUS)
		var line := AudioServer.get_bus_index(CALL_BUS)
		AudioServer.set_bus_send(line, BUS)
		var low_cut := AudioEffectHighPassFilter.new()
		low_cut.cutoff_hz = 420.0
		low_cut.db = AudioEffectFilter.FILTER_12DB
		var high_cut := AudioEffectLowPassFilter.new()
		high_cut.cutoff_hz = 3300.0
		high_cut.db = AudioEffectFilter.FILTER_12DB
		var grit := AudioEffectDistortion.new()
		grit.mode = AudioEffectDistortion.MODE_OVERDRIVE
		grit.drive = 0.12
		AudioServer.add_bus_effect(line, low_cut)
		AudioServer.add_bus_effect(line, high_cut)
		AudioServer.add_bus_effect(line, grit)
	_prepare_bus(MIC)
	var bus := AudioServer.get_bus_index(MIC)
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	AudioServer.add_bus_effect(bus, _capture)
	AudioServer.set_bus_mute(bus, true)
	_source_samples = roundi(AudioServer.get_mix_rate() * 0.02)
	_microphone = AudioStreamPlayer.new()
	_microphone.stream = AudioStreamMicrophone.new()
	_microphone.bus = MIC
	add_child(_microphone)


func sample(transmitting: bool) -> void:
	if not _microphone:
		return
	if not transmitting:
		if _microphone.playing:
			_microphone.stop()
			_capture.clear_buffer()
		return
	if not _microphone.playing:
		_capture.clear_buffer()
		_microphone.play()
	var available := _capture.get_frames_available()
	if available > _source_samples * 5:
		_capture.get_buffer(available - _source_samples * 3)
	for _frame in mini(floori(float(_capture.get_frames_available()) / _source_samples), 3):
		var input := _capture.get_buffer(_source_samples)
		var packet := PackedByteArray()
		packet.resize(SAMPLES * 2)
		for index in SAMPLES:
			var next := floori(index * float(input.size()) / SAMPLES)
			var end := floori((index + 1) * float(input.size()) / SAMPLES)
			var stereo := Vector2.ZERO
			for input_index in range(next, maxi(next + 1, end)):
				stereo += input[input_index]
			stereo /= maxi(1, end - next)
			packet.encode_s16(index * 2, roundi(clampf((stereo.x + stereo.y) * 0.5, -1.0, 1.0) * 32767.0))
		Party.send_game("voice", packet, 2)


func receive(speaker: Node3D, packet: PackedByteArray, on_call := false) -> void:
	if DisplayServer.get_name() == "headless" or packet.size() != SAMPLES * 2:
		return
	var source: Node = _call_player() if on_call else _receivers.get(speaker)
	if not is_instance_valid(source):
		source = AudioStreamPlayer3D.new()
		source.stream = _generator()
		source.bus = BUS
		source.position.y = 0.55
		source.unit_size = 3.5
		source.max_distance = 15.0
		source.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		speaker.add_child(source)
		source.play()
		_receivers[speaker] = source
	var playback: AudioStreamGeneratorPlayback = source.get_stream_playback() as AudioStreamGeneratorPlayback
	if not playback or not playback.can_push_buffer(SAMPLES):
		return
	var frames := PackedVector2Array()
	frames.resize(SAMPLES)
	var now := Time.get_ticks_msec()
	if now - int(_last_playback.get(speaker, -1000)) > 160 and playback.can_push_buffer(SAMPLES * 3):
		playback.push_buffer(frames)
		playback.push_buffer(frames)
	_last_playback[speaker] = now
	for index in SAMPLES:
		var sample_value := packet.decode_s16(index * 2) / 32768.0
		frames[index] = Vector2(sample_value, sample_value)
	playback.push_buffer(frames)


func _generator() -> AudioStreamGenerator:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = RATE
	generator.buffer_length = 0.12
	return generator


func _call_player() -> AudioStreamPlayer:
	if not _call:
		_call = AudioStreamPlayer.new()
		_call.stream = _generator()
		_call.bus = CALL_BUS
		_call.volume_db = 6.0  # the phone filter takes about this much away
		add_child(_call)
		_call.play()
	return _call


func forget(speaker: Node3D) -> void:
	_receivers.erase(speaker)
	_last_playback.erase(speaker)


func _prepare_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, bus_name)
