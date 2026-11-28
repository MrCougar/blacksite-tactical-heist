extends RefCounted
## Validates and applies player actions (GDD §5). Validation completes before any mutation,
## so a rejected action never changes position, AP or objectives. After every completed movement
## step: noise, detection and win evaluation (GDD §5.3).

const ActionResult = preload("res://core/action_result.gd")
const GameRules = preload("res://core/game_rules.gd")
const Guard = preload("res://core/guard.gd")
const GuardSystem = preload("res://core/guard_system.gd")
const MissionMap = preload("res://core/mission_map.gd")
const MissionRules = preload("res://core/mission_rules.gd")
const MissionState = preload("res://core/mission_state.gd")
const Perception = preload("res://core/perception.gd")
const TurnManager = preload("res://core/turn_manager.gd")

enum MoveMode { WALK, QUIET }
enum Equipment { DECOY, STUN, TAKEDOWN }

var _map: MissionMap
var _state: MissionState
var _rules: GameRules
var _turns: TurnManager
var _mission_rules: MissionRules
var _guards: GuardSystem


func _init(map: MissionMap, state: MissionState, rules: GameRules, turns: TurnManager, mission_rules: MissionRules, guards: GuardSystem) -> void:
	_map = map
	_state = state
	_rules = rules
	_turns = turns
	_mission_rules = mission_rules
	_guards = guards


## Walk (1 AP, normal noise) or quiet move (2 AP, no noise): one orthogonal tile.
func move(direction: Vector2i, mode: MoveMode = MoveMode.WALK) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not MissionMap.DIRECTIONS.has(direction):
		return ActionResult.new(false, ActionResult.Code.INVALID_DIRECTION, "Movement is four-directional only.")
	var cost := _rules.quiet_cost if mode == MoveMode.QUIET else _rules.walk_cost
	rejection = _turns.check_ap(cost)
	if rejection:
		return rejection
	rejection = _check_step(_state.player_pos + direction)
	if rejection:
		return rejection

	_turns.spend_ap(cost)
	var detected := _complete_step(_state.player_pos + direction, _rules.noise_quiet if mode == MoveMode.QUIET else _rules.noise_walk)
	return _step_result(detected, "Moved quietly." if mode == MoveMode.QUIET else "Moved.")


## Sprint (D-23): `tiles` (1..sprint_max_tiles) consecutive tiles in one direction for a flat AP
## cost. The whole path is validated before AP is charged; each completed step emits noise and
## checks detection, and the sprint stops on a new detection without refunding AP.
func sprint(direction: Vector2i, tiles: int) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not MissionMap.DIRECTIONS.has(direction):
		return ActionResult.new(false, ActionResult.Code.INVALID_DIRECTION, "Movement is four-directional only.")
	if tiles < 1 or tiles > _rules.sprint_max_tiles:
		return ActionResult.new(false, ActionResult.Code.INVALID_DISTANCE, "Sprint distance must be 1 to %d tiles." % _rules.sprint_max_tiles)
	rejection = _turns.check_ap(_rules.sprint_cost)
	if rejection:
		return rejection
	for i in range(1, tiles + 1):
		rejection = _check_step(_state.player_pos + direction * i)
		if rejection:
			rejection.message = "Sprint path blocked at tile %d: %s" % [i, rejection.message]
			return rejection

	_turns.spend_ap(_rules.sprint_cost)
	for i in tiles:
		var detected := _complete_step(_state.player_pos + direction, _rules.noise_sprint)
		if _state.phase == MissionState.Phase.ENDED:
			break # extraction or capture
		if detected:
			return _step_result(true, "Sprint stopped after %d of %d tiles: you were spotted." % [i + 1, tiles])
	return _step_result(false, "Sprinted %d tiles (noisy)." % tiles)


