extends RefCounted
## Deterministic four-directional breadth-first search over walkable tiles.
## Used for guard pathfinding and for noise propagation (shortest traversable distance, D-02).

const MissionMap = preload("res://core/mission_map.gd")

## Fixed neighbour expansion order so equal-length paths always resolve identically.
const ORDER: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


## Shortest path from `from` to `to`, excluding `from`. Tiles in `blocked` are impassable
## (except `to` itself). Returns an empty array if unreachable or if from == to.
## Among equally short paths, each step prefers the direction pointing most directly at `to`
## (so a guard keeps facing its goal), then the fixed ORDER. Fully deterministic.
static func find_path(map: MissionMap, from: Vector2i, to: Vector2i, blocked: Dictionary = {}) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if from == to or not map.is_walkable(to):
		return path
	# Distances measured from the goal, so any neighbour one step closer lies on a shortest path.
	var dist := {to: 0}
	var queue: Array[Vector2i] = [to]
	var head := 0
	while head < queue.size() and not dist.has(from):
		var current := queue[head]
		head += 1
		for dir in ORDER:
			var next := current + dir
			if dist.has(next) or not map.is_walkable(next):
				continue
			if blocked.has(next) and next != from:
				continue
			dist[next] = dist[current] + 1
			queue.append(next)
	if not dist.has(from):
		return path
	var current := from
	while current != to:
		var heading := Vector2(to - current).normalized()
		var best := Vector2i.ZERO
		var best_score := -INF
		for dir in ORDER:
			var next := current + dir
			if dist.get(next, -1) == dist[current] - 1:
				var score := Vector2(dir).dot(heading)
				if score > best_score + 0.000001:
					best = next
					best_score = score
		current = best
		path.append(current)
	return path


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
