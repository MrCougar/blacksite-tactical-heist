extends Control
## M5D application shell (project main scene): main menu, mission briefing, settings, how to play,
## credits, pause menu, results screens and fade transitions around the gameplay screen
## (scenes/main.tscn). Presentation only; the gameplay screen keeps all game input and rules.
##
## Pausing uses the scene tree's pause: the gameplay screen (and its enemy-phase timer and
## animation) stops; this shell and the audio director keep running.

const AudioDirector = preload("res://scenes/audio/audio_director.gd")
const AudioSettings = preload("res://scenes/audio/audio_settings.gd")
const Controls = preload("res://scenes/ui/controls.gd")
const GameSettings = preload("res://scenes/ui/game_settings.gd")
const IconView = preload("res://scenes/ui/icon_view.gd")
const ManualDiagram = preload("res://scenes/ui/manual_diagram.gd")
const KeyBindings = preload("res://scenes/ui/key_bindings.gd")
const MapView = preload("res://scenes/map_view.gd")
const Mission = preload("res://core/mission.gd")
const MissionState = preload("res://core/mission_state.gd")
const Palette = preload("res://scenes/palette.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
const UiStyle = preload("res://scenes/ui/ui_style.gd")

const GAME_SCENE := "res://scenes/main.tscn"
## Up / Down scroll step on the reference screens.
const SCROLL_LINE := 48.0
## Field manual (How to Play): page height, and the space the rest of its frame needs.
const MANUAL_HEIGHT := 300.0
const MANUAL_CHROME := 230.0

enum Screen { NONE, MAIN, BRIEFING, SETTINGS, HOW_TO, CREDITS, PAUSE, ABANDON, RESULTS, CONTROLS }

## Fade duration (each half); tests set 0 for synchronous transitions.
var transition_time: float = 0.25
## Pause after the mission ends before the results screen (lets the capture or extraction play).
var results_delay: float = 1.6
## Level for new missions (tests choose fixtures).
var level_id: String = "research"
## Settings file; tests point it at a scratch file before the shell enters the tree.
var settings_path: String = GameSettings.DEFAULT_PATH
var settings := GameSettings.new()
## The gameplay screen while a mission is running, else null.
var game: Control

var _screen: Screen = Screen.NONE
var _screens := {}
var _focus := {}
## Screen to return to from Settings / How to Play / Credits.
var _return_to: Screen = Screen.MAIN
var _game_holder: Control
var _backdrop: Control
var _dim: ColorRect
var _fade: ColorRect
var _menu_audio: AudioDirector
var _busy := false
var _finish_id := 0
var _results_title: Label
var _results_body: Label
var _results_flavour: Label
var _resolution_option: OptionButton
## Shows the window's actual size in physical pixels next to the display mode.
var _display_info: Label
var _display_option: OptionButton
var _vsync_check: CheckButton
var _scale_option: OptionButton
var _volume_sliders := {}
var _volume_labels := {}
## Screen -> [ScrollContainer, space the rest of its frame needs, largest height].
var _scrolls := {}
## Key remapping (Settings > Controls): the action waiting for a key, or "".
var _capturing: String = ""
var _binding_buttons := {}
var _binding_alts := {}
var _binding_status: Label
## Field manual tabs (How to Play).
var _manual_tab := 0
var _manual_buttons: Array = []
var _manual_pages: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit_scrolls)
	get_window().size_changed.connect(_sync_settings_ui)
	theme = UiStyle.make_theme()
	settings.path = settings_path
	settings.load_settings()
	settings.apply_audio()
	settings.apply_controls()
	settings.apply_display(get_window())

	var bg := ColorRect.new()
	bg.color = Color("#05070a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_game_holder = Control.new()
	_game_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	_game_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_game_holder)
	_backdrop = _build_backdrop()
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.01, 0.02, 0.72)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	_screens[Screen.MAIN] = _build_main_menu()
	_screens[Screen.BRIEFING] = _build_briefing()
	_screens[Screen.SETTINGS] = _build_settings()
	_screens[Screen.HOW_TO] = _build_how_to()
	_screens[Screen.CREDITS] = _build_credits()
	_screens[Screen.PAUSE] = _build_pause()
	_screens[Screen.ABANDON] = _build_abandon()
	_screens[Screen.RESULTS] = _build_results()
	_screens[Screen.CONTROLS] = _build_controls()
	for screen in _screens:
		layer.add_child(_screens[screen])
		_screens[screen].visible = false
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_start_menu_audio()
	show_screen(Screen.MAIN)


