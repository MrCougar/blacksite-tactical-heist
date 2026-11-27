extends Control
## Gameplay screen (M5A layout): fullscreen tactical map with a slim status bar on top, a compact
## action bar at the bottom, and on-demand panels (security comms, controls). Input handling.
## Reads authoritative state from `mission` and sends commands; never mutates state itself.
## M5D: hosted by scenes/app.gd (menus); it asks for the pause menu (Esc) and reports the mission
## end; it also runs stand-alone (tests). Restarting a mission in progress asks first (D-46).

signal pause_requested
## Emitted once when the mission ends (extraction or capture); cleared by a restart.
signal mission_finished(success: bool)

const ActionResult = preload("res://core/action_result.gd")
const ActionSystem = preload("res://core/action_system.gd")
const AudioDirector = preload("res://scenes/audio/audio_director.gd")
const Guard = preload("res://core/guard.gd")
const MapView = preload("res://scenes/map_view.gd")
const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")
const Palette = preload("res://scenes/palette.gd")
const Controls = preload("res://scenes/ui/controls.gd")
const KeyBindings = preload("res://scenes/ui/key_bindings.gd")
const UiStyle = preload("res://scenes/ui/ui_style.gd")
const GreyboxFacility = preload("res://levels/greybox_facility.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
## Playable level (M3C.1) and the earlier levels kept as regression fixtures.
const LEVELS := {"research": ResearchFacility, "security": SecurityFacility, "greybox": GreyboxFacility}

enum Mode { WALK, QUIET, SPRINT }

const LOG_LINES := 8
## HUD bar heights; the fitted map stays clear of them (it may scroll under them when zoomed).
const TOP_BAR_H := 50
const ACTION_BAR_H := 72
## Keyboard actions (KeyBindings, remappable in Settings) and what they do here.
const MOVE_ACTIONS := {
	"move_up": Vector2i.UP, "move_down": Vector2i.DOWN, "move_left": Vector2i.LEFT, "move_right": Vector2i.RIGHT,
}
const EVENT_PREFIX := {
	"spotted": "[ALERT] ", "capture": "[CAPTURED] ", "info": "[COMMS] ",
	"lost": "[COMMS] ", "search_end": "[COMMS] ", "abandon": "[COMMS] ",
	"gear": "[GEAR] ", "incapacitated": "[GEAR] ", "recover": "[COMMS] ",
	"camera": "[CAMERA] ", "discovery": "[ALERT] ", "alert": "[SECURITY] ", "door": "[DOOR] ",
	"intel": "[INTEL] ",
}
## Contextual interaction (E): checked in this order when the faced object is not usable.
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const ALERT_STYLE := {
	MissionState.Alert.NORMAL: ["[ - ]", Palette.TEXT],
	MissionState.Alert.SUSPICIOUS: ["[ ! ]", Palette.SUSPICION],
	MissionState.Alert.CONFIRMED: ["[!!!]", Palette.DANGER],
}
const EQUIPMENT_ACTIONS := {
	"decoy": ActionSystem.Equipment.DECOY,
	"stun": ActionSystem.Equipment.STUN,
	"takedown": ActionSystem.Equipment.TAKEDOWN,
}
const EQUIPMENT_NAMES := {
	ActionSystem.Equipment.DECOY: "DECOY",
	ActionSystem.Equipment.STUN: "STUN",
	ActionSystem.Equipment.TAKEDOWN: "TAKEDOWN",
}
const NOT_TARGETING := -1
const QUIET_RESULTS := ["Moved.", "Moved quietly."]

## Visible pause for the enemy phase. Tests set this to 0 for a synchronous transition.
var enemy_phase_delay: float = 0.4
## Level to play; set before the scene enters the tree (tests select fixtures with it).
var level_id: String = "research"
var mission: Mission

var _mode: Mode = Mode.WALK
var _sprint_tiles: int = 3
var _map_view: MapView
## M5C sound (presentation only).
var _audio: AudioDirector
var _objective_label: Label
var _status_label: Label
var _turn_label: Label
var _phase_label: Label
var _ap_label: Label
var _files_label: Label
var _mode_label: Label
var _mode_buttons: Array[Button] = []
var _guards_label: Label
## Contextual interaction button (E); its text names the action and its AP cost.
var _interact_button: Button
## Last movement direction: the interaction prefers the object in front (presentation state).
var _facing: Vector2i = Vector2i.DOWN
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
var _intel_label: Label
var _patrols_button: Button
var _hud: Control
var _top_bar: PanelContainer
var _action_bar: PanelContainer
var _comms_panel: PanelContainer
var _help_panel: PanelContainer
var _ticker_label: Label
var _log_button: Button
var _help_button: Button
var _help_open: bool = false
var _shown_alert: int = 0
## The [RESULT] debrief line is logged once per mission end.
var _result_logged: bool = false
var _finish_signalled: bool = false
## Restart confirmation (D-46).
var _confirm_panel: Control
var _confirm_label: Label
var _menu_button: Button
## Mouse movement (M5D): the hovered map tile drives the path preview.
var _hover_tile: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	KeyBindings.ensure_registered()
	var level = LEVELS[level_id]
	mission = Mission.new(level.LAYOUT, null, level.GUARDS, level.CAMERAS)
	_sprint_tiles = mission.rules.sprint_max_tiles
	mission.changed.connect(_refresh)
	_build_ui()
	_map_view.tile_hovered.connect(_on_map_tile_hovered)
	_audio = AudioDirector.new()
	_audio.mission = mission
	add_child(_audio)
	_push_log("Infiltration started. Retrieve the research files from the terminal.")
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	# One action per physical key press: held-key repeats (echo) are ignored.
	if key == null or not key.pressed or key.echo:
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if confirm_open():
		# The restart confirmation owns the keyboard (D-46).
		if code in [KEY_ENTER, KEY_KP_ENTER, KEY_Y]:
			restart_mission()
		elif code in [KEY_ESCAPE, KEY_N]:
			_cancel_restart()
		get_viewport().set_input_as_handled()
		return
	if _targeting != NOT_TARGETING:
		# Targeting owns the keyboard: no movement, no end turn, no terminal.
		_targeting_input(code, KeyBindings.action_for_event(key), key.shift_pressed)
		get_viewport().set_input_as_handled()
		return
	var action := KeyBindings.action_for_event(key)
	if code == KEY_ESCAPE and (_comms_panel.visible or _help_open):
		_comms_panel.visible = false
		_help_open = false
		_refresh()
	elif code == KEY_ESCAPE:
		pause_requested.emit()
	elif MOVE_ACTIONS.has(action):
		_move(MOVE_ACTIONS[action])
	elif EQUIPMENT_ACTIONS.has(action):
		_begin_targeting(EQUIPMENT_ACTIONS[action])
	elif _view_action(action):
		pass
	else:
		match action:
			"undo": _on_undo_pressed()
			"patrols": _on_patrols_toggled()
			"mode_walk": _select_mode(Mode.WALK)
			"mode_quiet": _select_mode(Mode.QUIET)
			"mode_sprint": _select_mode(Mode.SPRINT)
			"interact": _on_interact_pressed()
			"comms": _toggle_log()
			"help": _toggle_help()
			# End turn has its own key (Space by default); Enter is reserved for confirming targets.
			"end_turn": _on_end_turn_pressed()
			"restart": _on_restart_pressed()
			_: return
	get_viewport().set_input_as_handled()


## Zoom actions (M5A): in / out around the map centre, fit. Returns true if handled.
func _view_action(action: String) -> bool:
	var centre := Vector2(_map_view.size.x / 2.0, TOP_BAR_H + (_map_view.size.y - TOP_BAR_H - ACTION_BAR_H) / 2.0)
	match action:
		"zoom_in":
			_map_view.zoom_step(1, centre)
		"zoom_out":
			_map_view.zoom_step(-1, centre)
		"zoom_fit":
			_map_view.reset_view()
		_:
			return false
	return true


## Called by the menu shell after a key was remapped: HUD hints and the Help panel follow.
func refresh_bindings() -> void:
	_refresh()


## Button texts that name keys, from the active bindings (KeyBindings; remappable in Settings).
func _apply_key_hints() -> void:
	_log_button.text = "Comms [%s]" % KeyBindings.hint("comms")
	_help_button.text = "Help [%s]" % KeyBindings.hint("help")
	for i in _mode_buttons.size():
		_mode_buttons[i].text = "%s [%s]" % [["Walk", "Quiet", "Sprint"][i], KeyBindings.hint(["mode_walk", "mode_quiet", "mode_sprint"][i])]
	_undo_button.text = "Undo\n[%s]" % KeyBindings.hint("undo")
	_patrols_button.text = "Patrols\n[%s]" % KeyBindings.hint("patrols")
	_restart_button.text = "Restart\n[%s]" % KeyBindings.hint("restart")
	_end_turn_button.text = "END TURN\n[%s]" % KeyBindings.hint("end_turn")


func _toggle_log() -> void:
	_audio.ui("ui_click")
	_comms_panel.visible = not _comms_panel.visible
	_refresh()


func _toggle_help() -> void:
	_audio.ui("ui_click")
	_help_open = not _help_open
	_refresh()


func _move(direction: Vector2i) -> void:
	_facing = direction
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
	_audio.ui("ui_click")
	_refresh()


## Contextual interaction (E): doors, the terminal and the intelligence locker next to the player.
## The object in front (last movement direction) wins if it can be used now; otherwise the first
## usable one in a fixed order (terminal, intel, then doors Up, Right, Down, Left); if none can be
## used, the faced (or first) object is tried so its refusal reason is shown. Eligibility and costs
## are the actions' own. Returns {} when nothing is next to the player.
func _interaction() -> Dictionary:
	var m := mission
	var s := m.state
	var candidates: Array[Dictionary] = []
	if not s.files_acquired and m.can_reach_terminal():
		candidates.append({"kind": "terminal", "tile": m.map.terminal, "label": "Download files", "cost": m.rules.terminal_cost})
	if m.map.has_intel and not s.intel_acquired and m.can_reach_intel():
		candidates.append({"kind": "intel", "tile": m.map.intel, "label": "Collect intel", "cost": m.rules.intel_cost})
	for d in DIRECTIONS:
		var t: Vector2i = s.player_pos + d
		if m.map.is_door(t):
			var label: String = {MissionMap.DoorState.OPEN: "Close door", MissionMap.DoorState.CLOSED: "Open door",
					MissionMap.DoorState.LOCKED: "Door locked"}[m.map.door_state(t)]
			candidates.append({"kind": "door", "tile": t, "label": label, "cost": m.rules.door_cost})
	if candidates.is_empty():
		return {}
	var faced := s.player_pos + _facing
	candidates.sort_custom(func(a, b): return int(a["tile"] == faced) > int(b["tile"] == faced))
	for c in candidates:
		if _usable(c):
			return c
	return candidates[0]


func _usable(c: Dictionary) -> bool:
	var s := mission.state
	if s.phase != MissionState.Phase.PLAYER or s.ap < c["cost"]:
		return false
	return c["kind"] != "door" or mission.validate_door(c["tile"]) == null


func _on_interact_pressed() -> void:
	if _targeting != NOT_TARGETING:
		return
	var c := _interaction()
	match c.get("kind", ""):
		"terminal":
			_report(mission.interact_terminal())
		"intel":
			_report(mission.interact_intel())
		"door":
			_report(mission.interact_door(c["tile"]))
		_:
			_report(ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "Nothing to interact with here (stand next to a door, the terminal or the intelligence locker)."))


