extends "res://tests/test_case.gd"
## Patrol variety (D-37) and the patrol forecast behind the preview (D-29): waypoint waits, look
## stops, loop vs. back-and-forth routes, determinism, and forecast = actual scheduled behaviour.

const ResearchFacility = preload("res://levels/research_facility.gd")

## The player is walled into the top-left corner, so guards patrol rows 3-4 undisturbed.
const PEN: Array[String] = [
	"#########",
	"#S#.....#",
	"###.....#",
	"#.......#",
	"#.......#",
	"#T.....E#",
	"#########",
]


func _pen(guards: Array) -> Mission:
	return Mission.new(PEN, null, guards)


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


## Runs `n` enemy phases; returns the guard's [pos, facing] after each.
func _trace(m: Mission, n: int, index: int = 0) -> Array:
	var out := []
	for i in n:
		_phase(m)
		var g = m.state.guards[index]
		out.append([g.pos, g.facing])
	return out


func test_waypoint_wait_pauses_the_guard() -> void:
	var m := _pen([guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, [{"pos": Vector2i(1, 3), "wait": 2}, Vector2i(4, 3)])])
	assert_eq(m.load_error, "", "loads")
	var positions := []
	for step in _trace(m, 5):
		positions.append(step[0])
	assert_eq(positions, [Vector2i(1, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)], "two waiting activations, then moves on")
	assert_eq(m.state.guards[0].dwell, 0, "dwell reset after leaving")


func test_look_stop_turns_through_facings() -> void:
	var m := _pen([guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, [{"pos": Vector2i(1, 3), "look": [Vector2i.DOWN, Vector2i.RIGHT]}, Vector2i(4, 3)])])
	var trace := _trace(m, 3)
	assert_eq(trace[0], [Vector2i(1, 3), Vector2i.DOWN], "first look")
	assert_eq(trace[1], [Vector2i(1, 3), Vector2i.RIGHT], "second look")
	assert_eq(trace[2], [Vector2i(2, 3), Vector2i.RIGHT], "then continues the route")


func test_wait_longer_than_looks_extends_the_stop() -> void:
	var m := _pen([guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, [{"pos": Vector2i(1, 3), "wait": 3, "look": [Vector2i.DOWN]}, Vector2i(4, 3)])])
	var trace := _trace(m, 4)
	assert_eq([trace[0], trace[1], trace[2]], [[Vector2i(1, 3), Vector2i.DOWN], [Vector2i(1, 3), Vector2i.DOWN], [Vector2i(1, 3), Vector2i.DOWN]], "look, then keeps waiting")
	assert_eq(trace[3][0], Vector2i(2, 3), "dwell lasts max(wait, looks)")


func test_pingpong_reverses_and_loop_wraps() -> void:
	var route := [Vector2i(1, 3), Vector2i(3, 3), Vector2i(5, 3)]
	var spec_pp := guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, route)
	spec_pp["pingpong"] = true
	var pp := _pen([spec_pp])
	var loop := _pen([guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, route)])
	var pp_index := []
	var loop_index := []
	for i in 9:
		_phase(pp)
		_phase(loop)
		pp_index.append(pp.state.guards[0].route_index)
		loop_index.append(loop.state.guards[0].route_index)
	assert_eq(pp_index, [1, 1, 2, 2, 1, 1, 0, 0, 1], "back-and-forth: 0 1 2 1 0 1")
	assert_eq(loop_index, [1, 1, 2, 2, 0, 0, 0, 0, 1], "loop: 0 1 2 0 1")
	assert_eq(pp.state.guards[0].pos, Vector2i(2, 3), "pingpong position")


func test_plain_routes_are_unchanged() -> void:
	# A route without wait/look/pingpong behaves as before M3C.2: one tile per activation, looping.
	var m := _pen([guard_spec(1, Vector2i(3, 3), Vector2i.RIGHT, [Vector2i(3, 3), Vector2i(5, 3)])])
	var positions := []
	for step in _trace(m, 5):
		positions.append(step[0])
	assert_eq(positions, [Vector2i(4, 3), Vector2i(5, 3), Vector2i(4, 3), Vector2i(3, 3), Vector2i(4, 3)], "loop without pauses")