## Key capture for remapping comes first. Up / Down / Page Up / Page Down scroll the reference
## screens (before focus navigation sees them).
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and not _capturing.is_empty():
		get_viewport().set_input_as_handled()
		if key.pressed and not key.echo:
			_capture_key(key)
		return
	if key == null or not key.pressed or _busy or not (_screen in [Screen.HOW_TO, Screen.CREDITS]):
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if _screen == Screen.HOW_TO and code in [KEY_LEFT, KEY_RIGHT]:
		show_manual_tab(_manual_tab + (1 if code == KEY_RIGHT else -1))
		get_viewport().set_input_as_handled()
		return
	var scroll: ScrollContainer = _scrolls[_screen][0]
	var step := 0.0
	match code:
		KEY_UP: step = -SCROLL_LINE
		KEY_DOWN: step = SCROLL_LINE
		KEY_PAGEUP: step = -scroll.size.y * 0.9
		KEY_PAGEDOWN: step = scroll.size.y * 0.9
		_: return
	scroll.scroll_vertical += roundi(step)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _busy:
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code != KEY_ESCAPE:
		return
	match _screen:
		Screen.PAUSE:
			resume()
		Screen.SETTINGS, Screen.HOW_TO, Screen.CREDITS:
			_back()
		Screen.CONTROLS:
			_ui("ui_cancel")
			show_screen(Screen.SETTINGS)
		Screen.BRIEFING:
			_ui("ui_cancel")
			show_screen(Screen.MAIN)
		Screen.ABANDON:
			_ui("ui_cancel")
			show_screen(Screen.PAUSE)
		_:
			return
	get_viewport().set_input_as_handled()


func current_screen() -> Screen:
	return _screen


func show_screen(screen: Screen) -> void:
	_screen = screen
	for s in _screens:
		_screens[s].visible = s == screen
	_dim.visible = game != null and screen != Screen.NONE
	_backdrop.visible = game == null
	if _focus.has(screen) and is_inside_tree():
		(_focus[screen] as Control).grab_focus()


# --- Flow ---------------------------------------------------------------------------------------

func start_mission() -> void:
	_ui("ui_confirm")
	_transition(_open_game)


func _open_game() -> void:
	if _menu_audio != null:
		_menu_audio.queue_free()
		_menu_audio = null
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	game.level_id = level_id
	game.pause_requested.connect(pause)
	game.mission_finished.connect(_on_mission_finished)
	_game_holder.add_child(game)
	show_screen(Screen.NONE)


func pause() -> void:
	if game == null or _screen != Screen.NONE or _busy:
		return
	_ui("ui_click")
	get_tree().paused = true
	show_screen(Screen.PAUSE)


func resume() -> void:
	_ui("ui_cancel")
	get_tree().paused = false
	show_screen(Screen.NONE)


## Pause menu: back to the mission, where a mission in progress asks for confirmation (D-46).
func _restart_from_pause() -> void:
	get_tree().paused = false
	show_screen(Screen.NONE)
	game._on_restart_pressed()


func _ask_abandon() -> void:
	_ui("ui_click")
	if game.mission.state.phase == MissionState.Phase.ENDED:
		return_to_menu()
	else:
		show_screen(Screen.ABANDON)


func return_to_menu() -> void:
	_ui("ui_confirm")
	_transition(_close_game)


func _close_game() -> void:
	get_tree().paused = false
	_finish_id += 1
	if game != null:
		game.queue_free()
		game = null
	_start_menu_audio()
	show_screen(Screen.MAIN)


func _on_mission_finished(_success: bool) -> void:
	_finish_id += 1
	var id := _finish_id
	if results_delay <= 0.0:
		_show_results(id)
	else:
		get_tree().create_timer(results_delay, false).timeout.connect(_show_results.bind(id))


func _show_results(id: int) -> void:
	# A restart or a return to the menu during the delay cancels it.
	if id != _finish_id or game == null or game.mission.state.phase != MissionState.Phase.ENDED:
		return
	_fill_results()
	get_tree().paused = true
	show_screen(Screen.RESULTS)


func _retry() -> void:
	_ui("ui_confirm")
	get_tree().paused = false
	_finish_id += 1
	show_screen(Screen.NONE)
	game.restart_mission() # the mission has ended: nothing to confirm


func _open_sub(screen: Screen) -> void:
	_ui("ui_click")
	_return_to = _screen
	show_screen(screen)


