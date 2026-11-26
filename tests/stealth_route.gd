extends RefCounted
## Reference undetected route through the greybox facility, produced by
## tools/find_stealth_route.gd (shortest command sequence, 29 commands over 9 turns).
## Commands: "W:<dir>" walk, "Q:<dir>" quiet move, "O:<dir>" door interaction, "T" terminal, "N" intel,
## "E" end turn + enemy phase. Regenerate with the tool if a level or guard routes change.

const Mission = preload("res://core/mission.gd")
const ActionSystem = preload("res://core/action_system.gd")

const ROUTE: Array[String] = [
	"W:D", "W:R", "W:R", "E",
	"W:R", "W:D", "W:D", "E",
	"W:R", "W:R", "W:U", "E",
	"W:R", "W:R", "W:R", "E",
	"W:U", "T", "E",
	"E",
	"Q:R", "E",
	"W:D", "W:D", "W:D", "E",
	"W:D", "W:D", "W:D",
]

## Undetected route for the playable security facility (M3B), found by
## `tools/find_stealth_route.gd -- security` (30 commands, 4 AP budget): no guard or camera
## sighting, never Confirmed Intrusion, no equipment. Uses the closed door at (10,5).
const SECURITY_ROUTE: Array[String] = [
	"W:D", "W:R", "W:R", "W:R", "E",
	"W:D", "W:D", "W:R", "W:R", "E",
	"W:U", "W:R", "W:R", "W:R", "E",
	"Q:U", "E",
	"T", "E",
	"E",
	"Q:R", "E",
	"W:D", "W:D", "O:D", "W:D", "E",
	"W:D", "W:D", "W:D",
]

## Undetected route for the playable research facility (regenerated for M3C.2 patrol variety and
## rotating cameras), found by `tools/find_stealth_route.gd -- research` in waypoint (legs) mode:
## 133 commands. No guard or camera sighting, never Confirmed Intrusion, no equipment,
## primary objective only (D-39).
const RESEARCH_ROUTE: Array[String] = [
	"W:U", "W:L", "W:U", "W:U", "E",
	"W:R", "W:R", "W:U", "E",
	"E",
	"W:U", "W:R", "W:R", "W:R", "E",
	"W:U", "W:U", "W:R", "W:R", "E",
	"W:U", "W:R", "O:U", "W:U", "E",
	"W:U", "W:R", "W:R", "W:R", "E",
	"W:R", "W:R", "W:U", "W:U", "E",
	"W:R", "O:R", "W:R", "W:R", "E",
	"W:U", "W:R", "W:R", "E",
	"T", "W:D", "W:D", "E",
	"W:R", "E",
	"E",
	"E",
	"Q:D", "E",
	"E",
	"O:D", "W:D", "W:D", "W:U", "E",
	"E",
	"E",
	"W:U", "O:D", "E",
	"E",
	"O:D", "W:D", "E",
	"E",
	"E",
	"E",
	"E",
	"E",
	"E",
	"Q:D", "W:L", "W:L", "E",
	"W:L", "W:D", "W:D", "W:L", "E",
	"W:L", "W:L", "W:L", "W:L", "E",
	"W:D", "W:L", "W:D", "E",
	"E",
	"W:D", "W:L", "W:L", "W:D", "E",
	"E",
	"W:U", "Q:R", "E",
	"E",
	"E",
	"Q:R", "E",
	"Q:R", "E",
	"Q:R", "E",
	"W:R", "W:D", "W:D", "W:R", "E",
	"O:R", "W:R", "W:R", "E",
	"W:U", "W:U", "W:R", "W:R", "E",
	"W:R", "W:R", "W:R", "E",
	"W:D", "W:D", "W:D", "W:D",
]

## Research facility route that also collects the optional security intelligence (D-38, D-39),
## found in legs mode with `[[2,7],"I",[6,10],[8,8],[9,7],[9,5],[15,3],[17,3],"T",[20,7],[12,10],
## [11,12],[15,14],"E"]`: 144 commands, 42 turn ends. Undetected and equipment-free, although
## D-39 only requires the secondary objective to be achievable.
const RESEARCH_INTEL_ROUTE: Array[String] = [
	"W:U", "W:L", "W:U", "W:U", "E",
	"W:R", "W:R", "W:U", "E",
	"E",
	"W:U", "W:U", "W:U", "W:L", "E",
	"W:U", "O:U", "W:U", "W:U", "E",
	"W:U", "E",
	"W:U", "N", "W:D", "E",
	"W:D", "W:D", "W:D", "W:D", "E",
	"W:R", "W:D", "E",
	"W:D", "W:R", "W:R", "W:R", "E",
	"W:U", "W:U", "W:R", "E",
	"W:R", "W:U", "W:R", "W:R", "E",
	"E",
	"E",
	"W:L", "O:U", "W:U", "W:U", "E",
	"W:R", "E",
	"W:R", "W:R", "W:U", "W:U", "E",
	"W:U", "W:U", "W:R", "W:R", "E",
	"W:D", "W:D", "W:R", "O:R", "E",
	"Q:R", "E",
	"W:R", "W:R", "W:R", "W:U", "E",
	"T", "W:D", "W:D", "E",
	"W:D", "W:R", "E",
	"O:D", "W:D", "W:D", "W:U", "E",
	"W:U", "O:D", "E",
	"E",
	"E",
	"E",
	"O:D", "W:D", "Q:D", "E",
	"W:L", "W:L", "W:L", "W:D", "E",
	"W:D", "W:L", "W:L", "E",
	"E",
	"Q:L", "E",
	"Q:L", "E",
	"W:L", "W:D", "Q:L", "E",
	"W:D", "W:D", "W:R", "E",
	"W:R", "W:R", "W:D", "W:D", "E",
	"W:R", "E",
	"O:R", "W:R", "Q:R", "E",
	"W:D", "E",
	"E",
	"W:R", "W:R", "W:R", "W:R", "E",
	"W:R", "W:D",
]

const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}


## Applies commands [start, start + count) of ROUTE (to the end if count is -1).
## Returns the index of the first rejected command, or -1.
static func play(mission: Mission, count: int = -1, start: int = 0) -> int:
	return play_route(mission, ROUTE, count, start)


static func play_route(mission: Mission, route: Array[String], count: int = -1, start: int = 0) -> int:
	var stop := route.size() if count < 0 else start + count
	for i in range(start, stop):
		var command := route[i]
		var ok := false
		match command[0]:
			"W":
				ok = mission.move(DIRS[command[2]], ActionSystem.MoveMode.WALK).ok
			"Q":
				ok = mission.move(DIRS[command[2]], ActionSystem.MoveMode.QUIET).ok
			"O":
				ok = mission.interact_door(mission.state.player_pos + DIRS[command[2]]).ok
			"T":
				ok = mission.interact_terminal().ok
			"N":
				ok = mission.interact_intel().ok
			"E":
				ok = mission.end_turn().ok and mission.run_enemy_phase().ok
		if not ok:
			return i
	return -1
