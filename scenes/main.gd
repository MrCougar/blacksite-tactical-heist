extends Control
## Greybox prototype screen: HUD layout per GDD §10.3 plus input handling.
## Reads authoritative state from `mission` and sends commands; never mutates state itself.

const ActionResult = preload("res://core/action_result.gd")
const MapView = preload("res://scenes/map_view.gd")
const Mission = preload("res://core/mission.gd")
const MissionState = preload("res://core/mission_state.gd")
const Palette = preload("res://scenes/palette.gd")

const LOG_LINES := 5
const MOVE_KEYS := {
	KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP,
	KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
	KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT,
	KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
}

## Visible pause for the enemy phase. Tests set this to 0 for a synchronous transition.
var enemy_phase_delay: float = 0.4
var mission: Mission

var _map_view: MapView
var _objective_label: Label
var _status_label: Label
var _turn_label: Label
var _phase_label: Label
var _ap_label: Label
var _files_label: Label
var _terminal_button: Button
var _end_turn_button: Button
var _restart_button: Button
var _log_label: Label
var _log: PackedStringArray = []
var _transition_id: int = 0


func _ready() -> void:
	mission = Mission.new()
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
		_report(mission.move(MOVE_KEYS[code]))
	elif code == KEY_E:
		_on_terminal_pressed()
	elif code == KEY_ENTER or code == KEY_KP_ENTER:
		_on_end_turn_pressed()
	elif code == KEY_R:
		_on_restart_pressed()
	else:
		return
	get_viewport().set_input_as_handled()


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
	_log.clear()
	_push_log("Mission restarted.")
	_refresh()


func _report(result: ActionResult) -> void:
	if result.ok and result.message == "Moved.":
		return # Routine moves are reflected by the map and AP display.
	var prefix := "" if result.ok else "[DENIED] "
	if mission.state.mission_complete and result.ok:
		prefix = "[SUCCESS] "
	_push_log(prefix + result.message)
	_refresh()


func _push_log(line: String) -> void:
	_log.append("T%d  %s" % [mission.state.turn, line])
	while _log.size() > LOG_LINES:
		_log.remove_at(0)
	if _log_label:
		_log_label.text = "\n".join(_log)


func _refresh() -> void:
	var s := mission.state
	var rules := mission.rules
	if s.mission_complete:
		_objective_label.text = "OBJECTIVE: Complete"
		_status_label.text = "MISSION COMPLETE - press R or Restart to play again"
		_status_label.add_theme_color_override("font_color", Palette.OBJECTIVE)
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
	var player_turn := s.phase == MissionState.Phase.PLAYER
	_end_turn_button.disabled = not player_turn
	_terminal_button.disabled = not player_turn
	_map_view.queue_redraw()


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
	root.add_theme_constant_override("separation", 8)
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
	middle.add_theme_constant_override("separation", 8)
	root.add_child(middle)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(center)
	_map_view = MapView.new()
	center.add_child(_map_view)
	_map_view.setup(mission)

	var right := _panel(middle)
	right.custom_minimum_size.x = 300
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 10)
	right.add_child(right_box)
	_turn_label = _stat_label(right_box)
	_phase_label = _stat_label(right_box)
	_ap_label = _stat_label(right_box)
	_files_label = _stat_label(right_box)
	right_box.add_child(HSeparator.new())
	_terminal_button = _button(right_box, "Access Terminal  [E]  (2 AP)", _on_terminal_pressed)
	_end_turn_button = _button(right_box, "End Turn  [Enter]", _on_end_turn_pressed)
	_restart_button = _button(right_box, "Restart  [R]", _on_restart_pressed)
	right_box.add_child(HSeparator.new())
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 13)
	help.text = "CONTROLS\nWASD / Arrows: move 1 tile (1 AP)\nE: access terminal when directly next to it (2 AP)\nEnter: end turn (unused AP is lost)\nR: restart mission\n\nLEGEND\nP  player     TERM  terminal\nEXIT / LOCK  extraction (locked until files acquired)"
	right_box.add_child(help)

	# Bottom: communications / event log.
	var bottom := _panel(root)
	bottom.custom_minimum_size.y = 120
	var bottom_box := VBoxContainer.new()
	bottom.add_child(bottom_box)
	var log_title := Label.new()
	log_title.text = "COMMS / EVENT LOG"
	log_title.add_theme_color_override("font_color", Palette.WALL.lightened(0.3))
	log_title.add_theme_font_size_override("font_size", 12)
	bottom_box.add_child(log_title)
	_log_label = Label.new()
	_log_label.add_theme_font_size_override("font_size", 13)
	bottom_box.add_child(_log_label)


func _panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	return panel


func _stat_label(parent: Control) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 18)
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
	t.set_color("font_disabled_color", "Button", Palette.WALL)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Palette.HUD_PANEL
	panel.border_color = Palette.WALL.darkened(0.3)
	panel.set_border_width_all(1)
	panel.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", panel)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Palette.FLOOR
	normal.border_color = Palette.PLAYER.darkened(0.4)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = Palette.PLAYER
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Palette.HUD_PANEL
	disabled.border_color = Palette.WALL.darkened(0.3)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", hover)
	t.set_stylebox("disabled", "Button", disabled)
	return t