func _back() -> void:
	_ui("ui_cancel")
	show_screen(_return_to)


func _quit() -> void:
	get_tree().quit()


## Fade to black, run `change`, fade back in. Instant when transition_time is 0.
func _transition(change: Callable) -> void:
	if _busy:
		return
	if transition_time <= 0.0:
		change.call()
		return
	_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, transition_time)
	tween.tween_callback(change)
	tween.tween_property(_fade, "color:a", 0.0, transition_time)
	tween.tween_callback(_end_transition)


func _end_transition() -> void:
	_busy = false
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _focus.has(_screen):
		(_focus[_screen] as Control).grab_focus()


func _start_menu_audio() -> void:
	_menu_audio = AudioDirector.new()
	add_child(_menu_audio)


func _ui(sound: String) -> void:
	var director: AudioDirector = game._audio if game != null else _menu_audio
	if director != null:
		director.ui(sound)


# --- Settings -------------------------------------------------------------------------------------

func set_display_mode(mode: GameSettings.DisplayMode) -> void:
	settings.display_mode = mode
	_apply_settings()


func set_resolution(res: Vector2i) -> void:
	settings.resolution = res
	_apply_settings()


func set_vsync(on: bool) -> void:
	settings.vsync = on
	_apply_settings()


func set_ui_scale(scale: float) -> void:
	settings.ui_scale = scale
	_apply_settings()


func set_volume(channel: AudioSettings.Channel, value: float) -> void:
	settings.volumes[channel] = clampf(value, 0.0, 1.0)
	settings.apply_audio()
	settings.save_settings()
	_sync_settings_ui()


func reset_settings() -> void:
	_ui("ui_confirm")
	settings.reset_to_defaults()
	settings.apply_audio()
	_apply_settings()


func _apply_settings() -> void:
	settings.apply_display(get_window())
	settings.save_settings()
	_sync_settings_ui()


func _sync_settings_ui() -> void:
	if _display_option == null:
		return
	_display_option.select(int(settings.display_mode))
	var resolutions := GameSettings.available_resolutions()
	var index := resolutions.find(settings.resolution)
	_resolution_option.select(index if index >= 0 else 0)
	_resolution_option.disabled = settings.display_mode != GameSettings.DisplayMode.WINDOWED or GameSettings.embedded_in_editor()
	_display_option.disabled = GameSettings.embedded_in_editor()
	_vsync_check.disabled = GameSettings.embedded_in_editor()
	_display_info.text = "not available here" if GameSettings.embedded_in_editor() else "%d x %d" % [get_window().size.x, get_window().size.y]
	_vsync_check.set_pressed_no_signal(settings.vsync)
	_scale_option.select(GameSettings.UI_SCALES.find(settings.ui_scale))
	for channel in _volume_sliders:
		(_volume_sliders[channel] as HSlider).set_value_no_signal(settings.volumes[channel] * 100.0)
		(_volume_labels[channel] as Label).text = "%d %%" % roundi(settings.volumes[channel] * 100.0)


# --- Screens --------------------------------------------------------------------------------------

## Dimmed live view of the facility behind the menus (the game's own map renderer).
func _build_backdrop() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root) # in the tree before the map view is set up
	var mission := Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)
	var view := MapView.new()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.modulate = Color(0.42, 0.48, 0.55)
	root.add_child(view)
	view.setup(mission, ResearchFacility.AREAS)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.0, 0.01, 0.02, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	return root


## Centred framed panel with a title; returns [screen root, content box].
func _frame(title: String, subtitle: String, width: float) -> Array:
	var root := CenterContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.045, 0.94)
	style.border_color = Palette.PLAYER.darkened(0.45)
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = width
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	UiStyle.title(box, title, 30)
	if not subtitle.is_empty():
		UiStyle.label(box, subtitle, 13, UiStyle.CRIMSON)
	var rule := ColorRect.new()
	rule.color = Palette.PLAYER.darkened(0.6)
	rule.custom_minimum_size.y = 1
	box.add_child(rule)
	return [root, box]


