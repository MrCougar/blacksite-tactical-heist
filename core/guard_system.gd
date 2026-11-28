extends RefCounted
## Guard behaviour (GDD §6): perception updates, hearing, sighting reports, enemy-phase activation
## and capture. Deterministic: guards activate in ascending ID order and no randomness is used.
##
## Information hiding: the player's true position is read in exactly four places — `_observes_player`
## (vision, which yields an *observed* position), physical collision in `_step_toward`, which only
## turns the guard to face the blocked tile, physical co-location on recovery
## (`_tick_incapacitation`: a guard the player is standing on gets up beside them, facing away),
## and physical contact in `front_captor` (capture, D-45). Movement planning uses guard knowledge only.
##
## Capture (D-45, M5E): an active guard captures the player the moment the player stands on the
## tile directly in front of it, whatever its state, with no grace period. It is evaluated at the
## end of every update_perception(), which runs after each player step, guard step or turn, door
## change, equipment use, recovery and camera rotation. Side and rear contact never capture.
## (SecuritySystem cameras read it the same way: through the vision rule only.)
##
## M3B: update_perception() also evaluates cameras and discovery (SecuritySystem) and broadcasts
## their reports; noise responses and sightings feed the facility alert; guards open closed doors.

const Guard = preload("res://core/guard.gd")
const GameRules = preload("res://core/game_rules.gd")
const GridNav = preload("res://core/grid_nav.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")
const Perception = preload("res://core/perception.gd")
const SecuritySystem = preload("res://core/security_system.gd")
const SecurityCommander = preload("res://core/security_commander.gd")
const DirectiveValidator = preload("res://core/directive_validator.gd")

const CLOCKWISE := {
	Vector2i.UP: Vector2i.RIGHT, Vector2i.RIGHT: Vector2i.DOWN,
	Vector2i.DOWN: Vector2i.LEFT, Vector2i.LEFT: Vector2i.UP,
}

var _map: MissionMap
var _state: MissionState
var _rules: GameRules
var _security: SecuritySystem
## Called once when a capture happens (Mission sets MissionRules.fail). The capturing guard is kept
## in `captor` until the next spawn.
var on_capture: Callable
var captor: Guard


func _init(map: MissionMap, state: MissionState, rules: GameRules, security: SecuritySystem) -> void:
	_map = map
	_state = state
	_rules = rules
	_security = security


## Creates guards from level specs: {id, pos, facing, route, pingpong?}. Route entries are either a
## Vector2i or {pos, wait?, look?} (D-37): wait = activations to pause at the waypoint, look = facings
## to turn through while there (one per activation). Returns an error string or "".
func spawn(specs: Array) -> String:
	_state.guards.clear()
	captor = null
	var used := {}
	for spec in specs:
		var g := Guard.new()
		g.id = spec["id"]
		g.pos = spec["pos"]
		g.facing = spec["facing"]
		g.pingpong = spec.get("pingpong", false)
		for entry in spec.get("route", []):
			var looks: Array[Vector2i] = []
			if entry is Dictionary:
				g.route.append(entry["pos"])
				g.route_wait.append(int(entry.get("wait", 0)))
				for d in entry.get("look", []):
					if not MissionMap.DIRECTIONS.has(d):
						return "Guard %s has a non-cardinal look direction." % g.label()
					looks.append(d)
				if g.route_wait.back() < 0:
					return "Guard %s has a negative wait." % g.label()
			else:
				g.route.append(entry)
				g.route_wait.append(0)
			g.route_look.append(looks)
		if not _map.is_walkable(g.pos) or g.pos == _map.spawn or used.has(g.pos):
			return "Guard %s has an invalid or occupied start tile %s." % [g.label(), g.pos]
		if not MissionMap.DIRECTIONS.has(g.facing):
			return "Guard %s has an invalid facing." % g.label()
		for waypoint in g.route:
			if not _map.is_guard_passable(waypoint) or _map.is_door(waypoint):
				return "Guard %s has a non-walkable waypoint %s." % [g.label(), waypoint]
		used[g.pos] = true
		_state.guards.append(g)
	_state.guards.sort_custom(func(a: Guard, b: Guard) -> bool: return a.id < b.id)
	return ""


