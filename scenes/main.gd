extends Control
## Gameplay screen: the fullscreen tactical map with a minimal floating HUD (M5E). Always visible:
## a status row top left (AP, movement mode, alert, objectives toggle), system buttons top right
## (comms, controls, HUD toggle, pause menu), a command row bottom right (contextual interaction,
## undo, patrol preview, action wheel, End Turn) and the latest security message bottom left.
## Objectives, security comms and the controls panel expand on request; the radial action wheel
## (Q, the wheel button or a short right click) holds the movement modes and gear; V hides the HUD.
## Everything is playable with the mouse alone. Reads authoritative state from `mission` and sends
## commands; never mutates state itself.
## M5D: hosted by scenes/app.gd (menus); it asks for the pause menu (Esc) and reports the mission
## end; it also runs stand-alone (tests). Restarting a mission in progress asks first (D-46).

signal pause_requested
## Emitted once when the mission ends (extraction or capture); cleared by a restart.
signal mission_finished(success: bool)

const ActionResult = preload("res://core/action_result.gd")
const ActionSystem = preload("res://core/action_system.gd")
const ActionWheel = preload("res://scenes/ui/action_wheel.gd")
const AudioDirector = preload("res://scenes/audio/audio_director.gd")
const Guard = preload("res://core/guard.gd")
const IconButton = preload("res://scenes/ui/icon_button.gd")
const IconView = preload("res://scenes/ui/icon_view.gd")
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
## Screen bands the HUD rows use (M5E); the fitted map keeps clear of them while the HUD is shown
## (it may scroll under them when zoomed). Hiding the HUD gives the map the whole screen.
const HUD_TOP := 44
const HUD_BOTTOM := 56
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
const MODE_IDS := ["walk", "quiet", "sprint"]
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
var _hud: Control
## Status row (top left): AP, movement mode, alert, objectives toggle.
var _status_panel: PanelContainer
var _ap_label: Label
var _ap_pips: Control
var _mode_icon: Control
var _mode_label: Label
var _alert_label: Label
var _info_button: Button
## System buttons (top right).
var _system_bar: HBoxContainer
var _log_button: Button
var _help_button: Button
var _hud_button: Button
var _menu_button: Button
## Command row (bottom right).
var _command_bar: PanelContainer
## Contextual interaction (E); its text names the action and its AP cost. Hidden when there is none.
var _interact_button: Button
var _undo_button: Button
var _patrols_button: Button
var _wheel_button: Button
var _end_turn_button: Button
## Latest security message (bottom left); click to expand the comms panel.
var _ticker: Button
## Expandable panels.
var _info_panel: PanelContainer
var _objective_label: Label
var _files_label: Label
var _intel_label: Label
var _turn_label: Label
var _phase_label: Label
var _comms_panel: PanelContainer
var _log_label: Label
var _guards_label: Label
var _undo_label: Label
var _help_panel: PanelContainer
var _help_label: Label
var _info_open: bool = false
var _comms_open: bool = false
var _help_open: bool = false
## Banner (top centre): enemy phase, targeting (with mouse confirm / cancel), mission result.
var _banner: PanelContainer
var _status_label: Label
var _target_confirm: Button
var _target_cancel: Button
## Radial action wheel (M5E) and the HUD visibility toggle.
var _wheel: ActionWheel
var _hud_hidden: bool = false
var _hud_restore: Button
## Minimal HUD (shown while the HUD is hidden): AP counter top left, wheel button and restore
## button bottom right.
var _mini_ap: PanelContainer
var _mini_ap_label: Label
var _mini_ap_pips: Control
var _mini_bar: HBoxContainer
var _mini_wheel: Button
var _hud_rows: Array[Control] = []
## Last movement direction: the interaction prefers the object in front (presentation state).
var _facing: Vector2i = Vector2i.DOWN
var _log: PackedStringArray = []
var _events_shown: int = 0
var _transition_id: int = 0
## Equipment targeting mode (D-31). Presentation state only; nothing authoritative changes
## until a target is confirmed and Mission.use_equipment() validates and applies it.
var _targeting: int = NOT_TARGETING
var _targets: Array[Vector2i] = []
var _target_index: int = 0
## Target picked by a click: clicking it again confirms (mouse-only targeting, M5E).
var _armed_target: Vector2i = Vector2i(-1, -1)
var _shown_alert: int = 0
## The [RESULT] debrief line is logged once per mission end.
var _result_logged: bool = false
var _finish_signalled: bool = false
## Restart confirmation (D-46).
var _confirm_panel: Control
var _confirm_label: Label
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
	var action := KeyBindings.action_for_event(key)
	if _wheel.is_open():
		# Any key closes the wheel; Esc and the wheel key do nothing else.
		_wheel.close()
		if code == KEY_ESCAPE or action == "wheel":
			get_viewport().set_input_as_handled()
			return
	if action == "hud":
		toggle_hud()
		get_viewport().set_input_as_handled()
		return
	if _targeting != NOT_TARGETING:
		# Targeting owns the keyboard: no movement, no end turn, no terminal.
		_targeting_input(code, action, key.shift_pressed)
		get_viewport().set_input_as_handled()
		return
	if code == KEY_ESCAPE and (_comms_open or _help_open or _info_open):
		_comms_open = false
		_help_open = false
		_info_open = false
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
			"wheel": open_wheel()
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
	var centre := Vector2(_map_view.size.x / 2.0, HUD_TOP + (_map_view.size.y - HUD_TOP - HUD_BOTTOM) / 2.0)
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
	_log_button.text = "[%s]" % KeyBindings.hint("comms")
	_help_button.text = "[%s]" % KeyBindings.hint("help")
	_hud_button.text = "[%s]" % KeyBindings.hint("hud")
	_hud_restore.text = "[%s]" % KeyBindings.hint("hud")
	_mini_wheel.text = "[%s]" % KeyBindings.hint("wheel")
	_undo_button.text = "[%s]" % KeyBindings.hint("undo")
	_patrols_button.text = "[%s]" % KeyBindings.hint("patrols")
	_wheel_button.text = "[%s]" % KeyBindings.hint("wheel")
	_end_turn_button.text = "END TURN  [%s]" % KeyBindings.hint("end_turn")


