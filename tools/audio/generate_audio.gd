extends SceneTree
## Bootstrap generator for the M5C audio (original work, no external sources or samples).
## Synthesizes music, ambience and sound effects into res://assets/audio/ as 16-bit mono WAV
## files. Deterministic (fixed seed): rerunning reproduces the same files. After generation the
## WAVs are the source of truth; replace them with any edited or recorded sounds of the same name.
## Then import: "$GODOT_BIN" --headless --path . --import
##
## Usage: "$GODOT_BIN" --headless --path . --script res://tools/audio/generate_audio.gd
##
## Loops (music, ambience) are rendered circularly, so they repeat without clicks; the game sets
## their loop points at load time (scenes/audio/audio_director.gd).

const RATE := 22050
const ROOT := "res://assets/audio/"
const TABLE_SIZE := 2048
## Music: 4 chords of 6 s (A minor, F major 7, D minor 9, E minor); both layers share the length
## so the tension layer stays in sync with the calm layer.
const MUSIC_LENGTH := 24.0
const CHORDS := [[57, 60, 64], [53, 57, 60, 64], [50, 57, 60, 65], [52, 55, 59, 64]]
const BASS := [45, 41, 38, 40]

var rng := RandomNumberGenerator.new()
var tables := {}


func _initialize() -> void:
	rng.seed = 5150
	_build_tables()
	for dir in ["music", "ambience", "sfx"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + dir))
	_save("music/music_calm.wav", _music_calm(), 0.6, false)
	_save("music/music_tension.wav", _music_tension(), 0.6, false)
	_save("ambience/facility_hum.wav", _ambience(), 0.5, false)
	var sfx := {
		"step_walk": _step(0), "step_quiet": _step(1), "step_sprint": _step(2),
		"door_open": _door(true), "door_close": _door(false),
		"terminal": _terminal(), "intel": _intel(),
		"decoy_throw": _decoy_throw(), "decoy_ping": _decoy_ping(),
		"stun": _stun(), "takedown": _takedown(), "body_fall": _body_fall(), "guard_recover": _recover(),
		"detect": _detect(), "alert_suspicious": _alert_suspicious(), "alert_confirmed": _alert_confirmed(),
		"alert_clear": _alert_clear(), "capture": _capture(), "extraction": _extraction(),
		"ui_click": _ui_click(), "ui_confirm": _ui_confirm(), "ui_refuse": _ui_refuse(),
		"ui_target": _sweep(900.0, 1500.0), "ui_cancel": _sweep(1500.0, 900.0),
		"turn_end": _turn_end(), "turn_start": _turn_start(), "undo": _undo(),
	}
	for sound_name in sfx:
		_save("sfx/%s.wav" % sound_name, sfx[sound_name], 0.89, true)
	print("generated %d sounds" % (sfx.size() + 3))
	quit()


# --- Music and ambience (loops) -------------------------------------------------------------

func _music_calm() -> PackedFloat32Array:
	var b := _buf(MUSIC_LENGTH)
	for c in CHORDS.size():
		var at := c * 6.0
		for note in CHORDS[c]:
			for cents in [-5.0, 5.0]:
				_tone(b, at, 7.5, _hz(note) * pow(2.0, cents / 1200.0), 0.05, {"kind": "saw", "attack": 1.6, "release": 2.2, "wrap": true})
		_tone(b, at, 6.5, _hz(BASS[c]), 0.16, {"kind": "tri", "attack": 0.4, "release": 1.4, "wrap": true})
		# Sparse arpeggio: chord tones an octave up, some steps silent.
		var notes: Array = CHORDS[c]
		var pattern := [0, -1, 2, 1, -1, 3, 2, -1]
		for i in pattern.size():
			if pattern[i] < 0:
				continue
			var n: int = notes[pattern[i] % notes.size()] + 12
			_tone(b, at + i * 0.75, 1.4, _hz(n), 0.07, {"kind": "tri", "attack": 0.005, "decay": 3.0, "wrap": true})
	_add_noise(b, 0.0, MUSIC_LENGTH, 0.03, {"lp": 500.0, "wrap": true})
	_echo(b, 0.5625, 0.35, 0.4)
	_lowpass(b, 2600.0, true)
	return b