## Requires orthogonal adjacency and explicit initiation (D-22). The objective is acquired once.
func interact_terminal() -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if _state.files_acquired:
		return ActionResult.new(false, ActionResult.Code.ALREADY_ACQUIRED, "Research files already acquired. Head to extraction.")
	if not _mission_rules.can_reach_terminal():
		return ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "Stand directly next to the terminal (no diagonals) to access it.")
	rejection = _turns.check_ap(_rules.terminal_cost)
	if rejection:
		return rejection

	_turns.spend_ap(_rules.terminal_cost)
	_mission_rules.acquire_files()
	_guards.emit_noise(_state.player_pos, _rules.noise_terminal)
	_guards.update_perception()
	if _mission_rules.evaluate():
		return ActionResult.new(true, ActionResult.Code.OK, "Research files acquired. Mission complete.")
	return ActionResult.new(true, ActionResult.Code.OK, "Research files acquired. Reach the extraction point.")


## Optional security intelligence (D-38): explicit, orthogonally adjacent, 2 AP, once per mission.
func interact_intel() -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not _map.has_intel:
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "There is no intelligence to collect here.")
	if _state.intel_acquired:
		return ActionResult.new(false, ActionResult.Code.ALREADY_ACQUIRED, "Security intelligence already collected.")
	if not _mission_rules.can_reach_intel():
		return ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "Stand directly next to the intelligence cabinet (no diagonals).")
	rejection = _turns.check_ap(_rules.intel_cost)
	if rejection:
		return rejection
	_turns.spend_ap(_rules.intel_cost)
	_state.intel_acquired = true
	_guards.log_event("intel", "Security intelligence collected (optional objective).", {"type": "intel", "pos": _map.intel})
	_guards.emit_noise(_state.player_pos, _rules.intel_noise)
	_guards.update_perception()
	return ActionResult.new(true, ActionResult.Code.OK, "Security intelligence collected (optional).")


# --- Equipment and abilities (D-06, D-07, D-32) --------------------------------------------

## Null if `item` can be used now (phase, charges, AP), otherwise the rejection.
func check_equipment_available(item: Equipment) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	match item:
		Equipment.DECOY:
			if _state.decoy_charges <= 0:
				return ActionResult.new(false, ActionResult.Code.NO_CHARGES, "No decoys left.")
			return _turns.check_ap(_rules.decoy_cost)
		Equipment.STUN:
			if _state.stun_charges <= 0:
				return ActionResult.new(false, ActionResult.Code.NO_CHARGES, "No stun charges left.")
			return _turns.check_ap(_rules.stun_cost)
	return _turns.check_ap(_rules.takedown_cost)


## Null if using `item` on `target` is fully legal now, otherwise the rejection. Changes nothing.
func validate_equipment(item: Equipment, target: Vector2i) -> ActionResult:
	var rejection := check_equipment_available(item)
	if rejection:
		return rejection
	match item:
		Equipment.DECOY:
			return _check_decoy_target(target)
		Equipment.STUN:
			return _check_stun_target(target)
	return _check_takedown_target(target)


## Every tile `item` could legally target right now, nearest first (ties by row, then column).
func valid_targets(item: Equipment) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	if check_equipment_available(item) != null:
		return tiles
	for y in _map.height:
		for x in _map.width:
			var tile := Vector2i(x, y)
			if validate_equipment(item, tile) == null:
				tiles.append(tile)
	var origin := _state.player_pos
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := _manhattan(origin, a)
		var db := _manhattan(origin, b)
		if da != db:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x)
	return tiles


