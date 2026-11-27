extends "res://tests/test_case.gd"
## M3A.1 undo controls in the real main scene: Z (M5D default; was Ctrl+Z), button state, status text, and
## unavailability while targeting, during the enemy phase and after the mission ends.

const MAIN_SCENE := "res://scenes/main.tscn"


func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.level_id = "security" # fixture: these tests were written for the M3B security facility
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _key(main: Control, keycode: Key, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	event.ctrl_pressed = ctrl
	main._unhandled_input(event)


func _close(main: Control) -> void:
	main.queue_free()
	await tree.process_frame


func test_z_undoes_safe_movement() -> void:
	var main := _launch()
	var m = main.mission
	assert_true(main._undo_button.disabled, "nothing to undo at start")
	assert_true(main._undo_label.text.contains("no movement"), "status explains")
	_key(main, KEY_D)
	_key(main, KEY_S)
	assert_true(not main._undo_button.disabled, "undo enabled after safe moves")
	assert_true(main._undo_label.text.contains("2 moves can be undone"), "count shown")
	_key(main, KEY_Z)
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(2, 1), 3], "Z (the default undo key) undid the last move")
	assert_true(main._undo_button.text.contains("[Z]"), "button names the key")
	main._on_undo_pressed()
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(1, 1), 4], "button undid the first move")
	assert_true(main._log_label.text.contains("Undid walk"), "undo logged")
	_key(main, KEY_D)
	_key(main, KEY_Z, true)
	assert_eq(m.state.ap, 4, "Ctrl+Z still reaches undo (modifiers are ignored)")
	await _close(main)


func test_undo_unavailable_while_targeting() -> void:
	var main := _launch()
	var m = main.mission
	_key(main, KEY_D)
	_key(main, KEY_F)
	assert_true(main._undo_button.disabled, "button disabled while targeting")
	assert_true(main._undo_label.text.contains("while targeting"), "status explains")
	_key(main, KEY_Z, true)
	main._on_undo_pressed()
	assert_eq(m.state.player_pos, Vector2i(2, 1), "no undo while targeting")
	_key(main, KEY_ESCAPE)
	assert_true(not main._undo_button.disabled, "available again after cancelling")
	await _close(main)


func test_equipment_lock_is_explained() -> void:
	var main := _launch()
	_key(main, KEY_D)
	_key(main, KEY_F)
	_key(main, KEY_ENTER) # decoy
	assert_true(main._undo_button.disabled, "earlier move locked")
	assert_true(main._undo_label.text.contains("locked: Equipment used"), "reason shown")
	_key(main, KEY_Z, true)
	assert_true(main._log_label.text.contains("Cannot undo: Equipment used"), "rejection explained in the log")
	await _close(main)


func test_undo_unavailable_in_enemy_phase_and_after_mission() -> void:
	var main := _launch()
	var m = main.mission
	main.enemy_phase_delay = 10.0 # keep the enemy phase pending
	_key(main, KEY_D)
	main._on_end_turn_pressed()
	assert_true(main._undo_button.disabled, "disabled in the enemy phase")
	assert_true(main._undo_label.text.contains("enemy phase"), "status explains")
	main.restart_mission()
	main.enemy_phase_delay = 0.0
	assert_true(main._undo_label.text.contains("no movement"), "restart clears undo")
	var helper = preload("res://tests/test_stealth_and_replay.gd").new()
	assert_true(helper.provoke_capture(m), "captured")
	assert_true(main._undo_button.disabled, "disabled after defeat")
	assert_true(main._undo_label.text.contains("mission over"), "status explains")
	await _close(main)