func _build_main_menu() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 96
	column.offset_right = 520
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	root.add_child(column)
	UiStyle.title(column, "BLACKSITE", 64)
	UiStyle.title(column, "TACTICAL HEIST", 22, UiStyle.CRIMSON)
	UiStyle.label(column, "Turn-based infiltration. One operative. No second chances.", 14, Palette.TEXT.darkened(0.2))
	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	column.add_child(gap)
	_focus[Screen.MAIN] = UiStyle.menu_button(column, "START MISSION", _on_start_pressed)
	UiStyle.menu_button(column, "SETTINGS", _open_sub.bind(Screen.SETTINGS))
	UiStyle.menu_button(column, "HOW TO PLAY", _open_sub.bind(Screen.HOW_TO))
	UiStyle.menu_button(column, "CREDITS", _open_sub.bind(Screen.CREDITS))
	UiStyle.menu_button(column, "EXIT", _quit)
	var hint := UiStyle.label(root, "Arrows / Tab to choose   Enter to select   Esc back", 12, Palette.TEXT.darkened(0.4))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 96
	hint.offset_top = -40
	return root


func _on_start_pressed() -> void:
	_ui("ui_click")
	show_screen(Screen.BRIEFING)


## Mission briefing (M5E): a short narrative, objective cards, compact security-intelligence cards
## and loadout tiles. Counts come from the level and costs from the rules.
func _build_briefing() -> Control:
	var f := _frame("OPERATION NIGHTGLASS", "CORVANE RESEARCH ANNEX  //  NIGHT INSERTION", 860.0)
	var box: VBoxContainer = f[1]
	box.add_theme_constant_override("separation", 8)
	var probe := Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)
	var r := probe.rules
	var story := UiStyle.label(box, "Corvane's unlisted research is about to vanish into an overseas vault. Go in alone through the maintenance side, take the files, and leave by the vehicle-bay lift. No backup.", 14, Palette.TEXT.darkened(0.08))
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size.x = 800
	_brief_heading(box, "OBJECTIVES")
	var objectives := HBoxContainer.new()
	objectives.add_theme_constant_override("separation", 10)
	box.add_child(objectives)
	_brief_card(objectives, "objective", "PRIMARY 01", "DOWNLOAD THE FILES", "Lab terminal  ·  %d AP" % r.terminal_cost, Palette.OBJECTIVE)
	_brief_card(objectives, "door", "PRIMARY 02", "EXTRACT", "Vehicle-bay lift, files in hand", Palette.OBJECTIVE)
	_brief_card(objectives, "comms", "OPTIONAL", "SECURITY INTEL", "Security office  ·  %d AP" % r.intel_cost, Palette.SUSPICION)
	_brief_heading(box, "SECURITY INTELLIGENCE")
	var intel := HBoxContainer.new()
	intel.add_theme_constant_override("separation", 10)
	box.add_child(intel)
	_brief_tile(intel, "guard", str(probe.state.guards.size()), "GUARDS", "Instant capture face to face", Palette.DANGER)
	_brief_tile(intel, "camera", str(probe.state.cameras.size()), "CAMERAS", "Raise the alert", Palette.SUSPICION)
	_brief_tile(intel, "door", str(probe.map.doors.size()), "DOORS", "Some are locked", Palette.TEXT)
	_brief_tile(intel, "alert", "3", "ALERT LEVELS", "Confirmed intrusion stays", Palette.DANGER)
	_brief_heading(box, "LOADOUT")
	var loadout := HBoxContainer.new()
	loadout.add_theme_constant_override("separation", 10)
	box.add_child(loadout)
	_brief_tile(loadout, "ap", str(r.ap_per_turn), "AP PER TURN", "Unused AP is lost", Palette.PLAYER)
	_brief_tile(loadout, "decoy", "x%d" % r.decoy_charges, "DECOY", "%d AP  ·  noise lure" % r.decoy_cost, Palette.SUSPICION)
	_brief_tile(loadout, "stun", "x%d" % r.stun_charges, "STUN", "%d AP  ·  range %d" % [r.stun_cost, r.stun_range], Palette.SUSPICION)
	_brief_tile(loadout, "takedown", "%d AP" % r.takedown_cost, "TAKEDOWN", "No limit  ·  from behind", Palette.SUSPICION)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_focus[Screen.BRIEFING] = UiStyle.menu_button(row, "BEGIN INFILTRATION", start_mission, 260.0)
	UiStyle.menu_button(row, "BACK", _brief_back, 140.0)
	return f[0]


func _brief_heading(box: VBoxContainer, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 2
	box.add_child(gap)
	UiStyle.title(box, text, 13, Palette.PLAYER.darkened(0.15))


func _brief_style(accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.065, 0.95)
	style.border_color = Color(accent, 0.55)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


## Objective card: icon, tag (PRIMARY / OPTIONAL), title and where.
func _brief_card(parent: Control, icon: String, tag: String, title: String, detail: String, accent: Color) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _brief_style(accent))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	IconView.make(row, icon, accent, 26.0).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	UiStyle.title(col, tag, 10, accent)
	UiStyle.title(col, title, 15, Palette.TEXT)
	UiStyle.label(col, detail, 12, Palette.TEXT.darkened(0.3))


