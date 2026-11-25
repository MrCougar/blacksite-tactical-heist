extends "res://tests/test_case.gd"
## Turn flow, AP replenishment and phase gating (acceptance criteria 6-7).

const MissionState = preload("res://core/mission_state.gd")


func test_end_turn_enters_enemy_phase_then_replenishes() -> void:
	var m := Mission.new()
	m.move(Vector2i.RIGHT)
	assert_true(m.end_turn().ok, "end turn accepted")
	assert_eq(m.state.phase, MissionState.Phase.ENEMY, "enemy phase after end turn")
	assert_eq(m.state.ap, 0, "unused AP discarded on end turn")
	assert_eq(m.state.turn, 1, "turn counter unchanged until enemy phase resolves")
	assert_true(m.run_enemy_phase().ok, "enemy phase resolves")
	assert_eq(m.state.phase, MissionState.Phase.PLAYER, "back to player phase")
	assert_eq(m.state.ap, 3, "AP replenished")
	assert_eq(m.state.turn, 2, "turn counter incremented once")


func test_unused_ap_does_not_carry_over() -> void:
	var m := Mission.new()
	cycle_turn(m) # ended with 3 unused AP
	assert_eq(m.state.ap, 3, "AP capped at per-turn amount, not 6")
	m.move(Vector2i.RIGHT)
	cycle_turn(m) # ended with 2 unused AP
	assert_eq(m.state.ap, 3, "AP reset to 3, not 5")
	assert_eq(m.state.turn, 3, "turn counter after two cycles")


func test_end_turn_allowed_at_zero_ap() -> void:
	var m := Mission.new()
	m.move(Vector2i.RIGHT)
	m.move(Vector2i.RIGHT)
	m.move(Vector2i.RIGHT)
	assert_eq(m.state.ap, 0, "AP spent")
	assert_true(m.end_turn().ok, "end turn at 0 AP accepted")


func test_actions_rejected_during_enemy_phase() -> void:
	var m := Mission.new()
	m.end_turn()
	var before := m.state.to_dict()
	assert_true(not m.move(Vector2i.RIGHT).ok, "move rejected in enemy phase")
	assert_true(not m.interact_terminal().ok, "terminal rejected in enemy phase")
	assert_true(not m.end_turn().ok, "double end turn rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_enemy_phase_cannot_run_during_player_phase() -> void:
	var m := Mission.new()
	var before := m.state.to_dict()
	assert_true(not m.run_enemy_phase().ok, "enemy phase rejected during player phase")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_configured_ap_per_turn_is_used() -> void:
	var rules := preload("res://core/game_rules.gd").new()
	rules.ap_per_turn = 5
	var m := Mission.new([], rules)
	assert_eq(m.state.ap, 5, "starting AP from configuration")
	cycle_turn(m)
	assert_eq(m.state.ap, 5, "replenished AP from configuration")
