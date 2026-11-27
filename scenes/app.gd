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
	var scroll: ScrollContainer = _scrolls[_screen][0]
	var step := 0.0
	match key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode:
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


func _build_briefing() -> Control:
	var f := _frame("MISSION BRIEFING", "OPERATION NIGHTGLASS  //  CORVANE RESEARCH ANNEX", 760.0)
	var box: VBoxContainer = f[1]
	var probe := Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)
	var r := probe.rules
	var story := UiStyle.label(box, "Corvane Dynamics runs its unlisted projects out of a research annex below the old freight district. Our client wants the latest research files before they disappear into a vault overseas. You go in alone, at night, through the maintenance side. No backup, no extraction team: the lift in the vehicle bay is your only way out.", 14)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size.x = 700
	UiStyle.title(box, "OBJECTIVES", 16)
	UiStyle.label(box, "  PRIMARY    Download the research files at the lab terminal.\n  PRIMARY    Reach the extraction lift in the vehicle bay.\n  OPTIONAL   Collect the security intelligence in the security office.", 14, Palette.OBJECTIVE)
	UiStyle.title(box, "INTEL", 16)
	UiStyle.label(box, "  %d guards on patrol, %d security cameras, %d doors (some locked).\n  The facility alert rises with every incident; a confirmed intrusion puts every guard on the hunt.\n  Getting caught ends the operation." % [probe.state.guards.size(), probe.state.cameras.size(), probe.map.doors.size()], 14)
	UiStyle.title(box, "LOADOUT", 16)
	UiStyle.label(box, "  %d AP per turn   %d decoys   %d stun charge%s   takedowns from behind" % [r.ap_per_turn, r.decoy_charges, r.stun_charges, "" if r.stun_charges == 1 else "s"], 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_focus[Screen.BRIEFING] = UiStyle.menu_button(row, "BEGIN INFILTRATION", start_mission, 260.0)
	UiStyle.menu_button(row, "BACK", _brief_back, 140.0)
	return f[0]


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


## How to Play: the rules in short headed sections, then the controls by group with key caps.
## Both come from Controls, which also feeds the in-game controls panel.
func _build_how_to() -> Control:
	var f := _frame("HOW TO PLAY", "", 880.0)
	var box: VBoxContainer = f[1]
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	var margin := MarginContainer.new() # keeps text clear of the scroll bar
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_child(content)
	_scroll_area(box, Screen.HOW_TO, 200.0, 560.0).add_child(margin)
	_section_heading(content, "HOW IT WORKS", true)
	for rule in Controls.rules():
		_section_heading(content, rule[0], false)
		for paragraph in (rule[1] as String).split("\n"):
			var l := UiStyle.label(content, paragraph, 14, Palette.TEXT.darkened(0.08))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 780
	_section_heading(content, "CONTROLS", true)
	for group in Controls.GROUPS:
		_section_heading(content, group[0], false)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 6)
		content.add_child(grid)
		for entry in group[1]:
			var keys := HBoxContainer.new()
			keys.custom_minimum_size.x = 250
			keys.add_theme_constant_override("separation", 5)
			grid.add_child(keys)
			for key in Controls.entry_keys(entry):
				UiStyle.keycap(keys, key, group[2])
			var l := UiStyle.label(grid, entry[1], 14)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 500
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_focus[Screen.HOW_TO] = UiStyle.menu_button(row, "BACK", _back, 160.0)
	var hint := UiStyle.label(row, "Mouse wheel or Up / Down to scroll", 12, Palette.TEXT.darkened(0.4))
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return f[0]


## `major` headings name a part of the screen; minor ones a section within it.
func _section_heading(parent: VBoxContainer, text: String, major: bool) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 14 if major else 6
	parent.add_child(spacer)
	if major:
		UiStyle.title(parent, text, 20)
		var rule := ColorRect.new()
		rule.color = Palette.PLAYER.darkened(0.6)
		rule.custom_minimum_size.y = 1
		parent.add_child(rule)
	else:
		UiStyle.title(parent, text, 14, Palette.SUSPICION)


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
