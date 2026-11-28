extends "res://tests/test_case.gd"
## Gameplay HUD: radial action wheel (Q / short right click, outside click dismisses, selection,
## availability), mouse targeting (click twice, right click cancels), contextual takedowns (E or a
## click, adjacent only), capture-tile warning and safe mouse paths, the HUD visibility toggle, and a
## complete mission played with the mouse alone (menus included).

const App = preload("res://scenes/app.gd")
const KeyBindings = preload("res://scenes/ui/key_bindings.gd")
const MissionState = preload("res://core/mission_state.gd")
const StealthRoute = preload("res://tests/stealth_route.gd")
const MAIN_SCENE := "res://scenes/main.tscn"

## Guard (4,3) facing right in the open room: front (capture) tile (5,3), rear (3,3).
const GUARD_POS := Vector2i(4, 3)


func _launch(level := "greybox") -> Control:
	tree.root.size = Vector2i(1280, 720)
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.level_id = level
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _close(node: Node) -> void:
	tree.paused = false
	node.queue_free()
	await tree.process_frame


func _key(main: Control, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func _mouse(target: Control, button: MouseButton, at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	target._gui_input(e)


## Left click on a map tile, as the map receives it.
func _click_tile(main: Control, tile: Vector2i) -> void:
	_mouse(main._map_view, MOUSE_BUTTON_LEFT, main._map_view.tile_rect_px(tile).get_center(), true)


## Short right click (press and release, no drag) on the map.
func _right_click(main: Control, at: Vector2) -> void:
	_mouse(main._map_view, MOUSE_BUTTON_RIGHT, at, true)
	_mouse(main._map_view, MOUSE_BUTTON_RIGHT, at, false)


## Opens the wheel with a right click and clicks the segment `id`.
func _wheel_select(main: Control, id: String) -> void:
	_right_click(main, Vector2(640, 360))
	var items: Array = main._wheel.items
	for i in items.size():
		if items[i]["id"] == id:
			_mouse(main._wheel, MOUSE_BUTTON_LEFT, main._wheel.segment_center(i), true)
			return


func _swap(main: Control, m: Mission) -> Mission:
	main.mission = m # logic-only swap (the map view keeps drawing the old mission)
	main._refresh()
	return m


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node
	for c in node.get_children():
		var b := _find_button(c, text)
		if b != null:
			return b
	return null


func test_wheel_opens_at_the_centre_and_closes_without_acting() -> void:
	var main := _launch()
	var m: Mission = main.mission
	var before: Dictionary = m.state.to_dict()
	_right_click(main, Vector2(640, 360))
	assert_true(main.wheel_open(), "short right click opens the wheel")
	assert_eq(main._wheel.center, Vector2(640, 360), "at the screen centre")
	assert_eq((main._wheel.items as Array).map(func(i): return i["id"]), ["walk", "quiet", "sprint", "decoy", "stun", "takedown"], "modes and gear")
	_mouse(main._wheel, MOUSE_BUTTON_LEFT, Vector2(1200, 80), true)
	assert_true(not main.wheel_open(), "a click outside closes it")
	assert_eq(m.state.to_dict(), before, "without moving the player or spending anything")
	_right_click(main, Vector2(4, 700))
	assert_eq(main._wheel.center, Vector2(640, 360), "a right click at the screen edge still opens it at the centre")
	_mouse(main._wheel, MOUSE_BUTTON_RIGHT, Vector2(10, 10), true)
	assert_true(not main.wheel_open(), "right click closes it")
	_key(main, KEY_Q)
	assert_true(main.wheel_open(), "Q opens it")
	_key(main, KEY_Q)
	assert_true(not main.wheel_open(), "Q closes it")
	main._wheel_button.emit_signal("pressed")
	assert_true(main.wheel_open(), "the HUD wheel button opens it")
	_key(main, KEY_ESCAPE)
	assert_true(not main.wheel_open(), "Esc closes it (and does not pause)")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	await _close(main)


## Real event routing (Viewport.push_input), as the OS delivers mouse input: the wheel must cover
## the screen, take hover and clicks, and keep them from the map until it closes.
func _push_motion(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	tree.root.push_input(e)


func _push_click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = button
		e.pressed = pressed
		tree.root.push_input(e)


func test_wheel_receives_real_mouse_input_and_blocks_the_map() -> void:
	var main := _launch("research")
	await tree.process_frame
	var m: Mission = main.mission
	var before: Dictionary = m.state.to_dict()
	var map_point: Vector2 = main._map_view.tile_rect_px(Vector2i(6, 10)).get_center()
	_push_motion(map_point)
	assert_true(main._map_view.move_preview.size() > 0, "setup: hovering the map previews a path")
	_push_click(map_point, MOUSE_BUTTON_RIGHT)
	assert_true(main.wheel_open(), "a real right click opens the wheel")
	assert_eq(main._wheel.size, main.size, "the open wheel covers the whole screen")
	assert_true(main._map_view.move_preview.is_empty() and main._map_view._hover == main._map_view.NO_TILE, "map hover and path preview cleared")
	_push_motion(main._wheel.segment_center(1))
	assert_eq(tree.root.gui_get_hovered_control(), main._wheel, "the wheel is the control under the mouse")
	assert_eq(main._wheel.hovered, 1, "hovering a segment highlights it")
	assert_true(main._map_view._hover == main._map_view.NO_TILE and main._map_view.move_preview.is_empty(), "the map sees no hover while the wheel is open")
	_push_click(main._wheel.segment_center(1))
	assert_true(not main.wheel_open() and main._mode_label.text.contains("QUIET"), "a click selects quiet and closes the wheel")
	_push_click(map_point, MOUSE_BUTTON_RIGHT)
	_push_click(Vector2(40, 650))
	assert_true(not main.wheel_open(), "a click outside closes it")
	assert_eq([m.state.player_pos, m.state.ap], [before["player_pos"], before["ap"]], "no gameplay action from any of these clicks")
	_push_motion(map_point + Vector2(1, 0))
	assert_true(main._map_view._hover != main._map_view.NO_TILE, "normal map input after closing")
	await _close(main)


func test_wheel_and_descriptions_fit_every_supported_size() -> void:
	var main := _launch()
	var font: Font = main._wheel.get_theme_default_font()
	for window in [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080)]:
		for scale in [0.8, 0.9, 1.0, 1.15, 1.3]:
			tree.root.size = window
			tree.root.content_scale_factor = scale
			await tree.process_frame
			main.open_wheel()
			var wheel: Control = main._wheel
			var screen := Rect2(Vector2.ZERO, wheel.size)
			var ring := Rect2(wheel.center - Vector2.ONE * (wheel.OUTER + 30.0), Vector2.ONE * (wheel.OUTER + 30.0) * 2.0)
			assert_true(screen.encloses(ring), "%s at %d%%: ring inside %s" % [window, roundi(scale * 100), wheel.size])
			for item in wheel.items:
				for caption in [String(item["detail"]), String(item["reason"])]:
					if not caption.is_empty():
						assert_true(screen.encloses(wheel.caption_rect(font, caption)), "%s at %d%%: '%s' fits" % [window, roundi(scale * 100), caption.left(30)])
			wheel.close()
	tree.root.content_scale_factor = 1.0
	tree.root.size = Vector2i(1280, 720)
	await _close(main)


func test_wheel_selects_modes_and_explains_unavailable_gear() -> void:
	var main := _launch()
	_wheel_select(main, "quiet")
	assert_true(not main.wheel_open() and main._mode_label.text.contains("QUIET"), "quiet selected, wheel closed")
	_wheel_select(main, "sprint")
	_wheel_select(main, "sprint")
	assert_true(main._mode_label.text.contains("SPRINT 2 tiles"), "sprint again shortens it, as the 3 key does")
	var stun: Dictionary = main.wheel_items()[4]
	assert_true(not stun["available"] and not String(stun["reason"]).is_empty(), "stun unavailable here, with the reason")
	_wheel_select(main, "stun")
	assert_true(main.wheel_open() and main._targeting == main.NOT_TARGETING, "unavailable gear keeps the wheel open, nothing starts")
	main._wheel.close()
	_wheel_select(main, "decoy")
	assert_true(not main.wheel_open() and main._targeting == ActionSystem.Equipment.DECOY, "decoy targeting from the wheel")
	await _close(main)


func test_mouse_targeting_confirm_and_cancel() -> void:
	var main := _launch()
	var m: Mission = main.mission
	_wheel_select(main, "decoy")
	assert_true(main._target_confirm.visible and main._target_cancel.visible, "banner offers confirm and cancel")
	_right_click(main, Vector2(640, 360))
	assert_true(main._targeting == main.NOT_TARGETING and not main.wheel_open(), "right click cancels targeting (no wheel)")
	_wheel_select(main, "decoy")
	var pick: Vector2i = main._map_view.targets[main._map_view.targets.size() - 1]
	_click_tile(main, pick)
	assert_eq([main._map_view.cursor, m.state.decoy_charges], [pick, 2], "first click selects")
	_click_tile(main, pick)
	assert_eq(m.state.decoy_charges, 1, "second click on the same tile confirms")
	_wheel_select(main, "decoy")
	main._target_confirm.emit_signal("pressed")
	assert_eq(m.state.decoy_charges, 0, "CONFIRM button uses the selected target")
	await _close(main)


func test_right_drag_pans_without_opening_the_wheel() -> void:
	var main := _launch("research")
	await tree.process_frame
	var view: Control = main._map_view
	view.zoom_step(1, view.size / 2.0)
	view.zoom_step(1, view.size / 2.0)
	var origin: Vector2 = view.grid_origin
	_mouse(view, MOUSE_BUTTON_RIGHT, Vector2(600, 300), true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(560, 300)
	motion.relative = Vector2(-40, 0)
	view._gui_input(motion)
	_mouse(view, MOUSE_BUTTON_RIGHT, Vector2(560, 300), false)
	assert_true(view.grid_origin != origin, "right drag pans the zoomed map")
	assert_true(not main.wheel_open(), "a drag is not a click: no wheel")
	await _close(main)


func test_contextual_takedown_by_key_and_click() -> void:
	var main := _launch()
	var m := _swap(main, room_mission(Vector2i(3, 3), [guard_spec(1, GUARD_POS, Vector2i.RIGHT)]))
	assert_true(main._interact_button.visible and main._interact_button.text.begins_with("Take down G1"), "offered (%s)" % main._interact_button.text)
	_key(main, KEY_E)
	assert_eq([m.state.guards[0].state, m.state.ap], [Guard.State.INCAPACITATED, m.rules.ap_per_turn - m.rules.takedown_cost], "E takes it down: same AP and rules as the gear")
	var c := _swap(main, room_mission(Vector2i(3, 3), [guard_spec(1, GUARD_POS, Vector2i.RIGHT)]))
	_click_tile(main, GUARD_POS)
	assert_eq(c.state.guards[0].state, Guard.State.INCAPACITATED, "clicking the guard from behind takes it down")
	var far := _swap(main, room_mission(Vector2i(1, 3), [guard_spec(1, GUARD_POS, Vector2i.RIGHT)]))
	var before: Dictionary = far.state.to_dict()
	_click_tile(main, GUARD_POS)
	assert_eq(far.state.to_dict(), before, "a distant guard is not approached")
	assert_true(main._log_label.text.contains("in the way"), "explained")
	var side := _swap(main, room_mission(Vector2i(4, 2), [guard_spec(1, GUARD_POS, Vector2i.RIGHT)]))
	assert_true(not main._interact_button.visible, "beside the guard: no takedown offered")
	_click_tile(main, GUARD_POS)
	assert_eq(side.state.guards[0].state, Guard.State.PATROL, "and a click does nothing to it")
	await _close(main)


func test_capture_tiles_are_marked_and_mouse_paths_avoid_them() -> void:
	var main := _launch()
	var m := _swap(main, room_mission(Vector2i(1, 3), [guard_spec(1, GUARD_POS, Vector2i.UP)]))
	var front := GUARD_POS + Vector2i.UP
	assert_eq(m.capture_tiles(), [front] as Array[Vector2i], "the front tile is a capture tile")
	var path: Array[Vector2i] = main.click_path(Vector2i(7, 2))
	assert_true(not path.is_empty() and not path.has(front), "the mouse path goes around it (%s)" % [path])
	main._on_map_tile_hovered(front)
	assert_true(main._map_view.move_preview.is_empty() and not main._map_view.move_hazard.is_empty(), "hovering it previews a red, refused route")
	var before: Dictionary = m.state.to_dict()
	_click_tile(main, front)
	assert_eq(m.state.to_dict(), before, "clicking it does not move the player")
	assert_true(main._log_label.text.contains("capture tile"), "explained")
	# Keyboard movement stays deliberate and the rule stays authoritative.
	var k := _swap(main, room_mission(Vector2i(3, 2), [guard_spec(1, GUARD_POS, Vector2i.UP)]))
	assert_true(k.state.guards[0].sees_player and not k.state.mission_failed, "setup: seen diagonally, not captured")
	_key(main, KEY_D)
	assert_true(k.state.mission_failed, "a deliberate key step onto the capture tile is still a capture")
	await _close(main)


func test_hud_toggle_frees_the_screen_and_comes_back() -> void:
	var main := _launch("research")
	await tree.process_frame
	var fitted: float = main._map_view.tile_px
	_key(main, KEY_V)
	assert_true(main.hud_hidden() and not main._status_panel.visible and not main._command_bar.visible and not main._system_bar.visible, "V hides the HUD rows")
	assert_true(main._hud_restore.is_visible_in_tree() and main._mini_wheel.is_visible_in_tree() and main._mini_ap.is_visible_in_tree(), "minimal HUD: restore button, wheel button and AP counter remain")
	assert_true(main._mini_ap_label.text == main._ap_label.text and main._mini_wheel.text == "[Q]", "they show the AP and the wheel key")
	main._click_move(Vector2i(10, 15))
	assert_true(main._mini_ap_label.text.begins_with("AP  %d / %d" % [main.mission.state.ap, main.mission.rules.ap_per_turn]) and main._mini_ap_pips.pips == main.mission.state.ap, "the AP counter updates")
	main._mini_wheel.emit_signal("pressed")
	assert_true(main.wheel_open(), "the minimal wheel button opens the wheel")
	main._wheel.close()
	await tree.process_frame
	assert_true(main._map_view.tile_px >= fitted, "the map may use the whole screen")
	main._hud_restore.emit_signal("pressed")
	assert_true(not main.hud_hidden() and main._status_panel.visible and not main._hud_restore.visible, "the restore button brings it back")
	main._hud_button.emit_signal("pressed")
	assert_true(main.hud_hidden(), "so does the HUD button")
	await _close(main)


func test_compact_hud_controls_work_with_the_mouse() -> void:
	var main := _launch()
	var m: Mission = main.mission
	main._info_button.emit_signal("pressed")
	assert_true(main._info_panel.visible and main._objective_label.text.contains("OBJECTIVE"), "objectives expand")
	main._ticker.emit_signal("pressed")
	assert_true(main._comms_panel.visible, "the message ticker expands security comms")
	main._patrols_button.emit_signal("pressed")
	assert_true(main._map_view.show_patrols, "patrol preview button")
	_click_tile(main, Vector2i(2, 1))
	main._undo_button.emit_signal("pressed")
	assert_eq(m.state.player_pos, Vector2i(1, 1), "undo button")
	main._end_turn_button.emit_signal("pressed")
	assert_eq(m.state.turn, 2, "End Turn button")
	await _close(main)


## The whole mission with the mouse only: menus, briefing, movement (incl. quiet mode via the
## wheel), a door, the terminal, ending turns, pausing, and the results screen.
func test_complete_mission_with_the_mouse_only() -> void:
	tree.root.size = Vector2i(1280, 720)
	var app: Control = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	app.transition_time = 0.0
	app.results_delay = 0.0
	app.settings_path = "user://test_mouse_only.cfg"
	app.level_id = "security"
	tree.root.add_child(app)
	_find_button(app._screens[App.Screen.MAIN], "START MISSION").emit_signal("pressed")
	_find_button(app._screens[App.Screen.BRIEFING], "BEGIN INFILTRATION").emit_signal("pressed")
	var main: Control = app.game
	assert_true(main != null, "mission started from the menus")
	main.enemy_phase_delay = 0.0
	main._menu_button.emit_signal("pressed")
	assert_eq(app.current_screen(), App.Screen.PAUSE, "HUD menu button pauses")
	_find_button(app._screens[App.Screen.PAUSE], "RESUME").emit_signal("pressed")
	assert_eq(app.current_screen(), App.Screen.NONE, "resumed")
	var m: Mission = main.mission
	var quiet := false
	for command in StealthRoute.SECURITY_ROUTE:
		var turn: int = m.state.turn
		match command[0]:
			"W", "Q":
				if (command[0] == "Q") != quiet:
					quiet = command[0] == "Q"
					_wheel_select(main, "quiet" if quiet else "walk")
				_click_tile(main, m.state.player_pos + StealthRoute.DIRS[command[2]])
			"O":
				_click_tile(main, m.state.player_pos + StealthRoute.DIRS[command[2]])
			"T":
				_click_tile(main, m.map.terminal)
			"E":
				main._end_turn_button.emit_signal("pressed")
				assert_eq(m.state.turn, turn + 1, "End Turn button")
		if m.state.mission_failed:
			break
	assert_true(m.state.mission_complete and count_events(m, "spotted") == 0, "mission completed undetected with the mouse")
	assert_eq(app.current_screen(), App.Screen.RESULTS, "results screen")
	_find_button(app._screens[App.Screen.RESULTS], "MAIN MENU").emit_signal("pressed")
	await tree.process_frame
	assert_eq(app.current_screen(), App.Screen.MAIN, "back at the main menu")
	await _close(app)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_mouse_only.cfg"))


func test_new_bindings_are_remappable_and_old_saves_stay_valid() -> void:
	KeyBindings.reset_all()
	assert_eq([KeyBindings.primary("patrols"), KeyBindings.primary("wheel"), KeyBindings.primary("hud")], [KEY_P, KEY_Q, KEY_V], "defaults: P, Q, V")
	# A save from an earlier version may hold patrols on a key the new actions now use: it falls back.
	assert_eq(KeyBindings.apply({"patrols": KEY_Q}), {}, "conflicting old entry dropped")
	assert_eq(KeyBindings.primary("patrols"), KEY_P, "patrols keeps P")
	assert_eq(KeyBindings.rebind("wheel", KEY_X), "", "the wheel key can be remapped")
	var main := _launch()
	_key(main, KEY_X)
	assert_true(main.wheel_open(), "and the new key opens it")
	assert_true(main._wheel_button.text.contains("[X]"), "the HUD shows it")
	await _close(main)
	KeyBindings.reset_all()