## Patrol preview (D-29): presentation only, allowed in any phase, also while targeting.
func _on_patrols_toggled() -> void:
	_audio.ui("ui_click")
	_map_view.show_patrols = not _map_view.show_patrols
	_refresh()


# --- Equipment targeting (D-31) ------------------------------------------------------------

func _targeting_input(code: int, action: String, shift: bool) -> void:
	match code:
		KEY_ESCAPE:
			_cancel_targeting()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_confirm_target()
			return
		KEY_TAB:
			_cycle_target(-1 if shift else 1)
			return
	match action:
		"move_right", "move_down":
			_cycle_target(1)
		"move_left", "move_up":
			_cycle_target(-1)
		"restart":
			_on_restart_pressed()
		"patrols":
			_on_patrols_toggled()
		_:
			if _view_action(action):
				return
			if EQUIPMENT_ACTIONS.has(action):
				_begin_targeting(EQUIPMENT_ACTIONS[action])


func _begin_targeting(item: int) -> void:
	var unavailable := mission.equipment_available(item)
	if unavailable:
		_end_targeting()
		_report(unavailable)
		return
	var targets := mission.valid_targets(item)
	if targets.is_empty():
		_end_targeting()
		_push_log("[DENIED] %s: no valid target. %s" % [EQUIPMENT_NAMES[item], _restriction(item)])
		_audio.ui("ui_refuse")
		_refresh()
		return
	_audio.ui("ui_target")
	_targeting = item
	_targets = targets
	_target_index = 0
	_refresh()


