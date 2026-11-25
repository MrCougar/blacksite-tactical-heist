extends "res://tests/test_case.gd"
## Walking, AP cost and rejection of invalid moves (acceptance criteria 2-5).


func test_player_spawns_at_spawn_tile_with_full_ap() -> void:
	var m := Mission.new()
	assert_eq(m.state.player_pos, m.map.spawn, "player at spawn")
	assert_eq(m.state.ap, m.rules.ap_per_turn, "starting AP is the full budget")
	assert_eq(m.state.turn, 1, "starting turn")


func test_valid_move_costs_exactly_one_ap() -> void:
	var m := Mission.new()
	var result := m.move(Vector2i.RIGHT)
	assert_true(result.ok, "move right from spawn succeeds")
	assert_eq(m.state.player_pos, Vector2i(2, 1), "position updated")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 1, "AP reduced by 1")
	m.move(Vector2i.DOWN)
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "second move costs 1")


func test_move_into_wall_rejected_without_cost() -> void:
	var m := Mission.new()
	var before := m.state.to_dict()
	var result := m.move(Vector2i.UP) # (1,0) is a wall
	assert_true(not result.ok, "move into wall rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged after wall bump")


func test_move_into_terminal_rejected_without_cost() -> void:
	var m := Mission.new()
	walk_to(m, m.map.terminal + Vector2i.LEFT)
	var before := m.state.to_dict()
	assert_true(not m.move(Vector2i.RIGHT).ok, "terminal tile is impassable")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_move_outside_map_rejected_without_cost() -> void:
	# Borderless layout so the edge of the grid is reachable.
	var m := Mission.new(["S.T", "..E"])
	var before := m.state.to_dict()
	assert_true(not m.move(Vector2i.UP).ok, "move above row 0 rejected")
	assert_true(not m.move(Vector2i.LEFT).ok, "move left of column 0 rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_non_orthogonal_direction_rejected() -> void:
	var m := Mission.new()
	var before := m.state.to_dict()
	assert_true(not m.move(Vector2i(1, 1)).ok, "diagonal rejected")
	assert_true(not m.move(Vector2i(2, 0)).ok, "multi-tile vector rejected")
	assert_true(not m.move(Vector2i.ZERO).ok, "zero vector rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_ap_never_negative_and_zero_ap_blocks_moves() -> void:
	var m := Mission.new()
	for i in 6:
		m.move(Vector2i.RIGHT if i % 2 == 0 else Vector2i.LEFT)
		assert_true(m.state.ap >= 0, "AP non-negative after attempt %d" % i)
	assert_eq(m.state.ap, 0, "AP exhausted")
	var before := m.state.to_dict()
	var result := m.move(Vector2i.RIGHT)
	assert_true(not result.ok, "move with 0 AP rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged at 0 AP")
