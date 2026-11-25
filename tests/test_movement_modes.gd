extends "res://tests/test_case.gd"
## Quiet movement and sprint (D-23; acceptance criteria 7 and 8).

const ActionResult = preload("res://core/action_result.gd")


func test_quiet_move_costs_two_ap_and_rejects_without_cost() -> void:
	var m := room_mission(Vector2i(1, 1), [], rules_with_ap(LEGACY_AP)) # leaves exactly 1 AP after one quiet move
	assert_true(m.move(Vector2i.RIGHT, QUIET).ok, "quiet move accepted")
	assert_eq(m.state.player_pos, Vector2i(2, 1), "moved one tile")
	assert_eq(m.state.ap, 1, "2 AP spent")
	var before := m.state.to_dict()
	assert_eq(m.move(Vector2i.RIGHT, QUIET).code, ActionResult.Code.INSUFFICIENT_AP, "quiet move with 1 AP rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_sprint_costs_flat_two_ap_for_one_to_three_tiles() -> void:
	for tiles in [1, 2, 3]:
		var m := room_mission(Vector2i(1, 1), [])
		assert_true(m.sprint(Vector2i.RIGHT, tiles).ok, "sprint %d accepted" % tiles)
		assert_eq(m.state.player_pos, Vector2i(1 + tiles, 1), "sprint %d distance" % tiles)
		assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "sprint %d costs 2 AP" % tiles)


func test_invalid_sprints_rejected_without_cost() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(3, 2), Vector2i.DOWN)], rules_with_ap(LEGACY_AP)) # two walks leave 1 AP
	var before := m.state.to_dict()
	assert_eq(m.sprint(Vector2i.RIGHT, 0).code, ActionResult.Code.INVALID_DISTANCE, "0 tiles rejected")
	assert_eq(m.sprint(Vector2i.RIGHT, 4).code, ActionResult.Code.INVALID_DISTANCE, "4 tiles rejected")
	assert_eq(m.sprint(Vector2i.LEFT, 1).code, ActionResult.Code.BLOCKED, "into wall rejected")
	assert_eq(m.sprint(Vector2i.UP, 2).code, ActionResult.Code.BLOCKED, "path through wall rejected")
	assert_eq(m.sprint(Vector2i(1, 1), 1).code, ActionResult.Code.INVALID_DIRECTION, "diagonal rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged by rejected sprints")
	m.move(Vector2i.DOWN, WALK) # (1,2); guard at (3,2) is two tiles right
	before = m.state.to_dict()
	assert_eq(m.sprint(Vector2i.RIGHT, 3).code, ActionResult.Code.BLOCKED, "sprint through a guard rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")
	m.move(Vector2i.UP, WALK)
	assert_eq(m.state.ap, 1, "1 AP left")
	assert_eq(m.sprint(Vector2i.RIGHT, 1).code, ActionResult.Code.INSUFFICIENT_AP, "sprint with 1 AP rejected")


func test_cannot_walk_into_guard() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(2, 1), Vector2i.RIGHT)])
	var before := m.state.to_dict()
	assert_eq(m.move(Vector2i.RIGHT, WALK).code, ActionResult.Code.BLOCKED, "walk into guard rejected")
	assert_eq(m.move(Vector2i.RIGHT, QUIET).code, ActionResult.Code.BLOCKED, "quiet move into guard rejected")
	assert_eq(m.state.to_dict(), before, "state unchanged")


func test_sprint_stops_on_new_detection_without_refund() -> void:
	# Guard at (7,3) facing left: (2,1) is 5.39 away (unseen), (3,1) is 4.47 away inside the cone.
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 3), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_true(not g.sees_player, "not seen at start")
	var result := m.sprint(Vector2i.RIGHT, 3)
	assert_true(result.ok, "sprint accepted")
	assert_eq(m.state.player_pos, Vector2i(3, 1), "sprint stopped at the step where detection occurred")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "full sprint cost charged, no refund")
	assert_eq(g.state, Guard.State.PURSUE, "guard pursuing")
	assert_eq(count_events(m, "spotted"), 1, "one detection event")
	assert_true(result.message.contains("spotted"), "feedback mentions detection")


func test_sprint_emits_noise_every_step() -> void:
	# Guard at (7,1) faces the wall. Steps land at distance 5, 4, 3: heard on steps 2 and 3.
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 1), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.sprint(Vector2i.RIGHT, 3)
	assert_eq(count_events(m, "info"), 2, "noise heard after steps 2 and 3")
	assert_eq(g.target, Vector2i(4, 1), "newest disturbance location kept")
	assert_eq(g.state, Guard.State.INVESTIGATE, "investigating")