func _cycle_target(step: int) -> void:
	_target_index = posmod(_target_index + step, _targets.size())
	_audio.ui("ui_click")
	_refresh()


func _confirm_target() -> void:
	var item := _targeting
	var target := _targets[_target_index]
	_end_targeting()
	_report(mission.use_equipment(item, target))


func _cancel_targeting() -> void:
	var item := _targeting
	_end_targeting()
	_audio.ui("ui_cancel")
	_push_log("%s targeting cancelled." % EQUIPMENT_NAMES[item])
	_refresh()


func _end_targeting() -> void:
	_targeting = NOT_TARGETING
	_targets = []
	_target_index = 0


func _on_map_tile_clicked(tile: Vector2i) -> void:
	if confirm_open():
		return
	if _targeting == NOT_TARGETING:
		_click_move(tile)
		return
	var index := _targets.find(tile)
	if index < 0:
		_push_log("[DENIED] Not a valid %s target. %s" % [EQUIPMENT_NAMES[_targeting], _restriction(_targeting)])
		_audio.ui("ui_refuse")
	else:
		_target_index = index
		_audio.ui("ui_click")
	_refresh()


# --- Mouse movement (M5D, D-24) -------------------------------------------------------------
# Clicking a tile moves there in the current mode, one validated command per step: walk and quiet
# move follow the shortest path of enterable tiles; sprint goes in a straight line. Movement stops
# when AP runs out, a step is refused, or anything reacts (a new event), so nothing happens that
# the player could not have done with the keyboard. Clicking a closed door, the terminal or the
# intel next to the player uses it (like E while facing it).

