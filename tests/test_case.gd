extends RefCounted
## Minimal assertion base for the dependency-free headless runner (D-18).
## Test methods are any script methods whose name starts with "test_"; they may use `await`.

const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")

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
