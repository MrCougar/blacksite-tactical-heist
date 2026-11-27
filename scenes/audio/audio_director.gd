extends Node
## M5C presentation-only audio. Follows the authoritative mission state and its event log, like
## the animator, and never changes either. Plays layered music (a calm layer plus a tension layer
## that rises with the facility alert), a looping facility ambience, and one-shot effects for
## movement, interactions, equipment, detection, alerts, capture and extraction. The game screen
## calls ui() for interface feedback. Assets: res://assets/audio/ (tools/audio/generate_audio.gd).

const AudioSettings = preload("res://scenes/audio/audio_settings.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")

const ROOT := "res://assets/audio/"
## name -> [gain dB, pitch jitter]. The mix balance lives here; the buses carry user volume.
const SOUNDS := {
	"step_walk": [-14.0, 0.06], "step_quiet": [-21.0, 0.06], "step_sprint": [-11.0, 0.06],
	"door_open": [-9.0, 0.02], "door_close": [-9.0, 0.02], "terminal": [-8.0, 0.0], "intel": [-7.0, 0.0],
	"decoy_throw": [-10.0, 0.03], "decoy_ping": [-12.0, 0.0], "stun": [-7.0, 0.03], "takedown": [-6.0, 0.03],
	"body_fall": [-9.0, 0.04], "guard_recover": [-15.0, 0.03], "detect": [-5.0, 0.0],
	"alert_suspicious": [-8.0, 0.0], "alert_confirmed": [-11.0, 0.0], "alert_clear": [-10.0, 0.0],
	"capture": [-3.0, 0.0], "extraction": [-4.0, 0.0],
	"ui_click": [-16.0, 0.0], "ui_confirm": [-15.0, 0.0], "ui_refuse": [-15.0, 0.0],
	"ui_target": [-17.0, 0.0], "ui_cancel": [-17.0, 0.0], "turn_end": [-12.0, 0.0],
	"turn_start": [-14.0, 0.0], "undo": [-17.0, 0.0],
}
const STEP_SOUNDS := ["step_walk", "step_quiet", "step_sprint"]
## Seconds per tile, matching the animator's walk / quiet / sprint speeds (tiles per second).
const STEP_INTERVAL := [1.0 / 9.0, 1.0 / 6.0, 1.0 / 16.0]
const VOICES := 10
## Music layer levels (linear) per situation: [calm, tension].
const MUSIC_LEVELS := {
	MissionState.Alert.NORMAL: [0.4, 0.0],
	MissionState.Alert.SUSPICIOUS: [0.25, 0.32],
	MissionState.Alert.CONFIRMED: [0.13, 0.5],
}
const MUSIC_ENDED_SUCCESS := [0.32, 0.0]
const MUSIC_ENDED_FAILURE := [0.0, 0.0]
## Menus (M5D, no mission): the calm layer only.
const MUSIC_MENU := [0.4, 0.0]
## Linear volume change per second for music crossfades.
const MUSIC_FADE := 0.4
const AMBIENCE_DB := -13.0
## Sounds made by guards fade with distance from the player (tiles); beyond the limit, silent.
const HEARING_FULL := 4.0
const HEARING_LIMIT := 18.0
const DB_PER_TILE := 1.3

## Set by the game screen; the director reads it only.
var mission
## Current movement mode of the player (0 walk, 1 quiet, 2 sprint), set by the game screen.
var move_mode: int = 0
## Recently played sound names, newest last (diagnostics and tests).
var played: Array[String] = []
## Headless runs (tests, tools) have no audio device: sounds are recorded in `played` but no
## playback is started (the dummy driver would otherwise keep playbacks alive past exit).
var silent: bool = DisplayServer.get_name() == "headless"

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _calm: AudioStreamPlayer
var _tension: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _music := [0.0, 0.0]
## Scheduled one-shots: {at (seconds), name, db}.
var _queue: Array[Dictionary] = []
var _time := 0.0
var _rng := RandomNumberGenerator.new()

var _events_seen := 0
var _player_pos := Vector2i.ZERO
var _turn := 0
var _files := false
var _complete := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # music and menu sounds continue while the game is paused


func _ready() -> void:
	AudioSettings.ensure_buses()
	_rng.seed = 2077 # presentation only: pitch variation
	for sound_name in SOUNDS:
		_streams[sound_name] = _load("sfx/%s.wav" % sound_name, false)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = AudioSettings.bus_name(AudioSettings.Channel.SFX)
		add_child(p)
		_voices.append(p)
	_calm = _loop_player("music/music_calm.wav", AudioSettings.Channel.MUSIC)
	_tension = _loop_player("music/music_tension.wav", AudioSettings.Channel.MUSIC)
	_ambience = _loop_player("ambience/facility_hum.wav", AudioSettings.Channel.AMBIENCE)
	_ambience.volume_db = AMBIENCE_DB
	reset()
	for p in [_calm, _tension, _ambience]:
		if p.stream != null and not silent:
			p.play()


## Re-synchronises with the mission (start and restart): no sounds for the existing state.
func reset() -> void:
	_queue.clear()
	if mission == null:
		_music = MUSIC_MENU.duplicate()
		_apply_music()
		return
	var s: MissionState = mission.state
	_events_seen = s.events.size()
	_player_pos = s.player_pos
	_turn = s.turn
	_files = s.files_acquired
	_complete = s.mission_complete
	_music = _music_target(s).duplicate()
	_apply_music()


## Interface feedback (button presses, targeting, refusals).
func ui(sound_name: String) -> void:
	play(sound_name)