func _click_move(tile: Vector2i) -> void:
	var s := mission.state
	if tile == s.player_pos:
		return
	if not _clicked_interactable(tile).is_empty():
		_facing = tile - s.player_pos
		_on_interact_pressed()
		return
	if s.phase != MissionState.Phase.PLAYER:
		_report(ActionResult.new(false, ActionResult.Code.NOT_PLAYER_PHASE, "Mission over." if s.phase == MissionState.Phase.ENDED else "Wait for your turn."))
		return
	var path := click_path(tile)
	if path.is_empty():
		var why := "Sprint moves in a straight line, up to %d tiles." % _sprint_tiles if _mode == Mode.SPRINT else "No free path there."
		_report(ActionResult.new(false, ActionResult.Code.BLOCKED, "Cannot move to (%d, %d). %s" % [tile.x, tile.y, why]))
		return
	if _mode == Mode.SPRINT:
		_facing = path[0] - s.player_pos
		_report(mission.sprint(_facing, path.size()))
		return
	var steps := affordable_steps(path)
	if steps == 0:
		_move(path[0] - s.player_pos) # the command explains the refusal (AP)
		return
	for i in steps:
		var events_before := s.events.size()
		_move(path[i] - s.player_pos)
		if s.player_pos != path[i]:
			return # refused: already reported
		if s.events.size() != events_before or s.phase != MissionState.Phase.PLAYER:
			if s.phase == MissionState.Phase.PLAYER and i < path.size() - 1:
				_push_log("[MOVE] Stopped: something reacted to you.")
				_refresh()
			return
	if steps < path.size():
		_push_log("[MOVE] Out of AP: %d tile%s to go." % [path.size() - steps, "" if path.size() - steps == 1 else "s"])
		_refresh()