func _toggle_log() -> void:
	_audio.ui("ui_click")
	_comms_open = not _comms_open
	_refresh()


func _toggle_help() -> void:
	_audio.ui("ui_click")
	_help_open = not _help_open
	_refresh()


func _toggle_info() -> void:
	_audio.ui("ui_click")
	_info_open = not _info_open
	_refresh()


## HUD visibility (M5E, remappable, V by default): hides every HUD row and panel except the banner,
## leaving the minimal HUD (AP counter top left; action wheel and restore buttons bottom right),
## and gives the fitted map the whole screen.
func toggle_hud() -> void:
	_audio.ui("ui_click")
	_hud_hidden = not _hud_hidden
	for row in _hud_rows:
		row.visible = not _hud_hidden
	_mini_ap.visible = _hud_hidden
	_mini_bar.visible = _hud_hidden
	_hud_restore.visible = _hud_hidden
	_map_view.set_safe_area(0.0 if _hud_hidden else float(HUD_TOP), 0.0 if _hud_hidden else float(HUD_BOTTOM))
	_refresh()


func hud_hidden() -> bool:
	return _hud_hidden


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


## Contextual interaction (E): doors, the terminal, the intelligence locker and (M5E) takedowns of
## an eligible guard next to the player. The object in front (last movement direction) wins if it
## can be used now; otherwise the first usable one in a fixed order (terminal, intel, takedowns,
## then doors Up, Right, Down, Left); if none can be used, the faced (or first) object is tried so
## its refusal reason is shown. Eligibility and costs are the actions' own. Returns {} when nothing
## is next to the player.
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
		if m.validate_equipment(ActionSystem.Equipment.TAKEDOWN, t) == null:
			candidates.append({"kind": "takedown", "tile": t, "label": "Take down %s" % _guard_on(t).label(), "cost": m.rules.takedown_cost})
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


func _guard_on(tile: Vector2i) -> Guard:
	for g in mission.state.guards:
		if g.pos == tile:
			return g
	return null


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
		"takedown":
			# Contextual takedown (M5E): the same validated command as the gear, no targeting step.
			_report(mission.use_equipment(ActionSystem.Equipment.TAKEDOWN, c["tile"]))
		_:
			_report(ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "Nothing to interact with here (stand next to a door, the terminal or the intelligence locker, or directly behind an unaware guard)."))


