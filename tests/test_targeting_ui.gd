extends "res://tests/test_case.gd"
## Equipment targeting mode in the real main scene (D-31; M3A acceptance criteria 5 and 14, HUD).

const MAIN_SCENE := "res://scenes/main.tscn"
const MissionState = preload("res://core/mission_state.gd")


func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.level_id = "security" # fixture: these tests were written for the M3B security facility
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _key(main: Control, keycode: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	event.shift_pressed = shift
	main._unhandled_input(event)


func _close(main: Control) -> void:
	main.queue_free()
	await tree.process_frame


func test_cancel_targeting_changes_nothing() -> void:
	var main := _launch()
	var m = main.mission
	var before: Dictionary = m.state.to_dict()
	_key(main, KEY_F)
	assert_true(main._status_label.text.contains("TARGETING DECOY"), "decoy targeting shown")
	assert_true(main._map_view.targets.size() > 0, "valid targets highlighted")
	assert_eq(main._map_view.cursor, main._map_view.targets[0], "cursor on the nearest target")
	assert_true(main._help_label.text.contains("Range 1-4"), "restrictions explained")
	_key(main, KEY_TAB)
	_key(main, KEY_TAB, true)
	_key(main, KEY_ESCAPE)
	assert_eq(main._targeting, main.NOT_TARGETING, "targeting closed")
	assert_eq(main._map_view.targets.size(), 0, "highlights cleared")
	assert_eq(m.state.to_dict(), before, "authoritative state unchanged by targeting and cancel")
	assert_true(main._log_label.text.contains("cancelled"), "cancellation logged")
	await _close(main)


func test_targeting_blocks_movement_and_turn_end() -> void:
	var main := _launch()
	var m = main.mission
	_key(main, KEY_F)
	var pos: Vector2i = m.state.player_pos
	_key(main, KEY_D)
	_key(main, KEY_S)
	assert_eq(m.state.player_pos, pos, "movement keys cycle targets instead of moving")
	assert_eq(m.state.ap, m.rules.ap_per_turn, "no AP spent")
	assert_true(main._end_turn_button.disabled, "End Turn disabled while targeting")
	main._on_end_turn_pressed()
	_key(main, KEY_E)
	assert_eq(m.state.phase, MissionState.Phase.PLAYER, "turn not ended")
	assert_eq(m.state.turn, 1, "still turn 1")
	_key(main, KEY_ENTER) # confirms the decoy, never ends the turn
	assert_eq(m.state.phase, MissionState.Phase.PLAYER, "Enter confirmed the target, turn continues")
	assert_eq(m.state.decoy_charges, 1, "decoy used")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 1, "1 AP spent")
	assert_eq(main._targeting, main.NOT_TARGETING, "targeting closed after use")
	assert_true(not main._end_turn_button.disabled, "End Turn available again")
	await _close(main)


func test_keyboard_cycling_selects_confirmed_target() -> void:
	var main := _launch()
	var m = main.mission
	_key(main, KEY_F)
	var targets: Array[Vector2i] = main._map_view.targets.duplicate()
	_key(main, KEY_TAB)
	_key(main, KEY_TAB)
	_key(main, KEY_LEFT)
	assert_eq(main._map_view.cursor, targets[1], "Tab, Tab, Left lands on the second target")
	_key(main, KEY_ENTER)
	assert_true(main._log_label.text.contains("Decoy deployed at (%d, %d)" % [targets[1].x, targets[1].y]), "decoy placed at the selected tile")
	await _close(main)


func test_mouse_selects_only_valid_targets() -> void:
	var main := _launch()
	var m = main.mission
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = main._map_view.tile_rect_px(Vector2i(2, 1)).get_center()
	main._map_view._gui_input(click)
	assert_eq(m.state.player_pos, Vector2i(2, 1), "outside targeting a click moves the player (M5D mouse movement, D-24)")
	_key(main, KEY_F)
	var targets: Array[Vector2i] = main._map_view.targets
	var pick: Vector2i = targets[targets.size() - 1]
	click.position = main._map_view.tile_rect_px(pick).get_center()
	main._map_view._gui_input(click)
	assert_eq(main._map_view.cursor, pick, "click selects a highlighted tile")
	click.position = main._map_view.tile_rect_px(Vector2i(0, 0)).get_center()
	main._map_view._gui_input(click)
	assert_eq(main._map_view.cursor, pick, "click on a wall keeps the selection")
	assert_true(main._log_label.text.contains("Not a valid DECOY target"), "invalid click explained")
	assert_eq(m.state.decoy_charges, 2, "selection alone spends nothing")
	_key(main, KEY_ENTER)
	assert_eq(m.state.decoy_charges, 1, "Enter confirms the clicked target")
	await _close(main)


func test_unavailable_equipment_is_rejected() -> void:
	var main := _launch()
	var m = main.mission
	_key(main, KEY_G)
	assert_eq(main._targeting, main.NOT_TARGETING, "stun with no guard in range does not enter targeting")
	assert_true(main._log_label.text.contains("STUN: no valid target"), "reason shown")
	_key(main, KEY_T)
	assert_true(main._log_label.text.contains("TAKEDOWN: no valid target"), "takedown reason shown")
	var step := 0
	while m.state.ap > 0: # drain any budget by walking back and forth
		_key(main, KEY_D if step % 2 == 0 else KEY_A)
		step += 1
	assert_eq(m.state.ap, 0, "AP spent by moving")
	_key(main, KEY_F)
	assert_eq(main._targeting, main.NOT_TARGETING, "no targeting without AP")
	assert_true(main._log_label.text.contains("Not enough AP"), "AP reason shown")
	assert_eq(m.state.decoy_charges, 2, "nothing spent")
	await _close(main)


func test_equipment_hud_and_restart_during_targeting() -> void:
	var main := _launch()
	var m = main.mission
	assert_true(main.wheel_items()[3]["info"].contains("2/2"), "decoy charges shown (action wheel)")
	assert_true(main.wheel_items()[4]["info"].contains("1/1"), "stun charges shown")
	assert_true(main.wheel_items()[5]["info"].contains("2 AP"), "takedown cost shown")
	_key(main, KEY_F)
	_key(main, KEY_ENTER)
	assert_true(main.wheel_items()[3]["info"].contains("1/2"), "charge count updates")
	_key(main, KEY_F)
	_key(main, KEY_R)
	_key(main, KEY_ENTER) # confirm (D-46)
	assert_eq(main._targeting, main.NOT_TARGETING, "restart exits targeting")
	assert_eq(m.state.decoy_charges, 2, "restart restores inventory")
	assert_true(main.wheel_items()[3]["info"].contains("2/2"), "wheel shows restored inventory")
	var g = m.state.guards[0]
	g.state = Guard.State.INCAPACITATED
	g.incapacitated_remaining = 2
	main._refresh()
	assert_true(main._guards_label.text.contains("G1  INCAPACITATED"), "incapacitated state listed as text")
	await _close(main)
