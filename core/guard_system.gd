extends RefCounted
## Guard behaviour (GDD §6): perception updates, hearing, sighting reports, enemy-phase activation
## and capture. Deterministic: guards activate in ascending ID order and no randomness is used.
##
## Information hiding: the player's true position is read in exactly two places — `_observes_player`
## (vision, which yields an *observed* position) and physical collision in `_step_toward`, which
## only turns the guard to face the blocked tile. Movement planning uses guard knowledge only.

const Guard = preload("res://core/guard.gd")
const GameRules = preload("res://core/game_rules.gd")
const GridNav = preload("res://core/grid_nav.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")
const Perception = preload("res://core/perception.gd")

const CLOCKWISE := {
	Vector2i.UP: Vector2i.RIGHT, Vector2i.RIGHT: Vector2i.DOWN,
	Vector2i.DOWN: Vector2i.LEFT, Vector2i.LEFT: Vector2i.UP,
}

var _map: MissionMap
var _state: MissionState
var _rules: GameRules


func _init(map: MissionMap, state: MissionState, rules: GameRules) -> void:
	_map = map
	_state = state
	_rules = rules


## Creates guards from level specs: {id, pos, facing, route}. Returns an error string or "".
func spawn(specs: Array) -> String:
	_state.guards.clear()
	var used := {}
	for spec in specs:
		var g := Guard.new()
		g.id = spec["id"]
		g.pos = spec["pos"]
		g.facing = spec["facing"]
		for waypoint in spec.get("route", []):
			g.route.append(waypoint)
		if not _map.is_walkable(g.pos) or g.pos == _map.spawn or used.has(g.pos):
			return "Guard %s has an invalid or occupied start tile %s." % [g.label(), g.pos]
		if not MissionMap.DIRECTIONS.has(g.facing):
			return "Guard %s has an invalid facing." % g.label()
		for waypoint in g.route:
			if not _map.is_walkable(waypoint):
				return "Guard %s has a non-walkable waypoint %s." % [g.label(), waypoint]
		used[g.pos] = true
		_state.guards.append(g)
	_state.guards.sort_custom(func(a: Guard, b: Guard) -> bool: return a.id < b.id)
	return ""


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
	_log("incapacitated", "%s %s: out for %d enemy phase%s." % [g.label(), verb, phases, "" if phases == 1 else "s"])


func log_event(kind: String, text: String) -> void:
	_log(kind, text)


# --- Perception and information -------------------------------------------------------------

## Re-evaluates every guard's vision. Runs after each player step and each guard step or rotation.
## Returns true if any guard newly detected the player.
func update_perception() -> bool:
	var new_spotters: Array[Guard] = []
	for g in _state.guards:
		if g.state == Guard.State.INCAPACITATED:
			continue
		if _observes_player(g):
			g.target = _state.player_pos # observed, so known to this guard
			g.has_target = true
			g.info_turn = _state.turn
			g.info_seq = _next_seq()
			if not g.sees_player:
				g.sees_player = true
				g.detection_turn = _state.turn
				_set_state(g, Guard.State.PURSUE)
				new_spotters.append(g)
				_log("spotted", "%s spotted you at %s and is pursuing!" % [g.label(), _fmt(g.target)])
		elif g.sees_player:
			g.sees_player = false
			_set_state(g, Guard.State.SEARCH)
			_log("lost", "%s lost sight of you and is searching %s." % [g.label(), _fmt(g.target)])
	# Confirmed sightings are broadcast after all guards have looked (D-21).
	for spotter in new_spotters:
		for g in _state.guards:
			if g != spotter and not g.sees_player and g.state != Guard.State.INCAPACITATED:
				_receive_info(g, spotter.target, spotter.info_turn, spotter.info_seq,
						"%s received %s's sighting report (%s, turn %d)." % [g.label(), spotter.label(), _fmt(spotter.target), spotter.info_turn])
	return not new_spotters.is_empty()


## Noise at `source` reaches guards within `radius` traversable tiles (D-02). Radius 0 is silent.
## Hearing reveals only the disturbance location.
func emit_noise(source: Vector2i, radius: int) -> void:
	if radius <= 0:
		return
	var reach := GridNav.distances(_map, source, radius)
	for g in _state.guards:
		if reach.has(g.pos) and not g.sees_player and g.state != Guard.State.INCAPACITATED:
			_receive_info(g, source, _state.turn, _next_seq(), "%s heard a noise at %s and is investigating." % [g.label(), _fmt(source)])


func _receive_info(g: Guard, pos: Vector2i, turn: int, seq: int, message: String) -> void:
	if g.state == Guard.State.INCAPACITATED or seq <= g.info_seq:
		return # Older information never overwrites newer knowledge.
	g.target = pos
	g.has_target = true
	g.info_turn = turn
	g.info_seq = seq
	_set_state(g, Guard.State.INVESTIGATE)
	_log("info", message)


