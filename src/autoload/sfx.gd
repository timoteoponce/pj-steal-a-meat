extends Node
## Procedurally synthesized sound effects, animal voices and chiptune music. No asset files.
## Two music players crossfade: the stage song and the chase song (louder while you are chased).

const RATE := 22050

var sounds := {}
var _songs := {}
var _pool: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _chase: AudioStreamPlayer
var _want_song := ""
var _chase_level := 0.0
var _chase_target := 0.0
var _thread: Thread
var _last_play := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_chase = AudioStreamPlayer.new()
	_chase.bus = "Music"
	_chase.volume_db = -60.0
	add_child(_chase)
	_make_sounds()
	apply_volumes()
	_thread = Thread.new()
	_thread.start(_compose_all)


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


func _setup_buses() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")


func apply_volumes() -> void:
	if Save.data.is_empty() or AudioServer.get_bus_index("Music") == -1:
		return
	var m: float = Save.setting("music", 0.7)
	var s: float = Save.setting("sfx", 0.9)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(m, 0.0001)) - 7.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(s, 0.0001)))


## Plays a sound. The same sound is not restarted more than once every 40 ms (no machine-gun stacking).
func play(sname: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not sounds.has(sname):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sname, -1000)) < 40:
		return
	_last_play[sname] = now
	var best: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			best = p
			break
	if best == null:
		best = _pool[0]
		_pool.push_back(_pool.pop_front())
	best.stream = sounds[sname]
	best.pitch_scale = pitch
	best.volume_db = vol_db
	best.play()


## Plays a sound with volume by distance from the listener (simple 2D falloff, no 3D audio buses).
func play_at(sname: String, dist: float, pitch := 1.0, max_dist := 30.0) -> void:
	if dist > max_dist:
		return
	play(sname, pitch, -18.0 * clampf(dist / max_dist, 0.0, 1.0))


func music(song: String) -> void:
	_want_song = song
	if _songs.has(song):
		if _music.stream != _songs[song] or not _music.playing:
			_music.stream = _songs[song]
			_music.play()
	if _songs.has("chase") and song != "menu":
		if not _chase.playing:
			_chase.stream = _songs["chase"]
			_chase.play()
	elif song == "menu":
		_chase.stop()
	_chase_target = 0.0


func stop_music() -> void:
	_want_song = ""
	_music.stop()
	_chase.stop()


## 0 = calm stage music, 1 = full chase music.
func set_chase(level: float) -> void:
	_chase_target = clampf(level, 0.0, 1.0)


func _process(dt: float) -> void:
	_chase_level = move_toward(_chase_level, _chase_target, dt * (2.5 if _chase_target > _chase_level else 0.6))
	_chase.volume_db = linear_to_db(maxf(_chase_level, 0.0001))
	_music.volume_db = linear_to_db(maxf(1.0 - _chase_level * 0.85, 0.0001))


# ------------------------------------------------------------------ synthesis helpers

static func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


static func _sq(phase: float, duty := 0.5) -> float:
	return 1.0 if fposmod(phase, 1.0) < duty else -1.0


static func _tri(phase: float) -> float:
	var p := fposmod(phase, 1.0)
	return 4.0 * absf(p - 0.5) - 1.0


static func _note_hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Simple tone sweep with envelope. kind: 0 square, 1 triangle, 2 noise, 3 sine
func _tone(dur: float, f0: float, f1: float, kind := 0, vol := 0.5, decay := 4.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var noise := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t)
		phase += f / RATE
		var v := 0.0
		match kind:
			0: v = _sq(phase, 0.5)
			1: v = _tri(phase)
			2:
				if fposmod(phase, 1.0) < f / RATE * 1.5 or i % 2 == 0:
					noise = randf_range(-1, 1)
				v = noise
			3: v = sin(phase * TAU)
		var env := minf(1.0, i / (RATE * 0.004)) * exp(-decay * t)
		out[i] = v * vol * env
	return out


