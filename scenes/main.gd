extends Control
## Greybox prototype screen: HUD layout per GDD §10.3 plus input handling.
## Reads authoritative state from `mission` and sends commands; never mutates state itself.

const ActionResult = preload("res://core/action_result.gd")
const ActionSystem = preload("res://core/action_system.gd")
const Guard = preload("res://core/guard.gd")
const MapView = preload("res://scenes/map_view.gd")
const Mission = preload("res://core/mission.gd")
const MissionState = preload("res://core/mission_state.gd")
const Palette = preload("res://scenes/palette.gd")

enum Mode { WALK, QUIET, SPRINT }

const LOG_LINES := 6
const MOVE_KEYS := {
	KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP,
	KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
	KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT,
	KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
}
const EVENT_PREFIX := {
	"spotted": "[ALERT] ", "capture": "[CAPTURED] ", "info": "[COMMS] ",
	"lost": "[COMMS] ", "search_end": "[COMMS] ", "abandon": "[COMMS] ",
}
const QUIET_RESULTS := ["Moved.", "Moved quietly."]

## Visible pause for the enemy phase. Tests set this to 0 for a synchronous transition.
var enemy_phase_delay: float = 0.4
var mission: Mission

var _mode: Mode = Mode.WALK
var _sprint_tiles: int = 3
var _map_view: MapView
var _objective_label: Label
var _status_label: Label
var _turn_label: Label
var _phase_label: Label
var _ap_label: Label
var _files_label: Label
var _mode_label: Label
var _mode_buttons: Array[Button] = []
var _guards_label: Label
var _terminal_button: Button
var _end_turn_button: Button
var _restart_button: Button
var _log_label: Label
var _log: PackedStringArray = []
var _events_shown: int = 0
var _transition_id: int = 0


func _ready() -> void:
	mission = Mission.new()
	_sprint_tiles = mission.rules.sprint_max_tiles
	mission.changed.connect(_refresh)
	_build_ui()
	_push_log("Infiltration started. Retrieve the research files from the terminal.")
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	# One action per physical key press: held-key repeats (echo) are ignored.
	if key == null or not key.pressed or key.echo:
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if MOVE_KEYS.has(code):
		_move(MOVE_KEYS[code])
	elif code == KEY_1:
		_select_mode(Mode.WALK)
	elif code == KEY_2:
		_select_mode(Mode.QUIET)
	elif code == KEY_3:
		_select_mode(Mode.SPRINT)
	elif code == KEY_E:
		_on_terminal_pressed()
	elif code == KEY_ENTER or code == KEY_KP_ENTER:
		_on_end_turn_pressed()
	elif code == KEY_R:
		_on_restart_pressed()
	else:
		return
	get_viewport().set_input_as_handled()


func _move(direction: Vector2i) -> void:
	match _mode:
		Mode.WALK:
			_report(mission.move(direction, ActionSystem.MoveMode.WALK))
		Mode.QUIET:
			_report(mission.move(direction, ActionSystem.MoveMode.QUIET))
		Mode.SPRINT:
			_report(mission.sprint(direction, _sprint_tiles))


## Selecting Sprint while already in Sprint cycles the distance (max .. 1).
func _select_mode(mode: Mode) -> void:
	if mode == Mode.SPRINT and _mode == Mode.SPRINT:
		_sprint_tiles = _sprint_tiles - 1 if _sprint_tiles > 1 else mission.rules.sprint_max_tiles
	_mode = mode
	_refresh()


func _on_terminal_pressed() -> void:
	_report(mission.interact_terminal())


func _on_end_turn_pressed() -> void:
	var result := mission.end_turn()
	_report(result)
	if not result.ok:
		return
	_transition_id += 1
	if enemy_phase_delay <= 0.0:
		_finish_enemy_phase(_transition_id)
	else:
		get_tree().create_timer(enemy_phase_delay).timeout.connect(_finish_enemy_phase.bind(_transition_id))


func _finish_enemy_phase(transition_id: int) -> void:
	# A restart during the transition invalidates it.
	if transition_id != _transition_id:
		return
	_report(mission.run_enemy_phase())


