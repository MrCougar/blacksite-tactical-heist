extends RefCounted
## Validates a commander plan before the engine applies it (M4, GDD §9). Checks only what the
## facility could know (the same view the commander used) plus the static map. Any failure rejects
## the whole plan; the caller then falls back to broadcasting the report (GDD §6.7).

const GameRules = preload("res://core/game_rules.gd")
const MissionMap = preload("res://core/mission_map.gd")
const SecurityCommander = preload("res://core/security_commander.gd")


## Returns "" if the plan may be applied, otherwise the rejection reason.
static func validate(plan: Array, incident: Dictionary, view: Array, map: MissionMap, rules: GameRules) -> String:
	var by_id := {}
	for g in view:
		by_id[g["id"]] = g
	var priority: int = incident["priority"]
	var assigned := {}
	var counts := {SecurityCommander.INVESTIGATE: 0, SecurityCommander.INTERCEPT: 0}
	for a in plan:
		if not (a is Dictionary and a.has("guard_id") and a.has("role") and a.has("target")):
			return "malformed assignment"
		if not by_id.has(a["guard_id"]):
			return "unknown guard %s" % a["guard_id"]
		if assigned.has(a["guard_id"]):
			return "guard %s assigned twice" % a["guard_id"]
		assigned[a["guard_id"]] = true
		if not counts.has(a["role"]):
			return "unknown role %s" % a["role"]
		counts[a["role"]] += 1
		var g: Dictionary = by_id[a["guard_id"]]
		if not SecurityCommander.is_available(g, priority):
			return "guard %s is not available" % a["guard_id"]
		var target: Vector2i = a["target"]
		if a["role"] == SecurityCommander.INVESTIGATE and target != incident["pos"]:
			return "investigation target is not the reported tile"
		if a["role"] == SecurityCommander.INTERCEPT:
			if priority < SecurityCommander.SIGHTING_PRIORITY:
				return "interception only answers player sightings"
			if not SecurityCommander.is_chokepoint(map, target):
				return "interception post is not a chokepoint"
		if not map.in_bounds(target) or not map.is_guard_passable(target):
			return "target %s is not passable" % target
		if not SecurityCommander.distances(map, target).has(g["pos"]):
			return "target %s is unreachable for guard %s" % [target, a["guard_id"]]
	var max_investigators: int = rules.commander_investigators_sighting if priority >= SecurityCommander.SIGHTING_PRIORITY else rules.commander_investigators_discovery
	if counts[SecurityCommander.INVESTIGATE] > max_investigators:
		return "too many investigators"
	if counts[SecurityCommander.INTERCEPT] > rules.commander_interceptors:
		return "too many interceptors"
	return ""
