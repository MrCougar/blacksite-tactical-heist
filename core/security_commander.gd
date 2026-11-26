extends RefCounted
## Deterministic security commander (M4, GDD §6.7 and §9). For each authorized incident it plans
## complementary roles for existing guards instead of sending everyone to the same tile:
## - INVESTIGATE: the nearest available guards go to the incident tile;
## - INTERCEPT (player sightings only): guards hold the exits of the area around the incident (a
##   cordon), the exit on the route to the extraction first, then the nearest exits;
## - everyone else keeps patrolling.
##
## Information hiding: the commander works on a *facility view* built by view_guards() plus the
## incident from an authorized report and the static map. It never receives the player's position.
## Stateless and deterministic: the same view and incident always give the same plan.

const GameRules = preload("res://core/game_rules.gd")
const Guard = preload("res://core/guard.gd")
const MissionMap = preload("res://core/mission_map.gd")

const INVESTIGATE := "investigate"
const INTERCEPT := "intercept"
## Priority of a guard's current task by knowledge source (player observations rank highest).
const PRIORITY := {
	Guard.InfoSource.NONE: 0, Guard.InfoSource.NOISE: 1, Guard.InfoSource.RECOVERY: 1,
	Guard.InfoSource.DISCOVERY: 2, Guard.InfoSource.SIGHTING: 3, Guard.InfoSource.COMMAND: 3,
}
const SIGHTING_PRIORITY := 3
const DISCOVERY_PRIORITY := 2
const ORDER: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const NONE := Vector2i(-1, -1)
## A one-tile passage is a chokepoint only if there is no detour around it within this many steps
## (so aisles between furniture are not chokepoints, doors and wall gaps are).
const DETOUR_LIMIT := 8


## What the facility knows about its guards. An incapacitated guard nobody has discovered looks
## like an ordinary patrolling guard (its takedown is hidden information).
static func view_guards(guards: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in guards:
		var state: Guard.State = g.state
		var hidden_ko: bool = g.state == Guard.State.INCAPACITATED and not g.ko_discovered
		if hidden_ko:
			state = Guard.State.PATROL
		var tasked: bool = not hidden_ko and g.has_target and (state == Guard.State.INVESTIGATE or state == Guard.State.SEARCH)
		out.append({
			"id": g.id, "pos": g.pos, "state": state,
			"task": g.target if tasked else NONE,
			"task_priority": PRIORITY[g.info_source] if tasked else 0,
		})
	return out


## May this guard be (re)assigned for an incident of the given priority?
static func is_available(g: Dictionary, priority: int) -> bool:
	if g["state"] == Guard.State.PATROL:
		return true
	return g["state"] == Guard.State.INVESTIGATE and g["task_priority"] <= priority


## Plan for one incident {pos, priority}. Returns assignments [{guard_id, role, target}].
static func plan(incident: Dictionary, view: Array, map: MissionMap, rules: GameRules) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pos: Vector2i = incident["pos"]
	var priority: int = incident["priority"]
	var used := {}
	var from_incident := distances(map, pos)
	# Investigators: count guards already covering the incident (pursuing a sighting, or heading
	# to the same tile with at least this priority), then add the nearest available guards.
	var needed: int = rules.commander_investigators_sighting if priority >= SIGHTING_PRIORITY else rules.commander_investigators_discovery
	for g in view:
		var pursuing: bool = priority >= SIGHTING_PRIORITY and g["state"] == Guard.State.PURSUE
		var heading: bool = g["task"] == pos and g["task_priority"] >= priority
		if pursuing or heading:
			needed -= 1
			used[g["id"]] = true
	for g in _nearest(view, from_incident, used, priority, needed, 1 << 30):
		out.append({"guard_id": g["id"], "role": INVESTIGATE, "target": pos})
		used[g["id"]] = true
	if priority < SIGHTING_PRIORITY:
		return out
	# Interceptors: hold the area's exits (cordon), up to the configured number of posts.
	var posts := 0
	for post in exits(map, pos, rules.commander_intercept_min_distance):
		if posts >= rules.commander_interceptors:
			break
		if view.any(func(g): return g["pos"] == post or g["task"] == post):
			posts += 1
			continue # already held or being reached
		var picked := _nearest(view, distances(map, post), used, priority, 1, rules.commander_intercept_max_guard_distance)
		for g in picked:
			out.append({"guard_id": g["id"], "role": INTERCEPT, "target": post})
			used[g["id"]] = true
			posts += 1
	return out


## Exits of the area around `from`: the chokepoints met when flooding outward from `from` without
## crossing a chokepoint, at least `min_distance` steps away. The exit on the shortest route to the
## extraction comes first, then by distance (ties: row, column). Deterministic.
static func exits(map: MissionMap, from: Vector2i, min_distance: int) -> Array[Vector2i]:
	var seen := {from: 0}
	var queue: Array[Vector2i] = [from]
	var found: Array[Vector2i] = []
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for d in ORDER:
			var n := cur + d
			if seen.has(n) or not map.is_guard_passable(n):
				continue
			seen[n] = seen[cur] + 1
			if is_chokepoint(map, n):
				if seen[n] >= min_distance:
					found.append(n)
			else:
				queue.append(n)
	var route := path_between(map, from, map.extraction)
	found.sort_custom(func(a, b): return [0 if route.has(a) else 1, seen[a], a.y, a.x] < [0 if route.has(b) else 1, seen[b], b.y, b.x])
	return found


static func _nearest(view: Array, dist: Dictionary, used: Dictionary, priority: int, count: int, max_dist: int) -> Array:
	if count <= 0:
		return []
	var candidates: Array = []
	for g in view:
		if not used.has(g["id"]) and is_available(g, priority) and dist.has(g["pos"]) and dist[g["pos"]] <= max_dist:
			candidates.append(g)
	candidates.sort_custom(func(a, b): return [dist[a["pos"]], a["id"]] < [dist[b["pos"]], b["id"]])
	return candidates.slice(0, count)


## A door, or a straight one-tile passage with no detour around it within DETOUR_LIMIT steps.
static func is_chokepoint(map: MissionMap, p: Vector2i) -> bool:
	if not map.is_guard_passable(p):
		return false
	if map.is_door(p):
		return true
	var open: Array[Vector2i] = []
	for d in ORDER:
		if map.is_guard_passable(p + d):
			open.append(d)
	if open.size() != 2 or open[0] != -open[1]:
		return false
	# Bounded search from one side to the other that avoids `p`.
	var start := p + open[0]
	var goal := p + open[1]
	var seen := {start: 0, p: -1}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == goal:
			return false
		if seen[cur] >= DETOUR_LIMIT:
			continue
		for d in ORDER:
			var n := cur + d
			if not seen.has(n) and map.is_guard_passable(n):
				seen[n] = seen[cur] + 1
				queue.append(n)
	return true


## Guard-passable distances (closed doors passable, locked doors not), ignoring actors.
static func distances(map: MissionMap, from: Vector2i) -> Dictionary:
	var result := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for d in ORDER:
			var n := cur + d
			if not result.has(n) and map.is_guard_passable(n):
				result[n] = result[cur] + 1
				queue.append(n)
	return result


## Shortest guard path from `from` to `goal`, excluding `from` (empty if unreachable).
static func path_between(map: MissionMap, from: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var back := distances(map, goal)
	var path: Array[Vector2i] = []
	if not back.has(from):
		return path
	var cur := from
	while cur != goal:
		for d in ORDER:
			var n := cur + d
			if back.has(n) and back[n] == back[cur] - 1:
				cur = n
				break
		path.append(cur)
	return path