func test_patrol_schedules_are_deterministic() -> void:
	var specs := [
		guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, [{"pos": Vector2i(1, 3), "wait": 1, "look": [Vector2i.DOWN]}, Vector2i(6, 3)]),
		{"id": 2, "pos": Vector2i(6, 4), "facing": Vector2i.LEFT, "pingpong": true, "route": [Vector2i(6, 4), {"pos": Vector2i(3, 4), "wait": 2}, Vector2i(1, 4)]},
	]
	var a := _pen(specs)
	var b := _pen(specs)
	for i in 15:
		_phase(a)
		_phase(b)
	assert_eq(a.state.to_dict(), b.state.to_dict(), "identical state after 15 phases")
	a.restart()
	var c := _pen(specs)
	assert_eq(a.state.to_dict(), c.state.to_dict(), "restart restores the schedule (dwell, direction, index)")


func test_invalid_schedules_are_rejected() -> void:
	# Validated by the guard system's spawn directly, so no setup error is pushed to the log.
	var m := _pen([])
	assert_true(m._guards.spawn([guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, [{"pos": Vector2i(1, 3), "wait": -1}])]).contains("negative wait"), "negative wait rejected")
	assert_true(m._guards.spawn([guard_spec(1, Vector2i(1, 3), Vector2i.RIGHT, [{"pos": Vector2i(1, 3), "look": [Vector2i(1, 1)]}])]).contains("non-cardinal"), "diagonal look rejected")


func test_forecast_matches_actual_patrol() -> void:
	var spec := {"id": 1, "pos": Vector2i(1, 3), "facing": Vector2i.RIGHT, "pingpong": true, "route": [
		{"pos": Vector2i(1, 3), "look": [Vector2i.DOWN, Vector2i.RIGHT]}, Vector2i(5, 3), {"pos": Vector2i(5, 4), "wait": 2}]}
	var m := _pen([spec])
	var predicted := m.forecast(m.state.guards[0], 14)
	assert_eq(predicted.size(), 14, "one entry per activation")
	var before: Dictionary = m.state.to_dict()
	m.forecast(m.state.guards[0], 14)
	assert_eq(m.state.to_dict(), before, "forecast has no side effects")
	var trace := _trace(m, 14)
	for i in 14:
		assert_eq([predicted[i]["pos"], predicted[i]["facing"]], trace[i], "activation %d predicted" % (i + 1))
	assert_eq(predicted[0]["kind"], "look", "kind tagged")


func test_forecast_matches_research_facility_patrols() -> void:
	# The player stays at spawn; every guard keeps patrolling, so the preview must equal reality,
	# including real door handling and waits/looks/pingpong configured in the level.
	var m := Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)
	const N := 8
	var predicted := []
	for g in m.state.guards:
		predicted.append(m.forecast(g, N))
	var actual := []
	for g in m.state.guards:
		actual.append([])
	for i in N:
		_phase(m)
		for k in m.state.guards.size():
			var g = m.state.guards[k]
			actual[k].append([g.pos, g.facing, g.state])
	for k in m.state.guards.size():
		var g = m.state.guards[k]
		assert_eq(g.state, Guard.State.PATROL, "%s undisturbed" % g.label())
		for i in N:
			assert_eq([predicted[k][i]["pos"], predicted[k][i]["facing"]], [actual[k][i][0], actual[k][i][1]], "%s activation %d" % [g.label(), i + 1])


func test_forecast_is_empty_for_non_patrolling_guards() -> void:
	var m := _pen([guard_spec(1, Vector2i(3, 3), Vector2i.RIGHT, [Vector2i(3, 3), Vector2i(5, 3)])])
	var g = m.state.guards[0]
	for s in [Guard.State.INVESTIGATE, Guard.State.SEARCH, Guard.State.PURSUE, Guard.State.INCAPACITATED]:
		g.state = s
		assert_eq(m.forecast(g, 6).size(), 0, "no prediction for %s" % g.state_name())