## Intelligence or loadout tile: icon and big value, caption, one-line detail.
func _brief_tile(parent: Control, icon: String, value: String, caption: String, detail: String, accent: Color) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _brief_style(accent))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	panel.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	IconView.make(top, icon, accent, 22.0).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiStyle.title(top, value, 20, accent)
	UiStyle.title(col, caption, 11, Palette.TEXT)
	UiStyle.label(col, detail, 11, Palette.TEXT.darkened(0.3))

func _brief_back() -> void:
	_ui("ui_cancel")
	show_screen(Screen.MAIN)


func _build_settings() -> Control:
	var f := _frame("SETTINGS", "", 620.0)
	var box: VBoxContainer = f[1]
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	UiStyle.title(grid, "DISPLAY", 15)
	grid.add_child(Control.new())
	grid.add_child(Control.new())
	_display_option = _option_row(grid, "Mode")
	_display_info = grid.get_child(grid.get_child_count() - 1)
	for mode in GameSettings.DISPLAY_NAMES:
		_display_option.add_item(GameSettings.DISPLAY_NAMES[mode], mode)
	_display_option.item_selected.connect(func(i: int) -> void: set_display_mode(i as GameSettings.DisplayMode))
	_resolution_option = _option_row(grid, "Window size")
	var resolutions := GameSettings.available_resolutions()
	for res in resolutions:
		_resolution_option.add_item("%d x %d" % [res.x, res.y])
	_resolution_option.item_selected.connect(func(i: int) -> void: set_resolution(resolutions[i]))
	_vsync_check = CheckButton.new()
	_row_label(grid, "VSync")
	grid.add_child(_vsync_check)
	grid.add_child(Control.new())
	_vsync_check.toggled.connect(set_vsync)
	_scale_option = _option_row(grid, "Interface scale")
	for scale in GameSettings.UI_SCALES:
		_scale_option.add_item("%d %%" % roundi(scale * 100.0))
	_scale_option.item_selected.connect(func(i: int) -> void: set_ui_scale(GameSettings.UI_SCALES[i]))
	UiStyle.title(grid, "AUDIO", 15)
	grid.add_child(Control.new())
	grid.add_child(Control.new())
	for entry in [[AudioSettings.Channel.MUSIC, "Music"], [AudioSettings.Channel.AMBIENCE, "Ambience"], [AudioSettings.Channel.SFX, "Effects and interface"]]:
		_row_label(grid, entry[1])
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 5
		slider.custom_minimum_size = Vector2(260, 24)
		slider.value_changed.connect(func(v: float) -> void: set_volume(entry[0], v / 100.0))
		grid.add_child(slider)
		_volume_sliders[entry[0]] = slider
		_volume_labels[entry[0]] = UiStyle.label(grid, "", 14)
	var note_text := "Changes apply at once and are saved. Fullscreen and borderless use the desktop resolution; window size applies in windowed mode."
	if GameSettings.embedded_in_editor():
		note_text += "\nRunning inside the editor's Game view, which keeps its own window: run the game in a separate window to change display modes."
	var note := UiStyle.label(box, note_text, 12, Palette.TEXT.darkened(0.35))
	note.custom_minimum_size.x = 560
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_focus[Screen.SETTINGS] = UiStyle.menu_button(row, "BACK", _back, 160.0)
	UiStyle.menu_button(row, "RESTORE DEFAULTS", reset_settings, 240.0)
	UiStyle.menu_button(row, "CONTROLS", _open_controls, 180.0)
	_sync_settings_ui()
	return f[0]


func _row_label(parent: Control, text: String) -> void:
	var l := UiStyle.label(parent, text, 14)
	l.custom_minimum_size.x = 170


func _option_row(grid: GridContainer, text: String) -> OptionButton:
	_row_label(grid, text)
	var option := OptionButton.new()
	option.custom_minimum_size.x = 260
	grid.add_child(option)
	UiStyle.label(grid, "", 12, Palette.TEXT.darkened(0.35)) # third column: status
	return option


