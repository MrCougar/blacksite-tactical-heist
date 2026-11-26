extends RefCounted
## Facility security (M3B): cameras (D-09), discovery of incapacitated guards (D-11) and the
## facility alert level (D-08). Deterministic.
##
## Ownership: GuardSystem calls into this system; this system never references GuardSystem (no
## reference cycle). Observations that guards should act on are *returned* as reports and
## broadcast by GuardSystem.
##
## Information hiding: cameras read the player's position only through the shared vision rule,
## so a report is always an *observed* location. Discovery reports carry the incapacitated
## guard's tile, never the player's. Alert changes alter budgets only, never guard knowledge.

const Camera = preload("res://core/camera.gd")
const GameRules = preload("res://core/game_rules.gd")
const Guard = preload("res://core/guard.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionState = preload("res://core/mission_state.gd")
const Perception = preload("res://core/perception.gd")

var _map: MissionMap
var _state: MissionState
var _rules: GameRules
## Whether any guard was investigating or searching when the current enemy phase began.
var _active_at_phase_start: bool = false


func _init(map: MissionMap, state: MissionState, rules: GameRules) -> void:
	_map = map
	_state = state
	_rules = rules


## Creates cameras from level specs {id, pos, facing, range?, fov?, sequence?}. A `sequence` of 2-3
## cardinal facings makes the camera rotate (D-36); it starts on the first entry. Returns an error or "" on success.
func spawn_cameras(specs: Array) -> String:
	_state.cameras.clear()
	for spec in specs:
		var cam := Camera.new()
		cam.id = spec["id"]
		cam.pos = spec["pos"]
		cam.facing = spec["facing"]
		cam.vision_range = spec.get("range", _rules.camera_range)
		cam.fov_degrees = spec.get("fov", _rules.camera_fov_degrees)
		for d in spec.get("sequence", []):
			cam.sequence.append(d)
		if not cam.sequence.is_empty():
			if cam.sequence.size() < 2 or cam.sequence.size() > 3:
				return "Camera %s sequence must have 2 or 3 facings." % cam.label()
			for d in cam.sequence:
				if not MissionMap.DIRECTIONS.has(d):
					return "Camera %s sequence has a non-cardinal facing." % cam.label()
			cam.facing = cam.sequence[0]
		if not _map.in_bounds(cam.pos) or not MissionMap.DIRECTIONS.has(cam.facing):
			return "Camera %s has an invalid position or facing." % cam.label()
		_state.cameras.append(cam)
	_state.cameras.sort_custom(func(a: Camera, b: Camera) -> bool: return a.id < b.id)
	return ""


## Coverage overlay: the same rule as camera detection.
func camera_tiles(cam: Camera) -> Array[Vector2i]:
	return Perception.visible_tiles(_map, cam.pos, cam.facing, cam.vision_range, cam.fov_degrees)


## Coverage after the camera's next rotation (D-36 preview); same as camera_tiles when stationary.
func camera_next_tiles(cam: Camera) -> Array[Vector2i]:
	return Perception.visible_tiles(_map, cam.pos, cam.next_facing(), cam.vision_range, cam.fov_degrees)


func camera_sees(cam: Camera, target: Vector2i) -> bool:
	return Perception.can_see(_map, cam.pos, cam.facing, target, cam.vision_range, cam.fov_degrees)


# --- Cameras (D-09) ---------------------------------------------------------------------------

## Evaluates every camera. Returns new observations to broadcast: [{camera, pos}].
## An unchanged observation (same tile, still in view) is not reported again.
func evaluate_cameras() -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	for cam in _state.cameras:
		if not camera_sees(cam, _state.player_pos):
			cam.sees_player = false
			continue
		var observed := _state.player_pos # observed, so known to the facility
		var is_new := not cam.sees_player or not cam.has_report or cam.last_report != observed
		cam.sees_player = true
		if not is_new:
			continue
		cam.last_report = observed
		cam.has_report = true
		_state.log_event("camera", "%s spotted you at %s." % [cam.label(), _fmt(observed)],
				{"type": "camera_sighting", "reporter": cam.label(), "pos": observed, "authorized": true})
		escalate(MissionState.Alert.CONFIRMED, "%s spotted an intruder at %s" % [cam.label(), _fmt(observed)], cam.label(), observed)
		reports.append({"camera": cam, "pos": observed})
	return reports


## Advances every rotating camera one step (end of the enemy phase, D-36). Returns true if any
## camera rotated; the caller re-evaluates perception immediately.
func rotate_cameras() -> bool:
	var rotated := false
	for cam in _state.cameras:
		if cam.is_rotating():
			cam.rotate()
			rotated = true
	return rotated


# --- Discovery of incapacitated guards (D-11) ---------------------------------------------------

## Active guards and cameras that can see an undiscovered incapacitated guard discover it.
## One incident per incapacitation episode. Returns [{reporter, guard, pos}].
func evaluate_discovery() -> Array[Dictionary]:
	var incidents: Array[Dictionary] = []
	for ko in _state.guards:
		if ko.state != Guard.State.INCAPACITATED or ko.ko_discovered:
			continue
		var reporter := ""
		for g in _state.guards:
			if g != ko and g.state != Guard.State.INCAPACITATED \
					and Perception.can_see(_map, g.pos, g.facing, ko.pos, _rules.vision_range, _rules.vision_fov_degrees):
				reporter = g.label()
				break
		if reporter.is_empty():
			for cam in _state.cameras:
				if camera_sees(cam, ko.pos):
					reporter = cam.label()
					break
		if reporter.is_empty():
			continue
		ko.ko_discovered = true
		_state.log_event("discovery", "%s found %s incapacitated at %s." % [reporter, ko.label(), _fmt(ko.pos)],
				{"type": "discovery", "reporter": reporter, "pos": ko.pos, "authorized": true})
		escalate(MissionState.Alert.CONFIRMED, "%s found %s incapacitated" % [reporter, ko.label()], reporter, ko.pos)
		incidents.append({"reporter": reporter, "guard": ko, "pos": ko.pos})
	return incidents


# --- Facility alert (D-08) ----------------------------------------------------------------------

## Raises the alert to `level` if higher. Any qualifying incident also resets Suspicious decay.
func escalate(level: MissionState.Alert, reason: String, reporter: String = "", pos: Variant = null) -> void:
	_state.alert_incident_pending = true
	_state.alert_quiet_phases = 0
	if level <= _state.alert_level:
		return
	var from := _state.alert_level
	_state.alert_level = level
	_state.alert_reason = reason
	_state.log_event("alert", "Facility alert: %s (%s)." % [MissionState.ALERT_NAMES[level], reason],
			{"type": "alert_change", "reporter": reporter, "pos": pos, "alert_from": from, "alert_to": level, "authorized": true})


## A guard responded to a noise disturbance: Suspicious.
func on_noise_response(reporter: String, pos: Vector2i) -> void:
	escalate(MissionState.Alert.SUSPICIOUS, "%s heard a disturbance at %s" % [reporter, _fmt(pos)], reporter, pos)


## A guard newly saw the player: Confirmed Intrusion.
func on_guard_sighting(reporter: String, pos: Vector2i) -> void:
	escalate(MissionState.Alert.CONFIRMED, "%s spotted an intruder at %s" % [reporter, _fmt(pos)], reporter, pos)


## Called at the start of every enemy phase, before any guard activates.
func begin_enemy_phase() -> void:
	_active_at_phase_start = _any_guard_active()


## Called once at the end of every enemy phase. Suspicious returns to Normal after
## `alert_decay_phases` consecutive uneventful phases: no qualifying incident since the previous
## evaluation, and no guard investigating or searching at the start or the end of the phase.
func end_enemy_phase() -> void:
	var incident := _state.alert_incident_pending
	_state.alert_incident_pending = false
	if _state.alert_level != MissionState.Alert.SUSPICIOUS:
		return
	if incident or _active_at_phase_start or _any_guard_active():
		_state.alert_quiet_phases = 0
		return
	_state.alert_quiet_phases += 1
	if _state.alert_quiet_phases < _rules.alert_decay_phases:
		return
	_state.alert_level = MissionState.Alert.NORMAL
	_state.alert_reason = ""
	_state.alert_quiet_phases = 0
	_state.log_event("alert", "Facility alert: NORMAL (no further incidents).",
			{"type": "alert_change", "reporter": "facility", "alert_from": MissionState.Alert.SUSPICIOUS,
			"alert_to": MissionState.Alert.NORMAL, "authorized": true})


func _any_guard_active() -> bool:
	for g in _state.guards:
		if g.state == Guard.State.INVESTIGATE or g.state == Guard.State.SEARCH:
			return true
	return false


## Look-around budget for the current alert level (applies to Search and, per D-26, Investigate).
func search_budget() -> int:
	return _rules.search_budget_confirmed if _state.alert_level == MissionState.Alert.CONFIRMED else _rules.search_budget


static func _fmt(pos: Vector2i) -> String:
	return "(%d, %d)" % [pos.x, pos.y]