## Applies equipment only after complete validation.
func use_equipment(item: Equipment, target: Vector2i) -> ActionResult:
	var rejection := validate_equipment(item, target)
	if rejection:
		return rejection
	match item:
		Equipment.DECOY:
			_turns.spend_ap(_rules.decoy_cost)
			_state.decoy_charges -= 1
			# Player-only event (not authorized); the position drives presentation effects (M5B).
			_guards.log_event("gear", "Decoy thrown to %s." % _fmt(target), {"pos": target})
			_guards.emit_noise(target, _rules.decoy_noise)
			_guards.update_perception()
			return ActionResult.new(true, ActionResult.Code.OK, "Decoy deployed at %s (%d left)." % [_fmt(target), _state.decoy_charges])
		Equipment.STUN:
			var g := _guards.guard_at(target)
			_turns.spend_ap(_rules.stun_cost)
			_state.stun_charges -= 1
			_guards.incapacitate(g, _rules.stun_duration, "stunned")
			_guards.emit_noise(target, _rules.stun_noise)
			_guards.update_perception()
			return ActionResult.new(true, ActionResult.Code.OK, "%s stunned (%d stun charges left)." % [g.label(), _state.stun_charges])
	var guard := _guards.guard_at(target)
	_turns.spend_ap(_rules.takedown_cost)
	_guards.incapacitate(guard, _rules.takedown_duration, "taken down")
	_guards.emit_noise(target, _rules.takedown_noise)
	_guards.update_perception()
	return ActionResult.new(true, ActionResult.Code.OK, "%s taken down silently." % guard.label())


func _check_decoy_target(target: Vector2i) -> ActionResult:
	var distance := _manhattan(_state.player_pos, target)
	if distance < 1 or distance > _rules.decoy_range:
		return ActionResult.new(false, ActionResult.Code.OUT_OF_RANGE, "Decoy range is 1-%d tiles (grid distance)." % _rules.decoy_range)
	if not _map.is_walkable(target):
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "A decoy needs an empty floor tile.")
	if _guards.guard_at(target) != null:
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "That tile is occupied by a guard.")
	if not Perception.line_clear(_map, _state.player_pos, target):
		return ActionResult.new(false, ActionResult.Code.NO_LINE_OF_SIGHT, "No line of sight to that tile.")
	return null


func _check_stun_target(target: Vector2i) -> ActionResult:
	var distance := _manhattan(_state.player_pos, target)
	if distance < 1 or distance > _rules.stun_range:
		return ActionResult.new(false, ActionResult.Code.OUT_OF_RANGE, "Stun range is 1-%d tiles (grid distance)." % _rules.stun_range)
	var g := _guards.guard_at(target)
	if g == null:
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "No guard on that tile.")
	if g.state == Guard.State.INCAPACITATED:
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "%s is already incapacitated." % g.label())
	if not Perception.line_clear(_map, _state.player_pos, target):
		return ActionResult.new(false, ActionResult.Code.NO_LINE_OF_SIGHT, "No line of sight to %s." % g.label())
	return null


## Takedown (D-06, revised in M3A.1): the player stands directly behind the guard (the tile
## opposite its facing) and outside its current vision cone; the guard is in Patrol, Investigate
## or Search. Pursuing and incapacitated guards are ineligible. Earlier awareness does not matter.
func _check_takedown_target(target: Vector2i) -> ActionResult:
	var g := _guards.guard_at(target)
	if g == null:
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "No guard on that tile.")
	if g.state == Guard.State.INCAPACITATED:
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "%s is already incapacitated." % g.label())
	if _state.player_pos != g.pos - g.facing:
		return ActionResult.new(false, ActionResult.Code.NOT_ELIGIBLE, "Takedown requires standing directly behind %s." % g.label())
	if g.state == Guard.State.PURSUE:
		return ActionResult.new(false, ActionResult.Code.NOT_ELIGIBLE, "%s is pursuing you and cannot be taken down." % g.label())
	# Same vision rule as detection, evaluated now (not a cached flag).
	if Perception.can_see(_map, g.pos, g.facing, _state.player_pos, _rules.vision_range, _rules.vision_fov_degrees):
		return ActionResult.new(false, ActionResult.Code.NOT_ELIGIBLE, "%s can see you: stay outside its vision cone." % g.label())
	return null


# --- Doors (M3B, D-10) ------------------------------------------------------------------------