## The guard on `pos` that blocks movement (any state except incapacitated), or null.
func active_guard_at(pos: Vector2i) -> Guard:
	for g in _state.guards:
		if g.pos == pos and g.state != Guard.State.INCAPACITATED:
			return g
	return null


func guard_at(pos: Vector2i) -> Guard:
	for g in _state.guards:
		if g.pos == pos:
			return g
	return null


## Tiles currently visible to a guard (same rule as detection, D-04). Incapacitated guards see nothing.
func visible_tiles(g: Guard) -> Array[Vector2i]:
	if g.state == Guard.State.INCAPACITATED:
		return [] as Array[Vector2i]
	return Perception.visible_tiles(_map, g.pos, g.facing, _rules.vision_range, _rules.vision_fov_degrees)


## Disables a guard for `phases` complete enemy phases (D-11). Callers validate eligibility.
## Knowledge is kept but frozen; the guard cannot move, detect, hear, report or capture.
func incapacitate(g: Guard, phases: int, verb: String) -> void:
	_set_state(g, Guard.State.INCAPACITATED)
	g.sees_player = false
	g.incapacitated_remaining = phases
	g.ko_discovered = false # a new incapacitation episode can be discovered once (D-11)
	_log("incapacitated", "%s %s: out for %d enemy phase%s." % [g.label(), verb, phases, "" if phases == 1 else "s"],
			{"reporter": g.label(), "pos": g.pos, "cause": verb}) # not authorized: the facility does not know yet


func log_event(kind: String, text: String, extra: Dictionary = {}) -> void:
	_log(kind, text, extra)


# --- Perception and information -------------------------------------------------------------

## Re-evaluates every guard's vision, then capture. Runs after each player step and each guard step
## or rotation. Returns true if any guard newly detected the player.
func update_perception() -> bool:
	if _state.phase == MissionState.Phase.ENDED:
		return false
	var new_spotters: Array[Guard] = []
	for g in _state.guards:
		if g.state == Guard.State.INCAPACITATED:
			continue
		if _observes_player(g):
			g.target = _state.player_pos # observed, so known to this guard
			g.has_target = true
			g.info_turn = _state.turn
			g.info_seq = _next_seq()
			g.info_source = Guard.InfoSource.SIGHTING
			if not g.sees_player:
				g.sees_player = true
				g.detection_turn = _state.turn
				_set_state(g, Guard.State.PURSUE)
				new_spotters.append(g)
				_log("spotted", "%s spotted you at %s and is pursuing!" % [g.label(), _fmt(g.target)],
						{"type": "sighting", "reporter": g.label(), "pos": g.target, "authorized": true})
		elif g.sees_player:
			g.sees_player = false
			_set_state(g, Guard.State.SEARCH)
			_log("lost", "%s lost sight of you and is searching %s." % [g.label(), _fmt(g.target)],
					{"type": "lost_contact", "reporter": g.label(), "pos": g.target, "authorized": true})
	if _check_capture():
		return not new_spotters.is_empty() # the mission is over: no reports follow
	for spotter in new_spotters:
		_security.on_guard_sighting(spotter.label(), spotter.target)
	var camera_reports := _security.evaluate_cameras()
	var discoveries := _security.evaluate_discovery()
	# Reports are handled after everyone has looked (D-21). Discovery first, so newer player
	# information (sightings, camera reports) always takes precedence over incident reports.
	# The security commander (M4) assigns complementary roles; without a valid plan the report is
	# broadcast to every eligible guard as before.
	for incident in discoveries:
		var inform := func(g: Guard) -> void:
			_receive_info(g, incident["pos"], _state.turn, _next_seq(), Guard.InfoSource.DISCOVERY,
					"%s responds to %s's report: %s down at %s." % [g.label(), incident["reporter"], incident["guard"].label(), _fmt(incident["pos"])],
					{"type": "report", "reporter": incident["reporter"], "pos": incident["pos"], "authorized": true})
		if not _command(incident["pos"], SecurityCommander.DISCOVERY_PRIORITY, inform):
			for g in _state.guards:
				if _accepts_discovery_report(g):
					inform.call(g)
	for spotter in new_spotters:
		var inform := func(g: Guard) -> void:
			_receive_info(g, spotter.target, spotter.info_turn, spotter.info_seq, Guard.InfoSource.SIGHTING,
					"%s received %s's sighting report (%s, turn %d)." % [g.label(), spotter.label(), _fmt(spotter.target), spotter.info_turn],
					{"type": "report", "reporter": spotter.label(), "pos": spotter.target, "authorized": true})
		if not _command(spotter.target, SecurityCommander.SIGHTING_PRIORITY, inform):
			for g in _state.guards:
				if g != spotter and not g.sees_player and g.state != Guard.State.INCAPACITATED:
					inform.call(g)
	for report in camera_reports:
		var seq := _next_seq()
		var inform := func(g: Guard) -> void:
			_receive_info(g, report["pos"], _state.turn, seq, Guard.InfoSource.SIGHTING,
					"%s received %s's report (%s, turn %d)." % [g.label(), report["camera"].label(), _fmt(report["pos"]), _state.turn],
					{"type": "report", "reporter": report["camera"].label(), "pos": report["pos"], "authorized": true})
		if not _command(report["pos"], SecurityCommander.SIGHTING_PRIORITY, inform):
			for g in _state.guards:
				if not g.sees_player and g.state != Guard.State.INCAPACITATED:
					inform.call(g)
	return not new_spotters.is_empty()


