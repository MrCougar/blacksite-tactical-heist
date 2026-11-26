extends RefCounted
## Outcome of a gameplay command. Rejected commands never change state.

enum Code {
	OK,
	MISSION_OVER,
	NOT_PLAYER_PHASE,
	NOT_ENEMY_PHASE,
	INSUFFICIENT_AP,
	INVALID_DIRECTION,
	INVALID_DISTANCE,
	OUT_OF_BOUNDS,
	BLOCKED,
	NOT_ADJACENT,
	ALREADY_ACQUIRED,
	NO_CHARGES,
	OUT_OF_RANGE,
	INVALID_TARGET,
	NO_LINE_OF_SIGHT,
	NOT_ELIGIBLE,
	NOTHING_TO_UNDO,
	LOCKED,
	OCCUPIED,
}

var ok: bool
var code: Code
var message: String


func _init(p_ok: bool, p_code: Code, p_message: String) -> void:
	ok = p_ok
	code = p_code
	message = p_message