## A scrolling area for a reference screen; its height follows the window (_fit_scrolls) so the
## frame fits at every resolution and interface scale. Up / Down / Page keys scroll it.
func _scroll_area(box: VBoxContainer, screen: Screen, chrome: float, max_height: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_scrolls[screen] = [scroll, chrome, max_height]
	_fit_scrolls()
	return scroll


func _fit_scrolls() -> void:
	for screen in _scrolls:
		var entry: Array = _scrolls[screen]
		(entry[0] as ScrollContainer).custom_minimum_size.y = clampf(size.y - float(entry[1]), 120.0, float(entry[2]))


func _scroll_text(box: VBoxContainer, screen: Screen, text: String, chrome: float, max_height: float) -> void:
	var l := UiStyle.label(_scroll_area(box, screen, chrome, max_height), text, 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## How to Play (M5E field manual): tabs for Movement, Stealth, Gear and Controls. The first three
## show short illustrated cards (Controls.manual(): current keys and rule values); Controls shows
## the full controls reference with key caps (Controls.GROUPS, also the in-game panel's source).
## Left / Right switch tabs; Up / Down / Page keys scroll the Controls tab.
func _build_how_to() -> Control:
	var f := _frame("HOW TO PLAY", "FIELD MANUAL", 880.0)
	var box: VBoxContainer = f[1]
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	var group := ButtonGroup.new()
	_manual_buttons.clear()
	_manual_pages.clear()
	for i in Controls.TABS.size():
		var b := Button.new()
		b.text = Controls.TABS[i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(150, 34)
		b.add_theme_font_override("font", UiStyle.title_font())
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_pressed_color", Palette.PLAYER)
		b.add_theme_color_override("font_focus_color", Palette.PLAYER)
		b.pressed.connect(show_manual_tab.bind(i))
		tabs.add_child(b)
		_manual_buttons.append(b)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.y = MANUAL_HEIGHT
	box.add_child(stack)
	for tab in Controls.TABS:
		if Controls.MANUAL.has(tab):
			var page := GridContainer.new()
			page.columns = 2
			page.add_theme_constant_override("h_separation", 14)
			page.add_theme_constant_override("v_separation", 14)
			stack.add_child(page)
			for card in Controls.manual(tab):
				_manual_card(page, card)
			_manual_pages.append(page)
		else:
			_manual_pages.append(_controls_page(stack))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_focus[Screen.HOW_TO] = UiStyle.menu_button(row, "BACK", _back, 160.0)
	var hint := UiStyle.label(row, "Left / Right: tabs    Up / Down or mouse wheel: scroll the controls", 12, Palette.TEXT.darkened(0.4))
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	show_manual_tab(_manual_tab, false)
	return f[0]


## Shows field-manual tab `index` (0 = Movement ... 3 = Controls).
func show_manual_tab(index: int, sound: bool = true) -> void:
	_manual_tab = posmod(index, _manual_pages.size())
	for i in _manual_pages.size():
		(_manual_pages[i] as Control).visible = i == _manual_tab
		(_manual_buttons[i] as Button).set_pressed_no_signal(i == _manual_tab)
	if sound:
		_ui("ui_click")


func manual_tab() -> int:
	return _manual_tab


## One illustrated manual card: diagram on the left, heading and short text on the right.
func _manual_card(parent: Control, card: Array) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.045, 0.06, 0.95)
	style.border_color = UiStyle.EDGE
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	ManualDiagram.make(row, String(card[2]))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)
	UiStyle.title(col, String(card[0]), 14, Palette.SUSPICION)
	for paragraph in String(card[1]).split("\n"):
		var l := UiStyle.label(col, paragraph, 13, Palette.TEXT.darkened(0.06))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 196


## Controls tab: every control group with key caps, in two columns, scrollable.
func _controls_page(stack: VBoxContainer) -> Control:
	var scroll := _scroll_area(stack, Screen.HOW_TO, MANUAL_CHROME, MANUAL_HEIGHT)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	scroll.add_child(columns)
	var halves := [VBoxContainer.new(), VBoxContainer.new()]
	for half in halves:
		(half as VBoxContainer).add_theme_constant_override("separation", 6)
		columns.add_child(half)
	for gi in Controls.GROUPS.size():
		var group: Array = Controls.GROUPS[gi]
		var column: VBoxContainer = halves[0 if gi < 2 else 1]
		UiStyle.title(column, group[0], 14, Palette.SUSPICION)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 5)
		column.add_child(grid)
		for entry in group[1]:
			var keys := HBoxContainer.new()
			keys.custom_minimum_size.x = 150
			keys.add_theme_constant_override("separation", 4)
			grid.add_child(keys)
			for key in Controls.entry_keys(entry):
				UiStyle.keycap(keys, key, group[2])
			var l := UiStyle.label(grid, entry[1], 12)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 228
	return scroll