## Patrol preview (D-29): presentation only, allowed in any phase, also while targeting.
func _on_patrols_toggled() -> void:
	_audio.ui("ui_click")
	_map_view.show_patrols = not _map_view.show_patrols
	_refresh()


# --- Action wheel (M5E) ---------------------------------------------------------------------

## Opens the wheel, always at the centre of the screen (Q, the wheel buttons or a short right click);
## not while targeting or while the restart dialog is open.
func open_wheel() -> void:
	if confirm_open() or _targeting != NOT_TARGETING:
		return
	_audio.ui("ui_click")
	# The open wheel covers the map: drop its hover, preview and any drag until the wheel closes.
	_hover_tile = MapView.NO_TILE
	_map_view.clear_hover()
	_wheel.open(wheel_items())
	_update_move_preview()


func wheel_open() -> bool:
	return _wheel.is_open()


## The wheel's segments: the three movement modes, then the gear, with costs, charges and
## availability from the same checks the commands use.
func wheel_items() -> Array:
	var r := mission.rules
	var s := mission.state
	var items := []
	var modes := [
		["WALK", "%d AP / tile" % r.walk_cost, "Walk: %d AP per tile, noise %d." % [r.walk_cost, r.noise_walk]],
		["QUIET", "%d AP / tile" % r.quiet_cost, "Quiet: %d AP per tile, silent." % r.quiet_cost],
		["SPRINT %d" % _sprint_tiles, "%d AP" % r.sprint_cost, "Sprint: %d AP for up to %d tiles in a straight line, loud. Select again: length." % [r.sprint_cost, _sprint_tiles]],
	]
	for i in 3:
		items.append({"id": MODE_IDS[i], "icon": MODE_IDS[i], "label": modes[i][0], "info": modes[i][1], "detail": modes[i][2],
				"key": KeyBindings.hint("mode_" + MODE_IDS[i]), "available": true, "reason": "", "active": int(_mode) == i,
				"accent": Palette.PLAYER})
	var gear := [
		["decoy", "DECOY", "%d/%d  %d AP" % [s.decoy_charges, r.decoy_charges, r.decoy_cost], "Decoy: noise radius %d where it lands, range %d. Draws guards away." % [r.decoy_noise, r.decoy_range]],
		["stun", "STUN", "%d/%d  %d AP" % [s.stun_charges, r.stun_charges, r.stun_cost], "Stun: any active guard within %d tiles, out %d enemy phases. Noisy." % [r.stun_range, r.stun_duration]],
		["takedown", "TAKEDOWN", "%d AP" % r.takedown_cost, "Takedown: from directly behind an unaware guard, out %d phases. Silent." % r.takedown_duration],
	]
	for g in gear:
		var item: int = EQUIPMENT_ACTIONS[g[0]]
		var unavailable := mission.equipment_available(item)
		var reason := unavailable.message if unavailable != null else ""
		if reason.is_empty() and mission.valid_targets(item).is_empty():
			reason = "No valid target in reach. " + _restriction(item)
		items.append({"id": g[0], "icon": g[0], "label": g[1], "info": g[2], "detail": g[3], "key": KeyBindings.hint(g[0]),
				"available": reason.is_empty(), "reason": reason, "active": _targeting == item, "accent": Palette.SUSPICION})
	return items


## A segment was clicked: unavailable ones explain themselves in the wheel and keep it open.
func _on_wheel_selected(id: String) -> void:
	var items := wheel_items()
	for it in items:
		if it["id"] != id:
			continue
		if not it["available"]:
			_audio.ui("ui_refuse")
			_wheel.update_items(items)
			return
		_wheel.close()
		match id:
			"walk": _select_mode(Mode.WALK)
			"quiet": _select_mode(Mode.QUIET)
			"sprint": _select_mode(Mode.SPRINT)
			_: _on_equipment_pressed(EQUIPMENT_ACTIONS[id])
		return


func _on_wheel_button() -> void:
	open_wheel()


## Short right click on the map: closes the wheel or cancels targeting, otherwise opens the wheel.
func _on_map_context(_at: Vector2) -> void:
	if confirm_open():
		return
	if _wheel.is_open():
		_wheel.close()
		return
	if _targeting != NOT_TARGETING:
		_cancel_targeting()
		return
	open_wheel()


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
	_armed_target = MapView.NO_TILE
	_refresh()