func _on_restart_pressed() -> void:
	_transition_id += 1
	mission.restart()
	_mode = Mode.WALK
	_sprint_tiles = mission.rules.sprint_max_tiles
	_log.clear()
	_events_shown = 0
	_push_log("Mission restarted.")
	_refresh()


func _report(result: ActionResult) -> void:
	_flush_events()
	if result.ok and QUIET_RESULTS.has(result.message):
		return # Routine moves are reflected by the map and AP display.
	var prefix := "" if result.ok else "[DENIED] "
	if result.ok and mission.state.mission_complete:
		prefix = "[SUCCESS] "
	elif result.ok and mission.state.mission_failed:
		prefix = "[FAILED] "
	_push_log(prefix + result.message)
	_refresh()


## Appends simulation events (noise, sightings, reports, searches, capture) to the log.
func _flush_events() -> void:
	var events := mission.state.events
	while _events_shown < events.size():
		var e: Dictionary = events[_events_shown]
		_events_shown += 1
		_push_log(EVENT_PREFIX.get(e["kind"], "") + e["text"], e["turn"])


func _push_log(line: String, turn: int = -1) -> void:
	_log.append("T%d  %s" % [mission.state.turn if turn < 0 else turn, line])
	while _log.size() > LOG_LINES:
		_log.remove_at(0)
	if _log_label:
		_log_label.text = "\n".join(_log)


func _refresh() -> void:
	_flush_events()
	var s := mission.state
	var rules := mission.rules
	if s.mission_complete:
		_objective_label.text = "OBJECTIVE: Complete"
		_status_label.text = "MISSION COMPLETE - press R or Restart to play again"
		_status_label.add_theme_color_override("font_color", Palette.OBJECTIVE)
	elif s.mission_failed:
		_objective_label.text = "OBJECTIVE: Failed"
		_status_label.text = "CAPTURED - MISSION FAILED. Press R or Restart"
		_status_label.add_theme_color_override("font_color", Palette.DANGER)
	else:
		_objective_label.text = "OBJECTIVE: " + ("Reach the extraction point (EXIT)" if s.files_acquired else "Retrieve research files from the terminal (TERM)")
		_status_label.text = "ENEMY PHASE..." if s.phase == MissionState.Phase.ENEMY else ""
		_status_label.add_theme_color_override("font_color", Palette.SUSPICION)
	_turn_label.text = "TURN  %d" % s.turn
	_phase_label.text = "PHASE  " + {
		MissionState.Phase.PLAYER: "PLAYER",
		MissionState.Phase.ENEMY: "ENEMY",
		MissionState.Phase.ENDED: "ENDED",
	}[s.phase]
	_ap_label.text = "AP  %d / %d   [%s]" % [s.ap, rules.ap_per_turn, "#".repeat(s.ap) + "-".repeat(maxi(rules.ap_per_turn - s.ap, 0))]
	_files_label.text = "FILES  " + ("ACQUIRED" if s.files_acquired else "NOT ACQUIRED")
	_files_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.files_acquired else Palette.TEXT)
	_mode_label.text = "MODE  " + _mode_description()
	for i in _mode_buttons.size():
		_mode_buttons[i].button_pressed = i == _mode
	var guard_lines: PackedStringArray = []
	for g in s.guards:
		guard_lines.append("%s  %s%s" % [g.label(), g.state_name(), "  (sees you)" if g.sees_player else ""])
	_guards_label.text = "GUARDS\n" + "\n".join(guard_lines)
	var player_turn := s.phase == MissionState.Phase.PLAYER
	_end_turn_button.disabled = not player_turn
	_terminal_button.disabled = not player_turn
	_map_view.queue_redraw()


func _mode_description() -> String:
	var r := mission.rules
	match _mode:
		Mode.QUIET:
			return "QUIET  %d AP/tile, silent" % r.quiet_cost
		Mode.SPRINT:
			return "SPRINT %d tile%s  %d AP, loud" % [_sprint_tiles, "" if _sprint_tiles == 1 else "s", r.sprint_cost]
	return "WALK  %d AP/tile, noise %d" % [r.walk_cost, r.noise_walk]