## Null if the player may open/close the door at `target` now, otherwise the rejection.
func validate_door(target: Vector2i) -> ActionResult:
	var rejection := _turns.check_player_phase()
	if rejection:
		return rejection
	if not _map.is_door(target):
		return ActionResult.new(false, ActionResult.Code.INVALID_TARGET, "There is no door there.")
	if not MissionMap.is_orthogonally_adjacent(_state.player_pos, target):
		return ActionResult.new(false, ActionResult.Code.NOT_ADJACENT, "Stand directly next to the door (no diagonals).")
	if _map.door_state(target) == MissionMap.DoorState.LOCKED:
		return ActionResult.new(false, ActionResult.Code.LOCKED, "This door is locked and cannot be opened.")
	rejection = _turns.check_ap(_rules.door_cost)
	if rejection:
		return rejection
	if _map.door_state(target) == MissionMap.DoorState.OPEN and _guards.guard_at(target) != null:
		return ActionResult.new(false, ActionResult.Code.OCCUPIED, "The doorway is occupied; it cannot be closed.")
	return null


## Adjacent doors the player can open or close right now.
func door_targets() -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	for dir in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var tile: Vector2i = _state.player_pos + dir
		if validate_door(tile) == null:
			targets.append(tile)
	return targets


## Opens a closed door or closes an open one: 1 AP, noise radius 2 at the player's tile.
## The door changes first, so closing it also stops its own noise from passing through.
func interact_door(target: Vector2i) -> ActionResult:
	var rejection := validate_door(target)
	if rejection:
		return rejection
	_turns.spend_ap(_rules.door_cost)
	var opening := _map.door_state(target) == MissionMap.DoorState.CLOSED
	_map.doors[target] = MissionMap.DoorState.OPEN if opening else MissionMap.DoorState.CLOSED
	var verb := "opened" if opening else "closed"
	# The facility knows a door changed (door sensor), not who changed it.
	_guards.log_event("door", "You %s the door at %s." % [verb, _fmt(target)],
			{"type": "door", "reporter": "door sensor", "pos": target, "authorized": true})
	_guards.emit_noise(_state.player_pos, _rules.door_noise)
	_guards.update_perception()
	_mission_rules.evaluate()
	return ActionResult.new(true, ActionResult.Code.OK, "Door %s (%s)." % [verb, _fmt(target)])


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func _fmt(pos: Vector2i) -> String:
	return "(%d, %d)" % [pos.x, pos.y]


func _check_step(target: Vector2i) -> ActionResult:
	if not _map.in_bounds(target):
		return ActionResult.new(false, ActionResult.Code.OUT_OF_BOUNDS, "Cannot leave the facility grid.")
	if not _map.is_walkable(target):
		var what := "The terminal" if _map.tile_at(target) == MissionMap.Tile.TERMINAL else "A wall"
		return ActionResult.new(false, ActionResult.Code.BLOCKED, "%s blocks that way." % what)
	# Stunned or knocked-out guards can be stepped over (no extra cost); active guards block.
	if _guards.active_guard_at(target) != null:
		return ActionResult.new(false, ActionResult.Code.BLOCKED, "A guard blocks that way.")
	return null


## Moves one tile, then noise, detection and win evaluation. Returns true on a new detection.
func _complete_step(target: Vector2i, noise_radius: int) -> bool:
	_state.player_pos = target
	_guards.emit_noise(target, noise_radius)
	var detected := _guards.update_perception()
	_mission_rules.evaluate()
	return detected


func _step_result(detected: bool, message: String) -> ActionResult:
	if _state.mission_failed and _guards.captor != null:
		return ActionResult.new(true, ActionResult.Code.OK, "Captured by %s. Mission failed." % _guards.captor.label())
	if _state.mission_complete:
		return ActionResult.new(true, ActionResult.Code.OK, "Extraction reached with the research files. Mission complete.")
	if _state.player_pos == _map.extraction:
		message = "Extraction point reached, but the research files are still missing."
	elif detected and not message.begins_with("Sprint stopped"):
		message += " You were spotted!"
	return ActionResult.new(true, ActionResult.Code.OK, message)