func _cycle_target(step: int) -> void:
	_target_index = posmod(_target_index + step, _targets.size())
	_armed_target = MapView.NO_TILE
	_audio.ui("ui_click")
	_refresh()


func _confirm_target() -> void:
	if _targeting == NOT_TARGETING:
		return
	var item := _targeting
	var target := _targets[_target_index]
	_end_targeting()
	_report(mission.use_equipment(item, target))


func _cancel_targeting() -> void:
	if _targeting == NOT_TARGETING:
		return
	var item := _targeting
	_end_targeting()
	_audio.ui("ui_cancel")
	_push_log("%s targeting cancelled." % EQUIPMENT_NAMES[item])
	_refresh()


func _end_targeting() -> void:
	_targeting = NOT_TARGETING
	_targets = []
	_target_index = 0
	_armed_target = MapView.NO_TILE


## Left click on the map: moves (or interacts) outside targeting. While targeting, a click on a
## highlighted tile selects it and a second click on the same tile confirms it (mouse only).
func _on_map_tile_clicked(tile: Vector2i) -> void:
	if confirm_open() or _wheel.is_open():
		return
	if _targeting == NOT_TARGETING:
		_click_move(tile)
		return
	var index := _targets.find(tile)
	if index < 0:
		_push_log("[DENIED] Not a valid %s target. %s" % [EQUIPMENT_NAMES[_targeting], _restriction(_targeting)])
		_audio.ui("ui_refuse")
	elif tile == _armed_target and index == _target_index:
		_confirm_target()
		return
	else:
		_target_index = index
		_armed_target = tile
		_audio.ui("ui_click")
	_refresh()


# --- Mouse movement (M5D, D-24; safe paths M5E) ---------------------------------------------
# Clicking a tile moves there in the current mode, one validated command per step: walk and quiet
# move follow the shortest path of enterable tiles; sprint goes in a straight line. Paths never
# cross a capture tile (directly in front of an active guard, D-45); a destination reachable only
# through one is refused and previewed in red. Movement stops when AP runs out, a step is refused,
# or anything reacts (a new event), so nothing happens that the player could not have done with
# the keyboard. Clicking a closed door, the terminal, the intel or an eligible guard next to the
# player uses it (like E while facing it); distant guards are never approached automatically.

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
		var why := "No free path there."
		var g := _guard_on(tile)
		if g != null and g.state != Guard.State.INCAPACITATED:
			why = "%s is in the way. Take it down from directly behind (unaware guards only): %s or click it." % [g.label(), KeyBindings.hint("interact")]
		elif not hazard_path(tile).is_empty():
			why = "That route crosses a guard's capture tile (marked red). Choose another route."
		elif _mode == Mode.SPRINT:
			why = "Sprint moves in a straight line, up to %d tiles." % _sprint_tiles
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


## Path for a click (excluding the start), or [] if the current mode cannot get there. With
## `avoid_capture` (the default) capture tiles count as blocked, so the mouse never walks into one.
func click_path(goal: Vector2i, avoid_capture: bool = true) -> Array[Vector2i]:
	var m := mission
	var start := m.state.player_pos
	var path: Array[Vector2i] = []
	var danger: Array[Vector2i] = m.capture_tiles() if avoid_capture else ([] as Array[Vector2i])
	if goal == start or not m.player_can_enter(goal) or danger.has(goal):
		return path
	if _mode == Mode.SPRINT:
		var d := goal - start
		if (d.x != 0 and d.y != 0) or maxi(absi(d.x), absi(d.y)) > _sprint_tiles:
			return path
		var dir := Vector2i(signi(d.x), signi(d.y))
		var t := start
		while t != goal:
			t += dir
			if not m.player_can_enter(t) or danger.has(t):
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
			if not came.has(n) and m.player_can_enter(n) and not danger.has(n):
				came[n] = cur
				frontier.append(n)
	if not came.has(goal):
		return path
	var c := goal
	while c != start:
		path.push_front(c)
		c = came[c]
	return path


## The route the mouse refuses to take to `goal` because it crosses a capture tile, or [] if a safe
## route exists (or no route at all).
func hazard_path(goal: Vector2i) -> Array[Vector2i]:
	if not click_path(goal).is_empty():
		return [] as Array[Vector2i]
	return click_path(goal, false)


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