## Undo moves the player back without footsteps.
func player_undo() -> void:
	if mission != null:
		_player_pos = mission.state.player_pos
	play("undo")


func play(sound_name: String, delay: float = 0.0, gain_db: float = 0.0) -> void:
	if delay > 0.0:
		_queue.append({"at": _time + delay, "name": sound_name, "db": gain_db})
		return
	var stream: AudioStream = _streams.get(sound_name)
	played.append(sound_name)
	if played.size() > 64:
		played.remove_at(0)
	if stream == null:
		return
	var voice := _free_voice()
	var spec: Array = SOUNDS[sound_name]
	voice.stream = stream
	voice.volume_db = spec[0] + gain_db
	voice.pitch_scale = 1.0 + _rng.randf_range(-spec[1], spec[1])
	if not silent:
		voice.play()


func _process(delta: float) -> void:
	advance(delta)


## Observes the mission, plays due sounds and moves the music towards its target mix.
func advance(delta: float) -> void:
	_time += delta
	if mission != null:
		_observe()
	var due: Array[Dictionary] = []
	for q in _queue:
		if q["at"] <= _time:
			due.append(q)
	for q in due:
		_queue.erase(q)
		play(q["name"], 0.0, q["db"])
	var target: Array = _music_target(mission.state) if mission != null else MUSIC_MENU
	for i in 2:
		_music[i] = move_toward(_music[i], target[i], MUSIC_FADE * delta)
	_apply_music()


## Current linear music levels [calm, tension] (tests and diagnostics).
func music_levels() -> Array:
	return _music.duplicate()


# --- Observing the mission ---------------------------------------------------------------------

func _observe() -> void:
	var s: MissionState = mission.state
	if s.events.size() < _events_seen:
		reset() # restarted without an explicit reset
		return
	_footsteps(s)
	_consume_events(s)
	if s.files_acquired and not _files:
		play("terminal")
	if s.mission_complete and not _complete:
		play("extraction", 0.3)
	if s.turn > _turn and s.phase == MissionState.Phase.PLAYER:
		play("turn_start")
	_files = s.files_acquired
	_complete = s.mission_complete
	_turn = s.turn


func _footsteps(s: MissionState) -> void:
	if s.player_pos == _player_pos:
		return
	var d: Vector2i = s.player_pos - _player_pos
	var steps := maxi(absi(d.x), absi(d.y))
	var mode := 2 if steps > 1 else clampi(move_mode, 0, 2)
	for i in steps:
		play(STEP_SOUNDS[mode], i * STEP_INTERVAL[mode])
	_player_pos = s.player_pos


func _consume_events(s: MissionState) -> void:
	var detected := false
	while _events_seen < s.events.size():
		var e: Dictionary = s.events[_events_seen]
		_events_seen += 1
		var pos: Variant = e["pos"]
		match e["kind"]:
			"spotted", "camera", "discovery":
				if not detected:
					play("detect")
					detected = true
			"door":
				var by_player: bool = e["reporter"] == "door sensor"
				var opened: bool = mission.map.door_state(pos) == MissionMap.DoorState.OPEN if pos is Vector2i else true
				_play_at("door_open" if opened else "door_close", pos, by_player)
			"gear":
				if pos is Vector2i: # decoy: throw, then the lure where it lands
					play("decoy_throw")
					play("decoy_ping", 0.3)
			"incapacitated":
				play("stun" if e.get("cause", "") == "stunned" else "takedown")
				play("body_fall", 0.2)
			"recover":
				_play_at("guard_recover", pos, false)
			"intel":
				play("intel")
			"capture":
				play("capture")
			"alert":
				if e["alert_to"] != null and e["alert_from"] != null:
					var to := int(e["alert_to"])
					var from := int(e["alert_from"])
					if to > from:
						play("alert_confirmed" if to >= MissionState.Alert.CONFIRMED else "alert_suspicious")
					elif to < from and to == MissionState.Alert.NORMAL:
						play("alert_clear")


## Guard-made sounds fade with distance from the player; the player's own are full volume.
func _play_at(sound_name: String, pos: Variant, full: bool) -> void:
	if full or not pos is Vector2i:
		play(sound_name)
		return
	var dist := Vector2(pos - mission.state.player_pos).length()
	if dist > HEARING_LIMIT:
		return
	play(sound_name, 0.0, -maxf(0.0, dist - HEARING_FULL) * DB_PER_TILE)


func _music_target(s: MissionState) -> Array:
	if s.mission_complete:
		return MUSIC_ENDED_SUCCESS
	if s.mission_failed:
		return MUSIC_ENDED_FAILURE
	return MUSIC_LEVELS[s.alert_level]


func _apply_music() -> void:
	if _calm == null:
		return
	_calm.volume_db = linear_to_db(maxf(_music[0], 0.0001))
	_tension.volume_db = linear_to_db(maxf(_music[1], 0.0001))


# --- Players and streams -----------------------------------------------------------------------

func _free_voice() -> AudioStreamPlayer:
	for v in _voices:
		if not v.playing:
			return v
	var voice := _voices[_next_voice] # all busy: reuse the oldest-started in turn
	_next_voice = (_next_voice + 1) % _voices.size()
	return voice


func _loop_player(path: String, channel: AudioSettings.Channel) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = AudioSettings.bus_name(channel)
	p.stream = _load(path, true)
	add_child(p)
	return p


func _load(path: String, looping: bool) -> AudioStream:
	var stream := load(ROOT + path) as AudioStreamWAV
	if stream == null:
		push_warning("Missing audio asset %s (run tools/audio/generate_audio.gd and import)." % path)
		return null
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
	return stream
