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
const GreyboxFacility = preload("res://levels/greybox_facility.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
## Playable level (M3C.1) and the earlier levels kept as regression fixtures.
const LEVELS := {"research": ResearchFacility, "security": SecurityFacility, "greybox": GreyboxFacility}

enum Mode { WALK, QUIET, SPRINT }

const LOG_LINES := 5
const MOVE_KEYS := {
	KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP,
	KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
	KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT,
	KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
}
const EVENT_PREFIX := {
	"spotted": "[ALERT] ", "capture": "[CAPTURED] ", "info": "[COMMS] ",
	"lost": "[COMMS] ", "search_end": "[COMMS] ", "abandon": "[COMMS] ",
	"gear": "[GEAR] ", "incapacitated": "[GEAR] ", "recover": "[COMMS] ",
	"camera": "[CAMERA] ", "discovery": "[ALERT] ", "alert": "[SECURITY] ", "door": "[DOOR] ",
	"intel": "[INTEL] ",
}
## Door interaction reuses the targeting mode (D-10); not an equipment item.
const DOOR_ACTION := 10
const ALERT_STYLE := {
	MissionState.Alert.NORMAL: ["[ - ]", Palette.TEXT],
	MissionState.Alert.SUSPICIOUS: ["[ ! ]", Palette.SUSPICION],
	MissionState.Alert.CONFIRMED: ["[!!!]", Palette.DANGER],
}
const EQUIPMENT_KEYS := {
	KEY_F: ActionSystem.Equipment.DECOY,
	KEY_G: ActionSystem.Equipment.STUN,
	KEY_T: ActionSystem.Equipment.TAKEDOWN,
}
const EQUIPMENT_NAMES := {
	ActionSystem.Equipment.DECOY: "DECOY",
	ActionSystem.Equipment.STUN: "STUN",
	ActionSystem.Equipment.TAKEDOWN: "TAKEDOWN",
	DOOR_ACTION: "DOOR",
}
const NOT_TARGETING := -1
const QUIET_RESULTS := ["Moved.", "Moved quietly."]
const HELP_TEXT := "CONTROLS
Move: WASD / arrows    Mode: 1 Walk   2 Quiet   3 Sprint (3 again: length)
E terminal   I intel (optional)   Enter end turn   Ctrl+Z undo   R restart
Gear: F decoy  G stun  T takedown   Q door  -  Tab/arrows/click, Enter, Esc
P patrol preview: 1-6 next moves, W next waypoint, OFF ROUTE unpredictable
Cones: plain patrol, dots suspicious, hatched pursuit; ROT cam: hollow = next"

## Visible pause for the enemy phase. Tests set this to 0 for a synchronous transition.
var enemy_phase_delay: float = 0.4
## Level to play; set before the scene enters the tree (tests select fixtures with it).
var level_id: String = "research"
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
var _undo_button: Button
var _undo_label: Label
var _log_label: Label
var _log: PackedStringArray = []
var _events_shown: int = 0
var _transition_id: int = 0
## Equipment targeting mode (D-31). Presentation state only; nothing authoritative changes
## until a target is confirmed and Mission.use_equipment() validates and applies it.
var _targeting: int = NOT_TARGETING
var _targets: Array[Vector2i] = []
var _target_index: int = 0
var _equipment_buttons: Array[Button] = []
var _help_label: Label
var _alert_label: Label
var _door_button: Button
var _intel_button: Button
var _intel_label: Label
var _patrols_button: Button
## The [RESULT] debrief line is logged once per mission end.
var _result_logged: bool = false


func _ready() -> void:
	var level = LEVELS[level_id]
	mission = Mission.new(level.LAYOUT, null, level.GUARDS, level.CAMERAS)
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
	if _targeting != NOT_TARGETING:
		# Targeting owns the keyboard: no movement, no end turn, no terminal.
		_targeting_input(code, key.shift_pressed)
		get_viewport().set_input_as_handled()
		return
	if code == KEY_Z and key.ctrl_pressed:
		_on_undo_pressed()
	elif EQUIPMENT_KEYS.has(code):
		_begin_targeting(EQUIPMENT_KEYS[code])
	elif code == KEY_Q:
		_begin_targeting(DOOR_ACTION)
	elif MOVE_KEYS.has(code):
		_move(MOVE_KEYS[code])
	elif code == KEY_1:
		_select_mode(Mode.WALK)
	elif code == KEY_2:
		_select_mode(Mode.QUIET)
	elif code == KEY_3:
		_select_mode(Mode.SPRINT)
	elif code == KEY_E:
		_on_terminal_pressed()
	elif code == KEY_I:
		_on_intel_pressed()
	elif code == KEY_P:
		_on_patrols_toggled()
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
	if _targeting != NOT_TARGETING:
		return
	_report(mission.interact_terminal())


func _on_intel_pressed() -> void:
	if _targeting != NOT_TARGETING:
		return
	_report(mission.interact_intel())


## Patrol preview (D-29): presentation only, allowed in any phase, also while targeting.
func _on_patrols_toggled() -> void:
	_map_view.show_patrols = not _map_view.show_patrols
	_refresh()


# --- Equipment targeting (D-31) ------------------------------------------------------------

func _targeting_input(code: int, shift: bool) -> void:
	match code:
		KEY_ESCAPE:
			_cancel_targeting()
		KEY_ENTER, KEY_KP_ENTER:
			_confirm_target()
		KEY_TAB:
			_cycle_target(-1 if shift else 1)
		KEY_RIGHT, KEY_DOWN, KEY_D, KEY_S:
			_cycle_target(1)
		KEY_LEFT, KEY_UP, KEY_A, KEY_W:
			_cycle_target(-1)
		KEY_R:
			_on_restart_pressed()
		KEY_Q:
			_begin_targeting(DOOR_ACTION)
		KEY_P:
			_on_patrols_toggled()
		_:
			if EQUIPMENT_KEYS.has(code):
				_begin_targeting(EQUIPMENT_KEYS[code])


func _begin_targeting(item: int) -> void:
	var unavailable := _door_unavailable() if item == DOOR_ACTION else mission.equipment_available(item)
	if unavailable:
		_end_targeting()
		_report(unavailable)
		return
	var targets := mission.door_targets() if item == DOOR_ACTION else mission.valid_targets(item)
	if targets.is_empty():
		_end_targeting()
		_push_log("[DENIED] %s: no valid target. %s" % [EQUIPMENT_NAMES[item], _restriction(item)])
		_refresh()
		return
	_targeting = item
	_targets = targets
	_target_index = 0
	_refresh()


func _cycle_target(step: int) -> void:
	_target_index = posmod(_target_index + step, _targets.size())
	_refresh()


func _confirm_target() -> void:
	var item := _targeting
	var target := _targets[_target_index]
	_end_targeting()
	_report(mission.interact_door(target) if item == DOOR_ACTION else mission.use_equipment(item, target))


## Why door interaction is unavailable right now (null if some adjacent door can be used).
## Reports the specific rejection of an adjacent door, e.g. locked or occupied.
func _door_unavailable() -> ActionResult:
	if not mission.door_targets().is_empty():
		return null
	for dir in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var tile: Vector2i = mission.state.player_pos + dir
		if mission.map.is_door(tile):
			return mission.validate_door(tile)
	return ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "No door directly next to you.")


