extends "res://tests/test_case.gd"
## Main scene smoke test: launches headless, HUD mirrors authoritative state, input mapping
## (acceptance criteria 1 and 15, automated portion). Visual appearance is verified manually.

const MAIN_SCENE := "res://scenes/main.tscn"


func _launch() -> Control:
	var main_path: String = ProjectSettings.get_setting("application/run/main_scene")
	assert_eq(main_path, "res://scenes/app.tscn", "project main scene: the menu shell (M5D), which hosts this gameplay screen")
	var packed: PackedScene = load(MAIN_SCENE)
	assert_true(packed != null, "main scene loads")
	var main: Control = packed.instantiate()
	main.level_id = "security" # fixture: these tests were written for the M3B security facility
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
	assert_true(main._ap_label.text.begins_with("AP  %d / %d" % [s.ap, main.mission.rules.ap_per_turn]), context + ": AP label '%s'" % main._ap_label.text)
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
	assert_eq(main.mission.state.ap, main.mission.rules.ap_per_turn - 1, "wall bump costs nothing")
	assert_true(main._log_label.text.contains("[DENIED]"), "invalid action feedback shown")

	_key(main, KEY_ENTER)
	assert_eq(main.mission.state.turn, 1, "Enter no longer ends the turn (it only confirms targets)")
	_key(main, KEY_SPACE)
	_hud_matches_state(main, "after end turn")
	assert_eq(main.mission.state.turn, 2, "Space ends the turn")

	_key(main, KEY_R)
	assert_true(main.confirm_open() and main.mission.state.turn == 2, "R asks for confirmation mid-mission (D-46)")
	_key(main, KEY_ESCAPE)
	assert_true(not main.confirm_open() and main.mission.state.turn == 2, "Esc cancels: nothing restarted")
	_key(main, KEY_R)
	_key(main, KEY_ENTER)
	assert_eq(main.mission.state.player_pos, Vector2i(1, 1), "R + Enter restarts")
	_hud_matches_state(main, "after restart")
	main.queue_free()
	await tree.process_frame


func test_echo_key_events_do_not_move() -> void:
	var main := _launch()
	_key(main, KEY_RIGHT)
	_key(main, KEY_RIGHT, true)
	_key(main, KEY_RIGHT, true)
	assert_eq(main.mission.state.player_pos, Vector2i(2, 1), "held-key repeats ignored")
	assert_eq(main.mission.state.ap, main.mission.rules.ap_per_turn - 1, "only one AP spent")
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
	main.restart_mission()
	assert_true(not main._end_turn_button.disabled, "restart returns control to the player")
	main.queue_free()
	await tree.process_frame


func test_victory_shown_and_input_locked() -> void:
	var main := _launch()
	var m = main.mission
	# The scene plays the security facility (M3B): follow its undetected reference route up to
	# the terminal command, then access the terminal with the E key.
	var StealthRoute := preload("res://tests/stealth_route.gd")
	var route: Array[String] = StealthRoute.SECURITY_ROUTE
	var terminal_index := route.find("T")
	assert_eq(StealthRoute.play_route(m, route, terminal_index), -1, "route to the terminal accepted")
	_key(main, KEY_E)
	assert_true(m.state.files_acquired, "E accesses terminal")
	_hud_matches_state(main, "after terminal")
	assert_eq(StealthRoute.play_route(m, route, -1, terminal_index + 1), -1, "rest of the route accepted")
	assert_true(m.state.mission_complete, "mission complete")
	assert_true(main._status_label.text.contains("MISSION COMPLETE"), "victory banner shown")
	var pos: Vector2i = m.state.player_pos
	_key(main, KEY_LEFT)
	assert_eq(m.state.player_pos, pos, "movement locked after victory")
	main.queue_free()
	await tree.process_frame


func test_movement_mode_controls() -> void:
	var main := _launch()
	var m = main.mission
	assert_true(main._mode_label.text.contains("WALK"), "walk mode by default")
	_key(main, KEY_2)
	assert_true(main._mode_label.text.contains("QUIET"), "2 selects quiet")
	assert_true(main.wheel_items()[1]["active"] and main._mode_icon.icon_name == "quiet", "quiet shown as selected (wheel and HUD)")
	_key(main, KEY_D)
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "quiet move via keyboard costs 2 AP")
	main._on_end_turn_pressed()
	_key(main, KEY_3)
	assert_true(main._mode_label.text.contains("SPRINT 3 tiles"), "3 selects sprint (3 tiles)")
	_key(main, KEY_3)
	assert_true(main._mode_label.text.contains("SPRINT 2 tiles"), "pressing 3 again shortens the sprint")
	_key(main, KEY_D)
	assert_eq(m.state.player_pos, Vector2i(4, 1), "sprinted 2 tiles from (2,1)")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "sprint costs 2 AP")
	_key(main, KEY_1)
	assert_true(main._mode_label.text.contains("WALK"), "1 returns to walk")
	main.restart_mission()
	_key(main, KEY_3)
	assert_true(main._mode_label.text.contains("SPRINT 3 tiles"), "restart resets sprint length")
	main.queue_free()
	await tree.process_frame


func test_guard_status_and_capture_presentation() -> void:
	var main := _launch()
	var m = main.mission
	assert_true(main._guards_label.text.contains("G1  PATROL"), "guard states listed as text")
	# Deterministic capture on the greybox: walk toward G1 until spotted, then wait.
	var StealthTest := preload("res://tests/test_stealth_and_replay.gd")
	var helper = StealthTest.new()
	assert_true(helper.provoke_capture(m), "capture sequence")
	assert_true(main._status_label.text.contains("CAPTURED"), "defeat banner shown")
	assert_true(main._objective_label.text.contains("Failed"), "objective shows failure")
	assert_true(main._log_label.text.contains("captured you"), "capture in event log")
	assert_true(main._log_label.text.contains("[RESULT] Captured."), "results line on defeat (D-38)")
	var pos: Vector2i = m.state.player_pos
	_key(main, KEY_UP)
	_key(main, KEY_DOWN)
	assert_eq(m.state.player_pos, pos, "movement locked after capture")
	_key(main, KEY_R)
	assert_true(not m.state.mission_failed, "R restarts after capture")
	assert_eq(main._status_label.text, "", "banner cleared")
	assert_true(main._guards_label.text.contains("G2  PATROL"), "guards reset")
	main.queue_free()
	await tree.process_frame
