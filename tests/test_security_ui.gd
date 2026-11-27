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


func test_door_interaction_with_e() -> void:
	var main := _launch()
	var m = main.mission
	m.state.player_pos = Vector2i(4, 4) # setup: next to the open corridor door (5,4)
	main._refresh()
	assert_eq(main._interact_button.text, "Close door [E]\n1 AP", "action bar names the action and cost")
	assert_true(not main._interact_button.disabled, "available")
	_key(main, KEY_E)
	assert_eq(m.map.door_state(Vector2i(5, 4)), MissionMap.DoorState.CLOSED, "door closed")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 1, "1 AP")
	assert_true(main._log_label.text.contains("[DOOR] You closed the door at (5, 4)"), "door message")
	assert_true(main._undo_label.text.contains("Door state changed"), "rollback lock explained")
	await _close(main)


func test_door_refusals_are_explained() -> void:
	var main := _launch()
	var m = main.mission
	_key(main, KEY_E)
	assert_true(main._log_label.text.contains("Nothing to interact with here"), "reason")
	m.state.player_pos = Vector2i(9, 4) # setup: next to the locked door (9,5) only
	main._refresh()
	assert_true(main._interact_button.text.begins_with("Door locked") and main._interact_button.disabled, "shown, not usable")
	_key(main, KEY_E)
	assert_true(main._log_label.text.contains("locked"), "locked reason")
	assert_eq(m.state.ap, m.rules.ap_per_turn, "nothing spent")
	await _close(main)


## The exact key sequence documented in TESTING.md (M3B checklist item 11) wins undetected.
func test_documented_key_route_wins_undetected() -> void:
	var main := _launch()
	var m = main.mission
	var keys := {"S": KEY_S, "D": KEY_D, "W": KEY_W, "E": KEY_E, "1": KEY_1, "2": KEY_2, "Space": KEY_SPACE}
	var turns := ["S D D D Space", "S S D D Space", "W D D D Space", "2 W Space", "E Space", "Space",
			"2 D Space", "1 S S E S Space", "S S S"]
	for turn in turns:
		for k in turn.split(" "):
			_key(main, keys[k])
	assert_true(m.state.mission_complete, "documented keys complete the mission")
	assert_true(m.state.alert_level != MissionState.Alert.CONFIRMED, "never confirmed intrusion")
	assert_eq(count_events(m, "spotted") + count_events(m, "camera"), 0, "never seen")
	await _close(main)


## Contextual interaction picks what the player faces if usable, otherwise a fixed order.
func test_interaction_prefers_the_faced_object() -> void:
	var main := _launch()
	# Setup: a door above, a door to the left, the intel to the right and the terminal below.
	main.mission = Mission.new(["#######", "#..D..#", "#.DSI.#", "#..T..#", "#....E#", "#######"])
	var expect := {Vector2i.DOWN: "terminal", Vector2i.RIGHT: "intel", Vector2i.UP: "door", Vector2i.LEFT: "door"}
	for f in expect:
		main._facing = f
		var c: Dictionary = main._interaction()
		assert_eq(c["kind"], expect[f], "facing %s" % f)
		if c["kind"] == "door":
			assert_eq(c["tile"], main.mission.state.player_pos + f, "the faced door")
	main.mission = Mission.new(["#######", "#..L..#", "#..SI.#", "#..T..#", "#....E#", "#######"])
	main._facing = Vector2i.UP
	assert_eq(main._interaction()["kind"], "terminal", "a faced locked door yields to the first usable object (terminal, intel, doors)")
	main.mission.state.ap = 1
	assert_eq(main._interaction()["label"], "Door locked", "nothing usable: the faced object, to explain why")
	main.queue_free()
	await tree.process_frame
