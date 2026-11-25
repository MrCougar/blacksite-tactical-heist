extends RefCounted
## Validates and applies player actions (GDD §5). Validation completes before any mutation,
## so a rejected action never changes position, AP or objectives. After every completed movement
## step: noise, detection and win evaluation (GDD §5.3).

const ActionResult = preload("res://core/action_result.gd")
const GameRules = preload("res://core/game_rules.gd")
const GuardSystem = preload("res://core/guard_system.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionRules = preload("res://core/mission_rules.gd")
const MissionState = preload("res://core/mission_state.gd")
const TurnManager = preload("res://core/turn_manager.gd")

enum MoveMode { WALK, QUIET }

var _map: MissionMap
var _state: MissionState
var _rules: GameRules
var _turns: TurnManager
var _mission_rules: MissionRules
var _guards: GuardSystem


func _init(map: MissionMap, state: MissionState, rules: GameRules, turns: TurnManager, mission_rules: MissionRules, guards: GuardSystem) -> void:
	_map = map
	_state = state
	_rules = rules
	_turns = turns
	_mission_rules = mission_rules
	_guards = guards


## Walk (1 AP, normal noise) or quiet move (2 AP, no noise): one orthogonal tile.
func move(direction: Vector2i, mode: MoveMode = MoveMode.WALK) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not MissionMap.DIRECTIONS.has(direction):
		return ActionResult.new(false, ActionResult.Code.INVALID_DIRECTION, "Movement is four-directional only.")
	var cost := _rules.quiet_cost if mode == MoveMode.QUIET else _rules.walk_cost
	rejection = _turns.check_ap(cost)
	if rejection:
		return rejection
	rejection = _check_step(_state.player_pos + direction)
	if rejection:
		return rejection

	_turns.spend_ap(cost)
	var detected := _complete_step(_state.player_pos + direction, _rules.noise_quiet if mode == MoveMode.QUIET else _rules.noise_walk)
	return _step_result(detected, "Moved quietly." if mode == MoveMode.QUIET else "Moved.")


## Sprint (D-23): `tiles` (1..sprint_max_tiles) consecutive tiles in one direction for a flat AP
## cost. The whole path is validated before AP is charged; each completed step emits noise and
## checks detection, and the sprint stops on a new detection without refunding AP.
func sprint(direction: Vector2i, tiles: int) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not MissionMap.DIRECTIONS.has(direction):
		return ActionResult.new(false, ActionResult.Code.INVALID_DIRECTION, "Movement is four-directional only.")
	if tiles < 1 or tiles > _rules.sprint_max_tiles:
		return ActionResult.new(false, ActionResult.Code.INVALID_DISTANCE, "Sprint distance must be 1 to %d tiles." % _rules.sprint_max_tiles)
	rejection = _turns.check_ap(_rules.sprint_cost)
	if rejection:
		return rejection
	for i in range(1, tiles + 1):
		rejection = _check_step(_state.player_pos + direction * i)
		if rejection:
			rejection.message = "Sprint path blocked at tile %d: %s" % [i, rejection.message]
			return rejection

	_turns.spend_ap(_rules.sprint_cost)
	for i in tiles:
		var detected := _complete_step(_state.player_pos + direction, _rules.noise_sprint)
		if _state.mission_complete:
			break
		if detected:
			return _step_result(true, "Sprint stopped after %d of %d tiles: you were spotted." % [i + 1, tiles])
	return _step_result(false, "Sprinted %d tiles (noisy)." % tiles)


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
	_guards.emit_noise(_state.player_pos, _rules.noise_terminal)
	_guards.update_perception()
	if _mission_rules.evaluate():
		return ActionResult.new(true, ActionResult.Code.OK, "Research files acquired. Mission complete.")
	return ActionResult.new(true, ActionResult.Code.OK, "Research files acquired. Reach the extraction point.")


func _check_step(target: Vector2i) -> ActionResult:
	if not _map.in_bounds(target):
		return ActionResult.new(false, ActionResult.Code.OUT_OF_BOUNDS, "Cannot leave the facility grid.")
	if not _map.is_walkable(target):
		var what := "The terminal" if _map.tile_at(target) == MissionMap.Tile.TERMINAL else "A wall"
		return ActionResult.new(false, ActionResult.Code.BLOCKED, "%s blocks that way." % what)
	if _guards.guard_at(target) != null:
		return ActionResult.new(false, ActionResult.Code.BLOCKED, "A guard blocks that way.")
	return null


## Moves one tile, then noise, detection and win evaluation. Returns true on a new detection.
func _complete_step(target: Vector2i, noise_radius: int) -> bool:
	_state.player_pos = target
	_guards.emit_noise(target, noise_radius)
	var detected := _guards.update_perception()
	_mission_rules.evaluate()
	return detected


func _step_result(detected: bool, message: String) -> ActionResult:
	if _state.mission_complete:
		return ActionResult.new(true, ActionResult.Code.OK, "Extraction reached with the research files. Mission complete.")
	if _state.player_pos == _map.extraction:
		message = "Extraction point reached, but the research files are still missing."
	elif detected and not message.begins_with("Sprint stopped"):
		message += " You were spotted!"
	return ActionResult.new(true, ActionResult.Code.OK, message)
