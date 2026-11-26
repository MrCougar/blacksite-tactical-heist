extends "res://tests/test_case.gd"
## Guard patrol, movement constraints, pursuit, search, information sharing and information hiding
## (acceptance criteria 2, 3, 5, 9, 10, 11).

## Wall at (2,2) to break line of sight.
const PILLAR: Array[String] = [
	"#########",
	"#.......#",
	"#.#.....#",
	"#S......#",
	"#.......#",
	"#T.....E#",
	"#########",
]

## (7,4) and (7,5) form a pocket unreachable from the rest of the room.
const POCKET: Array[String] = [
	"#########",
	"#S......#",
	"#.......#",
	"#.....###",
	"#.....#.#",
	"#T....#E#",
	"#########",
]

## One-tile-wide corridor on row 2.
const CORRIDOR: Array[String] = [
	"#########",
	"#S#T#E###",
	"#.......#",
	"#########",
]


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func test_greybox_patrols_are_deterministic() -> void:
	var m := Mission.new()
	var g1: Guard = m.state.guards[0]
	var g2: Guard = m.state.guards[1]
	var g1_expected := [Vector2i(7, 1), Vector2i(8, 1), Vector2i(9, 1), Vector2i(10, 1), Vector2i(10, 2), Vector2i(10, 3),
			Vector2i(9, 3), Vector2i(8, 3), Vector2i(7, 3), Vector2i(6, 3), Vector2i(6, 2), Vector2i(6, 1), Vector2i(7, 1)]
	var g2_expected := [7, 6, 7, 8, 9, 10, 9, 8, 7, 6, 7, 8, 9]
	for i in g1_expected.size():
		_phase(m)
		assert_eq(g1.pos, g1_expected[i], "G1 position after phase %d" % (i + 1))
		assert_eq(g2.pos, Vector2i(g2_expected[i], 6), "G2 position after phase %d" % (i + 1))
		assert_eq(g1.state, Guard.State.PATROL, "G1 patrolling")
	assert_eq(g1.facing, Vector2i.RIGHT, "G1 faces its movement direction")
	assert_eq(count_events(m, "spotted"), 0, "player at spawn never seen")


func test_guards_respect_walls_bounds_and_occupancy() -> void:
	var m := Mission.new()
	for phase in 48:
		_phase(m)
		var seen := {}
		for g in m.state.guards:
			assert_true(m.map.is_walkable(g.pos), "%s on walkable tile in bounds (phase %d)" % [g.label(), phase])
			assert_true(not seen.has(g.pos), "guards do not overlap (phase %d)" % phase)
			assert_true(g.pos != m.state.player_pos, "guard not on player tile (phase %d)" % phase)
			seen[g.pos] = true


func test_guards_blocking_each_other_never_overlap() -> void:
	var m := Mission.new(CORRIDOR, null, [
		guard_spec(1, Vector2i(2, 2), Vector2i.RIGHT, [Vector2i(7, 2)]),
		guard_spec(2, Vector2i(6, 2), Vector2i.LEFT, [Vector2i(1, 2)]),
	])
	for phase in 12:
		_phase(m)
		var g1: Guard = m.state.guards[0]
		var g2: Guard = m.state.guards[1]
		assert_true(g1.pos != g2.pos, "no overlap in a one-tile corridor (phase %d)" % phase)
		assert_true(g1.pos.x < g2.pos.x, "guards cannot pass through each other (phase %d)" % phase)
		assert_true(m.map.is_walkable(g1.pos) and m.map.is_walkable(g2.pos), "both on walkable tiles")
	assert_true(m.state.guards[0].pos.x > 2, "G1 advanced until blocked")


