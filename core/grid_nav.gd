extends RefCounted
## Deterministic four-directional breadth-first search over walkable tiles.
## Used for guard pathfinding and for noise propagation (shortest traversable distance, D-02).

const MissionMap = preload("res://core/mission_map.gd")

## Fixed neighbour expansion order so equal-length paths always resolve identically.
const ORDER: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


## Cheapest guard path from `from` to `to`, excluding `from`. Entering a tile costs 1; entering a
## closed (unlocked) door costs 2, because the guard spends one movement opening it (D-10).
## Locked doors, walls and tiles in `blocked` (except `to`) are impassable. Empty if unreachable
## or if from == to. Among equally cheap paths, each step prefers the direction pointing most
## directly at `to` (so a guard keeps facing its goal), then the fixed ORDER. Deterministic.
## With no doors every cost is 1 and the result equals the M2 breadth-first path.
static func find_path(map: MissionMap, from: Vector2i, to: Vector2i, blocked: Dictionary = {}) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if from == to or not map.is_guard_passable(to):
		return path
	# Cost-to-goal for every tile, computed backwards from the goal (small grid: simple Dijkstra).
	var dist := {to: 0}
	var frontier: Array[Vector2i] = [to]
	var done := {}
	while not frontier.is_empty():
		var best_i := 0
		for i in range(1, frontier.size()):
			if dist[frontier[i]] < dist[frontier[best_i]]:
				best_i = i
		var current: Vector2i = frontier[best_i]
		frontier.remove_at(best_i)
		if done.has(current):
			continue
		done[current] = true
		if current == from:
			break
		var through: int = dist[current] + _enter_cost(map, current)
		for dir in ORDER:
			var prev := current + dir
			if done.has(prev) or not map.is_guard_passable(prev):
				continue
			if blocked.has(prev) and prev != from:
				continue
			if through < dist.get(prev, 1 << 30):
				dist[prev] = through
				frontier.append(prev)
	if not dist.has(from):
		return path
	var current := from
	while current != to:
		var heading := Vector2(to - current).normalized()
		var best := Vector2i.ZERO
		var best_score := -INF
		for dir in ORDER:
			var next := current + dir
			if dist.has(next) and dist[next] + _enter_cost(map, next) == dist[current] and done.has(next):
				var score := Vector2(dir).dot(heading)
				if score > best_score + 0.000001:
					best = next
					best_score = score
		if best_score == -INF:
			return [] as Array[Vector2i] # defensive: no consistent next step
		current = best
		path.append(current)
	return path


static func _enter_cost(map: MissionMap, pos: Vector2i) -> int:
	return 2 if map.is_door(pos) and map.door_state(pos) == MissionMap.DoorState.CLOSED else 1


## Walkable tiles within `max_distance` steps of `from`, mapped to their distance.
## Walls (and other non-walkable tiles) obstruct propagation; actors do not.
static func distances(map: MissionMap, from: Vector2i, max_distance: int) -> Dictionary:
	var result := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var current := queue[head]
		head += 1
		var d: int = result[current]
		if d >= max_distance:
			continue
		for dir in ORDER:
			var next := current + dir
			if not result.has(next) and map.is_walkable(next):
				result[next] = d + 1
				queue.append(next)
	return result
