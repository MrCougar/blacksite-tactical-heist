extends "res://tests/test_case.gd"
## Undetected completion, determinism and full restart (acceptance criteria 15, 16, 17).

const StealthRoute = preload("res://tests/stealth_route.gd")


## Walks toward G1 until spotted, then waits until captured. Returns true if captured.
func provoke_capture(m: Mission) -> bool:
	for turn in 40:
		if m.state.mission_failed:
			return true
		var pursued := false
		for g in m.state.guards:
			pursued = pursued or g.state == Guard.State.PURSUE
		if not pursued:
			var goal: Vector2i = m.state.guards[0].pos
			while m.state.ap >= m.rules.walk_cost:
				var path := find_path(m.map, m.state.player_pos, goal)
				if path.size() <= 1 or not m.move(path[0] - m.state.player_pos, WALK).ok:
					break
				if count_events(m, "spotted") > 0:
					break
		m.end_turn()
		m.run_enemy_phase()
	return m.state.mission_failed


func test_mission_completable_without_detection() -> void:
	var m := Mission.new()
	assert_eq(StealthRoute.play(m), -1, "every route command accepted")
	assert_true(m.state.mission_complete, "mission complete")
	assert_true(m.state.files_acquired, "files acquired")
	assert_eq(count_events(m, "spotted"), 0, "never detected")
	assert_eq(count_events(m, "capture"), 0, "never captured")


func test_identical_sequences_produce_identical_outcomes() -> void:
	var a := Mission.new()
	var b := Mission.new()
	StealthRoute.play(a)
	StealthRoute.play(b)
	assert_eq(a.state.to_dict(), b.state.to_dict(), "stealth route: identical final state including events")
	var c := Mission.new()
	var d := Mission.new()
	assert_true(provoke_capture(c), "capture sequence ends in capture")
	provoke_capture(d)
	assert_eq(c.state.to_dict(), d.state.to_dict(), "capture sequence: identical final state including events")


func test_restart_restores_every_system() -> void:
	var fresh := Mission.new().state.to_dict()
	var m := Mission.new()
	StealthRoute.play(m, 18) # mid-route, files acquired, guards moved
	assert_true(m.state.files_acquired, "precondition: mid-mission progress")
	m.restart()
	assert_eq(m.state.to_dict(), fresh, "restart mid-mission restores player, guards, events and counters")

	assert_true(provoke_capture(m), "precondition: captured")
	assert_true(count_events(m, "spotted") > 0, "precondition: detections and reports happened")
	m.restart()
	assert_eq(m.state.to_dict(), fresh, "restart after capture restores the initial state")
	assert_eq(StealthRoute.play(m), -1, "route replays after restart")
	assert_true(m.state.mission_complete, "and completes")
