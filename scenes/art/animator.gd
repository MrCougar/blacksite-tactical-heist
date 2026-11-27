extends RefCounted
## M5B presentation-only animation state. Follows the authoritative mission state and its event
## log; it never changes either. Input is never blocked: when a new action happens while the
## visuals are still catching up, they retarget (and skip ahead if they fall too far behind).
##
## Visual positions are in tile units (Vector2, tile centre = x + 0.5). Effects are short-lived
## records {kind, at, t, dur, delay, ...} that map_view draws; all durations are well under a second.

const Guard = preload("res://core/guard.gd")
const GridNav = preload("res://core/grid_nav.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")

## Movement speeds in tiles per second (walk, quiet, sprint; guards).
const SPEED := {0: 9.0, 1: 6.0, 2: 16.0}
const GUARD_SPEED := 7.0
## Visuals never lag more than this many tiles behind the authoritative position.
const MAX_LAG_TILES := 3
const DOOR_TIME := 0.2
const FALL_TIME := 0.25
const TURN_STEP := 0.07

var time: float = 0.0
## {pos, target (Vector2i), path (Array[Vector2]), speed, facing, mode, moving, lunge (Vector2), lunge_t, alpha}
var player := {}
## guard id -> {pos, target, path, facing, turn_t, moving, down (0 standing .. 1 lying), flicker, lunge, lunge_t}
var guards := {}
## door tile -> {closed: float 0..1 (visual), target: float}
var doors := {}
var effects: Array[Dictionary] = []
var shake: float = 0.0
## {color, t, dur} screen-edge pulse for alert changes and capture.
var vignette := {}

var _events_seen := 0
var _files := false
var _intel := false
var _complete := false


func reset(m) -> void:
	time = 0.0
	effects.clear()
	shake = 0.0
	vignette = {}
	var s: MissionState = m.state
	player = {"pos": _center(s.player_pos), "target": s.player_pos, "path": [], "speed": SPEED[0],
			"facing": Vector2i.DOWN, "mode": 0, "moving": false, "lunge": Vector2.ZERO, "lunge_t": 0.0, "alpha": 1.0}
	guards.clear()
	for g in s.guards:
		guards[g.id] = {"pos": _center(g.pos), "target": g.pos, "path": [], "facing": g.facing, "turn_t": 0.0,
				"moving": false, "down": 1.0 if g.state == Guard.State.INCAPACITATED else 0.0, "flicker": 0.0,
				"lunge": Vector2.ZERO, "lunge_t": 0.0}
	doors.clear()
	for d in m.map.doors:
		var closed := 0.0 if m.map.door_state(d) == MissionMap.DoorState.OPEN else 1.0
		doors[d] = {"closed": closed, "target": closed}
	_events_seen = s.events.size()
	_files = s.files_acquired
	_intel = s.intel_acquired
	_complete = s.mission_complete


## Advances the animation by `delta` seconds. Returns true while anything is moving or fading.
func update(delta: float, m, player_mode: int) -> bool:
	var s: MissionState = m.state
	if player.is_empty() or s.events.size() < _events_seen:
		reset(m) # first frame or restart
		return true
	time += delta
	_follow_player(s, player_mode)
	_follow_guards(m)
	_follow_doors(m)
	_consume_events(m)
	_state_changes(m)
	var busy := _advance(player, delta)
	for id in guards:
		var g = _guard(s, id)
		busy = _advance(guards[id], delta) or busy
		busy = _turn_and_fall(guards[id], g, delta) or busy
	for d in doors:
		var door: Dictionary = doors[d]
		if door["closed"] != door["target"]:
			door["closed"] = move_toward(door["closed"], door["target"], delta / DOOR_TIME)
			busy = true
	if s.mission_complete:
		player["alpha"] = move_toward(player["alpha"], 0.0, delta / 0.9)
	for e in effects:
		e["t"] += delta
	effects = effects.filter(func(e): return e["t"] < e.get("delay", 0.0) + e["dur"])
	if shake > 0.0:
		shake = maxf(shake - delta, 0.0)
	if not vignette.is_empty():
		vignette["t"] += delta
		if vignette["t"] >= vignette["dur"]:
			vignette = {}
	return busy or not effects.is_empty() or shake > 0.0 or not vignette.is_empty()