# --- Key remapping --------------------------------------------------------------------------------

## Settings > Controls: every remappable action with its key; select one, then press the new key.
func _build_controls() -> Control:
	var f := _frame("CONTROLS", "", 700.0)
	var box: VBoxContainer = f[1]
	var hint := UiStyle.label(box, "Select an action, then press its new key (Esc cancels). Each key can do one thing. Esc, Enter, Tab, Y and N are fixed; the extra keys shown on the right cannot be changed.", 12, Palette.TEXT.darkened(0.35))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 640
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	var scroll := _scroll_area(box, Screen.CONTROLS, 280.0, 440.0)
	scroll.follow_focus = true
	scroll.add_child(grid)
	for entry in KeyBindings.ACTIONS:
		_row_label(grid, entry[1])
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 30)
		b.add_theme_font_override("font", UiStyle.title_font())
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_focus_color", Palette.PLAYER)
		b.pressed.connect(_begin_capture.bind(entry[0]))
		grid.add_child(b)
		_binding_buttons[entry[0]] = b
		_binding_alts[entry[0]] = UiStyle.label(grid, "", 12, Palette.TEXT.darkened(0.35))
	_binding_status = UiStyle.label(box, " ", 13, Palette.SUSPICION)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_focus[Screen.CONTROLS] = UiStyle.menu_button(row, "BACK", _controls_back, 160.0)
	UiStyle.menu_button(row, "RESET TO DEFAULTS", reset_bindings, 260.0)
	_sync_controls_ui()
	return f[0]


func _open_controls() -> void:
	_ui("ui_click")
	_binding_status.text = " "
	show_screen(Screen.CONTROLS) # Back returns to Settings, which keeps its own way back


func _controls_back() -> void:
	_capturing = ""
	_ui("ui_cancel")
	show_screen(Screen.SETTINGS)


func _begin_capture(action: String) -> void:
	_ui("ui_click")
	_capturing = action
	_binding_status.text = "Press the new key for %s (Esc cancels)." % KeyBindings.label(action)
	_sync_controls_ui()


## Handles the key pressed while an action waits for one (modifier keys alone are ignored).
func _capture_key(key: InputEventKey) -> void:
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return
	var action := _capturing
	_capturing = ""
	if code == KEY_ESCAPE:
		_ui("ui_cancel")
		_binding_status.text = "Cancelled; %s keeps %s." % [KeyBindings.label(action), KeyBindings.hint(action)]
	else:
		var refused := rebind_key(action, code)
		_binding_status.text = refused if not refused.is_empty() else "%s: %s." % [KeyBindings.label(action), KeyBindings.hint(action)]
	_sync_controls_ui()
	(_binding_buttons[action] as Button).grab_focus()


## Binds ction to code and saves; returns "" or why the key was refused (nothing changes).
func rebind_key(action: String, code: int) -> String:
	var refused := KeyBindings.rebind(action, code)
	if not refused.is_empty():
		_ui("ui_refuse")
		return refused
	_ui("ui_confirm")
	_bindings_changed()
	return ""


func reset_bindings() -> void:
	_ui("ui_confirm")
	_capturing = ""
	KeyBindings.reset_all()
	_bindings_changed()
	_binding_status.text = "All keys restored to the defaults."


## Saves the bindings and updates everything that names keys: this screen, How to Play and the HUD.
func _bindings_changed() -> void:
	settings.capture_controls()
	settings.save_settings()
	_sync_controls_ui()
	var old: Control = _screens[Screen.HOW_TO]
	var fresh := _build_how_to()
	fresh.visible = false
	old.add_sibling(fresh)
	old.queue_free()
	_screens[Screen.HOW_TO] = fresh
	if game != null:
		game.refresh_bindings()


func _sync_controls_ui() -> void:
	for action in _binding_buttons:
		var b: Button = _binding_buttons[action]
		b.text = "..." if action == _capturing else KeyBindings.hint(action)
		var names := KeyBindings.key_names(action)
		names.remove_at(0)
		(_binding_alts[action] as Label).text = ("also " + ", ".join(PackedStringArray(names))) if not names.is_empty() else ""