## Voice-like glide: pitch follows keyframes [Vector2(t 0..1, hz)], with harmonics, vibrato and
## breath noise. Used for meows, howls, baby cries and the "ah" of a sneeze.
func _voice(dur: float, pts: Array, harm: Array, vib_hz := 0.0, vib := 0.0, breath := 0.0, vol := 0.5, attack := 0.03, release := 0.25) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var f: float = pts[0].y
		for k in range(1, pts.size()):
			if t <= pts[k].x:
				var a: Vector2 = pts[k - 1]
				var b: Vector2 = pts[k]
				f = lerpf(a.y, b.y, smoothstep(0.0, 1.0, (t - a.x) / maxf(b.x - a.x, 0.0001)))
				break
			f = pts[k].y
		f *= 1.0 + sin(TAU * vib_hz * t * dur) * vib
		phase += f / RATE
		var v := 0.0
		for h in harm.size():
			v += sin(phase * TAU * (h + 1)) * float(harm[h])
		lp = lerpf(lp, randf_range(-1, 1), 0.3)
		v += lp * breath
		var env := minf(1.0, t * dur / attack) * minf(1.0, (1.0 - t) * dur / release)
		out[i] = v * vol * env
	return out


func _seq(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in parts:
		out.append_array(p)
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array, offset := 0) -> PackedFloat32Array:
	var out := a.duplicate()
	if b.size() + offset > out.size():
		out.resize(b.size() + offset)
	for i in b.size():
		out[i + offset] += b[i]
	return out


func _silence(dur: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * RATE))
	return out


## Bright noise (first difference of white noise): hisses, swooshes, sneezes.
func _hiss(dur: float, vol := 0.4, decay := 3.0, attack := 0.02) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / n
		var w := randf_range(-1, 1)
		var env := minf(1.0, t * dur / attack) * exp(-decay * t)
		out[i] = (w - prev) * 0.5 * vol * env
		prev = w
	return out


