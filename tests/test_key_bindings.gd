extends "res://tests/test_case.gd"
## M5D keyboard remapping: InputMap actions with defaults (undo on Z), rebinding with conflict
## checks, capture in Settings > Controls, persistence, invalid saved bindings, reset, and every key
## reference (HUD, Help panel, How to Play) following the active bindings.

const App = preload("res://scenes/app.gd")
const Controls = preload("res://scenes/ui/controls.gd")
const GameSettings = preload("res://scenes/ui/game_settings.gd")
const KeyBindings = preload("res://scenes/ui/key_bindings.gd")
const SETTINGS := "user://test_bindings.cfg"


func _launch() -> Control:
	var app: Control = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	app.transition_time = 0.0
	app.settings_path = SETTINGS
	app.level_id = "greybox" # spawn (1,1), corridor to the right
	tree.root.add_child(app)
	return app


func _close(app: Control) -> void:
	tree.paused = false
	app.queue_free()
	await tree.process_frame
	KeyBindings.reset_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))


func _press(target: Node, keycode: Key, method := "_unhandled_input") -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	target.call(method, event)


func _texts(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for c in node.get_children():
		out += _texts(c)
	return out


func test_defaults_are_unique_and_undo_is_z() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	KeyBindings.reset_all()
	assert_eq(KeyBindings.primary("undo"), KEY_Z, "undo on Z")
	var seen := {}
	for entry in KeyBindings.ACTIONS:
		for k in KeyBindings.keys(entry[0]):
			assert_true(not seen.has(k), "%s bound once (also %s)" % [KeyBindings.key_name(k), seen.get(k, "")])
			assert_true(not (k in KeyBindings.RESERVED), "%s is not a reserved key" % KeyBindings.key_name(k))
			seen[k] = entry[0]


func test_rebind_refuses_conflicts_and_drives_the_game() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var app := _launch()
	app.start_mission()
	var game: Control = app.game
	var before := KeyBindings.overrides()
	assert_true(app.rebind_key("interact", KEY_W).contains("Move up"), "W is taken by Move up")
	assert_true(app.rebind_key("interact", KEY_UP).contains("Move up"), "fixed alternates count too")
	assert_true(app.rebind_key("interact", KEY_ENTER).contains("reserved"), "Enter is reserved")
	assert_true(not app.rebind_key("interact", KEY_SHIFT).is_empty(), "a modifier alone is refused")
	assert_eq(KeyBindings.overrides(), before, "refusals change nothing")
	assert_eq(app.rebind_key("move_right", KEY_K), "", "K is free")
	_press(game, KEY_D)
	assert_eq(game.mission.state.player_pos, Vector2i(1, 1), "the old key no longer moves")
	_press(game, KEY_K)
	assert_eq(game.mission.state.player_pos, Vector2i(2, 1), "the new key moves")
	_press(game, KEY_RIGHT)
	assert_eq(game.mission.state.player_pos, Vector2i(3, 1), "the arrow alternate still works")
	assert_eq(app.rebind_key("undo", KEY_D), "", "a freed key can be reused")
	_press(game, KEY_D)
	assert_eq(game.mission.state.player_pos, Vector2i(2, 1), "D now undoes")
	await _close(app)


func test_references_follow_the_bindings() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var app := _launch()
	app.start_mission()
	var game: Control = app.game
	app.rebind_key("interact", KEY_K)
	app.rebind_key("undo", KEY_U)
	assert_true(game._interact_button.text.contains("[K]") and game._undo_button.text.contains("[U]"), "HUD buttons")
	game._toggle_help()
	assert_true(game._help_label.text.contains("[K] Interact") and game._help_label.text.contains("[U] Undo"), "Help panel")
	var how_to := _texts(app._screens[App.Screen.HOW_TO])
	assert_true(how_to.contains("1 AP (K)") and how_to.contains("undone (U)"), "How to Play rules text")
	assert_true(not how_to.contains("(E)") and not how_to.contains("Ctrl+Z"), "no stale keys")
	await _close(app)


func test_capture_in_settings_saves_and_reloads() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var app := _launch()
	app._open_controls()
	assert_eq(app.current_screen(), App.Screen.CONTROLS, "Controls page")
	app._begin_capture("decoy")
	_press(app, KEY_ESCAPE, "_input")
	assert_eq(KeyBindings.primary("decoy"), KEY_F, "Esc cancels the capture")
	app._begin_capture("decoy")
	_press(app, KEY_SHIFT, "_input")
	assert_eq(app._capturing, "decoy", "a modifier alone keeps waiting")
	_press(app, KEY_G, "_input")
	assert_true(app._binding_status.text.contains("Stun"), "conflict explained (%s)" % app._binding_status.text)
	app._begin_capture("decoy")
	_press(app, KEY_B, "_input")
	assert_eq([KeyBindings.primary("decoy"), app._binding_buttons["decoy"].text], [KEY_B, "B"], "captured and shown")
	# Swap W and S through a free key, as a player would.
	app.rebind_key("move_up", KEY_I)
	app.rebind_key("move_down", KEY_W)
	app.rebind_key("move_up", KEY_S)
	var saved := GameSettings.new()
	saved.path = SETTINGS
	saved.load_settings()
	assert_eq(saved.bindings, {"decoy": KEY_B, "move_up": KEY_S, "move_down": KEY_W}, "saved to disk")
	await _close(app)
	var again := GameSettings.new()
	again.path = SETTINGS
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "decoy", KEY_B)
	cfg.set_value("controls", "move_up", KEY_S)
	cfg.set_value("controls", "move_down", KEY_W)
	cfg.save(SETTINGS)
	var relaunched := _launch()
	assert_eq([KeyBindings.primary("decoy"), KeyBindings.primary("move_up"), KeyBindings.primary("move_down")], [KEY_B, KEY_S, KEY_W], "restored on launch, swap included")
	relaunched._open_controls()
	relaunched.reset_bindings()
	assert_true(KeyBindings.overrides().is_empty() and KeyBindings.primary("decoy") == KEY_F, "reset to defaults")
	again.load_settings()
	assert_true(again.bindings.is_empty(), "the reset is saved")
	await _close(relaunched)


func test_invalid_saved_bindings_fall_back_safely() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "no_such_action", KEY_K) # unknown action
	cfg.set_value("controls", "decoy", "V") # wrong type
	cfg.set_value("controls", "stun", KEY_ENTER) # reserved
	cfg.set_value("controls", "takedown", -5) # not a key
	cfg.set_value("controls", "interact", KEY_W) # taken by Move up
	cfg.set_value("controls", "comms", KEY_MASK_SHIFT | KEY_K) # modifier combination
	cfg.set_value("controls", "patrols", KEY_O) # valid
	cfg.save(SETTINGS)
	var app := _launch()
	for action in ["decoy", "stun", "takedown", "interact", "comms"]:
		assert_true(KeyBindings.is_default(action), "%s keeps its default" % action)
	assert_eq(KeyBindings.primary("patrols"), KEY_O, "the valid entry applies")
	assert_eq(app.settings.bindings, {"patrols": KEY_O}, "only the valid entry is kept")
	# Two saved entries on the same key: the second is refused and keeps its default.
	assert_eq(KeyBindings.apply({"decoy": KEY_K, "stun": KEY_K}), {"decoy": KEY_K}, "conflicting entries")
	assert_eq(KeyBindings.primary("stun"), KEY_G, "stun keeps G")
	await _close(app)
