extends "res://tests/test_case.gd"
## Terminal objective, extraction, victory lock and restart (acceptance criteria 8-14).

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")


## The greybox map without guards. These tests cover objectives, victory and restart; their
## scripted walks ignore guards, which since D-45 (immediate front-tile capture) would end them.
## Guarded determinism and undetected completion are covered by test_stealth_and_replay.gd.
func _unguarded(rules: GameRules = null) -> Mission:
	return Mission.new([], rules, [])


## Greybox walk to the terminal on the legacy 3 AP budget the scripted path was written for.
func _at_terminal_with_full_ap() -> Mission:
	var m := _unguarded(rules_with_ap(LEGACY_AP))
	walk_to(m, terminal_access_tile(m))
	cycle_turn(m)
	return m


func test_terminal_rejected_when_not_adjacent() -> void:
	var m := Mission.new()
	var before := m.state.to_dict()
	var result := m.interact_terminal()
	assert_eq(result.code, ActionResult.Code.NOT_ADJACENT, "rejected at spawn")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_terminal_rejected_when_diagonal() -> void:
	var m := _unguarded()
	walk_to(m, m.map.terminal + Vector2i(-1, -1))
	cycle_turn(m)
	var before := m.state.to_dict()
	assert_eq(m.interact_terminal().code, ActionResult.Code.NOT_ADJACENT, "diagonal is not adjacent")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_terminal_rejected_with_insufficient_ap() -> void:
	var m := _at_terminal_with_full_ap()
	# Spend 2 AP by stepping away and back, leaving 1 AP.
	var access := m.state.player_pos
	for dir in MissionMap.DIRECTIONS:
		if m.map.is_walkable(access + dir):
			m.move(dir)
			m.move(-dir)
			break
	assert_eq(m.state.player_pos, access, "back at access tile")
	assert_eq(m.state.ap, 1, "1 AP left")
	var before := m.state.to_dict()
	assert_eq(m.interact_terminal().code, ActionResult.Code.INSUFFICIENT_AP, "rejected with 1 AP")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_terminal_success_costs_exactly_two_ap() -> void:
	var m := _at_terminal_with_full_ap()
	assert_true(m.interact_terminal().ok, "terminal access succeeds")
	assert_true(m.state.files_acquired, "files acquired")
	assert_eq(m.state.ap, 1, "exactly 2 AP spent")


func test_repeated_terminal_interaction_has_no_effect() -> void:
	var m := _at_terminal_with_full_ap()
	m.interact_terminal()
	var before := m.state.to_dict()
	assert_eq(m.interact_terminal().code, ActionResult.Code.ALREADY_ACQUIRED, "second access rejected")
	assert_eq(m.state.to_dict(), before, "no AP spent, state unchanged")
	cycle_turn(m)
	assert_eq(m.interact_terminal().code, ActionResult.Code.ALREADY_ACQUIRED, "rejected next turn too")
	assert_eq(m.state.ap, 3, "no AP spent next turn")


func test_extraction_without_files_does_not_win() -> void:
	var m := Mission.new()
	assert_true(walk_to(m, m.map.extraction), "walked to extraction")
	assert_eq(m.state.player_pos, m.map.extraction, "standing on extraction")
	assert_true(not m.state.mission_complete, "mission not complete without files")
	assert_eq(m.state.phase, MissionState.Phase.PLAYER, "game continues")


func test_extraction_with_files_wins() -> void:
	var m := _at_terminal_with_full_ap()
	m.interact_terminal()
	assert_true(walk_to(m, m.map.extraction), "walked to extraction")
	assert_true(m.state.mission_complete, "mission complete")
	assert_eq(m.state.phase, MissionState.Phase.ENDED, "phase ended")


func test_actions_rejected_after_victory() -> void:
	var m := _at_terminal_with_full_ap()
	m.interact_terminal()
	walk_to(m, m.map.extraction)
	var before := m.state.to_dict()
	for dir in MissionMap.DIRECTIONS:
		assert_eq(m.move(dir).code, ActionResult.Code.MISSION_OVER, "move rejected after victory")
	assert_eq(m.interact_terminal().code, ActionResult.Code.MISSION_OVER, "terminal rejected after victory")
	assert_eq(m.end_turn().code, ActionResult.Code.MISSION_OVER, "end turn rejected after victory")
	assert_true(not m.run_enemy_phase().ok, "enemy phase rejected after victory")
	assert_eq(m.state.to_dict(), before, "state unchanged after victory")


func test_restart_restores_initial_state() -> void:
	var m := _unguarded(rules_with_ap(LEGACY_AP)) # same setup as the scripted victory below
	var initial := m.state.to_dict()
	m.move(Vector2i.RIGHT)
	cycle_turn(m)
	assert_true(m.state.to_dict() != initial, "state changed mid-mission")
	m.restart()
	assert_eq(m.state.to_dict(), initial, "restart restores state mid-mission")

	var won := _at_terminal_with_full_ap()
	won.interact_terminal()
	walk_to(won, won.map.extraction)
	assert_true(won.state.mission_complete, "precondition: mission won")
	won.restart()
	assert_eq(won.state.to_dict(), initial, "restart restores state after victory")
	assert_true(won.move(Vector2i.RIGHT).ok, "actions accepted again after restart")


func test_full_mission_is_deterministic() -> void:
	var results: Array[Dictionary] = []
	for run in 2:
		var m := _at_terminal_with_full_ap()
		m.interact_terminal()
		walk_to(m, m.map.extraction)
		results.append(m.state.to_dict())
	assert_true(results[0]["mission_complete"], "scripted run wins")
	assert_eq(results[1], results[0], "identical final state across runs")
