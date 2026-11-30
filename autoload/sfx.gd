extends Node
## Sound effects. Every sound is synthesized in code the first time it plays,
## so the game has audio with no asset files. To replace one, drop a file with
## the same name into res://audio/sfx/ (e.g. fail.ogg); it's used instead.
##
## Buttons anywhere in the game get click and hover sounds automatically.
## Mute is saved to user://settings.cfg.

const RATE := 22050
const OVERRIDE_DIR := "res://audio/sfx/"
const SETTINGS_PATH := "user://settings.cfg"
## Every built-in sound, in the order they're listed in the README.
const NAMES: Array[StringName] = [&"click", &"hover", &"pop", &"whoosh", &"fail", &"ending", &"new",
		&"poof", &"thud", &"zap", &"meow", &"boing", &"splash", &"crash"]

signal muted_changed(muted: bool)

## Set false in tests so toggling mute doesn't touch the real settings file.
var persist := true
var muted := false:
	set(v):
		muted = v
		AudioServer.set_bus_mute(0, v)

var _cache: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_load_settings()
	get_tree().node_added.connect(_on_node_added)


func play(sound_name: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := get_stream(sound_name)
	if stream == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func set_muted(value: bool) -> void:
	muted = value
	muted_changed.emit(value)
	if persist:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("audio", "muted", value)
		cfg.save(SETTINGS_PATH)


func get_stream(sound_name: StringName) -> AudioStream:
	if _cache.has(sound_name):
		return _cache[sound_name]
	var stream: AudioStream = null
	for ext: String in ["ogg", "wav", "mp3"]:
		var path := OVERRIDE_DIR + String(sound_name) + "." + ext
		if ResourceLoader.exists(path):
			stream = load(path)
			break
	if stream == null and has_method("_synth_" + sound_name):
		stream = _to_wav(call("_synth_" + sound_name))
	if stream == null:
		push_warning("Sfx: no sound named '%s'." % sound_name)
	_cache[sound_name] = stream
	return stream


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		muted = cfg.get_value("audio", "muted", false)


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null:
		return
	button.pressed.connect(play.bind(&"click", -4.0, randf_range(0.95, 1.05)))
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			play(&"hover", -14.0, randf_range(0.95, 1.1)))


# --- Synthesis -----------------------------------------------------------------

static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav


static func _buffer(seconds: float) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(seconds * RATE))
	return buf


## Short fade in/out so nothing clicks.
static func _edge(i: int, n: int, attack := 0.005, release := 0.01) -> float:
	var t := float(i) / RATE
	var left := float(n - i) / RATE
	return minf(1.0, minf(t / attack, left / release))


static func _tone(buf: PackedFloat32Array, start: float, seconds: float, freq_from: float, freq_to: float,
		amp: float, wave := "sine", decay := 0.0, vibrato := 0.0) -> void:
	var first := int(start * RATE)
	var n := int(seconds * RATE)
	var phase := 0.0
	for i in n:
		if first + i >= buf.size():
			break
		var t := float(i) / RATE
		var f := lerpf(freq_from, freq_to, float(i) / n) * (1.0 + vibrato * sin(TAU * 6.0 * t))
		phase = fmod(phase + f / RATE, 1.0)
		var s: float
		match wave:
			"square": s = 1.0 if phase < 0.5 else -1.0
			"saw": s = phase * 2.0 - 1.0
			"tri": s = 1.0 - 4.0 * absf(phase - 0.5)
			_: s = sin(TAU * phase)
		var env := _edge(i, n) * (exp(-decay * t) if decay > 0.0 else 1.0)
		buf[first + i] += s * amp * env


## Low-passed noise; `smooth` 0..1, lower = darker.
static func _noise(buf: PackedFloat32Array, start: float, seconds: float, amp: float, smooth: float,
		decay: float, attack := 0.005) -> void:
	var first := int(start * RATE)
	var n := int(seconds * RATE)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in n:
		if first + i >= buf.size():
			break
		var t := float(i) / RATE
		y += (rng.randf_range(-1, 1) - y) * smooth
		var env := minf(1.0, t / attack) * exp(-decay * t) * _edge(i, n, 0.001)
		buf[first + i] += y * amp * env


func _synth_click() -> PackedFloat32Array:
	var b := _buffer(0.05)
	_tone(b, 0, 0.05, 1100, 700, 0.25, "square", 60)
	return b


func _synth_hover() -> PackedFloat32Array:
	var b := _buffer(0.035)
	_tone(b, 0, 0.035, 1800, 1900, 0.2, "sine", 60)
	return b