func _music_tension() -> PackedFloat32Array:
	var b := _buf(MUSIC_LENGTH)
	var bass := _buf(MUSIC_LENGTH)
	for c in BASS.size():
		var at := c * 6.0
		for i in 24: # eighth notes at 120 BPM
			var accent := 1.0 if i % 2 == 0 else 0.6
			_tone(bass, at + i * 0.25, 0.24, _hz(BASS[c]), 0.2 * accent, {"kind": "saw", "attack": 0.004, "decay": 9.0, "wrap": true})
		for beat in range(0, 12, 2): # half-time pulse
			_tone(b, at + beat * 0.5, 0.22, 60.0, 0.35, {"f1": 38.0, "attack": 0.002, "decay": 14.0, "wrap": true})
		_tone(b, at, 6.5, _hz(BASS[c] + 31), 0.02, {"kind": "square", "attack": 1.0, "release": 1.5, "trem": 4.0, "wrap": true})
	_lowpass(bass, 800.0, true)
	_mix(b, bass)
	for i in 192: # muted hats on sixteenths, offbeats stronger
		var amp := 0.05 if i % 4 == 2 else 0.018
		_add_noise(b, i * 0.125, 0.04, amp, {"hp": 5000.0, "decay": 90.0, "wrap": true})
	return b


func _ambience() -> PackedFloat32Array:
	var length := 8.0
	var b := _buf(length)
	for h in [[60.0, 0.05], [120.0, 0.03], [180.0, 0.012], [240.0, 0.006]]:
		_tone(b, 0.0, length, h[0], h[1], {"wrap": true})
	var air := _buf(length)
	_add_noise(air, 0.0, length, 1.0, {"wrap": true})
	_lowpass(air, 380.0, true)
	_lowpass(air, 380.0, true)
	_normalize(air, 0.35)
	for i in air.size(): # slow airflow swell; the period divides the loop length
		air[i] *= 0.75 + 0.25 * sin(TAU * float(i) / RATE / 4.0)
	_mix(b, air)
	_add_noise(b, 2.7, 0.05, 0.02, {"hp": 3000.0, "decay": 60.0}) # distant relay ticks
	_add_noise(b, 6.1, 0.05, 0.015, {"hp": 3000.0, "decay": 60.0})
	return b


# --- Sound effects ---------------------------------------------------------------------------

## 0 walk, 1 quiet, 2 sprint.
func _step(kind: int) -> PackedFloat32Array:
	var b := _buf(0.14)
	var noise_lp: float = [1200.0, 650.0, 2800.0][kind]
	var noise_amp: float = [0.5, 0.3, 0.65][kind]
	_add_noise(b, 0.0, 0.08, noise_amp, {"lp": noise_lp, "decay": [40.0, 55.0, 45.0][kind]})
	_tone(b, 0.0, 0.1, [110.0, 90.0, 140.0][kind], [0.5, 0.3, 0.55][kind], {"f1": 60.0, "decay": 30.0})
	if kind == 2:
		_add_noise(b, 0.0, 0.015, 0.25, {"hp": 3000.0, "decay": 200.0})
	return b


func _door(opening: bool) -> PackedFloat32Array:
	var b := _buf(0.55)
	_add_noise(b, 0.0, 0.35 if opening else 0.25, 0.3, {"hp": 2000.0, "attack": 0.02, "decay": 6.0})
	var f := [180.0, 320.0] if opening else [320.0, 180.0]
	_tone(b, 0.02, 0.3, f[0], 0.12, {"kind": "square", "f1": f[1], "attack": 0.03, "release": 0.08})
	var thunk := 0.32 if opening else 0.26
	_tone(b, thunk, 0.14, 85.0, 0.45 if opening else 0.6, {"f1": 55.0, "decay": 25.0})
	_add_noise(b, thunk, 0.05, 0.2, {"lp": 900.0, "decay": 60.0})
	_lowpass(b, 6000.0, false)
	return b


func _terminal() -> PackedFloat32Array:
	var b := _buf(0.95)
	var pitches := [880.0, 1175.0, 1320.0, 1568.0, 1760.0]
	for i in 9:
		_tone(b, i * 0.06, 0.04, pitches[rng.randi_range(0, pitches.size() - 1)], 0.15, {"kind": "square", "release": 0.01})
	_tone(b, 0.62, 0.12, 1320.0, 0.25, {"decay": 12.0})
	_tone(b, 0.72, 0.18, 1760.0, 0.25, {"decay": 10.0})
	_lowpass(b, 6000.0, false)
	return b


