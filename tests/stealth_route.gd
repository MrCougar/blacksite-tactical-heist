extends RefCounted
## Reference undetected route through the greybox facility, produced by
## tools/find_stealth_route.gd (shortest command sequence, 29 commands over 9 turns).
## Commands: "W:<dir>" walk, "Q:<dir>" quiet move, "T" terminal, "E" end turn + enemy phase.
## Regenerate with the tool if the level or guard routes change.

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

const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}


## Applies commands [start, start + count) (to the end if count is -1).
## Returns the index of the first rejected command, or -1.
static func play(mission: Mission, count: int = -1, start: int = 0) -> int:
	var stop := ROUTE.size() if count < 0 else start + count
	for i in range(start, stop):
		var command := ROUTE[i]
		var ok := false
		match command[0]:
			"W":
				ok = mission.move(DIRS[command[2]], ActionSystem.MoveMode.WALK).ok
			"Q":
				ok = mission.move(DIRS[command[2]], ActionSystem.MoveMode.QUIET).ok
			"T":
				ok = mission.interact_terminal().ok
			"E":
				ok = mission.end_turn().ok and mission.run_enemy_phase().ok
		if not ok:
			return i
	return -1