## Path for a click (excluding the start), or [] if the current mode cannot get there.
func click_path(goal: Vector2i) -> Array[Vector2i]:
	var m := mission
	var start := m.state.player_pos
	var path: Array[Vector2i] = []
	if goal == start or not m.player_can_enter(goal):
		return path
	if _mode == Mode.SPRINT:
		var d := goal - start
		if (d.x != 0 and d.y != 0) or maxi(absi(d.x), absi(d.y)) > _sprint_tiles:
			return path
		var dir := Vector2i(signi(d.x), signi(d.y))
		var t := start
		while t != goal:
			t += dir
			if not m.player_can_enter(t):
				return [] as Array[Vector2i]
			path.append(t)
		return path
	var came := {start: start}
	var frontier: Array[Vector2i] = [start]
	var head := 0
	while head < frontier.size() and not came.has(goal):
		var cur := frontier[head]
		head += 1
		for d in DIRECTIONS:
			var n: Vector2i = cur + d
			if not came.has(n) and m.player_can_enter(n):
				came[n] = cur
				frontier.append(n)
	if not came.has(goal):
		return path
	var c := goal
	while c != start:
		path.push_front(c)
		c = came[c]
	return path


## Steps of `path` the remaining AP pays for this turn in the current mode.
func affordable_steps(path: Array[Vector2i]) -> int:
	var s := mission.state
	var r := mission.rules
	match _mode:
		Mode.SPRINT:
			return path.size() if s.ap >= r.sprint_cost else 0
		Mode.QUIET:
			return mini(path.size(), s.ap / r.quiet_cost)
	return mini(path.size(), s.ap / r.walk_cost)


## A closed or locked door, the terminal or the intel orthogonally next to the player, or {}.
func _clicked_interactable(tile: Vector2i) -> Dictionary:
	var m := mission
	if not MissionMap.is_orthogonally_adjacent(tile, m.state.player_pos):
		return {}
	if m.map.is_door(tile) and m.map.door_state(tile) != MissionMap.DoorState.OPEN:
		return {"kind": "door"}
	if tile == m.map.terminal and not m.state.files_acquired:
		return {"kind": "terminal"}
	if m.map.has_intel and tile == m.map.intel and not m.state.intel_acquired:
		return {"kind": "intel"}
	return {}


func _on_map_tile_hovered(tile: Vector2i) -> void:
	_hover_tile = tile
	_update_move_preview()
	_map_view.queue_redraw()


func _update_move_preview() -> void:
	var path: Array[Vector2i] = []
	var reach := 0
	var s := mission.state
	if _targeting == NOT_TARGETING and not confirm_open() and s.phase == MissionState.Phase.PLAYER \
			and _hover_tile != MapView.NO_TILE and _clicked_interactable(_hover_tile).is_empty():
		path = click_path(_hover_tile)
		reach = affordable_steps(path)
	_map_view.move_preview = path
	_map_view.move_preview_reach = reach


func _on_menu_pressed() -> void:
	if _targeting != NOT_TARGETING or confirm_open():
		return
	pause_requested.emit()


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
	return "Stand directly behind a guard that is not pursuing you, outside its view. Out %d enemy phases; silent." % r.takedown_duration


func _on_end_turn_pressed() -> void:
	if _targeting != NOT_TARGETING:
		return
	var result := mission.end_turn()
	_report(result)
	if not result.ok:
		return
	_audio.ui("turn_end")
	_transition_id += 1
	if enemy_phase_delay <= 0.0:
		_finish_enemy_phase(_transition_id)
	else:
		get_tree().create_timer(enemy_phase_delay, false).timeout.connect(_finish_enemy_phase.bind(_transition_id))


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
	var result := mission.undo_move()
	if result.ok:
		_audio.player_undo()
	_report(result)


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


## R / Restart button: asks for confirmation while a mission is in progress (D-46).
func _on_restart_pressed() -> void:
	if restart_needs_confirmation():
		_end_targeting()
		_audio.ui("ui_target")
		_confirm_panel.visible = true
		_refresh()
	else:
		restart_mission()