## Coordinated response to one authorized incident (M4). The commander sees only the facility
## view (never the player's position); its plan is validated before anything changes. Returns
## false if the commander is disabled or the plan was rejected: the caller then broadcasts.
## `inform` delivers the original report to one investigator, exactly as a broadcast would.
func _command(pos: Vector2i, priority: int, inform: Callable) -> bool:
	if not _rules.commander_enabled:
		return false
	var view := SecurityCommander.view_guards(_state.guards)
	var incident := {"pos": pos, "priority": priority}
	var plan := SecurityCommander.plan(incident, view, _map, _rules)
	var rejection := DirectiveValidator.validate(plan, incident, view, _map, _rules)
	if not rejection.is_empty():
		_log("command", "Security commander plan rejected (%s); report broadcast instead." % rejection)
		return false
	for a in plan:
		var g := _guard_by_id(a["guard_id"])
		if a["role"] == SecurityCommander.INVESTIGATE:
			inform.call(g)
		else:
			_receive_info(g, a["target"], _state.turn, _next_seq(), Guard.InfoSource.COMMAND,
					"%s moves to intercept at %s." % [g.label(), _fmt(a["target"])],
					{"type": "dispatch", "reporter": "COMMAND", "pos": a["target"], "authorized": true})
	return true


func _guard_by_id(id: int) -> Guard:
	for g in _state.guards:
		if g.id == id:
			return g
	return null


## Discovery reports never override a direct player observation (D-11): pursuing and searching
## guards keep their contact, and investigators acting on a sighting report keep it.
func _accepts_discovery_report(g: Guard) -> bool:
	if g.sees_player or g.state == Guard.State.INCAPACITATED:
		return false
	if g.state == Guard.State.PURSUE or g.state == Guard.State.SEARCH:
		return false
	return not (g.state == Guard.State.INVESTIGATE and g.info_source == Guard.InfoSource.SIGHTING)


## Noise at `source` reaches guards within `radius` traversable tiles (D-02). Radius 0 is silent.
## Hearing reveals only the disturbance location.
func emit_noise(source: Vector2i, radius: int) -> void:
	if radius <= 0:
		return
	var reach := GridNav.distances(_map, source, radius)
	for g in _state.guards:
		if reach.has(g.pos) and not g.sees_player and g.state != Guard.State.INCAPACITATED:
			if _receive_info(g, source, _state.turn, _next_seq(), Guard.InfoSource.NOISE,
					"%s heard a noise at %s and is investigating." % [g.label(), _fmt(source)],
					{"type": "disturbance", "reporter": g.label(), "pos": source, "authorized": true}):
				_security.on_noise_response(g.label(), source)


