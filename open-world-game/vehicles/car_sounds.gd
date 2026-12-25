class_name CarSounds
## Engine and horn, calculated once instead of shipped as files.

const RATE := 22050

static var _engine: AudioStreamWAV
static var _horn: AudioStreamWAV


## One second of a four-cylinder engine at idle; made to loop and to be pitched up.
static func engine() -> AudioStreamWAV:
	if _engine == null:
		var random := RandomNumberGenerator.new()
		random.seed = 4
		var rough := PackedFloat32Array()
		for i in 60:
			rough.append(random.randf_range(0.75, 1.0))
		var samples := PackedFloat32Array()
		samples.resize(RATE)
		var hiss := 0.0
		for i in RATE:
			var beat := i * 60.0 / RATE
			var bang := fposmod(beat, 1.0)
			var strength := rough[int(beat) % 60]
			hiss = lerpf(hiss, random.randf_range(-1.0, 1.0), 0.18)
			var wave := sin(TAU * bang * 2.0) * exp(-bang * 3.2) * strength
			samples[i] = tanh(1.6 * (wave * 0.8 + 0.35 * sin(TAU * beat / 2.0) + hiss * 0.35 * exp(-bang * 2.0))) * 0.6
		_engine = _wav(samples)
		_engine.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_engine.loop_end = RATE
	return _engine


static func horn() -> AudioStreamWAV:
	if _horn == null:
		var samples := PackedFloat32Array()
		samples.resize(RATE / 2)
		for i in samples.size():
			var t := i / float(RATE)
			var wave := 0.0
			for tone: float in [415.0, 523.0]:
				for k in range(1, 6):
					wave += sin(TAU * tone * k * t) / k
			samples[i] = wave * 0.16 * minf(minf(t / 0.015, (0.5 - t) / 0.05), 1.0)
		_horn = _wav(samples)
	return _horn


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
