extends "res://tests/test_case.gd"
## Capture (replaces the earlier delayed pursuit capture): an active guard captures the player the moment
## the player stands on the tile directly in front of it, whatever its state, with no grace period.
## Evaluated after player steps, guard steps and turns, and state changes (recovery). Side, rear and
## diagonal contact never capture; incapacitated guards never capture.

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")

## Guard (4,3) facing left: front tile (3,3), sides (4,2) / (4,4), rear (5,3).
const GUARD_POS := Vector2i(4, 3)
const FRONT := Vector2i(3, 3)


func _guard_left(spawn: Vector2i, route: Array = []) -> Mission:
	return room_mission(spawn, [guard_spec(1, GUARD_POS, Vector2i.LEFT, route)])


func _assert_captured(m: Mission, result: ActionResult, what: String) -> void:
	assert_true(m.state.mission_failed and m.state.phase == MissionState.Phase.ENDED, "%s: mission failed" % what)
	assert_true(result.message.contains("Captured by G1"), "%s: reported (%s)" % [what, result.message])
	assert_eq(count_events(m, "capture"), 1, "%s: one capture event" % what)
	assert_eq(m.captor(), m.state.guards[0], "%s: captor recorded" % what)


func test_stepping_into_the_front_tile_captures_at_once() -> void:
	# (4,5) -> (4,4) side -> (3,4) seen on the cone edge -> (3,3) the front tile: captured on that step,
	# in the same turn as the detection (no reaction turn any more).
	var m := _guard_left(Vector2i(4, 5))
	m.move(Vector2i.UP, WALK)
	m.move(Vector2i.LEFT, WALK)
	assert_true(not m.state.mission_failed and m.state.guards[0].state == Guard.State.PURSUE, "setup: spotted, not captured")
	var result := m.move(Vector2i.UP, WALK)
	_assert_captured(m, result, "step into the front tile")
	assert_eq(m.state.player_pos, FRONT, "the step itself happened")


func test_capture_regardless_of_guard_state() -> void:
	for state in [Guard.State.PATROL, Guard.State.INVESTIGATE, Guard.State.SEARCH, Guard.State.PURSUE]:
		var m := _guard_left(Vector2i(3, 4)) # diagonal-front: seen, but not captured
		var g: Guard = m.state.guards[0]
		g.state = state
		g.target = Vector2i(1, 1)
		g.has_target = true
		var result := m.move(Vector2i.UP, WALK)
		assert_true(m.state.mission_failed and result.message.contains("Captured"), "captured by a %s guard" % Guard.STATE_NAMES[state])


func test_side_rear_and_diagonal_contact_never_capture() -> void:
	# Side and rear: unseen, and a stationary post never turns, so several turns pass safely.
	for spawn in [Vector2i(4, 2), Vector2i(4, 4), Vector2i(5, 3)]:
		var m := _guard_left(spawn)
		for i in 3:
			cycle_turn(m)
		assert_true(not m.state.mission_failed, "no capture from %s" % spawn)
	# Diagonal-front: seen (the guard reacts later), but contact alone does not capture.
	for spawn in [Vector2i(3, 2), Vector2i(3, 4)]:
		var m := _guard_left(spawn)
		assert_true(m.state.guards[0].sees_player and not m.state.mission_failed, "diagonal %s: seen, not captured" % spawn)
	# Approach along the side to the rear: stealth and takedowns stay possible.
	var m := _guard_left(Vector2i(5, 1))
	m.move(Vector2i.DOWN, WALK) # (5,2)
	m.move(Vector2i.DOWN, WALK) # (5,3): directly behind
	assert_true(not m.state.mission_failed and count_events(m, "spotted") == 0, "unseen behind the guard")
	assert_true(m.valid_targets(ActionSystem.Equipment.TAKEDOWN).has(GUARD_POS), "takedown from behind still possible")


