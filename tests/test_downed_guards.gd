extends "res://tests/test_case.gd"
## Stepping over incapacitated guards: free passage at normal cost, active guards still block,
## and recovery under the player never overlaps, traps or unfairly captures.

const MissionState = preload("res://core/mission_state.gd")

## Dead end at (1,1) (walls up, left and down); its only exit is (2,1).
const DEAD_END: Array[String] = [
	"#######",
	"#...S.#",
	"##....#",
	"#T...E#",
	"#######",
]


func _stunned_room() -> Mission:
	var m := room_mission(Vector2i(1, 3), [guard_spec(1, Vector2i(3, 3), Vector2i.RIGHT)])
	assert_true(m.use_equipment(ActionSystem.Equipment.STUN, Vector2i(3, 3)).ok, "stun")
	return m


func test_walk_over_downed_guard_at_normal_cost() -> void:
	var m := _stunned_room()
	m.end_turn()
	m.run_enemy_phase() # still down for one more phase
	var ap := m.state.ap
	assert_true(m.move(Vector2i.RIGHT, WALK).ok and m.move(Vector2i.RIGHT, WALK).ok, "onto the stunned guard's tile")
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(3, 3), ap - 2], "no extra AP")
	assert_true(m.move(Vector2i.RIGHT, WALK).ok, "and off again")


func test_sprint_passes_over_and_active_guards_block() -> void:
	var m := _stunned_room()
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.sprint(Vector2i.RIGHT, 3).ok, "sprint across the downed guard")
	assert_eq(m.state.player_pos, Vector2i(4, 3), "landed past it")
	var active := room_mission(Vector2i(1, 3), [guard_spec(1, Vector2i(2, 3), Vector2i.UP)])
	var r := active.move(Vector2i.RIGHT, WALK)
	assert_true(not r.ok and r.message.contains("guard blocks"), "an active guard still blocks")


func test_recovery_under_player_gets_up_beside_facing_away() -> void:
	var m := _stunned_room()
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.RIGHT, WALK)
	var g: Guard = m.state.guards[0]
	for i in m.rules.stun_duration:
		m.end_turn()
		m.run_enemy_phase()
	assert_eq(g.state, Guard.State.SEARCH, "recovered")
	assert_true(g.pos != m.state.player_pos and MissionMap.is_orthogonally_adjacent(g.pos, m.state.player_pos), "gets up beside the player (%s)" % g.pos)
	assert_eq(g.facing, g.pos - m.state.player_pos, "facing away")
	assert_true(not g.sees_player and not m.state.mission_failed, "no instant detection or capture")
	assert_true(m.move(Vector2i.LEFT, WALK).ok, "the player is not trapped")


func test_pinned_guard_stays_down() -> void:
	var m := Mission.new(DEAD_END, null, [guard_spec(1, Vector2i(1, 1), Vector2i.RIGHT), guard_spec(2, Vector2i(2, 1), Vector2i.RIGHT)])
	var a: Guard = m.state.guards[0]
	var b: Guard = m.state.guards[1]
	m._guards.incapacitate(a, 1, "test") # setup shortcut
	m._guards.incapacitate(b, 3, "test")
	for i in 3:
		assert_true(m.move(Vector2i.LEFT, WALK).ok, "step %d (over the downed guards)" % i)
	assert_eq(m.state.player_pos, a.pos, "standing on the dead-end guard")
	m.end_turn()
	m.run_enemy_phase()
	assert_eq([a.state, a.incapacitated_remaining], [Guard.State.INCAPACITATED, 1], "no free tile: stays down one more phase")
	m.move(Vector2i.RIGHT, WALK) # step onto the other downed guard, freeing the dead end
	m.end_turn()
	m.run_enemy_phase()
	assert_true(a.state != Guard.State.INCAPACITATED, "recovers once the tile is free")
	assert_true(a.pos != m.state.player_pos, "never shares a tile with the player while active")


func test_undo_onto_downed_guard() -> void:
	var m := _stunned_room()
	m.end_turn()
	m.run_enemy_phase()
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.RIGHT, WALK)
	assert_true(m.undo_move().ok, "undo back onto the downed guard's tile")
	assert_eq(m.state.player_pos, Vector2i(3, 3), "restored")
