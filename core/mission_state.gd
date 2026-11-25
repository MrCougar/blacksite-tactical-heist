extends RefCounted
## All mutable mission state. Owned by the simulation; presentation reads it only.

enum Phase { PLAYER, ENEMY, ENDED }

var player_pos: Vector2i
var ap: int = 0
var turn: int = 0
var phase: Phase = Phase.PLAYER
var files_acquired: bool = false
var mission_complete: bool = false


func reset(spawn: Vector2i, starting_ap: int) -> void:
	player_pos = spawn
	ap = starting_ap
	turn = 1
	phase = Phase.PLAYER
	files_acquired = false
	mission_complete = false


## Plain snapshot used for comparisons in tests and replay checks.
func to_dict() -> Dictionary:
	return {
		"player_pos": player_pos,
		"ap": ap,
		"turn": turn,
		"phase": phase,
		"files_acquired": files_acquired,
		"mission_complete": mission_complete,
	}
