extends "res://tests/test_case.gd"
## Main scene smoke test: launches headless, HUD mirrors authoritative state, input mapping
## (acceptance criteria 1 and 15, automated portion). Visual appearance is verified manually.

const MAIN_SCENE := "res://scenes/main.tscn"


func _launch() -> Control:
	var main_path: String = ProjectSettings.get_setting("application/run/main_scene")
	assert_eq(main_path, MAIN_SCENE, "project main scene")
	var packed: PackedScene = load(MAIN_SCENE)
	assert_true(packed != null, "main scene loads")
	var main: Control = packed.instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _key(main: Control, keycode: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	event.echo = echo
	main._unhandled_input(event)


func _hud_matches_state(main: Control, context: String) -> void:
	var s = main.mission.state
	assert_eq(main._turn_label.text, "TURN  %d" % s.turn, context + ": turn label")
	assert_true(main._ap_label.text.begins_with("AP  %d / 3" % s.ap), context + ": AP label '%s'" % main._ap_label.text)
	var files_text: String = "FILES  ACQUIRED" if s.files_acquired else "FILES  NOT ACQUIRED"
	assert_eq(main._files_label.text, files_text, context + ": files label")


func test_main_scene_launches_and_hud_tracks_state() -> void:
	var main := _launch()
	await tree.process_frame
	assert_true(main.is_inside_tree(), "main scene in tree")
	assert_true(main.mission != null, "mission created")
	assert_eq(main.mission.state.player_pos, Vector2i(1, 1), "player at spawn")
	_hud_matches_state(main, "initial")

	_key(main, KEY_D)
	assert_eq(main.mission.state.player_pos, Vector2i(2, 1), "D moves right")
	_hud_matches_state(main, "after move")

	_key(main, KEY_W) # wall above
	assert_eq(main.mission.state.ap, 2, "wall bump costs nothing")
	assert_true(main._log_label.text.contains("[DENIED]"), "invalid action feedback shown")

	_key(main, KEY_ENTER)
	_hud_matches_state(main, "after end turn")
	assert_eq(main.mission.state.turn, 2, "Enter ends the turn")

	_key(main, KEY_R)
	assert_eq(main.mission.state.player_pos, Vector2i(1, 1), "R restarts")
	_hud_matches_state(main, "after restart")
	main.queue_free()
	await tree.process_frame


func test_echo_key_events_do_not_move() -> void:
	var main := _launch()
	_key(main, KEY_RIGHT)
	_key(main, KEY_RIGHT, true)
	_key(main, KEY_RIGHT, true)
	assert_eq(main.mission.state.player_pos, Vector2i(2, 1), "held-key repeats ignored")
	assert_eq(main.mission.state.ap, 2, "only one AP spent")
	main.queue_free()
	await tree.process_frame


func test_end_turn_button_disabled_outside_player_phase() -> void:
	var main := _launch()
	main.enemy_phase_delay = 10.0 # keep the transition pending
	main._on_end_turn_pressed()
	assert_true(main._end_turn_button.disabled, "End Turn disabled during enemy phase")
	assert_true(main._status_label.text.contains("ENEMY"), "enemy phase shown")
	_key(main, KEY_RIGHT)
	assert_eq(main.mission.state.player_pos, Vector2i(1, 1), "no movement during enemy phase")
	main._on_restart_pressed()
	assert_true(not main._end_turn_button.disabled, "restart returns control to the player")
	main.queue_free()
	await tree.process_frame


func test_victory_shown_and_input_locked() -> void:
	var main := _launch()
	var m = main.mission
	walk_to(m, terminal_access_tile(m))
	cycle_turn(m)
	_key(main, KEY_E)
	assert_true(m.state.files_acquired, "E accesses terminal")
	_hud_matches_state(main, "after terminal")
	walk_to(m, m.map.extraction)
	assert_true(m.state.mission_complete, "mission complete")
	assert_true(main._status_label.text.contains("MISSION COMPLETE"), "victory banner shown")
	var pos: Vector2i = m.state.player_pos
	_key(main, KEY_LEFT)
	assert_eq(m.state.player_pos, pos, "movement locked after victory")
	main.queue_free()
	await tree.process_frame
