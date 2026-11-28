extends SceneTree
## Developer tool: breadth-first search for the shortest command sequence that completes a mission
## without detection: no guard sighting, no camera sighting and never Confirmed Intrusion.
## Usage:
##   "$GODOT_BIN" --headless --path . --script res://tools/find_stealth_route.gd             (greybox fixture)
##   "$GODOT_BIN" --headless --path . --script res://tools/find_stealth_route.gd -- security (security fixture)
##   ... -- security '["W:D","W:R"]'   (optional JSON prefix: search continues from that sequence,
##   which must itself be accepted and undetected; much faster for large state spaces)
##   ... -- research                     (research facility: best-first search, see below)
##   ... -- research '[]' @legs.json  (JSON may also be passed as @path to a file)
##   ... -- research '[]' '[[6,10],[8,8],"T","E"]'   (optional legs: best-first leg by leg through
##   waypoint tiles; "T" = acquire the files, "E" = extraction. Much faster on large maps.)
## Greybox and security use breadth-first search (shortest route). The 24 x 18 research facility
## uses best-first search ordered by distance to the current goal (terminal, then extraction) plus
## a small length penalty: not guaranteed shortest, but tractable. Every route is verified by
## replaying it on a fresh mission in the tests.
## Prints the route in the format used by tests/stealth_route.gd. Commands: walk, quiet move,
## terminal, intel ("N"), door interaction and end turn (sprint is never silent). States are cloned, not
## replayed; the found route is verified by replaying it in the tests.

const Mission = preload("res://core/mission.gd")
const ActionSystem = preload("res://core/action_system.gd")
const MissionState = preload("res://core/mission_state.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
const GridNav = preload("res://core/grid_nav.gd")

const MAX_NODES := 400000
const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
const COMMANDS := ["W:U", "W:D", "W:L", "W:R", "Q:U", "Q:D", "Q:L", "Q:R", "O:U", "O:D", "O:L", "O:R", "T", "N", "E"]

var level := "greybox"
var prefix: Array = []
var legs: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		level = args[0]
	if args.size() > 1:
		var parsed_prefix: Variant = _parse_arg(args[1])
		if parsed_prefix == null:
			print("INVALID PREFIX ARGUMENT: %s" % args[1])
			quit(2)
			return
		prefix = parsed_prefix
		var check := new_mission(level)
		if not apply_all(check, prefix) or _detected(check):
			print("PREFIX REJECTED OR DETECTED (%s)" % level)
			quit(2)
			return
	if args.size() > 2:
		var parsed_legs: Variant = _parse_arg(args[2])
		if parsed_legs == null:
			print("INVALID LEGS ARGUMENT: %s" % args[2])
			quit(2)
			return
		legs = parsed_legs
	var start := Time.get_ticks_msec()
	var route: Array
	if not legs.is_empty():
		route = _by_legs()
	elif level == "research":
		route = _best_first()
	else:
		route = _search()
	if route.is_empty():
		print("NO UNDETECTED ROUTE FOUND (%s)" % level)
		quit(1)
		return
	print("Route for %s (%d commands, %d ms):" % [level, route.size(), Time.get_ticks_msec() - start])
	print(JSON.stringify(route))
	quit(0)


## JSON argument, or "@path" to a file containing JSON (shells may strip quotes). Fails loudly.
static func _parse_arg(arg: String) -> Variant:
	var text := FileAccess.get_file_as_string(arg.substr(1)) if arg.begins_with("@") else arg
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Array else null


static func new_mission(level_name: String) -> Mission:
	if level_name == "security":
		return Mission.new(SecurityFacility.LAYOUT, null, SecurityFacility.GUARDS, SecurityFacility.CAMERAS)
	if level_name == "research":
		return Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)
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


## Leg-by-leg best-first search through waypoints (see usage).
func _by_legs() -> Array:
	var root := new_mission(level)
	apply_all(root, prefix)
	root.state.events.clear()
	var seq: Array = prefix.duplicate()
	for leg in legs:
		var goal_tiles: Array[Vector2i] = []
		if leg is String and leg == "T":
			goal_tiles = _terminal_access(root)
		elif leg is String and leg == "I":
			goal_tiles = _intel_access(root)
		elif leg is String and leg == "E":
			goal_tiles = [root.map.extraction] as Array[Vector2i]
		else:
			goal_tiles = [Vector2i(int(leg[0]), int(leg[1]))] as Array[Vector2i]
		var field := _distance_field(root, goal_tiles)
		var done := func(m: Mission) -> bool:
			if leg is String and leg == "T":
				return m.state.files_acquired
			if leg is String and leg == "I":
				return m.state.intel_acquired
			if leg is String and leg == "E":
				return m.state.mission_complete
			return m.state.player_pos == goal_tiles[0]
		var result := _leg_search(root, seq, field, done)
		if result.is_empty():
			print("LEG FAILED: %s after %d commands" % [str(leg), seq.size()])
			return []
		root = result[0]
		seq = result[1]
		print("leg %s reached after %d commands" % [str(leg), seq.size()])
	return seq


