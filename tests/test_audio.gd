extends "res://tests/test_case.gd"
## M5C audio: bundled assets load (loops loop), three volume buses with independent controls,
## gameplay events map to the right sounds, music follows the alert, and audio never changes state.

const AudioDirector = preload("res://scenes/audio/audio_director.gd")
const AudioSettings = preload("res://scenes/audio/audio_settings.gd")
const MissionState = preload("res://core/mission_state.gd")
const MAIN_SCENE := "res://scenes/main.tscn"

## Closed door at (4,2); spawn (3,2) next to it.
const DIVIDED: Array[String] = [
	"#########",
	"#...#...#",
	"#..SD...#",
	"#...#...#",
	"#...#...#",
	"#T..#..E#",
	"#########",
]


func _director(m: Mission) -> AudioDirector:
	var d := AudioDirector.new()
	d.mission = m
	tree.root.add_child(d)
	return d


func _advance(d: AudioDirector, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		d.advance(1.0 / 60.0)
		t += 1.0 / 60.0


func _count(d: AudioDirector, sound_name: String) -> int:
	return d.played.count(sound_name)


func _free(d: Node) -> void:
	d.queue_free()
	await tree.process_frame


func test_assets_load_and_loops_loop() -> void:
	var d := _director(room_mission(Vector2i(1, 1), []))
	for sound_name in AudioDirector.SOUNDS:
		var s := load("res://assets/audio/sfx/%s.wav" % sound_name) as AudioStreamWAV
		assert_true(s != null and s.get_length() > 0.02 and s.get_length() < 2.5, "%s loads as a short one-shot" % sound_name)
	for p in [d._calm, d._tension, d._ambience]:
		var stream := p.stream as AudioStreamWAV
		assert_true(stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end > 0, "%s loops" % p.stream.resource_path)
		assert_true(p.playing or d.silent, "loop playing (headless runs record only)")
	assert_eq(d._calm.stream.get_length(), d._tension.stream.get_length(), "music layers have the same length (stay in sync)")
	assert_eq([d._calm.bus, d._ambience.bus, d._voices[0].bus], [&"Music", &"Ambience", &"SFX"], "players route to their buses")
	await _free(d)


func test_three_independent_volume_controls() -> void:
	AudioSettings.ensure_buses()
	for channel in AudioSettings.BUSES:
		assert_true(AudioServer.get_bus_index(AudioSettings.bus_name(channel)) > 0, "bus %s exists" % AudioSettings.bus_name(channel))
	AudioSettings.set_volume(AudioSettings.Channel.MUSIC, 0.5)
	AudioSettings.set_volume(AudioSettings.Channel.AMBIENCE, 0.0)
	AudioSettings.set_volume(AudioSettings.Channel.SFX, 2.0)
	assert_true(absf(AudioSettings.get_volume(AudioSettings.Channel.MUSIC) - 0.5) < 0.001, "music 50 %")
	assert_eq(AudioSettings.get_volume(AudioSettings.Channel.AMBIENCE), 0.0, "ambience muted at 0")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ambience")), "0 mutes the bus")
	assert_eq(AudioSettings.get_volume(AudioSettings.Channel.SFX), 1.0, "clamped to 100 %")
	for channel in AudioSettings.BUSES:
		AudioSettings.set_volume(channel, 1.0)
	assert_true(not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ambience")), "restored")


func test_movement_sounds_per_mode() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	var d := _director(m)
	m.move(Vector2i.RIGHT, WALK)
	_advance(d, 0.1)
	d.move_mode = 1
	m.move(Vector2i.RIGHT, QUIET)
	_advance(d, 0.1)
	assert_eq([_count(d, "step_walk"), _count(d, "step_quiet")], [1, 1], "one step per tile, walk then quiet")
	m.end_turn()
	m.run_enemy_phase()
	_advance(d, 0.1)
	assert_eq(_count(d, "turn_start"), 1, "new player turn")
	m.sprint(Vector2i.DOWN, 3)
	_advance(d, 0.4)
	assert_eq(_count(d, "step_sprint"), 3, "three quick sprint steps")
	await _free(d)


func test_interaction_and_equipment_sounds() -> void:
	var m := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(5, 2), Vector2i.RIGHT)])
	var d := _director(m)
	assert_true(m.interact_door(Vector2i(4, 2)).ok, "open door")
	_advance(d, 0.05)
	assert_eq(_count(d, "door_open"), 1, "door opens")
	assert_true(m.use_equipment(ActionSystem.Equipment.STUN, Vector2i(5, 2)).ok, "stun")
	_advance(d, 0.3)
	assert_eq([_count(d, "stun"), _count(d, "body_fall")], [1, 1], "zap, then the fall")
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.use_equipment(ActionSystem.Equipment.DECOY, Vector2i(2, 4)).ok, "decoy")
	_advance(d, 0.1)
	assert_eq([_count(d, "decoy_throw"), _count(d, "decoy_ping")], [1, 0], "throw first")
	_advance(d, 0.3)
	assert_eq(_count(d, "decoy_ping"), 1, "lure where it lands")
	assert_true(m.interact_door(Vector2i(4, 2)).ok, "close door")
	_advance(d, 0.05)
	assert_eq(_count(d, "door_close"), 1, "door closes")
	await _free(d)