func _cancel_targeting() -> void:
	var item := _targeting
	_end_targeting()
	_push_log("%s targeting cancelled." % EQUIPMENT_NAMES[item])
	_refresh()


func _end_targeting() -> void:
	_targeting = NOT_TARGETING
	_targets = []
	_target_index = 0


func _on_map_tile_clicked(tile: Vector2i) -> void:
	if _targeting == NOT_TARGETING:
		return # mouse movement is deferred to M5 (D-24)
	var index := _targets.find(tile)
	if index < 0:
		_push_log("[DENIED] Not a valid %s target. %s" % [EQUIPMENT_NAMES[_targeting], _restriction(_targeting)])
	else:
		_target_index = index
	_refresh()


func _on_equipment_pressed(item: int) -> void:
	if _targeting == item:
		_cancel_targeting()
	else:
		_begin_targeting(item)


func _restriction(item: int) -> String:
	var r := mission.rules
	match item:
		ActionSystem.Equipment.DECOY:
			return "Range 1-%d (grid), line of sight, empty floor. Noise radius %d at the target." % [r.decoy_range, r.decoy_noise]
		ActionSystem.Equipment.STUN:
			return "Range 1-%d (grid), line of sight, any active guard. Out %d enemy phases; noise radius %d." % [r.stun_range, r.stun_duration, r.stun_noise]
		DOOR_ACTION:
			return "Adjacent unlocked door: open or close for %d AP (noise radius %d). Locked doors and occupied doorways are refused." % [r.door_cost, r.door_noise]
	return "Stand directly behind a guard that is not pursuing you, outside its view. Out %d enemy phases; silent." % r.takedown_duration


