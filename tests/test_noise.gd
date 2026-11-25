extends "res://tests/test_case.gd"
## Noise (D-02): traversable-distance propagation, radii per action, walls obstruct, location only
## (acceptance criteria 6 and 7).

## Wall column x=4 for rows 1-3; spawn at (3,1).
const DIVIDED: Array[String] = [
	"#########",
	"#..S#...#",
	"#...#...#",
	"#...#...#",
	"#.......#",
	"#T.....E#",
	"#########",
]


func test_walking_noise_reaches_one_tile() -> void:
	# Guard faces away (RIGHT) so only hearing can alert it.
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.move(Vector2i.RIGHT, WALK) # (2,1): distance 3
	m.move(Vector2i.RIGHT, WALK) # (3,1): distance 2
	assert_eq(g.state, Guard.State.PATROL, "not heard at distance 2")
	m.move(Vector2i.RIGHT, WALK) # (4,1): distance 1
	assert_eq(g.state, Guard.State.INVESTIGATE, "walking heard at distance 1")
	assert_eq(g.target, Vector2i(4, 1), "investigates the noise location")
	assert_true(not g.sees_player, "hearing is not seeing")


func test_quiet_movement_is_silent() -> void:
	var m := room_mission(Vector2i(3, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	assert_true(m.move(Vector2i.RIGHT, QUIET).ok, "quiet move to (4,1), adjacent to the guard")
	assert_eq(g.state, Guard.State.PATROL, "guard did not hear quiet movement")
	assert_eq(count_events(m, "info"), 0, "no noise event")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "quiet move cost 2 AP")


func test_terminal_noise_radius_one() -> void:
	# Terminal at (1,5); player at (2,5) uses it; guard at (3,5) facing away is 1 tile away.
	var m := room_mission(Vector2i(2, 5), [guard_spec(1, Vector2i(3, 5), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	assert_true(m.interact_terminal().ok, "terminal accessed")
	assert_eq(g.state, Guard.State.INVESTIGATE, "terminal noise heard at distance 1")
	assert_eq(g.target, Vector2i(2, 5), "investigates the terminal user's tile")
	var far := room_mission(Vector2i(2, 5), [guard_spec(1, Vector2i(4, 5), Vector2i.RIGHT)])
	far.interact_terminal()
	assert_eq(far.state.guards[0].state, Guard.State.PATROL, "not heard at distance 2")


func test_sprint_noise_uses_path_distance_and_walls_obstruct() -> void:
	# Guard at (5,3) behind the wall column. Path distance from (3,2) is 5, from (3,3) is 4.
	var m := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(5, 3), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	assert_true(m.sprint(Vector2i.DOWN, 1).ok, "sprint 1 tile to (3,2)")
	assert_eq(g.state, Guard.State.PATROL, "Manhattan distance 3 but path distance 5: not heard")
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.sprint(Vector2i.DOWN, 1).ok, "sprint 1 tile to (3,3)")
	assert_eq(g.state, Guard.State.INVESTIGATE, "path distance 4 within sprint radius 4")
	assert_eq(g.target, Vector2i(3, 3), "noise location recorded")


func test_noise_reveals_location_not_movement() -> void:
	var m := room_mission(Vector2i(3, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.move(Vector2i.RIGHT, WALK) # heard at (4,1)
	assert_eq(g.target, Vector2i(4, 1), "noise location")
	# Player slips away quietly, out of the guard's view; its knowledge must not follow.
	assert_true(m.move(Vector2i.DOWN, QUIET).ok, "quiet move to (4,2)")
	assert_true(not g.sees_player, "guard facing away does not see (4,2)")
	assert_eq(g.target, Vector2i(4, 1), "target unchanged by silent, unseen movement")
	m.end_turn()
	m.run_enemy_phase()
	assert_eq(g.pos, Vector2i(4, 1), "guard went to the noise location, not the player's tile")
	assert_true(not g.sees_player, "player at (4,2) is beside, not in front of, the guard")
	assert_eq(g.target, Vector2i(4, 1), "target still the disturbance location")