func _intel() -> PackedFloat32Array:
	var b := _buf(1.0)
	_add_noise(b, 0.0, 0.25, 0.25, {"lp": 1500.0, "hp": 200.0, "attack": 0.05, "release": 0.1})
	var notes := [76, 79, 83, 88]
	for i in notes.size():
		_tone(b, 0.2 + i * 0.07, 0.6, _hz(notes[i]), 0.2, {"kind": "tri", "decay": 6.0})
	_echo(b, 0.12, 0.3, 0.3, false)
	return b


func _decoy_throw() -> PackedFloat32Array:
	var b := _buf(0.3)
	_add_noise(b, 0.0, 0.26, 0.4, {"lp": 2500.0, "hp": 300.0, "attack": 0.12, "release": 0.13})
	return b


func _decoy_ping() -> PackedFloat32Array:
	var b := _buf(0.75)
	for i in 3:
		_tone(b, i * 0.18, 0.1, 1000.0, 0.2, {"kind": "square", "f1": 1060.0, "release": 0.03})
	_lowpass(b, 4500.0, false)
	_echo(b, 0.09, 0.3, 0.35, false)
	return b


func _stun() -> PackedFloat32Array:
	var b := _buf(0.42)
	_tone(b, 0.0, 0.08, 600.0, 0.15, {"f1": 2400.0})
	_tone(b, 0.02, 0.36, 90.0, 0.25, {"kind": "saw", "decay": 6.0})
	var crackle := _buf(0.42)
	_add_noise(crackle, 0.02, 0.36, 0.45, {"hp": 1500.0, "decay": 6.0})
	var gate := 0.0
	for i in crackle.size():
		if i % 60 == 0:
			gate = 1.0 if rng.randf() > 0.55 else 0.15
		crackle[i] *= gate
	_mix(b, crackle)
	return b


func _takedown() -> PackedFloat32Array:
	var b := _buf(0.3)
	_tone(b, 0.0, 0.22, 120.0, 0.7, {"f1": 45.0, "decay": 15.0})
	_add_noise(b, 0.0, 0.07, 0.5, {"lp": 1800.0, "decay": 40.0})
	return b


func _body_fall() -> PackedFloat32Array:
	var b := _buf(0.38)
	_tone(b, 0.0, 0.22, 70.0, 0.5, {"f1": 40.0, "decay": 18.0})
	_add_noise(b, 0.0, 0.16, 0.4, {"lp": 600.0, "decay": 20.0})
	_add_noise(b, 0.05, 0.12, 0.1, {"hp": 2500.0, "decay": 30.0}) # gear rattle
	return b


func _recover() -> PackedFloat32Array:
	var b := _buf(0.38)
	_tone(b, 0.0, 0.22, 150.0, 0.1, {"kind": "square", "f1": 260.0, "attack": 0.03, "release": 0.05})
	_tone(b, 0.25, 0.09, 660.0, 0.12, {"release": 0.04})
	_lowpass(b, 3000.0, false)
	return b


func _detect() -> PackedFloat32Array:
	var b := _buf(0.6)
	_tone(b, 0.0, 0.1, 1500.0, 0.2, {"f1": 2200.0})
	for n in [76, 82]: # tritone stab
		_tone(b, 0.0, 0.55, _hz(n), 0.25, {"kind": "saw", "attack": 0.005, "decay": 5.0})
	_lowpass(b, 5000.0, false)
	return b


func _alert_suspicious() -> PackedFloat32Array:
	var b := _buf(0.8)
	for at in [0.0, 0.28]:
		_tone(b, at, 0.4, 740.0, 0.3, {"kind": "tri", "decay": 4.0})
	return b


func _alert_confirmed() -> PackedFloat32Array:
	var b := _buf(1.5)
	for at in [0.0, 0.7]:
		_tone(b, at, 0.6, 450.0, 0.22, {"kind": "square", "f1": 900.0, "attack": 0.03, "release": 0.1})
	_lowpass(b, 4000.0, false)
	_echo(b, 0.15, 0.25, 0.25, false)
	return b


func _alert_clear() -> PackedFloat32Array:
	var b := _buf(0.6)
	_tone(b, 0.0, 0.3, 880.0, 0.25, {"decay": 4.0})
	_tone(b, 0.18, 0.4, 660.0, 0.25, {"decay": 4.0})
	return b


