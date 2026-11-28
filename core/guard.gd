extends RefCounted
## Guard data: position, facing, behaviour state and *knowledge*. A guard's knowledge holds only
## observed or reported information (GDD §6.1); it never stores the player's hidden position.

enum State { PATROL, INVESTIGATE, PURSUE, SEARCH, INCAPACITATED }
## Where the guard's current destination came from. Discovery reports never override knowledge
## that came from a player observation (own sighting, sighting report or camera report; D-11).
## COMMAND: an interception post assigned by the security commander (M4).
enum InfoSource { NONE, SIGHTING, NOISE, DISCOVERY, RECOVERY, COMMAND }

const STATE_NAMES := {
	State.PATROL: "PATROL",
	State.INVESTIGATE: "INVESTIGATE",
	State.PURSUE: "PURSUE",
	State.SEARCH: "SEARCH",
	State.INCAPACITATED: "INCAPACITATED",
}

var id: int
var pos: Vector2i
var facing: Vector2i
var state: State = State.PATROL
var route: Array[Vector2i] = []
var route_index: int = 0
## Patrol schedule (D-37), parallel to `route`: activations to wait at each waypoint and facings
## to turn through while waiting (one per activation). The dwell lasts max(wait, looks).
var route_wait: Array[int] = []
var route_look: Array = [] # Array of Array[Vector2i]
## Back-and-forth instead of looping; `route_dir` is the current direction (+1/-1).
var pingpong: bool = false
var route_dir: int = 1
## Activations already spent dwelling at the current waypoint.
var dwell: int = 0

## True if the guard saw the player at its most recent perception check.
var sees_player: bool = false
## Destination from knowledge: last observed player position, heard noise or received report.
var target: Vector2i
var has_target: bool = false
## Recency of `target` (turn and global sequence number); older information never overwrites newer.
var info_turn: int = -1
var info_seq: int = -1
## Turn of the most recent new detection (informational; capture no longer waits for a reaction turn, D-45).
var detection_turn: int = -1
## Remaining look-around activations once a destination is reached; -1 while approaching.
var sweep_remaining: int = -1
## Consecutive activations without movement progress (bounded fallback, D-03).
var stalled: int = 0
## Enemy phases left while Incapacitated (D-11); 0 otherwise.
var incapacitated_remaining: int = 0
## Source of `target` (see InfoSource).
var info_source: InfoSource = InfoSource.NONE
## True once this incapacitation episode has been discovered (one incident per episode, D-11).
var ko_discovered: bool = false


func label() -> String:
	return "G%d" % id


func state_name() -> String:
	return STATE_NAMES[state]


func to_dict() -> Dictionary:
	return {
		"id": id, "pos": pos, "facing": facing, "state": state, "route_index": route_index,
		"sees_player": sees_player, "target": target, "has_target": has_target,
		"info_turn": info_turn, "info_seq": info_seq, "detection_turn": detection_turn,
		"sweep_remaining": sweep_remaining, "stalled": stalled,
		"incapacitated_remaining": incapacitated_remaining,
		"info_source": info_source, "ko_discovered": ko_discovered,
		"route_dir": route_dir, "dwell": dwell,
	}
