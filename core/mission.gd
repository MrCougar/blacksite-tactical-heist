extends RefCounted
## Entry point to the simulation. Presentation sends commands here and observes `changed`;
## it never mutates state directly. Runs headless with no scene-tree dependency.

signal changed

const ActionResult = preload("res://core/action_result.gd")
const ActionSystem = preload("res://core/action_system.gd")
const GameRules = preload("res://core/game_rules.gd")
const GreyboxFacility = preload("res://levels/greybox_facility.gd")
const Guard = preload("res://core/guard.gd")
const GuardSystem = preload("res://core/guard_system.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionRules = preload("res://core/mission_rules.gd")
const MissionState = preload("res://core/mission_state.gd")
const MovementHistory = preload("res://core/movement_history.gd")
const SecuritySystem = preload("res://core/security_system.gd")
const Camera = preload("res://core/camera.gd")
const TurnManager = preload("res://core/turn_manager.gd")

var map: MissionMap
var rules: GameRules
var state: MissionState
var load_error: String = ""

var _guard_specs: Array
var _camera_specs: Array
var _security: SecuritySystem
var _turns: TurnManager
var _mission_rules: MissionRules
var _guards: GuardSystem
var _actions: ActionSystem
var _history: MovementHistory


## `layout` defaults to the greybox facility (the regression fixture). `guard_specs` and
## `camera_specs` default to the greybox lists when the default layout is used, and to none for a
## custom layout. `p_rules` defaults to GameRules.
func _init(layout: Array = [], p_rules: GameRules = null, guard_specs: Variant = null, camera_specs: Variant = null) -> void:
	rules = p_rules if p_rules != null else GameRules.new()
	map = MissionMap.new()
	var use_greybox := layout.is_empty()
	load_error = map.load_layout(GreyboxFacility.LAYOUT if use_greybox else layout)
	if guard_specs == null:
		_guard_specs = GreyboxFacility.GUARDS if use_greybox else []
	else:
		_guard_specs = guard_specs
	if camera_specs == null:
		_camera_specs = GreyboxFacility.CAMERAS if use_greybox else []
	else:
		_camera_specs = camera_specs
	state = MissionState.new()
	map.doors = state.doors # one live door-state Dictionary shared by map queries and state
	_turns = TurnManager.new(state, rules)
	_mission_rules = MissionRules.new(map, state)
	_security = SecuritySystem.new(map, state, rules)
	_guards = GuardSystem.new(map, state, rules, _security)
	_guards.on_capture = _mission_rules.fail # capture can happen at any step (D-45)
	_actions = ActionSystem.new(map, state, rules, _turns, _mission_rules, _guards)
	_history = MovementHistory.new()
	_register_irreversibility_probes()
	_reset()
	if not load_error.is_empty():
		push_error("Mission setup invalid: " + load_error)


func move(direction: Vector2i, mode: ActionSystem.MoveMode = ActionSystem.MoveMode.WALK) -> ActionResult:
	var action := "quiet move" if mode == ActionSystem.MoveMode.QUIET else "walk"
	var before := _history.capture()
	var entry := {"pos": state.player_pos, "ap": state.ap, "action": action}
	return _notify(_record_movement(_actions.move(direction, mode), before, entry))


## A sprint is recorded (and undone) as one complete action.
func sprint(direction: Vector2i, tiles: int) -> ActionResult:
	var before := _history.capture()
	var entry := {"pos": state.player_pos, "ap": state.ap, "action": "sprint"}
	return _notify(_record_movement(_actions.sprint(direction, tiles), before, entry))


func interact_terminal() -> ActionResult:
	var result := _actions.interact_terminal()
	if result.ok:
		_history.commit("Research files acquired")
	return _notify(result)


## Uses a decoy, stun or takedown on `target` (D-06, D-07). Fully validated before any effect.
func use_equipment(item: ActionSystem.Equipment, target: Vector2i) -> ActionResult:
	var result := _actions.use_equipment(item, target)
	if result.ok:
		_history.commit("Equipment used")
	return _notify(result)


## Collects the optional security intelligence (D-38). Irreversible for movement rollback.
func interact_intel() -> ActionResult:
	var result := _actions.interact_intel()
	if result.ok:
		_history.commit("Security intelligence collected")
	return _notify(result)


func can_reach_intel() -> bool:
	return _mission_rules.can_reach_intel()


## Scheduled patrol forecast for a patrolling guard (D-29); empty for any other state. Read-only.
func forecast(g: Guard, activations: int) -> Array[Dictionary]:
	return _guards.forecast(g, activations)


## Opens or closes an adjacent unlocked door (D-10). Irreversible for movement rollback.
func interact_door(target: Vector2i) -> ActionResult:
	var result := _actions.interact_door(target)
	if result.ok:
		_history.commit("Door state changed")
	return _notify(result)


## Adjacent doors the player can open or close right now (read-only).
func door_targets() -> Array[Vector2i]:
	return _actions.door_targets()


## Null if the door at `target` can be used now, otherwise the reason (read-only).
func validate_door(target: Vector2i) -> ActionResult:
	return _actions.validate_door(target)


## Camera coverage, computed by the same rule as camera detection.
func camera_tiles(cam: Camera) -> Array[Vector2i]:
	return _security.camera_tiles(cam)


## Coverage a rotating camera will have after the next enemy phase (D-36 preview). Read-only.
func camera_next_tiles(cam: Camera) -> Array[Vector2i]:
	return _security.camera_next_tiles(cam)


## Authorized security information for consumers such as the M4 commander: structured fields
## only (no player-facing text), and only events the facility could legitimately know.
func security_feed() -> Array[Dictionary]:
	var feed: Array[Dictionary] = []
	for e in state.events:
		if e["authorized"]:
			feed.append({"id": e["id"], "turn": e["turn"], "phase": e["phase"], "type": e["type"],
					"reporter": e["reporter"], "pos": e["pos"], "alert_from": e["alert_from"], "alert_to": e["alert_to"]})
	return feed


## Undoes the most recent safe movement of this player phase (M3A.1): restores the exact
## pre-movement position and AP. Never crosses an irreversible boundary.
func undo_move() -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not _history.can_undo():
		var why := "Nothing to undo this turn." if _history.locked_reason.is_empty() \
				else "Cannot undo: %s." % _history.locked_reason
		return ActionResult.new(false, ActionResult.Code.NOTHING_TO_UNDO, why)
	var entry := _history.peek()
	var pos: Vector2i = entry["pos"]
	var ap: int = entry["ap"]
	# Defensive: the restored state must be one this turn already had.
	if ap < state.ap or ap > rules.ap_per_turn or not map.is_walkable(pos) or _guards.active_guard_at(pos) != null:
		_history.commit("Movement history no longer matches the facility")
		return ActionResult.new(false, ActionResult.Code.NOTHING_TO_UNDO, "Cannot undo: %s." % _history.locked_reason)
	_history.pop()
	state.player_pos = pos
	state.ap = ap
	return _notify(ActionResult.new(true, ActionResult.Code.OK, "Undid %s: back to (%d, %d), %d AP." % [entry["action"], pos.x, pos.y, ap]))


func can_undo() -> bool:
	return state.phase == MissionState.Phase.PLAYER and _history.can_undo()


## Number of undoable movements this turn.
func undo_depth() -> int:
	return _history.size() if state.phase == MissionState.Phase.PLAYER else 0


## Why earlier movement is locked in this turn ("" if nothing has been committed).
func undo_locked_reason() -> String:
	return _history.locked_reason


## Null if `item` is usable now (phase, charges, AP), otherwise the reason it is not.
func equipment_available(item: ActionSystem.Equipment) -> ActionResult:
	return _actions.check_equipment_available(item)


## Null if using `item` on `target` is fully legal now, otherwise why not. Read-only.
func validate_equipment(item: ActionSystem.Equipment, target: Vector2i) -> ActionResult:
	return _actions.validate_equipment(item, target)


## Legal targets for `item` right now (empty if unavailable). Read-only.
func valid_targets(item: ActionSystem.Equipment) -> Array[Vector2i]:
	return _actions.valid_targets(item)


func end_turn() -> ActionResult:
	var result := _turns.end_turn()
	if result.ok:
		_history.clear()
	return _notify(result)


## Resolves the enemy phase: guards activate in ID order; capture ends the mission.
func run_enemy_phase() -> ActionResult:
	var rejection := _turns.check_enemy_phase()
	if rejection:
		return rejection
	var captor := _guards.run_enemy_phase()
	if captor != null:
		return _notify(ActionResult.new(true, ActionResult.Code.OK, "Captured by %s. Mission failed." % captor.label()))
	return _notify(_turns.begin_player_turn())


func restart() -> void:
	_reset()
	changed.emit()


## Tiles directly in front of active guards: stepping there is an immediate capture (D-45).
## Read-only, for presentation (danger markers, safe mouse paths).
func capture_tiles() -> Array[Vector2i]:
	return _guards.capture_tiles()


## The guard that captured the player (D-45), or null.
func captor() -> Guard:
	return _guards.captor


func can_reach_terminal() -> bool:
	return _mission_rules.can_reach_terminal()


## Read-only query for presentation (M5D mouse-movement paths): the player could step onto
## `pos` (walkable, no active guard). Commands still validate every step themselves.
func player_can_enter(pos: Vector2i) -> bool:
	return map.is_walkable(pos) and _guards.active_guard_at(pos) == null


## Tiles a guard currently sees, computed by the same rule as detection.
func visible_tiles(g: Guard) -> Array[Vector2i]:
	return _guards.visible_tiles(g)


func _reset() -> void:
	_history.clear()
	state.reset(map.spawn, rules.ap_per_turn, rules.decoy_charges, rules.stun_charges, map.initial_doors)
	if load_error.is_empty():
		load_error = _guards.spawn(_guard_specs)
	if load_error.is_empty():
		load_error = _security.spawn_cameras(_camera_specs)
	_guards.update_perception()


func _record_movement(result: ActionResult, before: Array, entry: Dictionary) -> ActionResult:
	if not result.ok:
		return result # invalid actions never create undo entries
	var locked := _history.after_movement(before, entry)
	if not locked.is_empty():
		result.message += " (Locked in: %s.)" % locked
	return result


## Irreversibility probes: authoritative state a safe movement must leave untouched.
## Future systems (cameras, doors, alerts, commander) add their own probes here.
func _register_irreversibility_probes() -> void:
	for probe in _irreversibility_probes(state):
		_history.register_probe(probe[0], probe[1], probe[2])


## Static on purpose: the probe lambdas capture only MissionState, never this Mission, so the
## Mission -> history -> probe references cannot form a cycle (which would leak every Mission).
static func _irreversibility_probes(s: MissionState) -> Array:
	return [
		["cameras",
			func() -> Array: return s.cameras.map(func(c: Camera) -> Dictionary: return c.to_dict()),
			func(_b: Variant, _a: Variant) -> String: return "a security camera observed you"],
		["guards",
			func() -> Array: return _snapshot_guards(s),
			func(b: Variant, a: Variant) -> String: return _describe_guard_change(b, a)],
		["facility alert",
			func() -> Array: return [s.alert_level, s.alert_quiet_phases, s.alert_incident_pending],
			func(_b: Variant, _a: Variant) -> String: return "the facility alert changed"],
		["doors",
			func() -> Dictionary: return s.doors.duplicate(),
			func(_b: Variant, _a: Variant) -> String: return "a door changed"],
		["security communications",
			func() -> int: return s.info_seq,
			func(_b: Variant, _a: Variant) -> String: return "security communications changed"],
		["mission",
			func() -> Array: return [s.files_acquired, s.intel_acquired, s.mission_complete, s.mission_failed, s.phase],
			func(_b: Variant, _a: Variant) -> String: return "mission state changed"],
		["inventory",
			func() -> Array: return [s.decoy_charges, s.stun_charges],
			func(_b: Variant, _a: Variant) -> String: return "inventory changed"],
	]


static func _snapshot_guards(s: MissionState) -> Array:
	var guards: Array = []
	for g in s.guards:
		guards.append(g.to_dict())
	return guards


static func _describe_guard_change(before: Variant, after: Variant) -> String:
	var b: Array = before
	var a: Array = after
	for i in mini(b.size(), a.size()):
		if not b[i]["sees_player"] and a[i]["sees_player"]:
			return "G%d spotted you" % a[i]["id"]
	for i in mini(b.size(), a.size()):
		if not b[i]["ko_discovered"] and a[i]["ko_discovered"]:
			return "incapacitated G%d was discovered" % a[i]["id"]
	for i in mini(b.size(), a.size()):
		if b[i]["state"] != a[i]["state"]:
			return "G%d reacted (now %s)" % [a[i]["id"], Guard.STATE_NAMES[a[i]["state"]]]
	for i in mini(b.size(), a.size()):
		if b[i] != a[i]:
			return "G%d's information about you changed" % a[i]["id"]
	return "guard state changed"


func _notify(result: ActionResult) -> ActionResult:
	if result.ok:
		changed.emit()
	return result
