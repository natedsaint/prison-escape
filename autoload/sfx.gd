extends Node
## Sound effects. Every sound is synthesized in code the first time it plays,
## so the game has audio with no asset files. To replace one, drop a file with
## the same name into res://audio/sfx/ (e.g. fail.ogg); it's used instead.
##
## Buttons anywhere in the game get click and hover sounds automatically.
## Mute is saved to user://settings.cfg.
##
## Music: play_music("escape_allies") loops a song until stop_music(). Songs are
## synthesized too (the _song_* functions), on a background thread when
## prepare_music() is called ahead of time, so they start without a hitch.
## Drop a file in res://audio/music/ (e.g. escape_allies.ogg) to replace one.

const RATE := 22050
const OVERRIDE_DIR := "res://audio/sfx/"
const MUSIC_DIR := "res://audio/music/"
const MUSIC_VOLUME_DB := -6.0
## Every built-in song.
const SONGS: Array[StringName] = [&"escape_allies"]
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

## The song playing now (&"" if none).
var current_music: StringName = &""
var _music: AudioStreamPlayer
var _songs: Dictionary = {}      # name -> AudioStream
var _song_tasks: Dictionary = {} # name -> WorkerThreadPool task id
var _song_lock := Mutex.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_VOLUME_DB
	add_child(_music)
	_load_settings()
	get_tree().node_added.connect(_on_node_added)


# --- Music ---------------------------------------------------------------------

func play_music(song: StringName) -> void:
	if song == current_music and _music.playing:
		return
	var stream := get_music(song)
	if stream == null:
		stop_music()
		return
	_music.stream = stream
	_music.play()
	current_music = song


func stop_music() -> void:
	_music.stop()
	current_music = &""


## Starts building a song in the background so play_music() won't stall.
func prepare_music(song: StringName) -> void:
	_song_lock.lock()
	var busy := _songs.has(song) or _song_tasks.has(song)
	if not busy:
		_song_tasks[song] = WorkerThreadPool.add_task(_build_song.bind(song))
	_song_lock.unlock()


func get_music(song: StringName) -> AudioStream:
	_song_lock.lock()
	var task: int = _song_tasks.get(song, -1)
	_song_lock.unlock()
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		_song_lock.lock()
		_song_tasks.erase(song)
		_song_lock.unlock()
	_song_lock.lock()
	var ready: bool = _songs.has(song)
	_song_lock.unlock()
	if not ready:
		_build_song(song)
	return _songs.get(song)


func _build_song(song: StringName) -> void:
	var stream: AudioStream = null
	for ext: String in ["ogg", "wav", "mp3"]:
		var path := MUSIC_DIR + String(song) + "." + ext
		if ResourceLoader.exists(path):
			stream = load(path)
			if "loop" in stream:
				stream.set("loop", true)
			break
	if stream == null and has_method("_song_" + song):
		var samples: PackedFloat32Array = call("_song_" + song)
		var wav := _to_wav(_normalize(samples, 0.7))
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
		stream = wav
	if stream == null:
		push_warning("Sfx: no song named '%s'." % song)
	_song_lock.lock()
	_songs[song] = stream
	_song_lock.unlock()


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



# --- Songs -------------------------------------------------------------------------

static func _midi(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


static func _normalize(samples: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var top := 0.0
	for v in samples:
		top = maxf(top, absf(v))
	if top > 0.0:
		var k := peak / top
		for i in samples.size():
			samples[i] *= k
	return samples


## notes: [beat, length in beats, midi note], played at `bpm`.
static func _play_notes(buf: PackedFloat32Array, bpm: float, notes: Array, wave: String, amp: float,
		decay: float, legato := 0.92, vibrato := 0.0) -> void:
	var spb := 60.0 / bpm
	for n: Array in notes:
		var f := _midi(n[2])
		_tone(buf, n[0] * spb, n[1] * spb * legato, f, f, amp, wave, decay, vibrato)


## Root position triads for chord names used below.
static func _chord(root: int, minor: bool) -> Array:
	return [root, root + (3 if minor else 4), root + 7]


## Escape Allies: bright, driving, in C major. I-V-vi-IV with a kick-snare beat.
func _song_escape_allies() -> PackedFloat32Array:
	var bpm := 140.0
	var bars := 8
	var buf := _buffer(bars * 4 * 60.0 / bpm)
	var roots := [48, 43, 45, 41, 48, 43, 41, 43]
	var minor := [false, false, true, false, false, false, false, false]
	var bass := []
	var arp := []
	for b in bars:
		for e in 8:
			bass.append([b * 4 + e * 0.5, 0.5, roots[b] - 12 + (12 if e % 4 == 2 else 0)])
		var tones: Array = _chord(roots[b] + 12, minor[b])
		tones.append(roots[b] + 24)
		for st in 16:
			arp.append([b * 4 + st * 0.25, 0.25, tones[[0, 1, 2, 3, 2, 1, 0, 1][st % 8]] + 12])
	var lead := [
		[0, 1, 76], [1, 1, 79], [2, 1.5, 84], [3.5, 0.5, 83],
		[4, 1, 86], [5, 1, 83], [6, 2, 79],
		[8, 1, 81], [9, 1, 84], [10, 1.5, 88], [11.5, 0.5, 86],
		[12, 1, 84], [13, 1, 81], [14, 2, 77],
		[16, 0.5, 76], [16.5, 0.5, 79], [17, 1, 84], [18, 1, 88], [19, 1, 86],
		[20, 1, 83], [21, 1, 86], [22, 2, 91],
		[24, 1, 93], [25, 1, 91], [26, 1, 89], [27, 1, 88],
		[28, 1, 86], [29, 1, 83], [30, 1, 79], [31, 1, 86],
	]
	_play_notes(buf, bpm, bass, "saw", 0.16, 6.0, 0.8)
	_play_notes(buf, bpm, arp, "tri", 0.07, 10.0, 0.9)
	_play_notes(buf, bpm, lead, "square", 0.09, 1.5, 0.92, 0.006)
	var spb := 60.0 / bpm
	for beat in bars * 4:
		var t := beat * spb
		if beat % 2 == 0:
			_tone(buf, t, 0.18, 130, 45, 0.55, "sine", 16)
		else:
			_noise(buf, t, 0.14, 0.3, 0.55, 22)
		_noise(buf, t + spb * 0.5, 0.04, 0.12, 0.95, 80)
	return buf
