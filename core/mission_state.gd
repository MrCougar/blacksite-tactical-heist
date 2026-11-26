extends RefCounted
## All mutable mission state. Owned by the simulation; presentation reads it only.

const Camera = preload("res://core/camera.gd")
const Guard = preload("res://core/guard.gd")

enum Phase { PLAYER, ENEMY, ENDED }
enum Alert { NORMAL, SUSPICIOUS, CONFIRMED }

const ALERT_NAMES := {Alert.NORMAL: "NORMAL", Alert.SUSPICIOUS: "SUSPICIOUS", Alert.CONFIRMED: "CONFIRMED INTRUSION"}

var player_pos: Vector2i
var ap: int = 0
var turn: int = 0
var phase: Phase = Phase.PLAYER
var files_acquired: bool = false
## Optional secondary objective (D-38). Does not affect victory.
var intel_acquired: bool = false
var mission_complete: bool = false
var mission_failed: bool = false
var guards: Array[Guard] = []
## Ordered security/gameplay events (see log_event()).
var events: Array[Dictionary] = []
## Live door states {Vector2i: MissionMap.DoorState}; the same Dictionary object as MissionMap.doors.
var doors: Dictionary = {}
var cameras: Array[Camera] = []
## Facility alert (D-08).
var alert_level: Alert = Alert.NORMAL
var alert_reason: String = ""
## Consecutive uneventful enemy phases while Suspicious.
var alert_quiet_phases: int = 0
## A qualifying security incident happened since the last enemy-phase evaluation.
var alert_incident_pending: bool = false
## Global monotonic counter ordering all guard information (D-21).
var info_seq: int = 0
## Equipment inventory (D-07). Set from GameRules on reset.
var decoy_charges: int = 0
var stun_charges: int = 0


## Resets player, inventory, doors, alert and mission fields. Guards and cameras are re-spawned
## by their systems. Doors are refilled in place so MissionMap keeps sharing the same Dictionary.
func reset(spawn: Vector2i, starting_ap: int, decoys: int = 0, stuns: int = 0, initial_doors: Dictionary = {}) -> void:
	doors.clear()
	doors.merge(initial_doors)
	cameras.clear()
	alert_level = Alert.NORMAL
	alert_reason = ""
	alert_quiet_phases = 0
	alert_incident_pending = false
	player_pos = spawn
	ap = starting_ap
	decoy_charges = decoys
	stun_charges = stuns
	turn = 1
	phase = Phase.PLAYER
	files_acquired = false
	intel_acquired = false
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
		"intel_acquired": intel_acquired,
		"mission_complete": mission_complete,
		"mission_failed": mission_failed,
		"guards": guard_dicts,
		"events": events.duplicate(true),
		"info_seq": info_seq,
		"decoy_charges": decoy_charges,
		"stun_charges": stun_charges,
		"doors": doors.duplicate(),
		"cameras": cameras.map(func(c: Camera) -> Dictionary: return c.to_dict()),
		"alert_level": alert_level,
		"alert_reason": alert_reason,
		"alert_quiet_phases": alert_quiet_phases,
		"alert_incident_pending": alert_incident_pending,
	}


## Single event pipeline (M3B). `kind` is the presentation category used by the HUD log;
## the structured fields serve security consumers (M4 commander):
##   id, turn, phase, type, reporter, pos (observed location or null), alert_from/alert_to,
##   authorized (true if the facility could legitimately know it; never the player's hidden position).
func log_event(kind: String, text: String, extra: Dictionary = {}) -> void:
	var event := {
		"id": events.size() + 1, "turn": turn, "phase": phase, "kind": kind, "text": text,
		"type": kind, "reporter": "", "pos": null, "alert_from": null, "alert_to": null,
		"authorized": false,
	}
	event.merge(extra, true)
	events.append(event)
