extends RefCounted
## All mutable mission state. Owned by the simulation; presentation reads it only.

const Guard = preload("res://core/guard.gd")

enum Phase { PLAYER, ENEMY, ENDED }

var player_pos: Vector2i
var ap: int = 0
var turn: int = 0
var phase: Phase = Phase.PLAYER
var files_acquired: bool = false
var mission_complete: bool = false
var mission_failed: bool = false
var guards: Array[Guard] = []
## Ordered security/gameplay events: {turn, kind, text}.
var events: Array[Dictionary] = []
## Global monotonic counter ordering all guard information (D-21).
var info_seq: int = 0
## Equipment inventory (D-07). Set from GameRules on reset.
var decoy_charges: int = 0
var stun_charges: int = 0


## Resets player, inventory and mission fields. Guards are re-spawned by GuardSystem.
func reset(spawn: Vector2i, starting_ap: int, decoys: int = 0, stuns: int = 0) -> void:
	player_pos = spawn
	ap = starting_ap
	decoy_charges = decoys
	stun_charges = stuns
	turn = 1
	phase = Phase.PLAYER
	files_acquired = false
	mission_complete = false
	mission_failed = false
	guards.clear()
	events.clear()
	info_seq = 0


## Plain snapshot used for comparisons in tests and replay checks.
func to_dict() -> Dictionary:
	var guard_dicts: Array[Dictionary] = []
	for g in guards:
		guard_dicts.append(g.to_dict())
	return {
		"player_pos": player_pos,
		"ap": ap,
		"turn": turn,
		"phase": phase,
		"files_acquired": files_acquired,
		"mission_complete": mission_complete,
		"mission_failed": mission_failed,
		"guards": guard_dicts,
		"events": events.duplicate(true),
		"info_seq": info_seq,
		"decoy_charges": decoy_charges,
		"stun_charges": stun_charges,
	}