# --- UI construction -----------------------------------------------------------------------

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()

	var background := ColorRect.new()
	background.color = Palette.BACKGROUND
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# Top: title, objective, mission status.
	var top := _panel(root)
	var top_box := HBoxContainer.new()
	top_box.add_theme_constant_override("separation", 24)
	top.add_child(top_box)
	var title := Label.new()
	title.text = "BLACKSITE: TACTICAL HEIST"
	title.add_theme_color_override("font_color", Palette.PLAYER)
	title.add_theme_font_size_override("font_size", 20)
	top_box.add_child(title)
	_objective_label = Label.new()
	_objective_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_box.add_child(_objective_label)
	_status_label = Label.new()
	top_box.add_child(_status_label)

	# Middle: map (center) and control panel (right).
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 6)
	root.add_child(middle)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(center)
	_map_view = MapView.new()
	center.add_child(_map_view)
	_map_view.setup(mission)

	var right := _panel(middle)
	right.custom_minimum_size.x = 320
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	right.add_child(right_box)
	_turn_label = _stat_label(right_box)
	_phase_label = _stat_label(right_box)
	_ap_label = _stat_label(right_box)
	_files_label = _stat_label(right_box)
	right_box.add_child(HSeparator.new())
	_mode_label = _stat_label(right_box, 14)
	var mode_row := HBoxContainer.new()
	right_box.add_child(mode_row)
	for entry in [["Walk [1]", Mode.WALK], ["Quiet [2]", Mode.QUIET], ["Sprint [3]", Mode.SPRINT]]:
		var button := _button(mode_row, entry[0], _select_mode.bind(entry[1]))
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mode_buttons.append(button)
	_terminal_button = _button(right_box, "Access Terminal  [E]  (2 AP)", _on_terminal_pressed)
	_end_turn_button = _button(right_box, "End Turn  [Enter]", _on_end_turn_pressed)
	_restart_button = _button(right_box, "Restart  [R]", _on_restart_pressed)
	right_box.add_child(HSeparator.new())
	_guards_label = _stat_label(right_box, 14)

	# Bottom: communications / event log (left) and controls (right).
	var bottom := _panel(root)
	bottom.custom_minimum_size.y = 136
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 16)
	bottom.add_child(bottom_row)
	var log_box := VBoxContainer.new()
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(log_box)
	var log_title := Label.new()
	log_title.text = "SECURITY COMMS / EVENT LOG"
	log_title.add_theme_color_override("font_color", Palette.WALL.lightened(0.3))
	log_title.add_theme_font_size_override("font_size", 12)
	log_box.add_child(log_title)
	_log_label = Label.new()
	_log_label.add_theme_font_size_override("font_size", 13)
	_log_label.clip_text = true
	log_box.add_child(_log_label)
	var help := Label.new()
	help.custom_minimum_size.x = 400
	help.add_theme_font_size_override("font_size", 12)
	help.text = "CONTROLS\nWASD / Arrows: move in the selected mode\n1 Walk (1 AP, noise 1)   2 Quiet (2 AP, silent)\n3 Sprint (2 AP, up to 3 tiles in a line, loud; press 3 again: length)\nE terminal (adjacent, 2 AP)   Enter end turn   R restart\nLEGEND  P you   1/2 guards (wedge = facing; PAT/INV/PUR/SRCH)\nCones: plain = patrol, dots = suspicious, hatched = pursuing   ? = search target"
	bottom_row.add_child(help)


func _panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	return panel


func _stat_label(parent: Control, font_size: int = 17) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = text
	# Buttons never take keyboard focus, so Enter/Space cannot trigger a hidden duplicate action.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", Palette.TEXT)
	t.set_color("font_color", "Button", Palette.TEXT)
	t.set_color("font_pressed_color", "Button", Palette.BACKGROUND)
	t.set_color("font_disabled_color", "Button", Palette.WALL)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Palette.HUD_PANEL
	panel.border_color = Palette.WALL.darkened(0.3)
	panel.set_border_width_all(1)
	panel.set_content_margin_all(10)
	t.set_stylebox("panel", "PanelContainer", panel)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Palette.FLOOR
	normal.border_color = Palette.PLAYER.darkened(0.4)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(6)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = Palette.PLAYER
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Palette.PLAYER
	pressed.border_color = Palette.PLAYER
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Palette.HUD_PANEL
	disabled.border_color = Palette.WALL.darkened(0.3)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	return t
