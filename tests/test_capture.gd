extends "res://tests/test_case.gd"
## Capture (D-05): pursuing guard, orthogonal adjacency and visibility at activation start, and a
## player reaction opportunity after new detection (acceptance criteria 12, 13, 14).

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")


## Guard (4,3) faces left. Player from (4,5): (4,4) unseen, (3,4) seen on the cone edge, (3,3)
## adjacent in front of the guard. Ends in the player phase of turn 1, adjacent and detected.
func _adjacent_after_new_detection() -> Mission:
	var m := room_mission(Vector2i(4, 5), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	m.move(Vector2i.UP, WALK)
	m.move(Vector2i.LEFT, WALK)
	m.move(Vector2i.UP, WALK)
	return m


func test_moving_adjacent_does_not_capture_immediately() -> void:
	var m := _adjacent_after_new_detection()
	var g: Guard = m.state.guards[0]
	assert_eq(m.state.player_pos, Vector2i(3, 3), "player adjacent to the guard")
	assert_eq(g.state, Guard.State.PURSUE, "guard pursuing")
	assert_eq(g.detection_turn, 1, "detected this turn")
	assert_eq(m.state.phase, MissionState.Phase.PLAYER, "still the player's phase")
	m.end_turn()
	m.run_enemy_phase()
	assert_true(not m.state.mission_failed, "no capture in the enemy phase right after detection")
	assert_eq(m.state.turn, 2, "player receives another turn")


func test_capture_after_reaction_opportunity() -> void:
	var m := _adjacent_after_new_detection()
	m.end_turn()
	m.run_enemy_phase() # turn 1 enemy phase: no capture
	m.end_turn() # player stays adjacent and visible
	var result := m.run_enemy_phase()
	assert_true(m.state.mission_failed, "captured")
	assert_eq(m.state.phase, MissionState.Phase.ENDED, "mission ended")
	assert_true(result.message.contains("Captured"), "capture reported")
	assert_eq(count_events(m, "capture"), 1, "capture event logged")


func test_escaping_adjacency_during_opportunity_prevents_capture() -> void:
	var m := _adjacent_after_new_detection()
	m.end_turn()
	m.run_enemy_phase()
	m.move(Vector2i.LEFT, WALK) # (2,3): visible but no longer adjacent
	m.end_turn()
	m.run_enemy_phase()
	assert_true(not m.state.mission_failed, "not adjacent at activation start: no capture")
	assert_true(MissionMap.is_orthogonally_adjacent(m.state.guards[0].pos, m.state.player_pos), "guard closed in instead")


func test_capture_requires_visibility() -> void:
	# Pursuing guard (stale knowledge) with the player adjacent but behind it.
	var m := room_mission(Vector2i(5, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	g.state = Guard.State.PURSUE
	g.target = Vector2i(2, 3)
	g.has_target = true
	g.detection_turn = 0
	m.end_turn()
	m.run_enemy_phase()
	assert_true(not m.state.mission_failed, "adjacent but not visible: no capture")


func test_capture_requires_orthogonal_adjacency() -> void:
	# Player diagonal-front of a pursuing guard: visible, but not orthogonally adjacent.
	var m := room_mission(Vector2i(3, 2), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_true(g.sees_player, "visible diagonally")
	g.detection_turn = 0 # reaction opportunity already granted
	m.end_turn()
	m.run_enemy_phase()
	assert_true(not m.state.mission_failed, "diagonal: no capture")


func test_capture_locks_gameplay_until_restart() -> void:
	var m := _adjacent_after_new_detection()
	m.end_turn()
	m.run_enemy_phase()
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.state.mission_failed, "precondition: captured")
	var before := m.state.to_dict()
	assert_eq(m.move(Vector2i.LEFT, WALK).code, ActionResult.Code.MISSION_OVER, "walk rejected")
	assert_eq(m.move(Vector2i.LEFT, QUIET).code, ActionResult.Code.MISSION_OVER, "quiet rejected")
	assert_eq(m.sprint(Vector2i.LEFT, 1).code, ActionResult.Code.MISSION_OVER, "sprint rejected")
	assert_eq(m.end_turn().code, ActionResult.Code.MISSION_OVER, "end turn rejected")
	assert_true(not m.run_enemy_phase().ok, "enemy phase rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")
	m.restart()
	assert_true(not m.state.mission_failed, "restart clears failure")
	assert_true(m.move(Vector2i.UP, WALK).ok, "actions accepted after restart")