func _observes_player(g: Guard) -> bool:
	return Perception.can_see(_map, g.pos, g.facing, _state.player_pos, _rules.vision_range, _rules.vision_fov_degrees)


# --- Enemy phase -----------------------------------------------------------------------------

## Activates each guard once in ID order, then advances incapacitation timers.
## Returns the capturing guard, or null.
func run_enemy_phase() -> Guard:
	for g in _state.guards:
		if g.state == Guard.State.INCAPACITATED:
			continue # no movement, perception, reports or capture (D-11)
		if _can_capture(g):
			_log("capture", "%s captured you. Mission failed." % g.label())
			return g
		match g.state:
			Guard.State.PATROL:
				_patrol(g)
			Guard.State.PURSUE:
				_pursue(g)
			Guard.State.INVESTIGATE:
				_approach_and_sweep(g, _rules.move_investigate)
			Guard.State.SEARCH:
				_approach_and_sweep(g, _rules.move_search)
	_tick_incapacitation()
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
		_set_state(g, Guard.State.SEARCH)
		g.target = g.pos
		g.has_target = true
		g.info_turn = _state.turn
		g.info_seq = _next_seq()
		recovered = true
		_log("recover", "%s recovered and is searching the area." % g.label())
	if recovered:
		update_perception()


## Capture (D-05): pursuing guard, player visible and orthogonally adjacent at the start of the
## guard's activation, and the player has had a player phase since this detection.
func _can_capture(g: Guard) -> bool:
	if g.state != Guard.State.PURSUE or not _observes_player(g):
		return false
	if not MissionMap.is_orthogonally_adjacent(g.pos, _state.player_pos):
		return false
	return g.detection_turn < _state.turn


func _patrol(g: Guard) -> void:
	if g.route.is_empty():
		return
	if g.pos == g.route[g.route_index]:
		g.route_index = (g.route_index + 1) % g.route.size()
		if g.pos == g.route[g.route_index]:
			return # single-waypoint route: stationary post
	var moved := 0
	for i in _rules.move_patrol:
		if not _step_toward(g, g.route[g.route_index]) or g.state != Guard.State.PATROL:
			break
		moved += 1
	if g.state == Guard.State.PATROL:
		_track_stall(g, moved > 0)
		if g.stalled >= _rules.max_stalled_activations:
			g.stalled = 0
			g.route_index = (g.route_index + 1) % g.route.size() # skip an unreachable or blocked waypoint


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
				_log("abandon", "%s could not reach %s and resumes patrol." % [g.label(), _fmt(g.target)])
				_resume_patrol(g)
			elif _arrived(g):
				_begin_sweep(g)
			return
	# Look around: rotate clockwise once per activation.
	g.sweep_remaining -= 1
	_face(g, CLOCKWISE[g.facing])
	if g.state != state:
		return
	if g.sweep_remaining <= 0:
		_log("search_end", "%s found nothing at %s and resumes patrol." % [g.label(), _fmt(g.target)])
		_resume_patrol(g)


func _arrived(g: Guard) -> bool:
	if g.pos == g.target:
		return true
	# Destination held by another guard: close enough once adjacent.
	return guard_at(g.target) != null and MissionMap.is_orthogonally_adjacent(g.pos, g.target)


func _begin_sweep(g: Guard) -> void:
	g.sweep_remaining = _rules.search_budget
	g.stalled = 0


## One step along a knowledge-based path. Other guards are avoided by replanning once; the
## player's tile is never planned around (that would leak hidden information), so stepping into
## it is a physical collision: the guard turns to face that tile instead. Returns true if moved.
func _step_toward(g: Guard, goal: Vector2i) -> bool:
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
	g.facing = next - g.pos
	g.pos = next
	update_perception()
	return true


func _face(g: Guard, direction: Vector2i) -> void:
	if g.facing != direction:
		g.facing = direction
		update_perception()


func _track_stall(g: Guard, progressed: bool) -> void:
	g.stalled = 0 if progressed else g.stalled + 1


func _resume_patrol(g: Guard) -> void:
	_set_state(g, Guard.State.PATROL)
	g.has_target = false


func _set_state(g: Guard, new_state: Guard.State) -> void:
	g.state = new_state
	g.sweep_remaining = -1
	g.stalled = 0


func _next_seq() -> int:
	_state.info_seq += 1
	return _state.info_seq


func _log(kind: String, text: String) -> void:
	_state.events.append({"turn": _state.turn, "kind": kind, "text": text})


static func _fmt(pos: Vector2i) -> String:
	return "(%d, %d)" % [pos.x, pos.y]
