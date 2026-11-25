extends RefCounted
## Entry point to the simulation. Presentation sends commands here and observes `changed`;
## it never mutates state directly. Runs headless with no scene-tree dependency.

signal changed

const ActionResult = preload("res://core/action_result.gd")
const ActionSystem = preload("res://core/action_system.gd")
const GameRules = preload("res://core/game_rules.gd")
const GreyboxFacility = preload("res://levels/greybox_facility.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionRules = preload("res://core/mission_rules.gd")
const MissionState = preload("res://core/mission_state.gd")
const TurnManager = preload("res://core/turn_manager.gd")

var map: MissionMap
var rules: GameRules
var state: MissionState
var load_error: String = ""

var _turns: TurnManager
var _mission_rules: MissionRules
var _actions: ActionSystem


## `layout` defaults to the greybox facility; `p_rules` defaults to GameRules defaults.
func _init(layout: Array = [], p_rules: GameRules = null) -> void:
	rules = p_rules if p_rules != null else GameRules.new()
	map = MissionMap.new()
	load_error = map.load_layout(layout if not layout.is_empty() else GreyboxFacility.LAYOUT)
	if not load_error.is_empty():
		push_error("Mission layout invalid: " + load_error)
	state = MissionState.new()
	_turns = TurnManager.new(state, rules)
	_mission_rules = MissionRules.new(map, state)
	_actions = ActionSystem.new(map, state, rules, _turns, _mission_rules)
	state.reset(map.spawn, rules.ap_per_turn)


func move(direction: Vector2i) -> ActionResult:
	return _notify(_actions.move(direction))


func interact_terminal() -> ActionResult:
	return _notify(_actions.interact_terminal())


func end_turn() -> ActionResult:
	return _notify(_turns.end_turn())


func run_enemy_phase() -> ActionResult:
	return _notify(_turns.run_enemy_phase())


func restart() -> void:
	state.reset(map.spawn, rules.ap_per_turn)
	changed.emit()


func can_reach_terminal() -> bool:
	return _mission_rules.can_reach_terminal()


func _notify(result: ActionResult) -> ActionResult:
	if result.ok:
		changed.emit()
	return result