func _on_end_turn_pressed() -> void:
	if _targeting != NOT_TARGETING:
		return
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


## Undo the last safe movement (M3A.1). Unavailable while targeting; the core rejects it outside
## the player phase and explains locked movement.
func _on_undo_pressed() -> void:
	if _targeting != NOT_TARGETING:
		return
	_report(mission.undo_move())


func _undo_status() -> String:
	var s := mission.state
	if s.phase == MissionState.Phase.ENEMY:
		return "UNDO  unavailable during the enemy phase"
	if s.phase == MissionState.Phase.ENDED:
		return "UNDO  unavailable: mission over"
	if _targeting != NOT_TARGETING:
		return "UNDO  unavailable while targeting"
	if mission.can_undo():
		var n := mission.undo_depth()
		return "UNDO  %d move%s can be undone" % [n, "" if n == 1 else "s"]
	if not mission.undo_locked_reason().is_empty():
		return "UNDO  earlier moves locked: %s" % mission.undo_locked_reason()
	return "UNDO  no movement to undo this turn"


func _on_restart_pressed() -> void:
	_transition_id += 1
	_end_targeting()
	mission.restart()
	_mode = Mode.WALK
	_sprint_tiles = mission.rules.sprint_max_tiles
	_log.clear()
	_events_shown = 0
	_result_logged = false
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


## Mission results (D-38): primary outcome plus optional-objective status, logged once.
func _log_result() -> void:
	var s := mission.state
	if _result_logged or s.phase != MissionState.Phase.ENDED:
		return
	_result_logged = true
	_push_log("[RESULT] %s. %s" % ["Files extracted" if s.mission_complete else "Captured", _intel_result()])