func _leg_search(root: Mission, base: Array, field: Dictionary, done: Callable) -> Array:
	var heap: Array = []
	var order := 0
	heap.append([field.get(root.state.player_pos, 99) * 4, order, root, base.duplicate()])
	var seen := {_key(root): true}
	var expanded := 0
	while not heap.is_empty() and expanded < MAX_NODES:
		var node: Array = _heap_pop(heap)
		expanded += 1
		for command in COMMANDS:
			var m := _clone(node[2])
			if not apply_all(m, [command]) or _detected(m):
				continue
			var seq: Array = node[3].duplicate()
			seq.append(command)
			if done.call(m):
				return [m, seq]
			m.state.events.clear()
			var key := _key(m)
			if seen.has(key):
				continue
			seen[key] = true
			order += 1
			_heap_push(heap, [field.get(m.state.player_pos, 99) * 4 + (seq.size() - base.size()), order, m, seq])
	return []


## Best-first search: priority = 4 * (remaining goal distance) + commands so far; ties by insertion
## order (deterministic). Distances use guard passability (closed doors passable, locked not).
func _best_first() -> Array:
	var root := new_mission(level)
	apply_all(root, prefix)
	root.state.events.clear()
	var to_terminal := _distance_field(root, _terminal_access(root))
	var to_exit := _distance_field(root, [root.map.extraction] as Array[Vector2i])
	var terminal_leg: int = to_exit.get(root.map.terminal + Vector2i.DOWN, 40)
	var heap: Array = [] # [priority, order, mission, seq]
	var order := 0
	heap.append([_heuristic(root, to_terminal, to_exit, terminal_leg) * 4 + prefix.size(), order, root, prefix.duplicate()])
	var seen := {_key(root): true}
	var expanded := 0
	while not heap.is_empty() and expanded < MAX_NODES:
		var node: Array = _heap_pop(heap)
		expanded += 1
		for command in COMMANDS:
			var m := _clone(node[2])
			if not apply_all(m, [command]) or _detected(m):
				continue
			var seq: Array = node[3].duplicate()
			seq.append(command)
			if m.state.mission_complete:
				print("expanded %d states" % expanded)
				return seq
			m.state.events.clear()
			var key := _key(m)
			if seen.has(key):
				continue
			seen[key] = true
			order += 1
			_heap_push(heap, [_heuristic(m, to_terminal, to_exit, terminal_leg) * 4 + seq.size(), order, m, seq])
	print("expanded %d states" % expanded)
	return []


static func _heuristic(m: Mission, to_terminal: Dictionary, to_exit: Dictionary, terminal_leg: int) -> int:
	if m.state.files_acquired:
		return to_exit.get(m.state.player_pos, 99)
	return to_terminal.get(m.state.player_pos, 99) + terminal_leg


static func _intel_access(m: Mission) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if m.map.has_intel and m.map.is_guard_passable(m.map.intel + d):
			tiles.append(m.map.intel + d)
	return tiles


static func _terminal_access(m: Mission) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if m.map.is_guard_passable(m.map.terminal + d):
			tiles.append(m.map.terminal + d)
	return tiles


## Multi-source distance (in steps) over guard-passable tiles.
static func _distance_field(m: Mission, sources: Array[Vector2i]) -> Dictionary:
	var dist := {}
	var queue: Array[Vector2i] = []
	for t in sources:
		dist[t] = 0
		queue.append(t)
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for d in GridNav.ORDER:
			var n: Vector2i = cur + d
			if not dist.has(n) and m.map.is_guard_passable(n):
				dist[n] = dist[cur] + 1
				queue.append(n)
	return dist


static func _less(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])


static func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if not _less(heap[i], heap[parent]):
			break
		var tmp: Array = heap[i]
		heap[i] = heap[parent]
		heap[parent] = tmp
		i = parent


static func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var smallest := i
		if l < heap.size() and _less(heap[l], heap[smallest]):
			smallest = l
		if r < heap.size() and _less(heap[r], heap[smallest]):
			smallest = r
		if smallest == i:
			break
		var tmp: Array = heap[i]
		heap[i] = heap[smallest]
		heap[smallest] = tmp
		i = smallest
	return top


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
			"N":
				ok = m.interact_intel().ok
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