func _capture() -> PackedFloat32Array:
	var b := _buf(1.9)
	_tone(b, 0.0, 0.5, 90.0, 0.8, {"f1": 35.0, "decay": 6.0})
	_add_noise(b, 0.0, 0.3, 0.4, {"lp": 1200.0, "decay": 10.0})
	for n in [45, 46, 51]: # dissonant cluster
		_tone(b, 0.0, 1.8, _hz(n), 0.12, {"kind": "saw", "attack": 0.02, "decay": 1.8})
	_lowpass(b, 2000.0, false)
	return b


func _extraction() -> PackedFloat32Array:
	var b := _buf(1.9)
	var notes := [69, 72, 76, 79, 81, 84]
	for i in notes.size():
		_tone(b, i * 0.1, 1.2, _hz(notes[i]), 0.18, {"kind": "tri", "decay": 2.5})
	_add_noise(b, 0.0, 1.4, 0.15, {"lp": 6000.0, "hp": 1000.0, "attack": 0.8, "release": 0.6})
	_echo(b, 0.18, 0.35, 0.35, false)
	return b


func _ui_click() -> PackedFloat32Array:
	var b := _buf(0.05)
	_tone(b, 0.0, 0.03, 1800.0, 0.4, {"decay": 120.0})
	_add_noise(b, 0.0, 0.006, 0.1, {"hp": 4000.0})
	return b


func _ui_confirm() -> PackedFloat32Array:
	var b := _buf(0.2)
	_tone(b, 0.0, 0.06, 1320.0, 0.3, {"release": 0.02})
	_tone(b, 0.06, 0.1, 1760.0, 0.3, {"decay": 20.0})
	return b


func _ui_refuse() -> PackedFloat32Array:
	var b := _buf(0.22)
	for f in [160.0, 151.0]:
		_tone(b, 0.0, 0.18, f, 0.3, {"kind": "square", "release": 0.04})
	_lowpass(b, 1500.0, false)
	return b


func _sweep(from: float, to: float) -> PackedFloat32Array:
	var b := _buf(0.15)
	_tone(b, 0.0, 0.11, from, 0.3, {"f1": to, "release": 0.04})
	return b


func _turn_end() -> PackedFloat32Array:
	var b := _buf(0.5)
	_add_noise(b, 0.0, 0.45, 0.25, {"lp": 1500.0, "attack": 0.2, "release": 0.25})
	_tone(b, 0.0, 0.45, 220.0, 0.2, {"f1": 165.0, "decay": 4.0})
	return b


func _turn_start() -> PackedFloat32Array:
	var b := _buf(0.4)
	_tone(b, 0.0, 0.3, 660.0, 0.2, {"kind": "tri", "decay": 6.0})
	_tone(b, 0.08, 0.3, 990.0, 0.2, {"kind": "tri", "decay": 6.0})
	return b


func _undo() -> PackedFloat32Array:
	var b := _buf(0.2)
	_tone(b, 0.0, 0.13, 1400.0, 0.3, {"f1": 700.0, "release": 0.04})
	return b


# --- Synthesis helpers -----------------------------------------------------------------------

func _build_tables() -> void:
	for kind in ["sine", "saw", "square", "tri"]:
		var t := PackedFloat32Array()
		t.resize(TABLE_SIZE)
		for i in TABLE_SIZE:
			var p := TAU * i / TABLE_SIZE
			var v := 0.0
			match kind:
				"sine":
					v = sin(p)
				"saw": # band-limited: few harmonics
					for k in range(1, 7):
						v += sin(p * k) / k * 0.55
				"square":
					for k in range(1, 8, 2):
						v += sin(p * k) / k * 0.8
				"tri":
					for k in range(1, 8, 2):
						v += sin(p * k) / (k * k) * (1.0 if (k / 2) % 2 == 0 else -1.0) * 0.81
			t[i] = v
		tables[kind] = t


func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


static func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