func _intel_result() -> String:
	if not mission.map.has_intel:
		return "No optional objective"
	return "Optional intel: " + ("collected" if mission.state.intel_acquired else "not collected")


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
	_log_result()
	var s := mission.state
	var rules := mission.rules
	if s.mission_complete:
		_objective_label.text = "OBJECTIVE: Complete"
		_status_label.text = "MISSION COMPLETE  (%s) - R to restart" % _intel_short()
		_status_label.add_theme_color_override("font_color", Palette.OBJECTIVE)
	elif s.mission_failed:
		_objective_label.text = "OBJECTIVE: Failed"
		_status_label.text = "CAPTURED - MISSION FAILED  (%s) - R to restart" % _intel_short()
		_status_label.add_theme_color_override("font_color", Palette.DANGER)
	else:
		_objective_label.text = "OBJECTIVE: " + ("Reach extraction (EXIT)" if s.files_acquired else "Retrieve the research files (TERM)")
		if mission.map.has_intel and not s.intel_acquired:
			_objective_label.text += "   Optional: INTEL"
		_status_label.text = "ENEMY PHASE..." if s.phase == MissionState.Phase.ENEMY else ""
		_status_label.add_theme_color_override("font_color", Palette.SUSPICION)
	var alert_style: Array = ALERT_STYLE[s.alert_level]
	_alert_label.text = "%s ALERT %d  %s" % [alert_style[0], s.alert_level, MissionState.ALERT_NAMES[s.alert_level]]
	_alert_label.add_theme_color_override("font_color", alert_style[1])
	_alert_label.tooltip_text = s.alert_reason
	_turn_label.text = "TURN  %d" % s.turn
	_phase_label.text = "PHASE  " + {
		MissionState.Phase.PLAYER: "PLAYER",
		MissionState.Phase.ENEMY: "ENEMY",
		MissionState.Phase.ENDED: "ENDED",
	}[s.phase]
	_ap_label.text = "AP  %d / %d   [%s]" % [s.ap, rules.ap_per_turn, "#".repeat(s.ap) + "-".repeat(maxi(rules.ap_per_turn - s.ap, 0))]
	_files_label.text = "FILES  " + ("ACQUIRED" if s.files_acquired else "NOT ACQUIRED")
	_files_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.files_acquired else Palette.TEXT)
	_intel_label.visible = mission.map.has_intel
	_intel_label.text = "INTEL (optional)  " + ("COLLECTED" if s.intel_acquired else "NOT COLLECTED")
	_intel_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.intel_acquired else Palette.TEXT)
	_mode_label.text = "MODE  " + _mode_description()
	for i in _mode_buttons.size():
		_mode_buttons[i].button_pressed = i == _mode
	# Two guards per line so six guards fit the 1280 x 720 layout (M3C.1).
	var entries: PackedStringArray = []
	for g in s.guards:
		entries.append(("%s  %s%s" % [g.label(), g.state_name(), " (sees you)" if g.sees_player else ""]).rpad(22))
	var guard_lines: PackedStringArray = []
	for i in range(0, entries.size(), 2):
		guard_lines.append(" ".join(entries.slice(i, i + 2)).strip_edges())
	_guards_label.text = "GUARDS\n" + "\n".join(guard_lines)
	var player_turn := s.phase == MissionState.Phase.PLAYER
	var targeting := _targeting != NOT_TARGETING
	_end_turn_button.disabled = not player_turn or targeting
	_terminal_button.disabled = not player_turn or targeting
	_door_button.disabled = not player_turn
	_intel_button.visible = mission.map.has_intel
	_intel_button.disabled = not player_turn or targeting or s.intel_acquired
	_patrols_button.button_pressed = _map_view.show_patrols
	_door_button.button_pressed = _targeting == DOOR_ACTION
	_undo_button.disabled = targeting or not mission.can_undo()
	_undo_label.text = _undo_status()
	var r := mission.rules
	var labels := [
		"Decoy [F]\n%d AP  %d/%d" % [r.decoy_cost, s.decoy_charges, r.decoy_charges],
		"Stun [G]\n%d AP  %d/%d" % [r.stun_cost, s.stun_charges, r.stun_charges],
		"Takedown [T]\n%d AP  no limit" % r.takedown_cost,
	]
	for i in _equipment_buttons.size():
		_equipment_buttons[i].text = labels[i]
		_equipment_buttons[i].disabled = not player_turn
		_equipment_buttons[i].button_pressed = _targeting == i
	if targeting:
		var tile := _targets[_target_index]
		var item_name: String = EQUIPMENT_NAMES[_targeting]
		_status_label.text = "TARGETING %s  %d/%d" % [item_name, _target_index + 1, _targets.size()]
		_status_label.add_theme_color_override("font_color", Palette.PLAYER)
		_help_label.text = "TARGETING %s  -  target (%d, %d)\n%s\nTab / arrows / WASD: next or previous target\nClick a highlighted tile: select it\nEnter: confirm     Esc: cancel (nothing is spent)" % [item_name, tile.x, tile.y, _restriction(_targeting)]
		_map_view.targets = _targets
		_map_view.cursor = tile
	else:
		_help_label.text = HELP_TEXT
		_map_view.targets = [] as Array[Vector2i]
		_map_view.cursor = MapView.NO_TILE
	_map_view.queue_redraw()