func _make_sounds() -> void:
	# UI
	sounds["click"] = _wav(_tone(0.05, 900, 900, 0, 0.22, 6))
	sounds["select"] = _wav(_seq([_tone(0.06, 660, 660, 0, 0.28, 3), _tone(0.1, 990, 990, 0, 0.28, 4)]))
	sounds["back"] = _wav(_seq([_tone(0.06, 660, 660, 0, 0.28, 3), _tone(0.1, 440, 440, 0, 0.28, 4)]))
	sounds["denied"] = _wav(_tone(0.25, 140, 110, 0, 0.3, 3))
	sounds["buy"] = _wav(_seq([_tone(0.05, 1318, 1318, 0, 0.25, 2), _tone(0.07, 1568, 1568, 0, 0.25, 2), _tone(0.22, 2093, 2093, 0, 0.25, 4)]))
	# money
	sounds["coin"] = _wav(_seq([_tone(0.06, 988, 988, 0, 0.22, 1), _tone(0.18, 1319, 1319, 0, 0.22, 5)]))
	sounds["cash"] = _wav(_mix(_seq([_tone(0.05, 1568, 1568, 0, 0.2, 1), _tone(0.05, 2093, 2093, 0, 0.2, 1), _tone(0.05, 2637, 2637, 0, 0.2, 1), _tone(0.3, 3136, 3136, 3, 0.3, 4)]), _hiss(0.12, 0.25, 8), 0))
	# stealing
	sounds["tick"] = _wav(_tone(0.03, 1500, 1500, 1, 0.15, 5))
	sounds["grab"] = _wav(_mix(_hiss(0.25, 0.3, 4, 0.08), _seq([_silence(0.05), _tone(0.06, 784, 784, 0, 0.22, 2), _tone(0.06, 1046, 1046, 0, 0.22, 2), _tone(0.16, 1568, 1568, 0, 0.22, 4)])))
	sounds["deposit"] = _wav(_seq([_tone(0.08, 523, 523, 1, 0.4, 1), _tone(0.08, 659, 659, 1, 0.4, 1), _tone(0.08, 784, 784, 1, 0.4, 1), _tone(0.35, 1046, 1046, 1, 0.4, 3)]))
	sounds["drop"] = _wav(_tone(0.25, 260, 90, 1, 0.5, 6))
	sounds["spotted"] = _wav(_seq([_tone(0.07, 1760, 1760, 0, 0.25, 1), _tone(0.16, 2349, 2349, 0, 0.25, 5)]))
	sounds["caught"] = _wav(_mix(_tone(0.35, 180, 50, 3, 0.7, 6), _seq([_silence(0.08), _voice(0.4, [Vector2(0, 300), Vector2(0.3, 700), Vector2(1, 200)], [1.0, 0.3], 14.0, 0.05, 0.0, 0.25, 0.01, 0.1)])))
	sounds["sizzle"] = _wav(_hiss(0.9, 0.18, 1.5, 0.1))
	sounds["hatch"] = _wav(_mix(_mix(_tone(0.25, 1500, 200, 2, 0.4, 8), _seq([_silence(0.12), _tone(0.08, 1046, 1046, 3, 0.35, 1), _tone(0.08, 1318, 1318, 3, 0.35, 1), _tone(0.08, 1568, 1568, 3, 0.35, 1), _tone(0.5, 2093, 2093, 3, 0.35, 3)])), _hiss(0.15, 0.2, 8)))
	sounds["legendary"] = _wav(_seq([_tone(0.12, 784, 784, 0, 0.22, 1), _tone(0.12, 988, 988, 0, 0.22, 1), _tone(0.12, 1175, 1175, 0, 0.22, 1), _tone(0.12, 1568, 1568, 0, 0.22, 1), _mix(_tone(0.9, 1568, 1568, 1, 0.35, 2), _tone(0.9, 2093, 2093, 3, 0.2, 2))]))
	sounds["alarm"] = _wav(_seq([_tone(0.22, 880, 1320, 0, 0.18, 0.5), _tone(0.22, 1320, 880, 0, 0.18, 0.5), _tone(0.22, 880, 1320, 0, 0.18, 0.5), _tone(0.22, 1320, 880, 0, 0.18, 0.5)]))
	sounds["lock"] = _wav(_mix(_tone(0.5, 200, 1600, 0, 0.15, 2), _tone(0.5, 300, 2400, 3, 0.2, 2)))
	sounds["unlock"] = _wav(_tone(0.4, 1600, 200, 0, 0.12, 3))
	# movement
	sounds["jump"] = _wav(_tone(0.16, 330, 760, 0, 0.18, 3))
	sounds["land"] = _wav(_tone(0.12, 140, 60, 3, 0.4, 8))
	# plastic minifig feet on studs: a tiny "tik" with a hollow body
	sounds["step"] = _wav(_mix(_tone(0.035, 2600, 2200, 1, 0.12, 14), _tone(0.05, 420, 300, 3, 0.18, 12)))
	# bricks clicking together / scattering
	sounds["clack"] = _wav(_seq([_mix(_tone(0.025, 3200, 2800, 1, 0.2, 10), _hiss(0.02, 0.25, 12, 0.001)), _silence(0.03), _mix(_tone(0.02, 2600, 2400, 1, 0.15, 10), _hiss(0.015, 0.2, 12, 0.001)), _silence(0.025), _tone(0.02, 3000, 2900, 1, 0.12, 10)]))
	# tools
	sounds["whoosh"] = _wav(_hiss(0.22, 0.45, 2.5, 0.06))
	sounds["bonk"] = _wav(_mix(_mix(_tone(0.3, 900, 300, 1, 0.45, 6), _tone(0.15, 1800, 1800, 3, 0.25, 12)), _tone(0.25, 160, 60, 3, 0.6, 7)))
	sounds["trap_set"] = _wav(_seq([_tone(0.05, 600, 600, 0, 0.2, 4), _tone(0.05, 900, 900, 0, 0.2, 4)]))
	sounds["snap"] = _wav(_mix(_hiss(0.12, 0.9, 12, 0.001), _tone(0.2, 2400, 900, 0, 0.25, 10)))
	sounds["shove"] = _wav(_mix(_voice(0.25, [Vector2(0, 160), Vector2(1, 120)], [1.0, 0.5, 0.3], 0, 0, 0.2, 0.5, 0.01, 0.1), _mix(_hiss(0.4, 0.4, 3, 0.03), _tone(0.4, 90, 40, 3, 0.7, 4))))
	sounds["sneeze"] = _wav(_seq([_voice(0.42, [Vector2(0, 260), Vector2(0.7, 420), Vector2(1, 460)], [1.0, 0.6, 0.35, 0.2], 6.0, 0.02, 0.15, 0.32, 0.08, 0.05), _silence(0.05), _mix(_hiss(0.35, 1.0, 6, 0.005), _voice(0.2, [Vector2(0, 520), Vector2(1, 300)], [1.0, 0.4], 0, 0, 0.3, 0.3, 0.005, 0.1))]))
	sounds["tantrum"] = _wav(_voice(1.0, [Vector2(0, 520), Vector2(0.15, 780), Vector2(0.5, 700), Vector2(0.8, 820), Vector2(1, 500)], [1.0, 0.7, 0.5, 0.3, 0.2], 8.0, 0.06, 0.12, 0.35, 0.03, 0.2))
	sounds["hup"] = _wav(_voice(0.18, [Vector2(0, 220), Vector2(1, 180)], [1.0, 0.6, 0.3], 0, 0, 0.15, 0.4, 0.01, 0.08))
	# an adult yelling "HEY!": low, harsh, rising then falling, lots of harmonics
	sounds["yell"] = _wav(_mix(_voice(0.55, [Vector2(0, 170), Vector2(0.18, 260), Vector2(0.5, 240), Vector2(1, 150)], [1.0, 0.9, 0.7, 0.55, 0.4, 0.3], 6.0, 0.04, 0.2, 0.5, 0.02, 0.15), _hiss(0.2, 0.12, 8.0)))
	sounds["grumble"] = _wav(_voice(0.7, [Vector2(0, 120), Vector2(0.3, 140), Vector2(0.6, 110), Vector2(1, 100)], [1.0, 0.8, 0.6, 0.4], 9.0, 0.08, 0.25, 0.35, 0.05, 0.2))
	# a cartoon punch: thump + slap crack
	sounds["punch"] = _wav(_mix(_mix(_tone(0.25, 140, 45, 0, 0.7, 9), _hiss(0.09, 0.5, 30.0, 0.001)), _tone(0.12, 2400, 900, 3, 0.2, 18)))
	# power-up: a fast rising arpeggio with sparkle
	var pw := _tone(0.12, 523, 523, 1, 0.3, 6)
	pw = _mix(pw, _tone(0.12, 659, 659, 1, 0.3, 6), int(0.07 * RATE))
	pw = _mix(pw, _tone(0.14, 784, 784, 1, 0.3, 6), int(0.14 * RATE))
	pw = _mix(pw, _tone(0.35, 1046, 1568, 1, 0.3, 5), int(0.21 * RATE))
	sounds["power"] = _wav(pw)
	sounds["ouch"] = _wav(_voice(0.3, [Vector2(0, 600), Vector2(0.2, 750), Vector2(1, 380)], [1.0, 0.5, 0.25], 10, 0.03, 0.08, 0.35, 0.01, 0.12))
	# animals
	sounds["meow"] = _wav(_voice(0.45, [Vector2(0, 520), Vector2(0.35, 880), Vector2(0.7, 760), Vector2(1, 560)], [0.6, 1.0, 0.5, 0.25], 6, 0.015, 0.05, 0.35, 0.04, 0.15))
	sounds["meow_angry"] = _wav(_voice(0.6, [Vector2(0, 450), Vector2(0.3, 900), Vector2(0.8, 820), Vector2(1, 500)], [0.5, 1.0, 0.7, 0.5, 0.3], 12, 0.04, 0.12, 0.38, 0.03, 0.2))
	sounds["hiss"] = _wav(_hiss(0.6, 0.55, 2.5, 0.05))
	sounds["purr"] = _wav(_purr())
	sounds["bark"] = _wav(_mix(_voice(0.16, [Vector2(0, 480), Vector2(0.3, 620), Vector2(1, 300)], [1.0, 0.8, 0.6, 0.4], 0, 0, 0.5, 0.5, 0.005, 0.06), _hiss(0.12, 0.3, 8, 0.003)))
	sounds["growl"] = _wav(_growl())
	sounds["howl"] = _wav(_voice(1.6, [Vector2(0, 330), Vector2(0.25, 600), Vector2(0.75, 640), Vector2(1, 420)], [1.0, 0.35, 0.15], 5.5, 0.02, 0.06, 0.35, 0.2, 0.5))
	sounds["yelp"] = _wav(_voice(0.25, [Vector2(0, 900), Vector2(0.3, 1300), Vector2(1, 700)], [1.0, 0.4], 0, 0, 0.1, 0.35, 0.005, 0.1))