## A closed or locked door, the terminal, the intel or a guard that can be taken down, orthogonally
## next to the player, or {}.
func _clicked_interactable(tile: Vector2i) -> Dictionary:
	var m := mission
	if not MissionMap.is_orthogonally_adjacent(tile, m.state.player_pos):
		return {}
	if m.validate_equipment(ActionSystem.Equipment.TAKEDOWN, tile) == null:
		return {"kind": "takedown"}
	if m.map.is_door(tile) and m.map.door_state(tile) != MissionMap.DoorState.OPEN:
		return {"kind": "door"}
	if tile == m.map.terminal and not m.state.files_acquired:
		return {"kind": "terminal"}
	if m.map.has_intel and tile == m.map.intel and not m.state.intel_acquired:
		return {"kind": "intel"}
	return {}


func _on_map_tile_hovered(tile: Vector2i) -> void:
	if _wheel.is_open():
		return
	_hover_tile = tile
	_update_move_preview()
	_map_view.queue_redraw()


func _update_move_preview() -> void:
	var path: Array[Vector2i] = []
	var hazard: Array[Vector2i] = []
	var reach := 0
	var s := mission.state
	if _targeting == NOT_TARGETING and not confirm_open() and not _wheel.is_open() and s.phase == MissionState.Phase.PLAYER \
			and _hover_tile != MapView.NO_TILE and _clicked_interactable(_hover_tile).is_empty():
		path = click_path(_hover_tile)
		reach = affordable_steps(path)
		if path.is_empty():
			hazard = click_path(_hover_tile, false)
	_map_view.move_preview = path
	_map_view.move_preview_reach = reach
	_map_view.move_hazard = hazard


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
	return "Stand directly behind a guard that is not pursuing you, outside its view. Out %d enemy phases; silent. From there %s or a click on the guard does it directly." % [r.takedown_duration, KeyBindings.hint("interact")]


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
		_wheel.close()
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
	_wheel.close()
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
	var player_turn := s.phase == MissionState.Phase.PLAYER
	var targeting := _targeting != NOT_TARGETING
	# Objectives (expandable) and the banner.
	var restart_key := KeyBindings.hint("restart")
	if s.mission_complete:
		_objective_label.text = "OBJECTIVE: Complete"
		_status_label.text = "MISSION COMPLETE  (%s) - %s to restart" % [_intel_short(), restart_key]
		_status_label.add_theme_color_override("font_color", Palette.OBJECTIVE)
	elif s.mission_failed:
		_objective_label.text = "OBJECTIVE: Failed"
		_status_label.text = "CAPTURED - MISSION FAILED  (%s) - %s to restart" % [_intel_short(), restart_key]
		_status_label.add_theme_color_override("font_color", Palette.DANGER)
	else:
		_objective_label.text = "OBJECTIVE: " + ("Reach extraction (EXIT)" if s.files_acquired else "Retrieve the research files (TERM)")
		if mission.map.has_intel and not s.intel_acquired:
			_objective_label.text += "   Optional: INTEL"
		_status_label.text = "ENEMY PHASE..." if s.phase == MissionState.Phase.ENEMY else ""
		_status_label.add_theme_color_override("font_color", Palette.SUSPICION)
	_info_button.tooltip_text = _objective_label.text
	# Latest comms line, so the log can stay collapsed.
	_ticker.text = _log[_log.size() - 1] if not _log.is_empty() else ""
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
	_ap_label.text = "AP  %d / %d" % [s.ap, rules.ap_per_turn]
	_ap_pips.set_pips(s.ap, rules.ap_per_turn)
	_mini_ap_label.text = _ap_label.text
	_mini_ap_pips.set_pips(s.ap, rules.ap_per_turn)
	_files_label.text = "FILES  " + ("ACQUIRED" if s.files_acquired else "NOT ACQUIRED")
	_files_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.files_acquired else Palette.TEXT)
	_intel_label.visible = mission.map.has_intel
	_intel_label.text = "INTEL (optional)  " + ("COLLECTED" if s.intel_acquired else "NOT COLLECTED")
	_intel_label.add_theme_color_override("font_color", Palette.OBJECTIVE if s.intel_acquired else Palette.TEXT)
	_mode_label.text = _mode_description()
	_mode_icon.icon_name = MODE_IDS[_mode]
	_mode_icon.queue_redraw()
	# Guard roster (security comms panel): two guards per line.
	var entries: PackedStringArray = []
	for g in s.guards:
		entries.append(("%s  %s%s" % [g.label(), g.state_name(), " (sees you)" if g.sees_player else ""]).rpad(22))
	var guard_lines: PackedStringArray = []
	for i in range(0, entries.size(), 2):
		guard_lines.append(" ".join(entries.slice(i, i + 2)).strip_edges())
	_guards_label.text = "GUARDS\n" + "\n".join(guard_lines)
	_end_turn_button.disabled = not player_turn or targeting
	# Contextual interaction: name, AP cost and availability of what E would do right now.
	var action := _interaction()
	if action.is_empty():
		_interact_button.text = "Interact [%s]\nnothing here" % KeyBindings.hint("interact")
		_interact_button.disabled = true
	else:
		_interact_button.text = "%s [%s]\n%d AP" % [action["label"], KeyBindings.hint("interact"), action["cost"]]
		_interact_button.disabled = targeting or not _usable(action)
	_interact_button.visible = not action.is_empty()
	_patrols_button.button_pressed = _map_view.show_patrols
	_undo_button.disabled = targeting or not mission.can_undo()
	_undo_label.text = _undo_status()
	_undo_button.tooltip_text = "Undo the last safe move\n" + _undo_label.text
	_wheel_button.disabled = targeting or s.phase == MissionState.Phase.ENDED
	_mini_wheel.disabled = _wheel_button.disabled
	_log_button.button_pressed = _comms_open
	_help_button.button_pressed = _help_open
	_info_button.button_pressed = _info_open
	_apply_key_hints()
	if targeting:
		var tile := _targets[_target_index]
		var item_name: String = EQUIPMENT_NAMES[_targeting]
		_status_label.text = "TARGETING %s  %d/%d" % [item_name, _target_index + 1, _targets.size()]
		_status_label.add_theme_color_override("font_color", Palette.PLAYER)
		_help_label.text = "TARGETING %s  -  target (%d, %d)\n%s\nTab / %s: next or previous target\nClick a highlighted tile to select it, click it again to confirm\nEnter or CONFIRM: use it     Esc, right click or CANCEL: cancel (nothing is spent)" % [item_name, tile.x, tile.y, _restriction(_targeting), " / ".join(PackedStringArray(["move_up", "move_left", "move_down", "move_right"].map(func(a: String) -> String: return KeyBindings.hint(a))))]
		_map_view.targets = _targets
		_map_view.cursor = tile
	else:
		_help_label.text = Controls.help_text()
		_map_view.targets = [] as Array[Vector2i]
		_map_view.cursor = MapView.NO_TILE
	_target_confirm.visible = targeting
	_target_cancel.visible = targeting
	_banner.visible = not _status_label.text.is_empty()
	# Panels open on request (the controls panel also while targeting) and hide with the HUD.
	_info_panel.visible = _info_open and not _hud_hidden
	_comms_panel.visible = _comms_open and not _hud_hidden
	_help_panel.visible = (_help_open or targeting) and not _hud_hidden
	if _wheel.is_open():
		_wheel.update_items(wheel_items())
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
	_map_view.set_safe_area(HUD_TOP, HUD_BOTTOM)
	_map_view.tile_clicked.connect(_on_map_tile_clicked)
	_map_view.context_clicked.connect(_on_map_context)

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	# Status row (top left): AP, movement mode, alert, objectives toggle.
	_status_panel = _glass(_panel(_hud), true)
	_status_panel.offset_left = 8
	_status_panel.offset_top = 4
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 10)
	_status_panel.add_child(status)
	_ap_label = _stat_label(status, 13)
	_ap_pips = IconView.make(status, "", Palette.PLAYER, 14.0)
	_divider(status)
	_mode_icon = IconView.make(status, "walk", Palette.PLAYER, 16.0)
	_mode_label = _stat_label(status, 12)
	_divider(status)
	_alert_label = _stat_label(status, 13)
	_alert_label.mouse_filter = Control.MOUSE_FILTER_PASS # tooltip: alert reason
	_divider(status)
	_info_button = IconButton.make(status, "objective", "OBJECTIVES", "", _toggle_info)
	_info_button.toggle_mode = true
	_info_button.custom_minimum_size = Vector2(0, 28)
	_info_button.add_theme_font_size_override("font_size", 11)

	# System buttons (top right).
	_system_bar = HBoxContainer.new()
	_system_bar.add_theme_constant_override("separation", 4)
	_hud.add_child(_system_bar)
	_system_bar.anchor_left = 1.0
	_system_bar.anchor_right = 1.0
	_system_bar.offset_left = -8
	_system_bar.offset_right = -8
	_system_bar.offset_top = 4
	_system_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_log_button = IconButton.make(_system_bar, "comms", "[L]", "Security comms and guard status", _toggle_log)
	_log_button.toggle_mode = true
	_help_button = IconButton.make(_system_bar, "help", "[H]", "Controls", _toggle_help)
	_help_button.toggle_mode = true
	_hud_button = IconButton.make(_system_bar, "hud", "[V]", "Hide the HUD", toggle_hud)
	_menu_button = IconButton.make(_system_bar, "menu", "[Esc]", "Pause menu", _on_menu_pressed)

	# Objectives and mission details (expands under the status row).
	_info_panel = _glass(_panel(_hud), true)
	_info_panel.offset_left = 8
	_info_panel.offset_top = HUD_TOP + 4
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	_info_panel.add_child(info)
	_objective_label = _stat_label(info, 14)
	_files_label = _stat_label(info, 12)
	_intel_label = _stat_label(info, 12)
	var turn_row := HBoxContainer.new()
	turn_row.add_theme_constant_override("separation", 16)
	info.add_child(turn_row)
	_turn_label = _stat_label(turn_row, 12)
	_phase_label = _stat_label(turn_row, 12)

	# Banner (top centre, only when there is something to say).
	_banner = _glass(_panel(_hud), true)
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.offset_top = HUD_TOP + 6
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var banner := HBoxContainer.new()
	banner.add_theme_constant_override("separation", 10)
	_banner.add_child(banner)
	_status_label = _stat_label(banner, 14)
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_target_confirm = IconButton.make(banner, "confirm", "CONFIRM", "Use the selected target (Enter, or click it again)", _confirm_target)
	_target_cancel = IconButton.make(banner, "cancel", "CANCEL", "Cancel targeting (Esc or right click); nothing is spent", _cancel_targeting)

	# Command row (bottom right): contextual interaction, undo, patrol preview, wheel, End Turn.
	_command_bar = _glass(_panel(_hud), false)
	_command_bar.anchor_left = 1.0
	_command_bar.anchor_right = 1.0
	_command_bar.anchor_top = 1.0
	_command_bar.anchor_bottom = 1.0
	_command_bar.offset_left = -8
	_command_bar.offset_right = -8
	_command_bar.offset_top = -4
	_command_bar.offset_bottom = -4
	_command_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_command_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var commands := HBoxContainer.new()
	commands.add_theme_constant_override("separation", 4)
	_command_bar.add_child(commands)
	_interact_button = _button(commands, "Interact", _on_interact_pressed)
	_interact_button.custom_minimum_size.x = 128
	_interact_button.add_theme_font_size_override("font_size", 11)
	_undo_button = IconButton.make(commands, "undo", "[Z]", "Undo the last safe move", _on_undo_pressed)
	_patrols_button = IconButton.make(commands, "patrols", "[P]", "Patrol preview: guards' next steps and turns", _on_patrols_toggled)
	_patrols_button.toggle_mode = true
	_wheel_button = IconButton.make(commands, "wheel", "[Q]", "Action wheel: movement modes and gear (or right-click the map)", _on_wheel_button)
	_end_turn_button = IconButton.make(commands, "end_turn", "END TURN", "End the turn; unused AP is lost", _on_end_turn_pressed)
	_end_turn_button.custom_minimum_size.x = 150
	(_end_turn_button as IconButton).accent = Palette.PLAYER
	for b in [_undo_button, _patrols_button, _wheel_button, _end_turn_button]:
		(b as Button).add_theme_font_size_override("font_size", 11)

	# Latest security message (bottom left); click to expand the comms panel.
	_ticker = IconButton.make(_hud, "comms", " ", "Security comms: click to expand", _toggle_log)
	_ticker.flat = true
	_ticker.clip_text = true
	_ticker.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ticker.add_theme_font_size_override("font_size", 12)
	_ticker.add_theme_color_override("font_color", Palette.TEXT.darkened(0.3))
	_ticker.anchor_top = 1.0
	_ticker.anchor_bottom = 1.0
	_ticker.anchor_right = 0.4
	_ticker.offset_left = 8
	_ticker.offset_right = 0
	_ticker.offset_top = -40
	_ticker.offset_bottom = -6

	# Security comms (expandable, L or the ticker): event log, guard roster, undo status.
	_comms_panel = _glass(_panel(_hud), true)
	_comms_panel.anchor_top = 1.0
	_comms_panel.anchor_bottom = 1.0
	_comms_panel.offset_left = 8
	_comms_panel.offset_right = 548
	_comms_panel.offset_bottom = -HUD_BOTTOM + 8
	_comms_panel.offset_top = -HUD_BOTTOM + 8
	_comms_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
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

	# Controls / targeting help (H or F1; also shown while targeting), below the banner's row.
	_help_panel = _glass(_panel(_hud), true)
	_help_panel.anchor_left = 1.0
	_help_panel.anchor_right = 1.0
	_help_panel.offset_right = -8
	_help_panel.offset_left = -548
	_help_panel.offset_top = HUD_TOP + 50
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help_label = _stat_label(_help_panel, 12)
	_help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_label.custom_minimum_size.x = 516
	_help_label.text = Controls.help_text()

	# Minimal HUD, shown only while the HUD is hidden: AP top left; the action wheel and the way back
	# for mouse players bottom right.
	_mini_ap = _glass(_panel(_hud), true)
	_mini_ap.offset_left = 8
	_mini_ap.offset_top = 4
	var mini_ap := HBoxContainer.new()
	mini_ap.add_theme_constant_override("separation", 8)
	_mini_ap.add_child(mini_ap)
	_mini_ap_label = _stat_label(mini_ap, 13)
	_mini_ap_pips = IconView.make(mini_ap, "", Palette.PLAYER, 14.0)
	_mini_ap.visible = false
	_mini_bar = HBoxContainer.new()
	_mini_bar.add_theme_constant_override("separation", 4)
	_hud.add_child(_mini_bar)
	_mini_bar.anchor_left = 1.0
	_mini_bar.anchor_right = 1.0
	_mini_bar.anchor_top = 1.0
	_mini_bar.anchor_bottom = 1.0
	_mini_bar.offset_left = -8
	_mini_bar.offset_right = -8
	_mini_bar.offset_top = -8
	_mini_bar.offset_bottom = -8
	_mini_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_mini_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_mini_wheel = IconButton.make(_mini_bar, "wheel", "[Q]", "Action wheel: movement modes and gear (or right-click the map)", _on_wheel_button)
	_hud_restore = IconButton.make(_mini_bar, "hud", "[V]", "Show the HUD", toggle_hud)
	_mini_wheel.add_theme_font_size_override("font_size", 11)
	_hud_restore.add_theme_font_size_override("font_size", 11)
	_mini_bar.visible = false
	_hud_rows = [_status_panel, _system_bar, _command_bar, _ticker]

	# Radial action wheel (M5E): above the HUD; covers the screen while open.
	_wheel = ActionWheel.new()
	add_child(_wheel)
	_wheel.selected.connect(_on_wheel_selected)

	# Restart confirmation (D-46): centred; owns the keyboard while open.
	# A full-screen dimmed layer: modal, so map clicks cannot act behind it.
	_confirm_panel = ColorRect.new()
	(_confirm_panel as ColorRect).color = Color(0.0, 0.01, 0.02, 0.6)
	_confirm_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_panel.visible = false
	add_child(_confirm_panel)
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


## HUD panel look: dark translucent glass with a thin edge; `accent` adds a cyan bar on the left.
func _glass(panel: PanelContainer, accent: bool) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.035, 0.05, 0.84)
	box.border_color = UiStyle.EDGE
	box.set_border_width_all(1)
	if accent:
		box.border_width_left = 3
		box.border_color = UiStyle.EDGE
	box.set_corner_radius_all(2)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", box)
	return panel


func _divider(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = UiStyle.EDGE
	line.custom_minimum_size = Vector2(1, 20)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(line)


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
