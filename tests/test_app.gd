extends "res://tests/test_case.gd"
## M5D application shell: main menu -> briefing -> mission, pause menu (resume, restart with
## confirmation, abandon), results for extraction and capture, persistent settings, screens.

const App = preload("res://scenes/app.gd")
const AudioSettings = preload("res://scenes/audio/audio_settings.gd")
const Controls = preload("res://scenes/ui/controls.gd")
const GameSettings = preload("res://scenes/ui/game_settings.gd")
const StealthRoute = preload("res://tests/stealth_route.gd")
const APP_SCENE := "res://scenes/app.tscn"
const SETTINGS := "user://test_settings.cfg"


func _launch(level := "greybox") -> Control:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var app: Control = (load(APP_SCENE) as PackedScene).instantiate()
	app.transition_time = 0.0
	app.results_delay = 0.0
	app.settings_path = SETTINGS
	app.level_id = level
	tree.root.size = Vector2i(1280, 720)
	tree.root.add_child(app)
	return app


func _close(app: Control) -> void:
	tree.paused = false
	app.queue_free()
	await tree.process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))


func _key(target: Node, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	target._unhandled_input(event)


func _texts(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for c in node.get_children():
		out += _texts(c)
	return out


func test_boots_to_main_menu_and_starts_through_the_briefing() -> void:
	var app := _launch()
	assert_eq(app.current_screen(), App.Screen.MAIN, "main menu first")
	var menu := _texts(app._screens[App.Screen.MAIN])
	for item in ["START MISSION", "SETTINGS", "HOW TO PLAY", "CREDITS", "EXIT"]:
		assert_true(menu.contains(item), "main menu has %s" % item)
	assert_true(app.game == null and app._menu_audio != null, "no mission yet; menu music")
	app._on_start_pressed()
	assert_eq(app.current_screen(), App.Screen.BRIEFING, "briefing before the mission")
	assert_true(_texts(app._screens[App.Screen.BRIEFING]).contains("OBJECTIVES"), "briefing lists objectives")
	_key(app, KEY_ESCAPE)
	assert_eq(app.current_screen(), App.Screen.MAIN, "Esc goes back")
	app._on_start_pressed()
	app.start_mission()
	assert_true(app.game != null and app.game.level_id == "greybox", "mission running")
	assert_eq(app.current_screen(), App.Screen.NONE, "no menu over the game")
	assert_true(app._menu_audio == null and not app._backdrop.visible, "menu music and backdrop give way to the game")
	await _close(app)


func test_pause_resume_restart_and_abandon() -> void:
	var app := _launch()
	app.start_mission()
	var game: Control = app.game
	_key(game, KEY_D)
	assert_eq(game.mission.state.player_pos, Vector2i(2, 1), "playing")
	_key(game, KEY_ESCAPE)
	assert_true(app.current_screen() == App.Screen.PAUSE and tree.paused, "Esc pauses")
	assert_true(_texts(app._screens[App.Screen.PAUSE]).contains("RETURN TO MAIN MENU"), "pause menu items")
	_key(app, KEY_ESCAPE)
	assert_true(app.current_screen() == App.Screen.NONE and not tree.paused, "Esc resumes")
	game._on_menu_pressed()
	assert_eq(app.current_screen(), App.Screen.PAUSE, "Menu button pauses too")
	app._open_sub(App.Screen.SETTINGS)
	_key(app, KEY_ESCAPE)
	assert_eq(app.current_screen(), App.Screen.PAUSE, "settings from the pause menu return to it")
	app._restart_from_pause()
	assert_true(not tree.paused and game.confirm_open(), "restart asks for confirmation mid-mission (D-46)")
	assert_eq(game.mission.state.player_pos, Vector2i(2, 1), "nothing restarted yet")
	_key(game, KEY_ENTER)
	assert_eq(game.mission.state.player_pos, Vector2i(1, 1), "confirmed restart")
	game._on_menu_pressed()
	app._ask_abandon()
	assert_eq(app.current_screen(), App.Screen.ABANDON, "leaving a mission asks first")
	_key(app, KEY_ESCAPE)
	assert_eq(app.current_screen(), App.Screen.PAUSE, "cancel returns to the pause menu")
	app._ask_abandon()
	app.return_to_menu()
	await tree.process_frame
	assert_true(app.game == null and app.current_screen() == App.Screen.MAIN and not tree.paused, "back at the main menu")
	assert_true(app._menu_audio != null and app._backdrop.visible, "menu music and backdrop again")
	await _close(app)


func test_results_after_extraction_and_retry() -> void:
	var app := _launch("research")
	app.start_mission()
	assert_eq(StealthRoute.play_route(app.game.mission, StealthRoute.RESEARCH_ROUTE), -1, "route completes")
	assert_true(app.current_screen() == App.Screen.RESULTS and tree.paused, "results screen")
	var text := _texts(app._screens[App.Screen.RESULTS])
	assert_true(text.contains("EXTRACTION SUCCESSFUL") and text.contains("SECURED") and text.contains("Times detected       0"), "debrief (%s)" % text)
	app._retry()
	assert_true(app.current_screen() == App.Screen.NONE and not tree.paused, "retry returns to the game")
	assert_eq(app.game.mission.state.turn, 1, "fresh mission, no confirmation needed after the end")
	await _close(app)


func test_results_after_capture() -> void:
	var app := _launch()
	app.start_mission()
	var helper = preload("res://tests/test_stealth_and_replay.gd").new()
	assert_true(helper.provoke_capture(app.game.mission), "captured")
	var text := _texts(app._screens[App.Screen.RESULTS])
	assert_true(app.current_screen() == App.Screen.RESULTS and text.contains("OPERATIVE CAPTURED"), "capture results")
	app.return_to_menu()
	await tree.process_frame
	assert_eq(app.current_screen(), App.Screen.MAIN, "main menu from the results")
	await _close(app)


func test_settings_apply_and_persist() -> void:
	var app := _launch()
	assert_eq(app.settings.display_mode, GameSettings.DisplayMode.FULLSCREEN, "fullscreen by default")
	app.set_volume(AudioSettings.Channel.MUSIC, 0.4)
	app.set_volume(AudioSettings.Channel.SFX, 0.0)
	app.set_display_mode(GameSettings.DisplayMode.WINDOWED)
	app.set_resolution(Vector2i(1600, 900))
	app.set_vsync(false)
	app.set_ui_scale(1.15)
	assert_true(absf(AudioSettings.get_volume(AudioSettings.Channel.MUSIC) - 0.4) < 0.001 and AudioSettings.get_volume(AudioSettings.Channel.SFX) == 0.0, "volumes applied")
	assert_true(absf(tree.root.content_scale_factor - 1.15) < 0.0001, "interface scale applied")
	assert_true(not app._resolution_option.disabled, "window size selectable in windowed mode")
	var loaded := GameSettings.new()
	loaded.path = SETTINGS
	loaded.load_settings()
	assert_eq([loaded.display_mode, loaded.resolution, loaded.vsync, loaded.ui_scale, loaded.volumes[AudioSettings.Channel.MUSIC]],
			[GameSettings.DisplayMode.WINDOWED, Vector2i(1600, 900), false, 1.15, 0.4], "saved to disk")
	app.reset_settings()
	assert_eq([app.settings.display_mode, app.settings.ui_scale, AudioSettings.get_volume(AudioSettings.Channel.SFX)], [GameSettings.DisplayMode.FULLSCREEN, 1.0, 1.0], "defaults restored")
	assert_eq(tree.root.content_scale_factor, 1.0, "scale restored")
	# Damaged or hand-edited files fall back to defaults.
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", 9)
	cfg.set_value("display", "resolution", Vector2i(5, 5))
	cfg.set_value("display", "ui_scale", 7.0)
	cfg.set_value("audio", "music", 3.0)
	cfg.save(SETTINGS)
	loaded.load_settings()
	assert_eq([loaded.display_mode, loaded.resolution, loaded.ui_scale, loaded.volumes[AudioSettings.Channel.MUSIC]],
			[GameSettings.DisplayMode.FULLSCREEN, Vector2i(1280, 720), 1.0, 1.0], "invalid values fall back")
	await _close(app)


func test_hud_fits_at_the_largest_interface_scale() -> void:
	var app := _launch("research")
	app.start_mission()
	var largest: float = GameSettings.UI_SCALES[GameSettings.UI_SCALES.size() - 1]
	var logical := Vector2(1280, 720) / largest
	var game: Control = app.game
	# Widest case: an interaction is offered, so the command row shows all its buttons.
	game._interact_button.visible = true
	var top: float = game._status_panel.get_combined_minimum_size().x + game._system_bar.get_combined_minimum_size().x + 24.0
	var bottom: float = game._command_bar.get_combined_minimum_size().x + 0.4 * logical.x + 16.0
	assert_true(top <= logical.x, "status row and system buttons (%.0f px) fit %.0f px" % [top, logical.x])
	assert_true(bottom <= logical.x, "command row and message ticker (%.0f px) fit" % bottom)
	assert_true(game._status_panel.get_combined_minimum_size().y + 4.0 <= game.HUD_TOP and game._command_bar.get_combined_minimum_size().y + 4.0 <= game.HUD_BOTTOM, "rows inside their bands")
	await _close(app)


func test_map_snaps_to_physical_pixels_at_any_scale() -> void:
	var app := _launch("research")
	app.set_ui_scale(1.15) # a non-integer pixel scale, like 1920 x 1080 over the 1280 x 720 base
	app.start_mission()
	await tree.process_frame
	var view: Control = app.game._map_view
	var s: float = view._pixel_scale()
	assert_true(absf(s - 1.15) < 0.001, "setup: pixel scale %.3f" % s)
	var phys: float = view.tile_px * s
	assert_true(absf(phys - roundf(phys)) < 0.01 and int(roundf(phys)) % 8 == 0, "tile is a multiple of 8 screen pixels (%.2f)" % phys)
	var origin: Vector2 = view.grid_origin * s
	assert_true(origin.distance_to(origin.round()) < 0.01, "grid origin on the pixel grid (%s)" % origin)
	view.zoom_step(1, view.size / 2.0)
	phys = view.tile_px * s
	assert_true(view.is_zoomed() and int(roundf(phys)) % 8 == 0, "zoom steps snap too (%.2f)" % phys)
	var tile := Vector2i(3, 4)
	assert_eq(view.tile_at_point(view.tile_rect_px(tile).get_center()), tile, "picking matches drawing")
	await _close(app)


func test_reference_screens_use_the_current_controls() -> void:
	var app := _launch()
	var how_to := _texts(app._screens[App.Screen.HOW_TO])
	for group in Controls.GROUPS:
		assert_true(how_to.contains(group[0]), "How to Play has the %s section" % group[0])
		for entry in group[1]:
			assert_true(how_to.contains(entry[1]), "How to Play lists '%s'" % entry[1])
			for key in Controls.entry_keys(entry):
				assert_true(how_to.contains(key), "key cap %s" % key)
	for tab in Controls.TABS:
		assert_true(how_to.contains(tab), "field manual tab %s" % tab)
		for card in Controls.manual(tab):
			assert_true(how_to.contains(card[0]), "manual card %s" % card[0])
			for paragraph in String(card[1]).split("\n"):
				assert_true(how_to.contains(paragraph), "card text shown (%s)" % paragraph)
			assert_true(not String(card[1]).contains("{"), "every placeholder filled in %s" % card[0])
	app._open_sub(App.Screen.HOW_TO)
	await tree.process_frame
	assert_eq(app.manual_tab(), 0, "opens on the first tab")
	assert_true(app._manual_pages[0].visible and not app._manual_pages[3].visible, "one page at a time")
	var right := InputEventKey.new()
	right.physical_keycode = KEY_RIGHT
	right.pressed = true
	for i in 3:
		app._input(right)
	assert_true(app.manual_tab() == 3 and app._manual_pages[3].visible, "Right walks to the Controls tab")
	app._manual_buttons[1].emit_signal("pressed")
	assert_eq(app.manual_tab(), 1, "clicking a tab opens it")
	app.show_manual_tab(3)
	await tree.process_frame
	await tree.process_frame
	var frame: Control = (app._screens[App.Screen.HOW_TO] as Control).get_child(0)
	assert_true(frame.get_combined_minimum_size().y <= 720.0, "the manual fits the window (%.0f px)" % frame.get_combined_minimum_size().y)
	var scroll: ScrollContainer = app._scrolls[App.Screen.HOW_TO][0]
	var down := InputEventKey.new()
	down.physical_keycode = KEY_PAGEDOWN
	down.pressed = true
	app._input(down)
	assert_true(scroll.scroll_vertical > 0, "Page Down scrolls the Controls tab")
	var game: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(game)
	assert_eq(game._help_label.text, Controls.help_text(), "the in-game panel uses the same reference")
	for group in Controls.GROUPS:
		assert_true(game._help_label.text.contains(group[0]), "in-game panel groups by %s" % group[0])
	game.queue_free()
	assert_true(_texts(app._screens[App.Screen.CREDITS]).contains("Godot Engine"), "credits include the engine licence")
	await _close(app)
