extends RefCounted
## Phase sequencing and action points (GDD §4). Player phase -> enemy phase -> next player phase.

const ActionResult = preload("res://core/action_result.gd")
const GameRules = preload("res://core/game_rules.gd")
const MissionState = preload("res://core/mission_state.gd")

var _state: MissionState
var _rules: GameRules


func _init(state: MissionState, rules: GameRules) -> void:
	_state = state
	_rules = rules


## Returns null when the player may act now, otherwise the rejection.
func check_player_phase() -> ActionResult:
	if _state.phase == MissionState.Phase.ENDED:
		return ActionResult.new(false, ActionResult.Code.MISSION_OVER, "Mission is over. Press Restart to play again.")
	if _state.phase != MissionState.Phase.PLAYER:
		return ActionResult.new(false, ActionResult.Code.NOT_PLAYER_PHASE, "Wait for the enemy phase to finish.")
	return null


## Returns null when the enemy phase may be resolved now, otherwise the rejection.
func check_enemy_phase() -> ActionResult:
	if _state.phase != MissionState.Phase.ENEMY:
		return ActionResult.new(false, ActionResult.Code.NOT_ENEMY_PHASE, "Not in the enemy phase.")
	return null


## Returns null when `cost` AP can be spent, otherwise the rejection.
func check_ap(cost: int) -> ActionResult:
	if _state.ap < cost:
		return ActionResult.new(false, ActionResult.Code.INSUFFICIENT_AP,
				"Not enough AP (need %d, have %d). End your turn." % [cost, _state.ap])
	return null


## Callers must have validated with check_ap(); AP never drops below zero.
func spend_ap(cost: int) -> void:
	_state.ap = maxi(_state.ap - cost, 0)


func end_turn() -> ActionResult:
	var rejection := check_player_phase()
	if rejection:
		return rejection
	_state.ap = 0 # Unused AP does not carry over (D-01).
	_state.phase = MissionState.Phase.ENEMY
	return ActionResult.new(true, ActionResult.Code.OK, "Turn ended. Enemy phase.")


## Called after the enemy phase resolved without ending the mission.
func begin_player_turn() -> ActionResult:
	_state.turn += 1
	_state.ap = _rules.ap_per_turn
	_state.phase = MissionState.Phase.PLAYER
	return ActionResult.new(true, ActionResult.Code.OK, "Turn %d. AP restored to %d." % [_state.turn, _state.ap])