## A mission is in progress once anything happened: a later turn or AP spent. Not after it ended.
func restart_needs_confirmation() -> bool:
	var s := mission.state
	return s.phase != MissionState.Phase.ENDED and (s.turn > 1 or s.ap < mission.rules.ap_per_turn)


func confirm_open() -> bool:
	return _confirm_panel != null and _confirm_panel.visible


func _cancel_restart() -> void:
	_confirm_panel.visible = false
	_audio.ui("ui_cancel")
	_refresh()


## Restarts immediately (confirmed, or nothing to lose).
func restart_mission() -> void:
	if _confirm_panel != null:
		_confirm_panel.visible = false
	_finish_signalled = false
	_transition_id += 1
	_end_targeting()
	mission.restart()
	_map_view.reset_animation()
	_audio.reset()
	_audio.ui("ui_confirm")
	_mode = Mode.WALK
	_sprint_tiles = mission.rules.sprint_max_tiles
	_log.clear()
	_events_shown = 0
	_result_logged = false
	_push_log("Mission restarted.")
	_refresh()


func _report(result: ActionResult) -> void:
	_flush_events()
	if not result.ok:
		_audio.ui("ui_refuse")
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
	if s.phase == MissionState.Phase.ENDED and not _finish_signalled:
		_finish_signalled = true
		mission_finished.emit(s.mission_complete)
	_update_move_preview()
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
	# Latest comms line, so the log can stay collapsed.
	_ticker_label.text = _log[_log.size() - 1] if not _log.is_empty() else ""
	var alert_style: Array = ALERT_STYLE[s.alert_level]
	_alert_label.text = "%s ALERT %d  %s" % [alert_style[0], s.alert_level, MissionState.ALERT_NAMES[s.alert_level]]
	_alert_label.add_theme_color_override("font_color", alert_style[1])
	_alert_label.tooltip_text = s.alert_reason
	# Brief flash when the alert rises (M5B, presentation only).
	if s.alert_level > _shown_alert and is_inside_tree():
		_alert_label.modulate = Color(2.2, 2.2, 2.2)
		create_tween().tween_property(_alert_label, "modulate", Color.WHITE, 0.6)
	_shown_alert = s.alert_level
	_map_view.player_move_mode = _mode
	_audio.move_mode = _mode
	_turn_label.text = "TURN  %d" % s.turn
	_phase_label.text = "PHASE  " + {
		MissionState.Phase.PLAYER: "PLAYER",
		MissionState.Phase.ENEMY: "ENEMY",
		MissionState.Phase.ENDED: "ENDED",
	}[s.phase]
	_ap_label.text = "AP  %d / %d  [%s]" % [s.ap, rules.ap_per_turn, "#".repeat(s.ap) + "-".repeat(maxi(rules.ap_per_turn - s.ap, 0))]
	_files_label.text = "FILES  " + ("ACQUIRED" if s.files_acquired else "NOT ACQUIRED")
	_files_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.files_acquired else Palette.TEXT)
	_intel_label.visible = mission.map.has_intel
	_intel_label.text = "INTEL (optional)  " + ("COLLECTED" if s.intel_acquired else "NOT COLLECTED")
	_intel_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.intel_acquired else Palette.TEXT)
	_mode_label.text = "MOVE  " + _mode_description()
	for i in _mode_buttons.size():
		_mode_buttons[i].button_pressed = i == _mode
	# Guard roster (security comms panel): two guards per line.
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
	# Contextual interaction: name, AP cost and availability of what E would do right now.
	var action := _interaction()
	if action.is_empty():
		_interact_button.text = "Interact [%s]\nnothing here" % KeyBindings.hint("interact")
		_interact_button.disabled = true
	else:
		_interact_button.text = "%s [%s]\n%d AP" % [action["label"], KeyBindings.hint("interact"), action["cost"]]
		_interact_button.disabled = targeting or not _usable(action)
	_patrols_button.button_pressed = _map_view.show_patrols
	_undo_button.disabled = targeting or not mission.can_undo()
	_undo_label.text = _undo_status()
	_undo_button.tooltip_text = _undo_label.text
	_log_button.button_pressed = _comms_panel.visible
	_help_button.button_pressed = _help_open
	_apply_key_hints()
	var r := mission.rules
	var labels := [
		"Decoy [%s]\n%d AP  %d/%d" % [KeyBindings.hint("decoy"), r.decoy_cost, s.decoy_charges, r.decoy_charges],
		"Stun [%s]\n%d AP  %d/%d" % [KeyBindings.hint("stun"), r.stun_cost, s.stun_charges, r.stun_charges],
		"Takedown [%s]\n%d AP  no limit" % [KeyBindings.hint("takedown"), r.takedown_cost],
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
		_help_label.text = "TARGETING %s  -  target (%d, %d)\n%s\nTab / %s: next or previous target\nClick a highlighted tile: select it\nEnter: confirm     Esc: cancel (nothing is spent)" % [item_name, tile.x, tile.y, _restriction(_targeting), " / ".join(PackedStringArray(["move_up", "move_left", "move_down", "move_right"].map(func(a: String) -> String: return KeyBindings.hint(a))))]
		_map_view.targets = _targets
		_map_view.cursor = tile
	else:
		_help_label.text = Controls.help_text()
		_map_view.targets = [] as Array[Vector2i]
		_map_view.cursor = MapView.NO_TILE
	# The controls panel opens on request, and by itself while targeting (restrictions, keys).
	_help_panel.visible = _help_open or targeting
	_map_view.ensure_visible(s.player_pos)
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
	background.color = Color("#05070a")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# The map is the fullscreen gameplay view (zoom, pan, tooltips); the HUD floats over it.
	_map_view = MapView.new()
	_map_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_map_view)
	# Level AREAS (optional) name the areas and select the styled ones.
	_map_view.setup(mission, LEVELS[level_id].get_script_constant_map().get("AREAS", []))
	_map_view.set_safe_area(TOP_BAR_H, ACTION_BAR_H)
	_map_view.tile_clicked.connect(_on_map_tile_clicked)

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	# Top status bar: objective and status (left), turn / AP / alert (right), panel toggles.
	_top_bar = _panel(_hud)
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = TOP_BAR_H
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	_top_bar.add_child(top)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	top.add_child(left)
	_objective_label = _stat_label(left, 14)
	_objective_label.clip_text = true
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 12)
	left.add_child(status_row)
	_status_label = _stat_label(status_row, 13)
	_ticker_label = _stat_label(status_row, 12)
	_ticker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_label.clip_text = true
	_ticker_label.add_theme_color_override("font_color", Palette.TEXT.darkened(0.35))
	var stats := GridContainer.new()
	stats.columns = 3
	stats.add_theme_constant_override("h_separation", 16)
	stats.add_theme_constant_override("v_separation", 0)
	top.add_child(stats)
	_turn_label = _stat_label(stats, 13)
	_phase_label = _stat_label(stats, 13)
	_files_label = _stat_label(stats, 12)
	_ap_label = _stat_label(stats, 13)
	_alert_label = _stat_label(stats, 13)
	_alert_label.mouse_filter = Control.MOUSE_FILTER_PASS # tooltip: alert reason
	_intel_label = _stat_label(stats, 12)
	var toggles := HBoxContainer.new()
	top.add_child(toggles)
	_menu_button = _button(toggles, "Menu [Esc]", _on_menu_pressed)
	_log_button = _button(toggles, "Comms [L]", _toggle_log)
	_log_button.toggle_mode = true
	_help_button = _button(toggles, "Help [H]", _toggle_help)
	_help_button.toggle_mode = true

	# Bottom action bar: movement, gear, interaction and turn controls in captioned groups.
	# Key hints in button texts follow the active bindings (_apply_key_hints).
	_action_bar = _panel(_hud)
	_action_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_action_bar.offset_top = -ACTION_BAR_H
	_action_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 22)
	_action_bar.add_child(bar)
	var move := _group(bar, "")
	_mode_label = move[0]
	for entry in [["Walk [1]", Mode.WALK], ["Quiet [2]", Mode.QUIET], ["Sprint [3]", Mode.SPRINT]]:
		var button := _button(move[1], entry[0], _select_mode.bind(entry[1]))
		button.toggle_mode = true
		_mode_buttons.append(button)
	var gear := _group(bar, "GEAR")
	for item in [ActionSystem.Equipment.DECOY, ActionSystem.Equipment.STUN, ActionSystem.Equipment.TAKEDOWN]:
		var button := _button(gear[1], "", _on_equipment_pressed.bind(item))
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 11)
		_equipment_buttons.append(button)
	var act := _group(bar, "INTERACT")
	_interact_button = _button(act[1], "Interact [E]", _on_interact_pressed)
	_interact_button.custom_minimum_size.x = 132
	_interact_button.add_theme_font_size_override("font_size", 11)
	var turn := _group(bar, "TURN")
	_undo_button = _button(turn[1], "Undo\n[Ctrl+Z]", _on_undo_pressed)
	_patrols_button = _button(turn[1], "Patrols\n[Q]", _on_patrols_toggled)
	_patrols_button.toggle_mode = true
	_restart_button = _button(turn[1], "Restart\n[R]", _on_restart_pressed)
	_end_turn_button = _button(turn[1], "END TURN\n[Space]", _on_end_turn_pressed)
	_end_turn_button.custom_minimum_size.x = 110
	for button in [_undo_button, _patrols_button, _restart_button, _end_turn_button]:
		button.add_theme_font_size_override("font_size", 11)

	# Security comms (collapsible, L): event log, guard roster, undo status.
	_comms_panel = _panel(_hud)
	_comms_panel.anchor_top = 1.0
	_comms_panel.anchor_bottom = 1.0
	_comms_panel.offset_left = 8
	_comms_panel.offset_right = 548
	_comms_panel.offset_bottom = -ACTION_BAR_H - 8
	_comms_panel.offset_top = -ACTION_BAR_H - 8
	_comms_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_comms_panel.visible = false
	var comms := VBoxContainer.new()
	_comms_panel.add_child(comms)
	var comms_title := _stat_label(comms, 11)
	comms_title.text = "SECURITY COMMS / EVENT LOG"
	comms_title.add_theme_color_override("font_color", Palette.PLAYER.darkened(0.2))
	_log_label = _stat_label(comms, 12)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.custom_minimum_size.x = 516 # wrap width (panel width minus margins)
	_guards_label = _stat_label(comms, 12)
	_undo_label = _stat_label(comms, 11)
	_undo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_undo_label.custom_minimum_size.x = 516

	# Controls / targeting help (H or F1; also shown while targeting).
	_help_panel = _panel(_hud)
	_help_panel.anchor_left = 1.0
	_help_panel.anchor_right = 1.0
	_help_panel.offset_right = -8
	_help_panel.offset_left = -548
	_help_panel.offset_top = TOP_BAR_H + 8
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help_panel.visible = false
	_help_label = _stat_label(_help_panel, 12)
	_help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_label.custom_minimum_size.x = 516
	_help_label.text = Controls.help_text()

	# Restart confirmation (D-46): centred; owns the keyboard while open.
	# A full-screen dimmed layer: modal, so map clicks cannot act behind it.
	_confirm_panel = ColorRect.new()
	(_confirm_panel as ColorRect).color = Color(0.0, 0.01, 0.02, 0.6)
	_confirm_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_panel.visible = false
	_hud.add_child(_confirm_panel)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_panel.add_child(centre)
	var confirm_box := _panel(centre)
	var confirm := VBoxContainer.new()
	confirm.add_theme_constant_override("separation", 10)
	confirm_box.add_child(confirm)
	_confirm_label = _stat_label(confirm, 15)
	_confirm_label.text = "RESTART MISSION?\nAll progress in this mission will be lost."
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	confirm.add_child(row)
	_button(row, "Restart [Enter]", restart_mission).custom_minimum_size.x = 140
	_button(row, "Cancel [Esc]", _cancel_restart).custom_minimum_size.x = 140


## Captioned button group for the action bar: returns [caption label, button row].
func _group(parent: Control, caption: String) -> Array:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	var label := _stat_label(box, 10)
	label.text = caption
	label.add_theme_color_override("font_color", Palette.PLAYER.darkened(0.25))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	return [label, row]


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
	return UiStyle.make_theme()
