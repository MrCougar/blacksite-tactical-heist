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
const TurnManager = preload("res://core/turn_manager.gd")

var map: MissionMap
var rules: GameRules
var state: MissionState
var load_error: String = ""

var _guard_specs: Array
var _turns: TurnManager
var _mission_rules: MissionRules
var _guards: GuardSystem
var _actions: ActionSystem


## `layout` defaults to the greybox facility. `guard_specs` defaults to the greybox guards when the
## default layout is used, and to no guards for a custom layout. `p_rules` defaults to GameRules.
func _init(layout: Array = [], p_rules: GameRules = null, guard_specs: Variant = null) -> void:
	rules = p_rules if p_rules != null else GameRules.new()
	map = MissionMap.new()
	var use_greybox := layout.is_empty()
	load_error = map.load_layout(GreyboxFacility.LAYOUT if use_greybox else layout)
	if guard_specs == null:
		_guard_specs = GreyboxFacility.GUARDS if use_greybox else []
	else:
		_guard_specs = guard_specs
	state = MissionState.new()
	_turns = TurnManager.new(state, rules)
	_mission_rules = MissionRules.new(map, state)
	_guards = GuardSystem.new(map, state, rules)
	_actions = ActionSystem.new(map, state, rules, _turns, _mission_rules, _guards)
	_reset()
	if not load_error.is_empty():
		push_error("Mission setup invalid: " + load_error)


func move(direction: Vector2i, mode: ActionSystem.MoveMode = ActionSystem.MoveMode.WALK) -> ActionResult:
	return _notify(_actions.move(direction, mode))


func sprint(direction: Vector2i, tiles: int) -> ActionResult:
	return _notify(_actions.sprint(direction, tiles))


func interact_terminal() -> ActionResult:
	return _notify(_actions.interact_terminal())


## Uses a decoy, stun or takedown on `target` (D-06, D-07). Fully validated before any effect.
func use_equipment(item: ActionSystem.Equipment, target: Vector2i) -> ActionResult:
	return _notify(_actions.use_equipment(item, target))


## Null if `item` is usable now (phase, charges, AP), otherwise the reason it is not.
func equipment_available(item: ActionSystem.Equipment) -> ActionResult:
	return _actions.check_equipment_available(item)


## Legal targets for `item` right now (empty if unavailable). Read-only.
func valid_targets(item: ActionSystem.Equipment) -> Array[Vector2i]:
	return _actions.valid_targets(item)


func end_turn() -> ActionResult:
	return _notify(_turns.end_turn())


## Resolves the enemy phase: guards activate in ID order; capture ends the mission.
func run_enemy_phase() -> ActionResult:
	var rejection := _turns.check_enemy_phase()
	if rejection:
		return rejection
	var captor := _guards.run_enemy_phase()
	if captor != null:
		_mission_rules.fail()
		return _notify(ActionResult.new(true, ActionResult.Code.OK, "Captured by %s. Mission failed." % captor.label()))
	return _notify(_turns.begin_player_turn())


func restart() -> void:
	_reset()
	changed.emit()


func can_reach_terminal() -> bool:
	return _mission_rules.can_reach_terminal()


## Tiles a guard currently sees, computed by the same rule as detection.
func visible_tiles(g: Guard) -> Array[Vector2i]:
	return _guards.visible_tiles(g)


func _reset() -> void:
	state.reset(map.spawn, rules.ap_per_turn, rules.decoy_charges, rules.stun_charges)
	if load_error.is_empty():
		load_error = _guards.spawn(_guard_specs)
	_guards.update_perception()


func _notify(result: ActionResult) -> ActionResult:
	if result.ok:
		changed.emit()
	return result
