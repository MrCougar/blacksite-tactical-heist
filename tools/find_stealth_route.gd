extends SceneTree
## Developer tool: breadth-first search for the shortest command sequence that completes a mission
## without detection: no guard sighting, no camera sighting and never Confirmed Intrusion.
## Usage:
##   "$GODOT_BIN" --headless --path . --script res://tools/find_stealth_route.gd             (greybox fixture)
##   "$GODOT_BIN" --headless --path . --script res://tools/find_stealth_route.gd -- security (M3B mission)
##   ... -- security '["W:D","W:R"]'   (optional JSON prefix: search continues from that sequence,
##   which must itself be accepted and undetected; much faster for large state spaces)
## Prints the route in the format used by tests/stealth_route.gd. Commands: walk, quiet move,
## terminal, door interaction and end turn (sprint is never silent). States are cloned, not
## replayed; the found route is verified by replaying it in the tests.

const Mission = preload("res://core/mission.gd")
const ActionSystem = preload("res://core/action_system.gd")
const MissionState = preload("res://core/mission_state.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")

const MAX_NODES := 400000
const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
const COMMANDS := ["W:U", "W:D", "W:L", "W:R", "Q:U", "Q:D", "Q:L", "Q:R", "O:U", "O:D", "O:L", "O:R", "T", "E"]

var level := "greybox"
var prefix: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		level = args[0]
	if args.size() > 1:
		prefix = JSON.parse_string(args[1])
		var check := new_mission(level)
		if not apply_all(check, prefix) or _detected(check):
			print("PREFIX REJECTED OR DETECTED (%s)" % level)
			quit(2)
			return
	var start := Time.get_ticks_msec()
	var route := _search()
	if route.is_empty():
		print("NO UNDETECTED ROUTE FOUND (%s)" % level)
		quit(1)
		return
	print("Route for %s (%d commands, %d ms):" % [level, route.size(), Time.get_ticks_msec() - start])
	print(JSON.stringify(route))
	quit(0)


static func new_mission(level_name: String) -> Mission:
	if level_name == "security":
		return Mission.new(SecurityFacility.LAYOUT, null, SecurityFacility.GUARDS, SecurityFacility.CAMERAS)
	return Mission.new()


## Breadth-first search over cloned states (each candidate costs one command, not a replay).
func _search() -> Array:
	var root := new_mission(level)
	apply_all(root, prefix)
	root.state.events.clear() # detection is judged from authoritative state; events not needed
	var queue: Array = [[root, prefix.duplicate()]]
	var seen := {_key(root): true}
	var head := 0
	while head < queue.size() and head < MAX_NODES:
		var node: Array = queue[head]
		queue[head] = null # release memory of processed nodes
		head += 1
		for command in COMMANDS:
			var m := _clone(node[0])
			if not apply_all(m, [command]):
				continue
			if _detected(m):
				continue
			var seq: Array = node[1].duplicate()
			seq.append(command)
			if m.state.mission_complete:
				return seq
			m.state.events.clear()
			var key := _key(m)
			if seen.has(key):
				continue
			seen[key] = true
			queue.append([m, seq])
	return []


## Deep copy of the authoritative mission state into a fresh mission of the same level.
func _clone(src: Mission) -> Mission:
	var dst := new_mission(level)
	_copy_props(src.state, dst.state, ["guards", "cameras", "doors"])
	dst.state.doors.clear()
	dst.state.doors.merge(src.state.doors) # in place: the map shares this Dictionary
	for i in src.state.guards.size():
		_copy_props(src.state.guards[i], dst.state.guards[i])
	for i in src.state.cameras.size():
		_copy_props(src.state.cameras[i], dst.state.cameras[i])
	return dst


static func _copy_props(src: Object, dst: Object, skip: Array = []) -> void:
	for prop in src.get_property_list():
		if not (prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE) or skip.has(prop["name"]):
			continue
		var value: Variant = src.get(prop["name"])
		if value is Array or value is Dictionary:
			value = value.duplicate(true)
		dst.set(prop["name"], value)


## Applies commands; returns false if any command is rejected.
static func apply_all(m: Mission, commands: Array) -> bool:
	for command: String in commands:
		var ok := false
		match command[0]:
			"W":
				ok = m.move(DIRS[command[2]], ActionSystem.MoveMode.WALK).ok
			"Q":
				ok = m.move(DIRS[command[2]], ActionSystem.MoveMode.QUIET).ok
			"O":
				ok = m.interact_door(m.state.player_pos + DIRS[command[2]]).ok
			"T":
				ok = m.interact_terminal().ok
			"E":
				ok = m.end_turn().ok and m.run_enemy_phase().ok
		if not ok:
			return false
	return true


## Guard and camera sightings both escalate to Confirmed Intrusion, so the alert level is the
## authoritative detection signal.
static func _detected(m: Mission) -> bool:
	return m.state.alert_level == MissionState.Alert.CONFIRMED or m.state.mission_failed


static func _key(m: Mission) -> String:
	var parts := [m.state.player_pos, m.state.ap, m.state.files_acquired, m.state.alert_level,
			m.state.alert_quiet_phases, m.state.doors]
	for g in m.state.guards:
		parts.append([g.pos, g.facing, g.state, g.route_index, g.target, g.sweep_remaining, g.stalled])
	return str(parts)