## Walk-cycle row (0 idle, 1 stride, 2 passing, 3 opposite stride) for an actor.
func frame(actor: Dictionary) -> int:
	if actor["moving"]:
		var rate: float = 8.0 if actor.get("mode", 0) != 2 else 14.0
		return [1, 2, 3, 2][int(time * rate) % 4]
	# Idle: a short breathing bob every 1.6 s.
	return 2 if fmod(time + actor["pos"].x * 0.37, 1.6) < 0.25 else 0


## Screen-shake offset in design units.
func shake_offset() -> Vector2:
	if shake <= 0.0:
		return Vector2.ZERO
	var k := shake / 0.35 * 5.0
	return Vector2(sin(time * 90.0), cos(time * 77.0)) * k


# --- Following the authoritative state -------------------------------------------------------

func _follow_player(s: MissionState, mode: int) -> void:
	var target: Vector2i = s.player_pos
	if target == player["target"]:
		return
	var from: Vector2i = player["target"]
	var steps := maxi(absi(target.x - from.x), absi(target.y - from.y))
	var dir := Vector2i(signi(target.x - from.x), signi(target.y - from.y))
	var path: Array = player["path"]
	if dir.x != 0 and dir.y != 0:
		path.append(_center(target)) # not a straight move (e.g. restart-like jump): go directly
	else:
		for i in range(1, steps + 1):
			path.append(_center(from + dir * i))
	player["target"] = target
	player["mode"] = 2 if steps > 1 else mode
	player["speed"] = SPEED[player["mode"]]
	_cap_lag(player)


func _follow_guards(m) -> void:
	for g in m.state.guards:
		var a: Dictionary = guards.get(g.id, {})
		if a.is_empty() or g.pos == a["target"]:
			continue
		var path: Array[Vector2i] = GridNav.find_path(m.map, a["target"], g.pos)
		if path.is_empty() or path.size() > MAX_LAG_TILES + 2 or path[path.size() - 1] != g.pos:
			a["path"].append(_center(g.pos))
		else:
			for p in path:
				a["path"].append(_center(p))
		a["target"] = g.pos
		_cap_lag(a)


func _follow_doors(m) -> void:
	for d in doors:
		doors[d]["target"] = 0.0 if m.map.door_state(d) == MissionMap.DoorState.OPEN else 1.0


func _cap_lag(actor: Dictionary) -> void:
	var path: Array = actor["path"]
	while path.size() > MAX_LAG_TILES:
		actor["pos"] = path.pop_front()


## Moves an actor along its path. Returns true while moving.
func _advance(actor: Dictionary, delta: float) -> bool:
	var path: Array = actor["path"]
	if actor.get("lunge_t", 0.0) > 0.0:
		actor["lunge_t"] = maxf(actor["lunge_t"] - delta, 0.0)
	if path.is_empty():
		actor["moving"] = false
		return actor.get("lunge_t", 0.0) > 0.0
	var budget: float = actor.get("speed", GUARD_SPEED) * delta
	while budget > 0.0 and not path.is_empty():
		var next: Vector2 = path[0]
		var to: Vector2 = next - (actor["pos"] as Vector2)
		if to.length() > 0.001:
			actor["facing"] = Vector2i(signi(roundi(to.x * 10)), 0) if absf(to.x) >= absf(to.y) else Vector2i(0, signi(roundi(to.y * 10)))
		if to.length() <= budget:
			actor["pos"] = next
			budget -= to.length()
			path.pop_front()
		else:
			actor["pos"] += to.normalized() * budget
			budget = 0.0
	actor["moving"] = not path.is_empty()
	return true


## Guard turning (180-degree turns pass through a side facing) and falling / getting up.
func _turn_and_fall(a: Dictionary, g, delta: float) -> bool:
	if g == null:
		return false
	var busy := false
	if not a["moving"] and a["facing"] != g.facing:
		a["turn_t"] -= delta
		if a["turn_t"] <= 0.0:
			var f: Vector2i = a["facing"]
			a["facing"] = Vector2i(-f.y, f.x) if f == -g.facing else g.facing
			a["turn_t"] = TURN_STEP
		busy = true
	var down_target := 1.0 if g.state == Guard.State.INCAPACITATED else 0.0
	if a["down"] != down_target:
		a["down"] = move_toward(a["down"], down_target, delta / FALL_TIME)
		busy = true
	if a["flicker"] > 0.0:
		a["flicker"] = maxf(a["flicker"] - delta, 0.0)
		busy = true
	return busy