func _synth_pop() -> PackedFloat32Array:
	var b := _buffer(0.09)
	_tone(b, 0, 0.09, 450, 1100, 0.35, "sine", 25)
	return b


func _synth_whoosh() -> PackedFloat32Array:
	var b := _buffer(0.35)
	var n := b.size()
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in n:
		var p := float(i) / n
		y += (rng.randf_range(-1, 1) - y) * lerpf(0.04, 0.35, sin(PI * p))
		b[i] = y * 0.7 * sin(PI * p)
	return b


func _synth_fail() -> PackedFloat32Array:
	# Sad trombone: three falling notes, then a long wobbly one.
	var b := _buffer(1.5)
	var notes := [[392.0, 0.0], [370.0, 0.28], [349.0, 0.56]]
	for note in notes:
		_tone(b, note[1], 0.26, note[0], note[0], 0.22, "saw", 3)
		_tone(b, note[1], 0.26, note[0] * 0.5, note[0] * 0.5, 0.12, "tri", 3)
	_tone(b, 0.84, 0.66, 330, 300, 0.22, "saw", 2.5, 0.025)
	_tone(b, 0.84, 0.66, 165, 150, 0.12, "tri", 2.5, 0.025)
	return b


func _synth_ending() -> PackedFloat32Array:
	var b := _buffer(1.1)
	var arp := [523.25, 659.25, 783.99]
	for i in arp.size():
		_tone(b, i * 0.11, 0.14, arp[i], arp[i], 0.25, "tri", 8)
	for f in [523.25, 659.25, 783.99, 1046.5]:
		_tone(b, 0.36, 0.7, f, f, 0.14, "tri", 3, 0.004)
	return b


func _synth_new() -> PackedFloat32Array:
	var b := _buffer(0.25)
	_tone(b, 0, 0.08, 1568, 1568, 0.22, "sine", 20)
	_tone(b, 0.07, 0.18, 2093, 2093, 0.22, "sine", 14)
	return b


func _synth_poof() -> PackedFloat32Array:
	var b := _buffer(0.4)
	_noise(b, 0, 0.4, 0.9, 0.12, 9, 0.01)
	return b


func _synth_thud() -> PackedFloat32Array:
	var b := _buffer(0.28)
	_tone(b, 0, 0.28, 130, 40, 0.8, "sine", 14)
	_noise(b, 0, 0.05, 0.4, 0.3, 60)
	return b


func _synth_zap() -> PackedFloat32Array:
	var b := _buffer(0.32)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var step := 0.016
	var t := 0.0
	while t < 0.3:
		var f := rng.randf_range(300, 1400)
		_tone(b, t, step, f, f * 1.2, 0.16 * (1.0 - t / 0.32), "square")
		t += step
	return b


func _synth_meow() -> PackedFloat32Array:
	var b := _buffer(0.5)
	var n := b.size()
	var phase := 0.0
	for i in n:
		var p := float(i) / n
		var t := float(i) / RATE
		var f := (450.0 + 380.0 * sin(PI * minf(p * 1.6, 1.0)) - 80.0 * p) * (1.0 + 0.02 * sin(TAU * 7.0 * t))
		phase = fmod(phase + f / RATE, 1.0)
		var s := sin(TAU * phase) + 0.5 * sin(TAU * phase * 2.0) + 0.25 * sin(TAU * phase * 3.0)
		var env := sin(PI * p) * (0.6 + 0.4 * sin(PI * minf(p * 2.0, 1.0)))
		b[i] = s * 0.22 * env
	return b


func _synth_boing() -> PackedFloat32Array:
	var b := _buffer(0.4)
	var n := b.size()
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 220.0 * (1.0 + 0.6 * sin(TAU * 14.0 * t) * exp(-5.0 * t)) * (1.0 + t)
		phase = fmod(phase + f / RATE, 1.0)
		b[i] = sin(TAU * phase) * 0.4 * exp(-6.0 * t) * _edge(i, n)
	return b


func _synth_splash() -> PackedFloat32Array:
	var b := _buffer(0.7)
	_noise(b, 0, 0.7, 0.8, 0.5, 5, 0.02)
	for i in 4:
		var f := 600.0 + i * 260.0
		_tone(b, 0.05 + i * 0.07, 0.08, f, f * 1.6, 0.12, "sine", 30)
	return b


func _synth_crash() -> PackedFloat32Array:
	var b := _buffer(0.8)
	_noise(b, 0, 0.8, 0.9, 0.35, 4)
	_tone(b, 0, 0.3, 110, 40, 0.7, "sine", 10)
	for i in 3:
		var f := 900.0 + i * 450.0
		_tone(b, 0.04 * i, 0.4, f, f * 0.98, 0.06, "square", 10)
	return b