func test_objective_capture_and_alert_cues() -> void:
	var m := room_mission(Vector2i(1, 4), [])
	var d := _director(m)
	assert_true(m.interact_terminal().ok, "download")
	_advance(d, 0.05)
	assert_eq(_count(d, "terminal"), 1, "terminal")
	assert_true(walk_to(m, Vector2i(7, 5)) and m.state.mission_complete, "extracted")
	_advance(d, 0.5)
	assert_eq(_count(d, "extraction"), 1, "extraction")

	var caught := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(3, 1), Vector2i.LEFT)])
	var d2 := _director(caught)
	cycle_turn(caught)
	cycle_turn(caught)
	_advance(d2, 0.05)
	assert_true(caught.state.mission_failed, "captured")
	assert_eq(_count(d2, "capture"), 1, "capture cue")

	var seen := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(6, 2), Vector2i.LEFT)])
	var d3 := _director(seen)
	assert_eq(count_events(seen, "spotted"), 0, "setup: hidden behind the closed door")
	seen.interact_door(Vector2i(4, 2))
	cycle_turn(seen)
	_advance(d3, 0.05)
	assert_true(count_events(seen, "spotted") >= 1, "setup: the guard spots the player")
	assert_eq(_count(d3, "detect"), 1, "one detection cue")
	await _free(d3)
	_advance(d2, 2.0)
	assert_eq(d2.music_levels(), AudioDirector.MUSIC_ENDED_FAILURE, "music falls silent after capture")
	await _free(d)
	await _free(d2)


func test_music_follows_alert_and_never_changes_state() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	var d := _director(m)
	assert_eq(d.music_levels(), AudioDirector.MUSIC_LEVELS[MissionState.Alert.NORMAL], "calm at start")
	m.state.alert_level = MissionState.Alert.CONFIRMED # setup shortcut
	m.state.log_event("alert", "test", {"alert_from": MissionState.Alert.NORMAL, "alert_to": MissionState.Alert.CONFIRMED})
	var before: Dictionary = m.state.to_dict()
	_advance(d, 0.1)
	assert_eq(_count(d, "alert_confirmed"), 1, "confirmed-intrusion cue")
	var mid: Array = d.music_levels()
	assert_true(mid[1] > 0.0 and mid[1] < 0.5, "tension fades in, not a jump")
	_advance(d, 2.0)
	assert_eq(d.music_levels(), AudioDirector.MUSIC_LEVELS[MissionState.Alert.CONFIRMED], "tension layer up, calm down")
	assert_eq(m.state.to_dict(), before, "audio never changes game state")
	await _free(d)


func test_scene_ui_sounds_and_restart() -> void:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	var d: AudioDirector = main._audio
	main._select_mode(main.Mode.QUIET)
	assert_eq(d.played.back(), "ui_click", "mode change clicks")
	main._on_interact_pressed() # nothing next to the spawn
	assert_eq(d.played.back(), "ui_refuse", "refusal sound")
	main._select_mode(main.Mode.WALK)
	main._move(Vector2i.RIGHT)
	d.advance(0.2)
	assert_eq(_count(d, "step_walk"), 1, "footstep")
	main._on_undo_pressed()
	d.advance(0.2)
	assert_eq([d.played.back(), _count(d, "step_walk")], ["undo", 1], "undo sound, no footstep back")
	main._on_end_turn_pressed()
	d.advance(0.05)
	assert_true(d.played.has("turn_end") and d.played.has("turn_start"), "turn sounds")
	var count := d.played.size()
	main._on_restart_pressed()
	d.advance(0.5)
	assert_eq(d.played.slice(count), ["ui_confirm"], "restart: one confirmation, no replayed events")
	main.queue_free()
	await tree.process_frame