## Returns true if the information was accepted.
func _receive_info(g: Guard, pos: Vector2i, turn: int, seq: int, source: Guard.InfoSource, message: String, extra: Dictionary = {}) -> bool:
	if g.state == Guard.State.INCAPACITATED or seq <= g.info_seq:
		return false # Older information never overwrites newer knowledge.
	g.target = pos
	g.has_target = true
	g.info_turn = turn
	g.info_seq = seq
	g.info_source = source
	_set_state(g, Guard.State.INVESTIGATE)
	_log("info", message, extra)
	return true


func _observes_player(g: Guard) -> bool:
	return Perception.can_see(_map, g.pos, g.facing, _state.player_pos, _rules.vision_range, _rules.vision_fov_degrees)


# --- Enemy phase -----------------------------------------------------------------------------

## Activates each guard once in ID order, then advances incapacitation timers. A capture (D-45)
## during any step or turn ends the phase at once. Returns the capturing guard, or null.
func run_enemy_phase() -> Guard:
	_security.begin_enemy_phase()
	for g in _state.guards:
		if captor != null:
			return captor
		if g.state == Guard.State.INCAPACITATED:
			continue # no movement, perception, reports or capture (D-11)
		match g.state:
			Guard.State.PATROL:
				_patrol_core(g, _step_toward, _face)
			Guard.State.PURSUE:
				_pursue(g)
			Guard.State.INVESTIGATE:
				_approach_and_sweep(g, _rules.move_investigate)
			Guard.State.SEARCH:
				_approach_and_sweep(g, _rules.move_search)
	if captor != null:
		return captor
	_tick_incapacitation()
	if captor != null:
		return captor # a recovering guard that already faces the player
	# Rotating cameras step at the end of the enemy phase; coverage and detection update at once (D-36).
	if _security.rotate_cameras():
		update_perception()
	_security.end_enemy_phase()
	return null


## Runs at the end of the enemy phase, after every activation, so a guard disabled for N phases
## skips exactly N activations and recovery never grants an action in the final disabled phase.
## Recovered guards search their own tile: no knowledge of the player is granted.
func _tick_incapacitation() -> void:
	var recovered := false
	for g in _state.guards:
		if g.state != Guard.State.INCAPACITATED:
			continue
		g.incapacitated_remaining -= 1
		if g.incapacitated_remaining > 0:
			continue
		g.incapacitated_remaining = 0
		if g.pos == _state.player_pos and not _get_up_beside_player(g):
			g.incapacitated_remaining = 1 # pinned with no free tile: stays down one more phase
			continue
		_set_state(g, Guard.State.SEARCH)
		g.target = g.pos
		g.has_target = true
		g.info_turn = _state.turn
		g.info_seq = _next_seq()
		g.info_source = Guard.InfoSource.RECOVERY
		recovered = true
		_log("recover", "%s recovered and is searching the area." % g.label(),
				{"type": "recovery", "reporter": g.label(), "pos": g.pos, "authorized": true})
	if recovered:
		update_perception()


## A guard recovering under the player gets up on the first free neighbouring floor tile (Up,
## Right, Down, Left), facing away from the player, so it never shares a tile with an active
## character and does not see the player the moment it wakes. Returns false if no tile is free.
func _get_up_beside_player(g: Guard) -> bool:
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var n: Vector2i = g.pos + d
		if _map.is_walkable(n) and guard_at(n) == null and n != _state.player_pos:
			g.pos = n
			g.facing = d
			return true
	return false


## The first active guard (ID order) whose front tile the player occupies, or null (D-45).
## Physical contact: no vision, state or reaction-time condition. Side and rear never count.
func front_captor() -> Guard:
	for g in _state.guards:
		if g.state != Guard.State.INCAPACITATED and g.pos + g.facing == _state.player_pos:
			return g
	return null


## Front tiles of active guards the player could stand on (D-45). Read-only: presentation marks them
## and mouse paths avoid them. Guard positions and facings are already visible to the player.
func capture_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for g in _state.guards:
		var t := g.pos + g.facing
		if g.state != Guard.State.INCAPACITATED and _map.is_walkable(t) and not out.has(t):
			out.append(t)
	return out


