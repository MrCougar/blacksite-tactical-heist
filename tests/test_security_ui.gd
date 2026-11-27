extends "res://tests/test_case.gd"
## M3B HUD in the real main scene (security facility): alert indicator, security messages,
## door targeting with Q, door refusals.

const MAIN_SCENE := "res://scenes/main.tscn"
const MissionState = preload("res://core/mission_state.gd")


func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.level_id = "security" # fixture: these tests were written for the M3B security facility
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _key(main: Control, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func _close(main: Control) -> void:
	main.queue_free()
	await tree.process_frame


func test_scene_plays_the_security_facility() -> void:
	var main := _launch()
	var m = main.mission
	assert_eq(m.state.cameras.size(), 2, "two cameras")
	assert_eq(m.map.doors.size(), 3, "three doors")
	assert_true(main._alert_label.text.contains("ALERT 0") and main._alert_label.text.contains("NORMAL"), "alert shown as text")
	assert_true(main._alert_label.text.contains("[ - ]"), "and as a symbol")
	await _close(main)


func test_alert_indicator_and_security_messages() -> void:
	var main := _launch()
	var m = main.mission
	m.state.player_pos = Vector2i(1, 5) # setup: just outside CAM1's view
	_key(main, KEY_S) # (1,6): CAM1 sees the player
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "confirmed intrusion")
	assert_true(main._alert_label.text.contains("ALERT 2") and main._alert_label.text.contains("CONFIRMED INTRUSION"), "indicator updated")
	assert_true(main._alert_label.text.contains("[!!!]"), "symbol updated")
	assert_true(main._alert_label.tooltip_text.contains("CAM1"), "escalation reason available")
	assert_true(main._log_label.text.contains("[CAMERA] CAM1 spotted you"), "camera message")
	assert_true(main._log_label.text.contains("[SECURITY] Facility alert: CONFIRMED INTRUSION"), "alert message")
	await _close(main)


func test_door_targeting_with_q() -> void:
	var main := _launch()
	var m = main.mission
	m.state.player_pos = Vector2i(4, 4) # setup: next to the open corridor door (5,4)
	main._refresh()
	var before: Dictionary = m.state.to_dict()
	_key(main, KEY_Q)
	assert_eq(main._targeting, main.DOOR_ACTION, "door targeting")
	assert_eq(main._map_view.cursor, Vector2i(5, 4), "the adjacent door is selected")
	assert_true(main._door_button.button_pressed, "door button shows the mode")
	_key(main, KEY_ESCAPE)
	assert_eq(m.state.to_dict(), before, "cancel changes nothing")
	_key(main, KEY_Q)
	_key(main, KEY_ENTER)
	assert_eq(m.map.door_state(Vector2i(5, 4)), MissionMap.DoorState.CLOSED, "door closed")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 1, "1 AP")
	assert_true(main._log_label.text.contains("[DOOR] You closed the door at (5, 4)"), "door message")
	assert_true(main._undo_label.text.contains("Door state changed"), "rollback lock explained")
	await _close(main)


func test_door_refusals_are_explained() -> void:
	var main := _launch()
	var m = main.mission
	_key(main, KEY_Q)
	assert_eq(main._targeting, main.NOT_TARGETING, "no door nearby")
	assert_true(main._log_label.text.contains("No door directly next to you"), "reason")
	m.state.player_pos = Vector2i(9, 4) # setup: next to the locked door (9,5) only
	_key(main, KEY_Q)
	assert_eq(main._targeting, main.NOT_TARGETING, "locked door cannot be targeted")
	assert_true(main._log_label.text.contains("locked"), "locked reason")
	assert_eq(m.state.ap, m.rules.ap_per_turn, "nothing spent")
	await _close(main)


## The exact key sequence documented in TESTING.md (M3B checklist item 11) wins undetected.
func test_documented_key_route_wins_undetected() -> void:
	var main := _launch()
	var m = main.mission
	var keys := {"S": KEY_S, "D": KEY_D, "W": KEY_W, "E": KEY_E, "Q": KEY_Q, "1": KEY_1, "2": KEY_2, "Enter": KEY_ENTER, "Space": KEY_SPACE}
	var turns := ["S D D D Space", "S S D D Space", "W D D D Space", "2 W Space", "E Space", "Space",
			"2 D Space", "1 S S Q Enter S Space", "S S S"]
	for turn in turns:
		for k in turn.split(" "):
			_key(main, keys[k])
	assert_true(m.state.mission_complete, "documented keys complete the mission")
	assert_true(m.state.alert_level != MissionState.Alert.CONFIRMED, "never confirmed intrusion")
	assert_eq(count_events(m, "spotted") + count_events(m, "camera"), 0, "never seen")
	await _close(main)