# --- Events and state changes -> effects -----------------------------------------------------

func _consume_events(m) -> void:
	var events: Array = m.state.events
	while _events_seen < events.size():
		var e: Dictionary = events[_events_seen]
		_events_seen += 1
		var at: Vector2 = _center(e["pos"]) if e["pos"] is Vector2i else player["pos"]
		match e["kind"]:
			"spotted":
				var g = _guard_by_label(m, e["reporter"])
				var where: Vector2 = guards[g.id]["pos"] if g != null else at
				_fx({"kind": "pop", "at": where, "glyph": "!", "dur": 0.45})
				_fx({"kind": "ring", "at": where, "color": "danger", "dur": 0.5})
			"camera":
				for cam in m.state.cameras:
					if cam.label() == e["reporter"]:
						_fx({"kind": "ring", "at": _center(cam.pos), "color": "danger", "dur": 0.5})
			"gear":
				if e["pos"] is Vector2i:
					_fx({"kind": "throw", "from": player["pos"], "at": at, "dur": 0.3})
					_fx({"kind": "noise", "at": at, "delay": 0.3, "dur": 0.7})
			"incapacitated":
				var g = _guard_by_label(m, e["reporter"])
				if g == null:
					continue
				var a: Dictionary = guards[g.id]
				if e.get("cause", "") == "stunned":
					_fx({"kind": "bolt", "from": player["pos"], "at": a["pos"], "dur": 0.3})
					a["flicker"] = 0.35
				else:
					player["lunge"] = (a["pos"] - player["pos"]).normalized() * 0.3
					player["lunge_t"] = 0.2
					_fx({"kind": "impact", "at": a["pos"], "dur": 0.3})
				_fx({"kind": "dust", "at": a["pos"], "delay": FALL_TIME * 0.8, "dur": 0.35})
			"recover":
				var g = _guard_by_label(m, e["reporter"])
				if g != null:
					_fx({"kind": "dust", "at": guards[g.id]["pos"], "dur": 0.35})
			"capture":
				var g = _guard_by_label(m, e["reporter"])
				if g != null:
					guards[g.id]["lunge"] = (player["pos"] - guards[g.id]["pos"]).normalized() * 0.35
					guards[g.id]["lunge_t"] = 0.25
				_fx({"kind": "ring", "at": player["pos"], "color": "danger", "dur": 0.6})
				shake = 0.35
				vignette = {"color": "danger", "t": 0.0, "dur": 1.2}
			"intel":
				_fx({"kind": "collect", "at": _center(m.map.intel), "text": "+ INTEL", "dur": 1.0})
			"alert":
				if e["alert_to"] != null and e["alert_from"] != null and int(e["alert_to"]) > int(e["alert_from"]):
					vignette = {"color": "danger" if int(e["alert_to"]) >= MissionState.Alert.CONFIRMED else "suspicion", "t": 0.0, "dur": 0.9}


func _state_changes(m) -> void:
	var s: MissionState = m.state
	if s.files_acquired and not _files:
		_fx({"kind": "collect", "at": _center(m.map.terminal), "text": "+ FILES", "dur": 1.0})
	if s.mission_complete and not _complete:
		_fx({"kind": "beam", "at": _center(m.map.extraction), "dur": 1.2})
	_files = s.files_acquired
	_intel = s.intel_acquired
	_complete = s.mission_complete


func _fx(e: Dictionary) -> void:
	e["t"] = 0.0
	effects.append(e)


static func _center(p: Vector2i) -> Vector2:
	return Vector2(p) + Vector2(0.5, 0.5)


static func _guard(s: MissionState, id: int):
	for g in s.guards:
		if g.id == id:
			return g
	return null


static func _guard_by_label(m, label) -> Variant:
	for g in m.state.guards:
		if g.label() == str(label):
			return g
	return null