func _intel_short() -> String:
	if not mission.map.has_intel:
		return "no optional objective"
	return "intel " + ("collected" if mission.state.intel_acquired else "not collected")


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
	_alert_label = Label.new()
	top_box.add_child(_alert_label)
	_status_label = Label.new()
	top_box.add_child(_status_label)

	# Middle: map (center) and control panel (right).
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 6)
	root.add_child(middle)
	# The map view fills the centre area and scales the grid to fit it (D-28).
	_map_view = MapView.new()
	_map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(_map_view)
	_map_view.setup(mission)
	_map_view.tile_clicked.connect(_on_map_tile_clicked)

	var right := _panel(middle)
	right.custom_minimum_size.x = 320
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	right.add_child(right_box)
	_turn_label = _stat_label(right_box)
	_phase_label = _stat_label(right_box)
	_ap_label = _stat_label(right_box)
	_files_label = _stat_label(right_box)
	_intel_label = _stat_label(right_box, 13)
	_mode_label = _stat_label(right_box, 14)
	var mode_row := HBoxContainer.new()
	right_box.add_child(mode_row)
	for entry in [["Walk [1]", Mode.WALK], ["Quiet [2]", Mode.QUIET], ["Sprint [3]", Mode.SPRINT]]:
		var button := _button(mode_row, entry[0], _select_mode.bind(entry[1]))
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mode_buttons.append(button)
	var gear_row := HBoxContainer.new()
	right_box.add_child(gear_row)
	for item in [ActionSystem.Equipment.DECOY, ActionSystem.Equipment.STUN, ActionSystem.Equipment.TAKEDOWN]:
		var gear := _button(gear_row, "", _on_equipment_pressed.bind(item))
		gear.toggle_mode = true
		gear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gear.add_theme_font_size_override("font_size", 13)
		_equipment_buttons.append(gear)
	var interact_row := HBoxContainer.new()
	right_box.add_child(interact_row)
	_terminal_button = _button(interact_row, "Term [E] %dAP" % mission.rules.terminal_cost, _on_terminal_pressed)
	_intel_button = _button(interact_row, "Intel [I] %dAP" % mission.rules.intel_cost, _on_intel_pressed)
	_door_button = _button(interact_row, "Door [Q] %dAP" % mission.rules.door_cost, _on_equipment_pressed.bind(DOOR_ACTION))
	_door_button.toggle_mode = true
	for button in [_terminal_button, _intel_button, _door_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 13)
	_end_turn_button = _button(right_box, "End Turn  [Enter]", _on_end_turn_pressed)
	var undo_row := HBoxContainer.new()
	right_box.add_child(undo_row)
	_undo_button = _button(undo_row, "Undo [Ctrl+Z]", _on_undo_pressed)
	_patrols_button = _button(undo_row, "Patrols [P]", _on_patrols_toggled)
	_patrols_button.toggle_mode = true
	_restart_button = _button(undo_row, "Restart [R]", _on_restart_pressed)
	for button in [_undo_button, _patrols_button, _restart_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 13)
	_undo_label = Label.new()
	_undo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_undo_label.add_theme_font_size_override("font_size", 12)
	right_box.add_child(_undo_label)
	# No separators: the M3C.2 intel and preview controls must still fit 1280 x 720.
	_guards_label = _stat_label(right_box, 14)

	# Bottom: communications / event log (left) and controls (right).
	var bottom := _panel(root)
	# Fixed height (fits 5 log lines and the 6-line help) so the map never resizes as the log fills.
	bottom.custom_minimum_size.y = 144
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
	_help_label = Label.new()
	_help_label.custom_minimum_size.x = 470
	_help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_label.add_theme_font_size_override("font_size", 12)
	_help_label.text = HELP_TEXT
	bottom_row.add_child(_help_label)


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
