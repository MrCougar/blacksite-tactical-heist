extends RefCounted
## Objective, win and loss evaluation (GDD §2).

const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")

var _map: MissionMap
var _state: MissionState


func _init(map: MissionMap, state: MissionState) -> void:
	_map = map
	_state = state


func can_reach_terminal() -> bool:
	return MissionMap.is_orthogonally_adjacent(_state.player_pos, _map.terminal)


func can_reach_intel() -> bool:
	return _map.has_intel and MissionMap.is_orthogonally_adjacent(_state.player_pos, _map.intel)


func acquire_files() -> void:
	_state.files_acquired = true


## Evaluated after every state change. Returns true if the mission was just completed.
func evaluate() -> bool:
	if _state.phase == MissionState.Phase.ENDED:
		return false
	if _state.files_acquired and _state.player_pos == _map.extraction:
		_state.mission_complete = true
		_state.phase = MissionState.Phase.ENDED
		return true
	return false


## Capture (D-05) ends the mission; all gameplay actions are rejected until restart.
func fail() -> void:
	_state.mission_failed = true
	_state.phase = MissionState.Phase.ENDED
