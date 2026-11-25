extends RefCounted
## Validates and applies player actions (GDD §5). Validation completes before any mutation,
## so a rejected action never changes position, AP or objectives.

const ActionResult = preload("res://core/action_result.gd")
const GameRules = preload("res://core/game_rules.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionRules = preload("res://core/mission_rules.gd")
const MissionState = preload("res://core/mission_state.gd")
const TurnManager = preload("res://core/turn_manager.gd")

var _map: MissionMap
var _state: MissionState
var _rules: GameRules
var _turns: TurnManager
var _mission_rules: MissionRules


func _init(map: MissionMap, state: MissionState, rules: GameRules, turns: TurnManager, mission_rules: MissionRules) -> void:
	_map = map
	_state = state
	_rules = rules
	_turns = turns
	_mission_rules = mission_rules


func move(direction: Vector2i) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not MissionMap.DIRECTIONS.has(direction):
		return ActionResult.new(false, ActionResult.Code.INVALID_DIRECTION, "Movement is four-directional only.")
	rejection = _turns.check_ap(_rules.walk_cost)
	if rejection:
		return rejection
	var target := _state.player_pos + direction
	if not _map.in_bounds(target):
		return ActionResult.new(false, ActionResult.Code.OUT_OF_BOUNDS, "Cannot leave the facility grid.")
	if not _map.is_walkable(target):
		var what := "The terminal" if _map.tile_at(target) == MissionMap.Tile.TERMINAL else "A wall"
		return ActionResult.new(false, ActionResult.Code.BLOCKED, "%s blocks that way." % what)

	_turns.spend_ap(_rules.walk_cost)
	_state.player_pos = target
	if _mission_rules.evaluate():
		return ActionResult.new(true, ActionResult.Code.OK, "Extraction reached with the research files. Mission complete.")
	if target == _map.extraction:
		return ActionResult.new(true, ActionResult.Code.OK, "Extraction point reached, but the research files are still missing.")
	return ActionResult.new(true, ActionResult.Code.OK, "Moved.")


## Requires orthogonal adjacency and explicit initiation (D-22). The objective is acquired once.
func interact_terminal() -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if _state.files_acquired:
		return ActionResult.new(false, ActionResult.Code.ALREADY_ACQUIRED, "Research files already acquired. Head to extraction.")
	if not _mission_rules.can_reach_terminal():
		return ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "Stand directly next to the terminal (no diagonals) to access it.")
	rejection = _turns.check_ap(_rules.terminal_cost)
	if rejection:
		return rejection

	_turns.spend_ap(_rules.terminal_cost)
	_mission_rules.acquire_files()
	if _mission_rules.evaluate():
		return ActionResult.new(true, ActionResult.Code.OK, "Research files acquired. Mission complete.")
	return ActionResult.new(true, ActionResult.Code.OK, "Research files acquired. Reach the extraction point.")