func _purr() -> PackedFloat32Array:
	var n := int(0.8 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, randf_range(-1, 1), 0.08)
		var am := 0.5 + 0.5 * sin(TAU * 24.0 * t)
		out[i] = (lp * 2.0 + sin(TAU * 45.0 * t) * 0.3) * am * 0.4 * minf(1.0, (0.8 - t) * 5.0)
	return out


func _growl() -> PackedFloat32Array:
	var n := int(0.7 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp = lerpf(lp, randf_range(-1, 1), 0.05)
		ph += (85.0 + lp * 30.0) / RATE
		var am := 0.6 + 0.4 * sin(TAU * 31.0 * t * 0.7)
		out[i] = (_sq(ph, 0.3) * 0.5 + _tri(ph * 2.0) * 0.3) * am * 0.45 * minf(1.0, t * 8.0) * minf(1.0, (1.0 - t) * 5.0)
	return out


# ------------------------------------------------------------------ music (runs on a thread)

func _compose_all() -> void:
	var songs := [
		["menu", 116, [60, 65, 57, 67], false, 1, 11],
		["sara", 124, [60, 57, 65, 67], false, 1, 21],
		["lucy", 132, [62, 59, 55, 57], false, 0, 5],
		["koga", 118, [57, 53, 55, 52], true, 1, 9],
		["chase", 168, [57, 57, 53, 55], true, 0, 3],
	]
	for s in songs:
		var st := _compose(s[1], s[2], s[3], s[4], s[5])
		call_deferred("_song_ready", s[0], st)


func _song_ready(sname: String, stream: AudioStreamWAV) -> void:
	_songs[sname] = stream
	if _want_song != "" and (_want_song == sname or sname == "chase"):
		music(_want_song)


func _compose(bpm: float, chords: Array, minor: bool, lead_kind: int, seed_val: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var step := 60.0 / bpm / 4.0  # 16th note
	var steps_per_chord := 32  # 2 bars
	var total_steps := steps_per_chord * chords.size() * 2
	var spl := int(step * RATE)
	var n := spl * total_steps
	var out := PackedFloat32Array()
	out.resize(n)
	var scale := [0, 2, 3, 5, 7, 8, 10, 12, 14, 15] if minor else [0, 2, 4, 5, 7, 9, 11, 12, 14, 16]
	var triad := [0, 3, 7, 12] if minor else [0, 4, 7, 12]
	var rhythm := [1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 1, 0]
	# a 2-bar motif repeated with variation sounds more like a tune than free random notes
	var motif := []
	for s in steps_per_chord:
		if rhythm[s % 16] == 1:
			motif.append([0, 2, 4, 7, 4, 2, 9, 7][rng.randi() % 8] if rng.randf() < 0.75 else rng.randi() % scale.size())
		else:
			motif.append(-99)
	var lead_phase := 0.0
	var bass_phase := 0.0
	var noise := 0.0
	for s in total_steps:
		var ci: int = (s / steps_per_chord) % chords.size()
		var chord: int = chords[ci]
		var bass_note: int = chord - 24 + (12 if s % 4 == 2 else 0)
		var bass_f := _note_hz(bass_note)
		var deg: int = motif[s % steps_per_chord]
		var second_half := s >= total_steps / 2
		if deg != -99 and second_half and (s % 8 == 6):
			deg += 2
		var mel := -1
		if deg != -99:
			var d: int = clampi(deg, 0, scale.size() - 1)
			mel = chord + 12 + int(scale[d]) - (12 if chord > 64 else 0)
		var mel_f := _note_hz(mel) if mel >= 0 else 0.0
		var arp_f := _note_hz(chord + int(triad[s % 4]))
		for j in spl:
			var i := s * spl + j
			var t := float(j) / spl
			var v := 0.0
			bass_phase += bass_f / RATE
			v += _tri(bass_phase) * 0.26 * (1.0 - t * 0.5)
			if mel >= 0:
				lead_phase += mel_f / RATE
				var lv := _sq(lead_phase, 0.25) if lead_kind == 0 else _tri(lead_phase)
				v += lv * (0.1 if lead_kind == 0 else 0.19) * exp(-2.5 * t)
			v += sin(TAU * arp_f * float(i) / RATE) * 0.05 * exp(-4.0 * t)
			var beat := s % 16
			if beat % 4 == 0:
				v += sin(TAU * (60.0 + 90.0 * exp(-30.0 * t)) * t * step) * 0.42 * exp(-8.0 * t)
			if beat == 4 or beat == 12:
				if j % 2 == 0:
					noise = randf_range(-1, 1)
				v += noise * 0.15 * exp(-10.0 * t)
			if beat % 2 == 1:
				if j % 2 == 0:
					noise = randf_range(-1, 1)
				v += noise * 0.045 * exp(-30.0 * t)
			out[i] = clampf(v, -1.0, 1.0) * 0.8
	return _wav(out, true)