## Ends the mission if a guard faces the player from an adjacent tile. Returns true on capture.
func _check_capture() -> bool:
	var g := front_captor()
	if g == null:
		return false
	captor = g
	_log("capture", "%s captured you. Mission failed." % g.label(),
			{"type": "capture", "reporter": g.label(), "pos": _state.player_pos, "authorized": true})
	if on_capture.is_valid():
		on_capture.call()
	return true


## One patrol activation (D-37). Shared by real guards (`step` = _step_toward, `face` = _face) and
## by the forecast (dry-run callables), so the preview follows exactly the scheduled behaviour.
## Returns what the guard did: "move", "wait", "look", "hold" or "blocked".
func _patrol_core(g: Guard, step: Callable, face: Callable) -> String:
	if g.route.is_empty():
		return "hold"
	if g.pos == g.route[g.route_index]:
		var looks: Array = g.route_look[g.route_index]
		var dwell_total := maxi(g.route_wait[g.route_index], looks.size())
		if g.dwell < dwell_total:
			var k := g.dwell
			g.dwell += 1
			if k < looks.size():
				face.call(g, looks[k])
				return "look"
			return "wait"
		g.dwell = 0
		_advance_route(g)
		if g.pos == g.route[g.route_index]:
			return "hold" # single-waypoint route: stationary post
	var moved := 0
	for i in _rules.move_patrol:
		if not step.call(g, g.route[g.route_index]) or g.state != Guard.State.PATROL:
			break
		moved += 1
	if g.state == Guard.State.PATROL:
		_track_stall(g, moved > 0)
		if g.stalled >= _rules.max_stalled_activations:
			g.stalled = 0
			g.dwell = 0
			_advance_route(g) # skip an unreachable or blocked waypoint
	return "move" if moved > 0 else "blocked"


## Next waypoint: looping, or back-and-forth for pingpong routes (D-37).
static func _advance_route(g: Guard) -> void:
	var n := g.route.size()
	if n <= 1:
		return
	if g.pingpong:
		if g.route_index + g.route_dir < 0 or g.route_index + g.route_dir >= n:
			g.route_dir = -g.route_dir
		g.route_index += g.route_dir
	else:
		g.route_index = (g.route_index + 1) % n