## Adds a tone. opts: kind (sine/saw/square/tri), f1 (exponential glide target), attack, release
## (linear, seconds), decay (exponential rate), trem (tremolo Hz), wrap (index modulo the buffer).
func _tone(b: PackedFloat32Array, at: float, dur: float, f0: float, amp: float, opts := {}) -> void:
	var table: PackedFloat32Array = tables[opts.get("kind", "sine")]
	var f1: float = opts.get("f1", f0)
	var attack: float = opts.get("attack", 0.002)
	var release: float = opts.get("release", 0.0)
	var decay: float = opts.get("decay", 0.0)
	var trem: float = opts.get("trem", 0.0)
	var wrap: bool = opts.get("wrap", false)
	var start := int(at * RATE)
	var count := int(dur * RATE)
	var size := b.size()
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var env := minf(1.0, t / attack) if attack > 0.0 else 1.0
		if release > 0.0 and t > dur - release:
			env *= maxf(0.0, (dur - t) / release)
		if decay > 0.0:
			env *= exp(-t * decay)
		if trem > 0.0:
			env *= 0.7 + 0.3 * sin(TAU * trem * t)
		var f := f0 * pow(f1 / f0, t / dur) if f1 != f0 else f0
		phase = fmod(phase + f / RATE, 1.0)
		var idx := start + i
		if wrap:
			idx %= size
		elif idx >= size:
			break
		b[idx] += table[int(phase * TABLE_SIZE) % TABLE_SIZE] * amp * env


## Adds filtered white noise. opts: lp, hp (one-pole cutoffs), attack, release, decay, wrap.
func _add_noise(b: PackedFloat32Array, at: float, dur: float, amp: float, opts := {}) -> void:
	var n := _buf(dur)
	for i in n.size():
		n[i] = rng.randf_range(-1.0, 1.0)
	var wrap: bool = opts.get("wrap", false)
	if opts.has("lp"):
		_lowpass(n, opts["lp"], wrap)
	if opts.has("hp"):
		_highpass(n, opts["hp"], wrap)
	var attack: float = opts.get("attack", 0.002)
	var release: float = opts.get("release", 0.0)
	var decay: float = opts.get("decay", 0.0)
	var start := int(at * RATE)
	for i in n.size():
		var t := float(i) / RATE
		var env := minf(1.0, t / attack) if attack > 0.0 and not wrap else 1.0
		if release > 0.0 and t > dur - release:
			env *= maxf(0.0, (dur - t) / release)
		if decay > 0.0:
			env *= exp(-t * decay)
		var idx := start + i
		if wrap:
			idx %= b.size()
		elif idx >= b.size():
			break
		b[idx] += n[i] * amp * env


## One-pole low-pass. Circular: a warm-up pass first, so the loop seam is continuous.
func _lowpass(b: PackedFloat32Array, cutoff: float, circular: bool) -> void:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	if circular:
		for i in b.size():
			y += a * (b[i] - y)
	for i in b.size():
		y += a * (b[i] - y)
		b[i] = y


func _highpass(b: PackedFloat32Array, cutoff: float, circular: bool) -> void:
	var low := b.duplicate()
	_lowpass(low, cutoff, circular)
	for i in b.size():
		b[i] -= low[i]


## Feedback echo mixed in. Circular echoes wrap around the loop (two passes approach steady state).
func _echo(b: PackedFloat32Array, delay: float, feedback: float, mix: float, circular := true) -> void:
	var d := int(delay * RATE)
	var dry := b.duplicate()
	var wet := b.duplicate()
	var n := b.size()
	for p in (2 if circular else 1):
		for i in n:
			var j := i - d
			if j < 0:
				if not circular:
					continue
				j += n
			wet[i] = dry[i] + feedback * wet[j]
	for i in n:
		b[i] = dry[i] + mix * (wet[i] - dry[i])


func _mix(b: PackedFloat32Array, other: PackedFloat32Array) -> void:
	for i in mini(b.size(), other.size()):
		b[i] += other[i]


func _normalize(b: PackedFloat32Array, peak: float) -> void:
	var m := 0.0
	for v in b:
		m = maxf(m, absf(v))
	if m > 0.0:
		for i in b.size():
			b[i] *= peak / m


func _save(path: String, b: PackedFloat32Array, peak: float, fade: bool) -> void:
	_normalize(b, peak)
	if fade: # 3 ms edges, no clicks on one-shots
		var edge := mini(int(0.003 * RATE), b.size() / 2)
		for i in edge:
			b[i] *= float(i) / edge
			b[b.size() - 1 - i] *= float(i) / edge
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, clampi(int(b[i] * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	var err := stream.save_to_wav(ROOT + path)
	if err != OK:
		push_error("could not save %s (%d)" % [path, err])