func test_sighting_starts_pursuit_toward_observed_position() -> void:
	var m := Mission.new(PILLAR, null, [guard_spec(1, Vector2i(6, 2), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_true(not g.sees_player, "unseen at spawn (1,3)")
	m.move(Vector2i.RIGHT, WALK) # (2,3)
	assert_true(g.sees_player, "seen at (2,3)")
	assert_eq(g.state, Guard.State.PURSUE, "visual detection starts pursuit immediately")
	assert_eq(g.target, Vector2i(2, 3), "pursues the observed position")
	assert_eq(count_events(m, "spotted"), 1, "detection logged")


func test_pathfinding_prefers_direction_toward_goal() -> void:
	var GridNav := preload("res://core/grid_nav.gd")
	var m := room_mission(Vector2i(1, 1), [])
	var path := GridNav.find_path(m.map, Vector2i(6, 2), Vector2i(4, 3))
	assert_eq(path.size(), 3, "shortest length")
	assert_eq(path[0], Vector2i(5, 2), "first step heads toward the goal (LEFT), not DOWN")
	assert_eq(GridNav.find_path(m.map, Vector2i(6, 2), Vector2i(4, 3)), path, "same result every call")


func test_pursuing_guard_keeps_stationary_player_in_view() -> void:
	# Regression: a pursuit step must not turn the guard away from a visible target on open floor.
	var m := room_mission(Vector2i(3, 4), [guard_spec(1, Vector2i(7, 2), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_true(g.sees_player, "seen at start")
	_phase(m)
	assert_eq(g.state, Guard.State.PURSUE, "still pursuing after moving")
	assert_true(g.sees_player, "target still in view")
	assert_eq(count_events(m, "lost"), 0, "never lost sight")


func test_lost_sight_searches_last_known_then_reacquires() -> void:
	var m := Mission.new(PILLAR, null, [guard_spec(1, Vector2i(6, 2), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	m.move(Vector2i.RIGHT, WALK) # seen at (2,3)
	m.move(Vector2i.LEFT, WALK) # back to (1,3): 5.10 away, out of range
	assert_true(not g.sees_player, "sight lost")
	assert_eq(g.state, Guard.State.SEARCH, "losing sight starts a search")
	assert_eq(g.target, Vector2i(2, 3), "search target is the last known position, not (1,3)")
	assert_eq(count_events(m, "lost"), 1, "loss logged")
	_phase(m)
	assert_eq(g.state, Guard.State.PURSUE, "reacquiring sight resumes pursuit")
	assert_eq(count_events(m, "spotted"), 2, "reacquisition is a new detection")


func test_search_budget_then_return_to_patrol() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	g.state = Guard.State.SEARCH
	g.target = Vector2i(7, 4)
	g.has_target = true
	_phase(m)
	assert_eq(g.pos, Vector2i(7, 4), "reached the last known position")
	assert_eq(g.state, Guard.State.SEARCH, "still searching on arrival")
	for i in 2:
		_phase(m)
		assert_eq(g.state, Guard.State.SEARCH, "searching during look-around activation %d" % (i + 1))
	assert_eq(g.facing, Vector2i.LEFT, "looked around clockwise (RIGHT -> DOWN -> LEFT)")
	_phase(m)
	assert_eq(g.state, Guard.State.PATROL, "returns to patrol after 3 look-around activations")
	assert_eq(count_events(m, "search_end"), 1, "search end logged")
	assert_eq(count_events(m, "spotted"), 0, "player never seen")


func test_unreachable_search_destination_is_abandoned() -> void:
	var m := Mission.new(POCKET, null, [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	g.state = Guard.State.SEARCH
	g.target = Vector2i(7, 4)
	g.has_target = true
	for i in 2:
		_phase(m)
		assert_eq(g.state, Guard.State.SEARCH, "still trying after %d stalled activations" % (i + 1))
		assert_eq(g.pos, Vector2i(4, 3), "no movement toward an unreachable tile")
	_phase(m)
	assert_eq(g.state, Guard.State.PATROL, "abandoned after 3 stalled activations")
	assert_eq(count_events(m, "abandon"), 1, "abandonment logged")


func test_shared_sighting_is_a_report_not_tracking() -> void:
	var m := room_mission(Vector2i(1, 1), [
		guard_spec(1, Vector2i(6, 2), Vector2i.LEFT),
		guard_spec(2, Vector2i(4, 5), Vector2i.RIGHT),
	])
	var g1: Guard = m.state.guards[0]
	var g2: Guard = m.state.guards[1]
	m.move(Vector2i.RIGHT, WALK) # (2,1), seen by G1
	assert_eq(g1.state, Guard.State.PURSUE, "G1 pursuing")
	assert_eq(g2.state, Guard.State.INVESTIGATE, "G2 investigates the report")
	assert_true(not g2.sees_player, "a report is not direct detection")
	assert_eq(g2.target, Vector2i(2, 1), "report location")
	assert_eq(g2.info_turn, 1, "report carries the turn number")
	m.move(Vector2i.RIGHT, WALK) # (3,1): G1 still sees; no new detection, no new report
	assert_eq(g1.target, Vector2i(3, 1), "spotter tracks what it sees")
	assert_eq(g2.target, Vector2i(2, 1), "receiver does not track the player")


func test_older_information_does_not_overwrite_newer() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.RIGHT, WALK) # heard at (4,1)
	var seq := g.info_seq
	m._guards._receive_info(g, Vector2i(2, 4), 0, seq - 1, Guard.InfoSource.NOISE, "stale report")
	assert_eq(g.target, Vector2i(4, 1), "older report ignored")
	assert_eq(g.info_seq, seq, "knowledge recency unchanged")


func test_guard_decisions_ignore_hidden_player_position() -> void:
	# Same facility and guards; only the (unseen) spawn differs: (1,1) vs (2,8).
	var greybox := preload("res://levels/greybox_facility.gd")
	var rows := (greybox.LAYOUT as Array).duplicate()
	rows[1] = "#....#.....#"
	rows[8] = "#.S..#....E#"
	var a := Mission.new()
	var b := Mission.new(rows, null, greybox.GUARDS)
	assert_true(a.state.player_pos != b.state.player_pos, "different hidden positions")
	for i in 16:
		_phase(a)
		_phase(b)
		for j in a.state.guards.size():
			assert_eq(a.state.guards[j].to_dict(), b.state.guards[j].to_dict(), "guard %d identical after phase %d" % [j + 1, i + 1])
	assert_eq(count_events(a, "spotted") + count_events(b, "spotted"), 0, "player unseen in both missions")