## Patrol forecast (D-29): the next `activations` of a patrolling guard's *scheduled* behaviour,
## computed by the same patrol code on a copy, without side effects. Assumes no interference
## (other guards, the player, new information). Empty for guards that are not patrolling.
## Entries: {pos, facing, kind, waypoint}.
func forecast(g: Guard, activations: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if g.state != Guard.State.PATROL:
		return out
	var sim := Guard.new()
	for prop in ["id", "pos", "facing", "state", "route", "route_index", "route_wait", "route_look", "pingpong", "route_dir", "dwell", "stalled"]:
		sim.set(prop, g.get(prop))
	var opened := {}
	var step := func(sg: Guard, goal: Vector2i) -> bool: return _dry_step(sg, goal, opened)
	var face := func(sg: Guard, d: Vector2i) -> void: sg.facing = d
	for i in activations:
		var kind := _patrol_core(sim, step, face)
		out.append({"pos": sim.pos, "facing": sim.facing, "kind": kind, "waypoint": sim.route_index})
	return out


## Side-effect-free step for the forecast: same path choice as _step_toward, ignoring actors; a
## closed door is "opened" virtually (one movement), as a real guard would.
func _dry_step(g: Guard, goal: Vector2i, opened: Dictionary) -> bool:
	var path := GridNav.find_path(_map, g.pos, goal)
	if path.is_empty():
		return false
	var next := path[0]
	g.facing = next - g.pos
	if _map.is_door(next) and _map.door_state(next) == MissionMap.DoorState.CLOSED and not opened.has(next):
		opened[next] = true
		return true
	g.pos = next
	return true


func _pursue(g: Guard) -> void:
	for i in _rules.move_pursue:
		if MissionMap.is_orthogonally_adjacent(g.pos, g.target):
			break
		if not _step_toward(g, g.target) or g.state != Guard.State.PURSUE:
			break
	if g.state == Guard.State.PURSUE and MissionMap.is_orthogonally_adjacent(g.pos, g.target):
		_face(g, g.target - g.pos)


## Shared by Investigate and Search: travel to the destination, then look around for
## `search_budget` activations, then return to patrol. Unreachable destinations are abandoned
## after `max_stalled_activations` activations without progress.
func _approach_and_sweep(g: Guard, allowance: int) -> void:
	var state := g.state
	if g.sweep_remaining < 0:
		if _arrived(g):
			_begin_sweep(g)
		else:
			var moved := 0
			for i in allowance:
				var target := g.target
				if _arrived(g):
					break
				var stepped := _step_toward(g, target)
				if g.state != state or g.target != target:
					return # new knowledge (sighting, report) took over
				if not stepped:
					break
				moved += 1
			_track_stall(g, moved > 0)
			if g.stalled >= _rules.max_stalled_activations:
				_log("abandon", "%s could not reach %s and resumes patrol." % [g.label(), _fmt(g.target)],
						{"type": "abandon", "reporter": g.label(), "pos": g.target, "authorized": true})
				_resume_patrol(g)
			elif _arrived(g):
				_begin_sweep(g)
			return
	# Look around: rotate clockwise once per activation.
	g.sweep_remaining -= 1
	_face(g, CLOCKWISE[g.facing])
	if g.state != state or captor != null:
		return
	if g.sweep_remaining <= 0:
		_log("search_end", "%s found nothing at %s and resumes patrol." % [g.label(), _fmt(g.target)],
				{"type": "search_end", "reporter": g.label(), "pos": g.target, "authorized": true})
		_resume_patrol(g)


func _arrived(g: Guard) -> bool:
	if g.pos == g.target:
		return true
	# Destination held by another guard: close enough once adjacent.
	return guard_at(g.target) != null and MissionMap.is_orthogonally_adjacent(g.pos, g.target)


func _begin_sweep(g: Guard) -> void:
	g.sweep_remaining = _security.search_budget() # 5 at Confirmed Intrusion (D-08)
	g.stalled = 0


## One step along a knowledge-based path. Other guards are avoided by replanning once; the
## player's tile is never planned around (that would leak hidden information), so stepping into
## it is a physical collision: the guard turns to face that tile instead. Returns true if moved.
func _step_toward(g: Guard, goal: Vector2i) -> bool:
	if captor != null:
		return false # the mission ended mid-activation
	var others := {}
	for other in _state.guards:
		if other != g:
			others[other.pos] = true
	var path := GridNav.find_path(_map, g.pos, goal)
	if path.is_empty():
		return false
	if others.has(path[0]):
		path = GridNav.find_path(_map, g.pos, goal, others)
		if path.is_empty() or others.has(path[0]):
			return false
	var next := path[0]
	if next == _state.player_pos:
		_face(g, next - g.pos)
		return false
	if _map.is_door(next) and _map.door_state(next) == MissionMap.DoorState.CLOSED:
		# Opening costs this movement; entering the doorway costs the next one (D-10).
		_map.doors[next] = MissionMap.DoorState.OPEN
		_log("door", "%s opened the door at %s." % [g.label(), _fmt(next)],
				{"type": "door", "reporter": g.label(), "pos": next, "authorized": true})
		g.facing = next - g.pos
		update_perception()
		return true
	g.facing = next - g.pos
	g.pos = next
	update_perception()
	return true


func _face(g: Guard, direction: Vector2i) -> void:
	if captor == null and g.facing != direction:
		g.facing = direction
		update_perception()


func _track_stall(g: Guard, progressed: bool) -> void:
	g.stalled = 0 if progressed else g.stalled + 1


func _resume_patrol(g: Guard) -> void:
	_set_state(g, Guard.State.PATROL)
	g.has_target = false
	g.dwell = 0


func _set_state(g: Guard, new_state: Guard.State) -> void:
	g.state = new_state
	g.sweep_remaining = -1
	g.stalled = 0


func _next_seq() -> int:
	_state.info_seq += 1
	return _state.info_seq


func _log(kind: String, text: String, extra: Dictionary = {}) -> void:
	_state.log_event(kind, text, extra)


static func _fmt(pos: Vector2i) -> String:
	return "(%d, %d)" % [pos.x, pos.y]
