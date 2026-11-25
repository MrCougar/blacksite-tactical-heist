extends SceneTree
## Developer tool: breadth-first search for the shortest command sequence that completes the
## greybox mission without any guard detecting the player (no "spotted" event).
## Usage: "$GODOT_BIN" --headless --path . --script res://tools/find_stealth_route.gd
## Prints the route in the format used by tests/stealth_route.gd. Uses walk, quiet move, terminal
## and end turn (sprint is never silent). States are replayed from scratch (simulation is deterministic).

const Mission = preload("res://core/mission.gd")
const ActionSystem = preload("res://core/action_system.gd")

const MAX_NODES := 200000
const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}


func _initialize() -> void:
	var start := Time.get_ticks_msec()
	var route := _search()
	if route.is_empty():
		print("NO UNDETECTED ROUTE FOUND")
		quit(1)
		return
	print("Route (%d commands, %d ms):" % [route.size(), Time.get_ticks_msec() - start])
	print(JSON.stringify(route))
	quit(0)


func _search() -> Array:
	var queue: Array = [[]]
	var seen := {}
	var head := 0
	while head < queue.size() and head < MAX_NODES:
		var seq: Array = queue[head]
		head += 1
		for command in ["W:U", "W:D", "W:L", "W:R", "Q:U", "Q:D", "Q:L", "Q:R", "T", "E"]:
			var next := seq.duplicate()
			next.append(command)
			var m := Mission.new()
			if not apply_all(m, next):
				continue
			if _spotted(m):
				continue
			if m.state.mission_complete:
				return next
			var key := _key(m)
			if seen.has(key):
				continue
			seen[key] = true
			queue.append(next)
	return []


## Applies commands; returns false if any command is rejected.
static func apply_all(m: Mission, commands: Array) -> bool:
	for command: String in commands:
		var ok := false
		match command[0]:
			"W":
				ok = m.move(DIRS[command[2]], ActionSystem.MoveMode.WALK).ok
			"Q":
				ok = m.move(DIRS[command[2]], ActionSystem.MoveMode.QUIET).ok
			"T":
				ok = m.interact_terminal().ok
			"E":
				ok = m.end_turn().ok and m.run_enemy_phase().ok
		if not ok:
			return false
	return true


static func _spotted(m: Mission) -> bool:
	for e in m.state.events:
		if e["kind"] == "spotted":
			return true
	return false


static func _key(m: Mission) -> String:
	var parts := [m.state.player_pos, m.state.ap, m.state.files_acquired]
	for g in m.state.guards:
		parts.append([g.pos, g.facing, g.state, g.route_index, g.target, g.sweep_remaining, g.stalled])
	return str(parts)
