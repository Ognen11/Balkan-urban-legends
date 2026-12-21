extends RefCounted

const ROOM_TONE_FREQUENCIES := {&"parlor": 59.0, &"hall": 47.0, &"cellar": 34.0, &"bedroom": 68.0}

static var _streams: Dictionary[StringName, AudioStreamWAV] = {}


static func stream(kind: StringName) -> AudioStreamWAV:
	if not _streams.has(kind):
		_streams[kind] = _build(kind)
	return _streams[kind]


static func _build(kind: StringName) -> AudioStreamWAV:
	# Small synthesized beds keep the ambience independent of external downloads.
	var rate := 8000
	var length := int(rate * 0.32) if kind == &"heartbeat" else rate * 3
	var wind_overlap := 0
	if kind == &"wind":
		length = rate * 6
		wind_overlap = int(rate * 0.10)
	if kind in [&"hiss", &"screech", &"rasp", &"crunch", &"crack", &"staff_tap"]:
		length = int(rate * 0.72)
	if kind == &"splash":
		length = int(rate * 1.3)
	elif kind == &"boil":
		length = rate * 10
	var samples := PackedByteArray()
	samples.resize(length * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var wind := 0.0
	var drip := 0.0
	var drip_pitch := 200.0
	for i in length + wind_overlap:
		var t := float(i) / rate
		var wave := 0.0
		match kind:
			&"wind":
				wind = lerpf(wind, rng.randf_range(-1.0, 1.0), 0.07)
				wave = wind * 0.62
			&"drone":
				wave = 0.25 * sin(TAU * 41.0 * t) + 0.18 * sin(TAU * 57.0 * t)
			&"parlor", &"hall", &"cellar", &"bedroom":
				var frequency: float = ROOM_TONE_FREQUENCIES[kind]
				wave = sin(TAU * frequency * t) * (0.055 + 0.027 * sin(t * TAU / 3.0))
			&"insects":
				var chirp := pow(maxf(0.0, sin(t * TAU * 2.1)), 6.0)
				wave = chirp * sin(TAU * 2250.0 * t) * 0.11
			&"dogs":
				var bark := exp(-fposmod(t + 0.45, 0.8) * 24.0)
				wave = bark * (sin(TAU * (195.0 + 16.0 * sin(t * TAU * 2.0)) * t) * 0.23 + rng.randf_range(-0.09, 0.09))
			&"heartbeat":
				var beats := exp(-t * 31.0) + (exp(-(t - 0.13) * 38.0) * 0.65 if t > 0.13 else 0.0)
				wave = beats * sin(TAU * 58.0 * t) * 0.5
			&"hiss":
				wave = rng.randf_range(-0.32, 0.32) * exp(-t * 6.0) * minf(1.0, t * 55.0)
			&"screech":
				var carrier := sin(TAU * (288.0 * t - 90.0 * t * t) + sin(TAU * 32.0 * t))
				wave = (carrier * 0.39 + rng.randf_range(-0.19, 0.19)) * exp(-t * 4.0) * minf(1.0, t * 39.0)
			&"rasp":
				var throat := pow(absf(sin(TAU * 27.0 * t)), 1.8)
				wave = (sin(TAU * (78.0 * t + 8.0 * t * t)) * 0.20 + rng.randf_range(-0.27, 0.27)) * throat * exp(-t * 4.0)
			&"crunch":
				var crackle := exp(-t * 19.0) + exp(-absf(t - 0.082) * 44.0) * 0.65
				wind = lerpf(wind, rng.randf_range(-1.0, 1.0), 0.33)
				wave = (wind * 0.53 + sin(TAU * 92.0 * t) * 0.28) * crackle
			&"crack":
				wave = (rng.randf_range(-0.61, 0.61) + sin(TAU * 630.0 * t) * 0.18) * exp(-t * 45.0)
			&"staff_tap":
				# A hard wooden knock with a short body, like a stick on a floorboard.
				var knock := exp(-t * 42.0)
				wave = (sin(TAU * 212.0 * t) * 0.42 + sin(TAU * 437.0 * t) * 0.22) * knock
				wave += rng.randf_range(-0.34, 0.34) * exp(-t * 190.0) + sin(TAU * 96.0 * t) * 0.20 * exp(-t * 19.0)
			&"splash":
				# The slap of a body on thick stew, then the drops falling back in.
				wind = lerpf(wind, rng.randf_range(-1.0, 1.0), 0.50 * exp(-t * 2.4) + 0.05)
				wave = wind * 1.15 * exp(-t * 3.6) * minf(1.0, t * 90.0) + sin(TAU * (92.0 * t - 34.0 * t * t)) * 0.42 * exp(-t * 8.0)
				if rng.randf() < 0.004:
					drip = 1.0
					drip_pitch = rng.randf_range(420.0, 980.0)
				drip *= 0.991
				wave += sin(TAU * drip_pitch * (1.0 + (1.0 - drip) * 0.6) * t) * drip * 0.10 * smoothstep(0.1, 0.4, t) * (1.0 - smoothstep(0.9, 1.3, t))
			&"boil":
				if rng.randf() < 0.0016:
					drip = 1.0
					drip_pitch = rng.randf_range(90.0, 260.0)
				drip *= 0.9965
				wind = lerpf(wind, rng.randf_range(-1.0, 1.0), 0.05)
				wave = sin(TAU * drip_pitch * t) * drip * 0.30 + wind * 0.22
			&"humming":
				var line := 116.0 * t + 6.0 * maxf(0.0, t - 0.49) + 9.0 * maxf(0.0, t - 1.09) - 21.0 * maxf(0.0, t - 1.42)
				var starts := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(2.12, 3.0, t))
				var throat := sin(TAU * line + 0.27 * sin(t * TAU * 4.7))
				wave = (throat * 0.23 + pow(absf(throat), 5.0) * rng.randf_range(-0.26, 0.26)) * starts
		var sample := int(clampf(wave, -1.0, 1.0) * 32767)
		if i < length:
			samples.encode_s16(i * 2, sample)
		else:
			# Fold the continuation into the start so wind crosses the loop without a dip.
			var j := i - length
			var blend := smoothstep(0.0, float(wind_overlap - 1), float(j))
			samples.encode_s16(j * 2, roundi(lerpf(sample, samples.decode_s16(j * 2), blend)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = samples
	if kind in [&"wind", &"drone", &"parlor", &"hall", &"cellar", &"bedroom"]:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = length
	return stream