func test_guard_turning_to_face_an_adjacent_player_captures() -> void:
	# The guard's post turns it to face down: the player beside it at (4,4) is captured in the enemy phase.
	var m := _guard_left(Vector2i(4, 4), [{"pos": GUARD_POS, "wait": 0, "look": [Vector2i.DOWN, Vector2i.LEFT]}])
	m.end_turn()
	var result := m.run_enemy_phase()
	_assert_captured(m, result, "guard turned")
	assert_eq(m.state.guards[0].facing, Vector2i.DOWN, "it faces the player")


func test_guard_stepping_up_to_the_player_captures() -> void:
	# Patrol toward (1,3) along row 3; the player waits on that row: the guard walks up and faces them.
	var m := _guard_left(Vector2i(2, 3), [Vector2i(1, 3), Vector2i(6, 3)])
	m.end_turn()
	var result := m.run_enemy_phase()
	_assert_captured(m, result, "guard walked up")
	assert_eq(m.state.guards[0].pos, FRONT, "adjacent, facing the player")


func test_recovering_guard_that_faces_the_player_captures() -> void:
	# Stun from the side, stand in the downed guard's front tile, wait for it to get up.
	var m := _guard_left(Vector2i(4, 1))
	assert_true(m.use_equipment(ActionSystem.Equipment.STUN, GUARD_POS).ok, "setup: stunned")
	m.move(Vector2i.LEFT, WALK) # (3,1)
	m.move(Vector2i.DOWN, WALK) # (3,2)
	var result: ActionResult
	for i in m.rules.stun_duration:
		if i == 1:
			m.move(Vector2i.DOWN, WALK) # (3,3): the downed guard's front tile
			assert_true(not m.state.mission_failed, "a downed guard cannot capture")
		m.end_turn()
		result = m.run_enemy_phase()
	_assert_captured(m, result, "guard recovered facing the player")


func test_capture_stops_the_enemy_phase() -> void:
	# G1 captures first (ID order); G2 must not act afterwards.
	var m := room_mission(Vector2i(4, 4), [
		guard_spec(1, GUARD_POS, Vector2i.LEFT, [{"pos": GUARD_POS, "look": [Vector2i.DOWN]}]),
		guard_spec(2, Vector2i(7, 4), Vector2i.UP, [Vector2i(7, 1), Vector2i(7, 4)]),
	])
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.state.mission_failed, "captured by G1")
	assert_eq(m.state.guards[1].pos, Vector2i(7, 4), "G2 did not move after the capture")


func test_capture_locks_gameplay_until_restart() -> void:
	var m := _guard_left(Vector2i(3, 4))
	m.move(Vector2i.UP, WALK)
	assert_true(m.state.mission_failed, "precondition: captured")
	var before := m.state.to_dict()
	assert_eq(m.move(Vector2i.LEFT, WALK).code, ActionResult.Code.MISSION_OVER, "walk rejected")
	assert_eq(m.move(Vector2i.LEFT, QUIET).code, ActionResult.Code.MISSION_OVER, "quiet rejected")
	assert_eq(m.sprint(Vector2i.LEFT, 1).code, ActionResult.Code.MISSION_OVER, "sprint rejected")
	assert_eq(m.end_turn().code, ActionResult.Code.MISSION_OVER, "end turn rejected")
	assert_true(not m.run_enemy_phase().ok, "enemy phase rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")
	m.restart()
	assert_true(not m.state.mission_failed and m.captor() == null, "restart clears the capture")
	assert_true(m.move(Vector2i.DOWN, WALK).ok, "actions accepted after restart")


func test_sprint_stops_at_the_front_tile() -> void:
	# (3,5) -> (3,4): spotted, the first sprint stops. Then a 2-tile sprint up column 3 enters the
	# front tile (3,3) first and ends there; (3,2) is never reached.
	var m := _guard_left(Vector2i(3, 5))
	m.sprint(Vector2i.UP, 1)
	assert_true(m.state.guards[0].sees_player and not m.state.mission_failed, "setup: seen, not captured")
	var result := m.sprint(Vector2i.UP, 2)
	assert_true(m.state.mission_failed and result.message.contains("Captured"), "captured mid-sprint")
	assert_eq(m.state.player_pos, FRONT, "stopped on the front tile")
