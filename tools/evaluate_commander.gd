extends SceneTree
## Developer tool (not in the test suite): measures the security commander against the
## broadcast response on representative incidents in the research facility.
## Usage: "$GODOT_BIN" --headless --path . --script res://tools/evaluate_commander.gd -- [count]
##
## A scenario is a deterministic command sequence (reference-route prefix + seeded careless play)
## ending with the turn in which the first commander-handled incident (guard sighting, camera
## sighting or discovery) happened. Before that incident both rule sets behave identically; the
## same commands are replayed with the commander on and off, then a player stand-in plays HORIZON
## more turns. Ground truth is used only for scoring. (Derived from an earlier local-LLM proof of concept.)

const ActionSystem = preload("res://core/action_system.gd")
const GameRules = preload("res://core/game_rules.gd")
const Guard = preload("res://core/guard.gd")
const Mission = preload("res://core/mission.gd")
const MissionState = preload("res://core/mission_state.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
const StealthRoute = preload("res://tests/stealth_route.gd")

const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
const DIR_KEYS := ["U", "R", "D", "L"]
const HANDLED := ["sighting", "camera_sighting", "discovery"]
const HORIZON := 8
const POLICIES := ["hide", "evade", "flee"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() > 0 else 40
	var scenarios := generate(count)
	var totals := {}
	for sc in scenarios:
		for policy in POLICIES:
			for enabled in [false, true]:
				var r := run(sc, policy, enabled)
				var key := "%s/%s/%s" % [sc["category"], policy, "commander" if enabled else "broadcast"]
				if not totals.has(key):
					totals[key] = {"n": 0, "detected": 0, "captured": 0, "turns_to_capture": 0, "first_detect": 0, "dist": 0.0, "responders": 0, "intercepts": 0, "patrolling": 0}
				var t: Dictionary = totals[key]
				t["n"] += 1
				t["detected"] += int(r["detected"])
				t["captured"] += int(r["captured"])
				t["turns_to_capture"] += r["capture_turn"] if r["captured"] else 0
				t["first_detect"] += r["first_detect"] if r["detected"] else 0
				t["dist"] += r["dist"]
				t["responders"] += r["responders"]
				t["intercepts"] += r["intercepts"]
				t["patrolling"] += r["patrolling"]
	print("scenarios: %d (%s)" % [scenarios.size(), _categories(scenarios)])
	print("incident/policy/response                n  re-detected  captured  mean turns to capture  mean nearest guard  responders  interceptors  still patrolling")
	for key in totals:
		var t: Dictionary = totals[key]
		print("%-36s %4d %12d %9d %22.2f %19.2f %11.2f %13.2f %18.2f" % [key, t["n"], t["detected"], t["captured"],
				float(t["turns_to_capture"]) / maxi(t["captured"], 1), t["dist"] / t["n"],
				float(t["responders"]) / t["n"], float(t["intercepts"]) / t["n"], float(t["patrolling"]) / t["n"]])
	quit(0)


static func new_mission(enabled: bool) -> Mission:
	var rules := GameRules.new()
	rules.commander_enabled = enabled
	return Mission.new(ResearchFacility.LAYOUT, rules, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)


## W/Q:<dir> move, S:<dir> sprint 3, K:x,y takedown, T terminal, N intel, O:<dir> door, E end turn.
static func apply(m: Mission, command: String) -> bool:
	match command[0]:
		"W":
			return m.move(DIRS[command[2]], ActionSystem.MoveMode.WALK).ok
		"Q":
			return m.move(DIRS[command[2]], ActionSystem.MoveMode.QUIET).ok
		"S":
			return m.sprint(DIRS[command[2]], 3).ok
		"O":
			return m.interact_door(m.state.player_pos + DIRS[command[2]]).ok
		"K":
			var p := command.substr(2).split(",")
			return m.use_equipment(ActionSystem.Equipment.TAKEDOWN, Vector2i(int(p[0]), int(p[1]))).ok
		"T":
			return m.interact_terminal().ok
		"N":
			return m.interact_intel().ok
		"E":
			return m.end_turn().ok and m.run_enemy_phase().ok
	return false


static func replay(commands: Array, enabled: bool) -> Mission:
	var m := new_mission(enabled)
	for c in commands:
		apply(m, c)
	return m


static func handled_count(m: Mission) -> int:
	return m.state.events.filter(func(e): return HANDLED.has(e["type"])).size()


static func generate(count: int) -> Array:
	var routes := [StealthRoute.RESEARCH_ROUTE, StealthRoute.RESEARCH_INTEL_ROUTE]
	var out: Array = []
	var n_seed := 1
	while out.size() < count and n_seed < 4000:
		var route: Array = routes[n_seed % 2]
		var rng := RandomNumberGenerator.new()
		rng.seed = n_seed
		n_seed += 1
		var ends: Array = []
		for i in route.size():
			if route[i] == "E":
				ends.append(i + 1)
		var commands: Array = route.slice(0, ends[rng.randi_range(0, ends.size() - 2)])
		var m := replay(commands, false)
		if handled_count(m) > 0:
			continue
		for turn in 10:
			_careless_turn(m, rng, commands)
			if m.state.phase == MissionState.Phase.ENDED:
				break
			if handled_count(m) > 0:
				var first: Dictionary = m.state.events.filter(func(e): return HANDLED.has(e["type"]))[0]
				out.append({"commands": commands, "category": first["type"]})
				break
	return out


static func _careless_turn(m: Mission, rng: RandomNumberGenerator, commands: Array) -> void:
	for step in 4:
		if m.state.phase != MissionState.Phase.PLAYER:
			return
		var roll := rng.randf()
		var takedowns := m.valid_targets(ActionSystem.Equipment.TAKEDOWN)
		var command := ""
		if roll < 0.5 and not takedowns.is_empty():
			command = "K:%d,%d" % [takedowns[0].x, takedowns[0].y]
		elif roll < 0.65:
			command = "S:" + DIR_KEYS[rng.randi_range(0, 3)]
		else:
			command = "W:" + DIR_KEYS[rng.randi_range(0, 3)]
		if apply(m, command):
			commands.append(command)
	if m.state.phase == MissionState.Phase.PLAYER and apply(m, "E"):
		commands.append("E")


static func run(sc: Dictionary, policy: String, enabled: bool) -> Dictionary:
	var m := replay(sc["commands"], enabled)
	var r := {"detected": false, "captured": m.state.mission_failed, "capture_turn": 0, "first_detect": 0, "dist": 0.0,
			"responders": 0, "intercepts": 0, "patrolling": 0}
	var start_events := m.state.events.size()
	for g in m.state.guards:
		if g.state == Guard.State.INVESTIGATE:
			r["responders"] += 1
		if g.state == Guard.State.INVESTIGATE and g.info_source == Guard.InfoSource.COMMAND:
			r["intercepts"] += 1
		if g.state == Guard.State.PATROL:
			r["patrolling"] += 1
	var phases := 0
	for turn in HORIZON:
		if m.state.phase != MissionState.Phase.PLAYER:
			break
		_player_turn(m, policy)
		if m.state.phase != MissionState.Phase.PLAYER:
			break
		m.end_turn()
		m.run_enemy_phase()
		phases += 1
		r["dist"] += _nearest_guard(m)
		if not r["detected"] and m.state.events.slice(start_events).any(func(e): return e["type"] in ["sighting", "camera_sighting"]):
			r["detected"] = true
			r["first_detect"] = phases
		if m.state.mission_failed:
			r["captured"] = true
			r["capture_turn"] = phases
			break
	r["dist"] = r["dist"] / maxi(phases, 1)
	return r


## Stand-ins: hide stays put; evade takes two quiet steps away from the nearest visible guard;
## flee walks up to four tiles along the shortest open path to the extraction.
static func _player_turn(m: Mission, policy: String) -> void:
	match policy:
		"evade":
			for step in 2:
				var best := Vector2i.ZERO
				var best_d := _manhattan_to_guards(m, m.state.player_pos)
				for k in DIR_KEYS:
					var n: Vector2i = m.state.player_pos + DIRS[k]
					if m.map.is_walkable(n) and m._guards.guard_at(n) == null and _manhattan_to_guards(m, n) > best_d:
						best_d = _manhattan_to_guards(m, n)
						best = DIRS[k]
				if best == Vector2i.ZERO or not m.move(best, ActionSystem.MoveMode.QUIET).ok:
					return
		"flee":
			for step in 4:
				var dist := _open_distances(m, m.map.extraction)
				var here: int = dist.get(m.state.player_pos, -1)
				if here <= 0:
					return
				var moved := false
				for k in DIR_KEYS:
					var n: Vector2i = m.state.player_pos + DIRS[k]
					if dist.get(n, -1) == here - 1 and m._guards.guard_at(n) == null:
						moved = m.move(DIRS[k], ActionSystem.MoveMode.WALK).ok
						break
				if not moved or m.state.phase != MissionState.Phase.PLAYER:
					return


static func _open_distances(m: Mission, from: Vector2i) -> Dictionary:
	var result := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for k in DIR_KEYS:
			var n: Vector2i = cur + DIRS[k]
			if not result.has(n) and m.map.is_walkable(n):
				result[n] = result[cur] + 1
				queue.append(n)
	return result


static func _manhattan_to_guards(m: Mission, p: Vector2i) -> int:
	var best := 999
	for g in m.state.guards:
		if g.state != Guard.State.INCAPACITATED:
			best = mini(best, absi(g.pos.x - p.x) + absi(g.pos.y - p.y))
	return best


static func _nearest_guard(m: Mission) -> float:
	var reach := _open_distances(m, m.state.player_pos)
	var best := 30
	for g in m.state.guards:
		if g.state != Guard.State.INCAPACITATED and reach.has(g.pos):
			best = mini(best, reach[g.pos])
	return best


static func _categories(scenarios: Array) -> Dictionary:
	var c := {}
	for sc in scenarios:
		c[sc["category"]] = c.get(sc["category"], 0) + 1
	return c