func _build_credits() -> Control:
	var f := _frame("CREDITS", "", 760.0)
	var box: VBoxContainer = f[1]
	UiStyle.label(box, "BLACKSITE: TACTICAL HEIST\nDesign, programming, pixel art, music and sound: the Blacksite team.\nAll art and audio are original, generated by the project's own tools.\nNo third-party art, audio, fonts or services are used; the game runs fully offline.", 14)
	UiStyle.title(box, "MADE WITH GODOT ENGINE", 15)
	var parts: PackedStringArray = []
	for info in Engine.get_copyright_info():
		parts.append(str(info["name"]))
	var text := "Godot Engine %s\n\n%s\n\nThird-party components in the engine (licences in the Godot source and documentation): %s." % [Engine.get_version_info()["string"], Engine.get_license_text(), ", ".join(parts)]
	_scroll_text(box, Screen.CREDITS, text, 330.0, 300.0)
	_focus[Screen.CREDITS] = UiStyle.menu_button(box, "BACK", _back, 160.0)
	return f[0]


func _build_pause() -> Control:
	var f := _frame("PAUSED", "MISSION ON HOLD", 380.0)
	var box: VBoxContainer = f[1]
	_focus[Screen.PAUSE] = UiStyle.menu_button(box, "RESUME", resume, 320.0)
	UiStyle.menu_button(box, "RESTART MISSION", _restart_from_pause, 320.0)
	UiStyle.menu_button(box, "SETTINGS", _open_sub.bind(Screen.SETTINGS), 320.0)
	UiStyle.menu_button(box, "RETURN TO MAIN MENU", _ask_abandon, 320.0)
	return f[0]


func _build_abandon() -> Control:
	var f := _frame("ABANDON MISSION?", "", 440.0)
	var box: VBoxContainer = f[1]
	UiStyle.label(box, "All progress in this mission will be lost.", 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_focus[Screen.ABANDON] = UiStyle.menu_button(row, "CANCEL", _cancel_abandon, 170.0)
	UiStyle.menu_button(row, "ABANDON", return_to_menu, 170.0)
	return f[0]


func _cancel_abandon() -> void:
	_ui("ui_cancel")
	show_screen(Screen.PAUSE)


func _build_results() -> Control:
	var f := _frame("", "", 560.0)
	var box: VBoxContainer = f[1]
	_results_title = box.get_child(0) as Label
	_results_flavour = UiStyle.label(box, "", 14)
	_results_flavour.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_results_flavour.custom_minimum_size.x = 500
	_results_body = UiStyle.label(box, "", 14)
	_results_body.add_theme_font_override("font", UiStyle.title_font())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_focus[Screen.RESULTS] = UiStyle.menu_button(row, "RETRY MISSION", _retry, 220.0)
	UiStyle.menu_button(row, "MAIN MENU", return_to_menu, 200.0)
	return f[0]


## Debrief from the final state and the event log (presentation only; no scoring, D-12).
func _fill_results() -> void:
	var m = game.mission
	var s: MissionState = m.state
	var success := s.mission_complete
	_results_title.text = "EXTRACTION SUCCESSFUL" if success else "OPERATIVE CAPTURED"
	_results_title.add_theme_color_override("font_color", Palette.OBJECTIVE if success else Palette.DANGER)
	_results_flavour.text = "You are clear of the annex. The research files are on their way to the client." if success \
			else "Corvane security has you in custody. The annex goes into lockdown; the files stay inside."
	var detected := 0
	var downed := 0
	var peak := 0
	for e in s.events:
		match e["kind"]:
			"spotted", "camera":
				detected += 1
			"incapacitated":
				downed += 1
			"alert":
				if e["alert_to"] != null:
					peak = maxi(peak, int(e["alert_to"]))
	peak = maxi(peak, int(s.alert_level))
	var lines: PackedStringArray = [
		"Turns                %d" % s.turn,
		"Research files       %s" % ("SECURED" if success else ("TAKEN, LOST" if s.files_acquired else "NOT TAKEN")),
		"Security intel       %s" % (("COLLECTED" if s.intel_acquired else "NOT COLLECTED") if m.map.has_intel else "-"),
		"Highest alert        %s" % MissionState.ALERT_NAMES[peak],
		"Times detected       %d" % detected,
		"Guards neutralised   %d" % downed,
		"Gear used            %d decoy%s, %d stun%s" % [m.rules.decoy_charges - s.decoy_charges, "" if m.rules.decoy_charges - s.decoy_charges == 1 else "s", m.rules.stun_charges - s.stun_charges, "" if m.rules.stun_charges - s.stun_charges == 1 else "s"],
	]
	_results_body.text = "\n".join(lines)
