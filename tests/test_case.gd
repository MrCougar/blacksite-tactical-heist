extends RefCounted
## Minimal assertion base for the dependency-free headless runner (D-18).
## Test methods are any script methods whose name starts with "test_"; they may use `await`.

const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")
const ActionSystem = preload("res://core/action_system.gd")
const Guard = preload("res://core/guard.gd")
const Perception = preload("res://core/perception.gd")
const GameRules = preload("res://core/game_rules.gd")

## Pre-M3A.1 default budget. Scenarios whose setup drains AP to an exact remainder, or whose
## guard pacing was verified at 3 AP, run on this explicit configuration (configurable-budget coverage).
const LEGACY_AP := 3

## Open 7 x 5 interior room for guard and noise scenarios.
const ROOM: Array[String] = [
	"#########",
	"#S......#",
	"#.......#",
	"#.......#",
	"#.......#",
	"#T.....E#",
	"#########",
]

const WALK := ActionSystem.MoveMode.WALK
const QUIET := ActionSystem.MoveMode.QUIET


## Level-style guard spec. An empty route makes a stationary guard.
static func guard_spec(id: int, pos: Vector2i, facing: Vector2i, route: Array = []) -> Dictionary:
	return {"id": id, "pos": pos, "facing": facing, "route": route}


## Default rules with a different AP budget.
static func rules_with_ap(ap: int) -> GameRules:
	var rules := GameRules.new()
	rules.ap_per_turn = ap
	return rules


## ROOM with the spawn moved to `spawn` and the given guards.
static func room_mission(spawn: Vector2i, guards: Array, rules: GameRules = null) -> Mission:
	var rows := ROOM.duplicate()
	rows[1] = "#.......#"
	var row: String = rows[spawn.y]
	rows[spawn.y] = row.substr(0, spawn.x) + "S" + row.substr(spawn.x + 1)
	return Mission.new(rows, rules, guards)


func count_events(mission: Mission, kind: String) -> int:
	var n := 0
	for e in mission.state.events:
		if e["kind"] == kind:
			n += 1
	return n

var tree: SceneTree
var failures: PackedStringArray = []
var assertions: int = 0


func assert_true(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	assertions += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: expected <%s>, got <%s>" % [message, str(expected), str(actual)])


## Ends the player turn and completes the enemy phase.
func cycle_turn(mission: Mission) -> void:
	mission.end_turn()
	mission.run_enemy_phase()


## Shortest four-directional path of walkable tiles from `from` to `to`, excluding `from`.
## Test helper only; guard pathfinding is an M2 concern.
func find_path(map: MissionMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var came_from := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if current == to:
			break
		for dir in MissionMap.DIRECTIONS:
			var next: Vector2i = current + dir
			if map.is_walkable(next) and not came_from.has(next):
				came_from[next] = current
				queue.append(next)
	var path: Array[Vector2i] = []
	if not came_from.has(to):
		return path
	var step := to
	while step != from:
		path.push_front(step)
		step = came_from[step]
	return path


## Walks the player to `target`, ending turns whenever AP runs out. Returns false if unreachable.
func walk_to(mission: Mission, target: Vector2i) -> bool:
	var path := find_path(mission.map, mission.state.player_pos, target)
	if path.is_empty() and mission.state.player_pos != target:
		return false
	for step in path:
		if mission.state.ap < mission.rules.walk_cost:
			cycle_turn(mission)
		if not mission.move(step - mission.state.player_pos).ok:
			return false
	return true


## Any walkable tile orthogonally adjacent to the terminal.
func terminal_access_tile(mission: Mission) -> Vector2i:
	for dir in MissionMap.DIRECTIONS:
		var pos: Vector2i = mission.map.terminal + dir
		if mission.map.is_walkable(pos) and not find_path(mission.map, mission.map.spawn, pos).is_empty():
			return pos
	return Vector2i(-1, -1)
