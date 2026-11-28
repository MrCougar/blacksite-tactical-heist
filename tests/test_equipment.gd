extends "res://tests/test_case.gd"
## Decoy, stun and takedown (D-06, D-07, D-32): inventory, costs, validation, noise
## (M3A acceptance criteria 2, 3, 4, 6, 7, 8, 9).

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")

const DECOY := ActionSystem.Equipment.DECOY
const STUN := ActionSystem.Equipment.STUN
const TAKEDOWN := ActionSystem.Equipment.TAKEDOWN

## Wall column at x=2 for rows 1-2 (blocks line of sight from (1,1) to row 1).
const SCREENED: Array[String] = [
	"#########",
	"#S#.....#",
	"#.#.....#",
	"#.......#",
	"#.......#",
	"#T.....E#",
	"#########",
]


func test_starting_inventory() -> void:
	var m := Mission.new()
	assert_eq(m.state.decoy_charges, 2, "two decoys")
	assert_eq(m.state.stun_charges, 1, "one stun charge")


# --- Decoy -------------------------------------------------------------------------------------

func test_decoy_costs_and_noise_at_target() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(5, 3), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	var result := m.use_equipment(DECOY, Vector2i(4, 1))
	assert_true(result.ok, "decoy accepted")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 1, "1 AP spent")
	assert_eq(m.state.decoy_charges, 1, "1 charge spent")
	assert_eq(g.state, Guard.State.INVESTIGATE, "guard within radius 5 investigates")
	assert_eq(g.target, Vector2i(4, 1), "investigates the decoy tile")
	assert_eq(count_events(m, "gear"), 1, "decoy logged")


func test_decoy_does_not_reveal_player() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(5, 3), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.use_equipment(DECOY, Vector2i(4, 1))
	assert_true(not g.sees_player, "decoy noise is not a sighting")
	assert_eq(count_events(m, "spotted"), 0, "no detection")
	assert_true(g.target != m.state.player_pos, "knowledge is the decoy tile, not the player")
	m.end_turn()
	m.run_enemy_phase()
	assert_eq(g.target, Vector2i(4, 1), "still heading for the decoy after its move")


func test_decoy_radius_is_five_path_tiles() -> void:
	var near := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 3), Vector2i.RIGHT)])
	near.use_equipment(DECOY, Vector2i(4, 1)) # path distance 3 + 2 = 5
	assert_eq(near.state.guards[0].state, Guard.State.INVESTIGATE, "heard at distance 5")
	var far := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 4), Vector2i.RIGHT)])
	far.use_equipment(DECOY, Vector2i(4, 1)) # distance 6
	assert_eq(far.state.guards[0].state, Guard.State.PATROL, "not heard at distance 6")


func test_invalid_decoys_cost_nothing() -> void:
	var m := Mission.new(SCREENED, null, [guard_spec(1, Vector2i(1, 4), Vector2i.DOWN)])
	var before := m.state.to_dict()
	assert_eq(m.use_equipment(DECOY, Vector2i(6, 1)).code, ActionResult.Code.OUT_OF_RANGE, "Manhattan 5 rejected (limit 4)")
	assert_eq(m.use_equipment(DECOY, Vector2i(1, 6)).code, ActionResult.Code.OUT_OF_RANGE, "distance 5 rejected")
	assert_eq(m.use_equipment(DECOY, Vector2i(1, 1)).code, ActionResult.Code.OUT_OF_RANGE, "own tile rejected")
	assert_eq(m.use_equipment(DECOY, Vector2i(2, 1)).code, ActionResult.Code.INVALID_TARGET, "wall rejected")
	assert_eq(m.use_equipment(DECOY, Vector2i(1, 4)).code, ActionResult.Code.INVALID_TARGET, "guard-occupied tile rejected")
	assert_eq(m.use_equipment(DECOY, Vector2i(3, 1)).code, ActionResult.Code.NO_LINE_OF_SIGHT, "tile behind the wall rejected")
	assert_eq(m.state.to_dict(), before, "nothing changed")


func test_decoy_charges_and_ap_exhaustion() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	assert_true(m.use_equipment(DECOY, Vector2i(2, 1)).ok, "first decoy")
	assert_true(m.use_equipment(DECOY, Vector2i(3, 1)).ok, "second decoy")
	var before := m.state.to_dict()
	assert_eq(m.use_equipment(DECOY, Vector2i(2, 2)).code, ActionResult.Code.NO_CHARGES, "third decoy rejected")
	assert_eq(m.valid_targets(DECOY).size(), 0, "no targets offered without charges")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	var poor := room_mission(Vector2i(1, 1), [], rules_with_ap(LEGACY_AP)) # three walks drain the budget
	poor.move(Vector2i.RIGHT, WALK)
	poor.move(Vector2i.LEFT, WALK)
	poor.move(Vector2i.RIGHT, WALK)
	before = poor.state.to_dict()
	assert_eq(poor.use_equipment(DECOY, Vector2i(3, 1)).code, ActionResult.Code.INSUFFICIENT_AP, "0 AP rejected")
	assert_eq(poor.state.to_dict(), before, "nothing changed")
	poor.end_turn()
	before = poor.state.to_dict()
	assert_eq(poor.use_equipment(DECOY, Vector2i(3, 1)).code, ActionResult.Code.NOT_PLAYER_PHASE, "enemy phase rejected")
	assert_eq(poor.state.to_dict(), before, "nothing changed")


# --- Stun --------------------------------------------------------------------------------------

func _stun_fixture(state: Guard.State) -> Mission:
	# Guard at (3,1), player at (1,1): Manhattan 2, clear line of sight.
	var facing := Vector2i.LEFT if state == Guard.State.PURSUE else Vector2i.RIGHT
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(3, 1), facing)])
	var g: Guard = m.state.guards[0]
	if state == Guard.State.INVESTIGATE or state == Guard.State.SEARCH:
		g.state = state
		g.target = Vector2i(6, 1)
		g.has_target = true
	return m


func test_stun_works_against_every_active_state() -> void:
	for state in [Guard.State.PATROL, Guard.State.INVESTIGATE, Guard.State.PURSUE, Guard.State.SEARCH]:
		var m := _stun_fixture(state)
		var g: Guard = m.state.guards[0]
		assert_eq(g.state, state, "precondition: guard in %s" % Guard.STATE_NAMES[state])
		assert_true(m.use_equipment(STUN, Vector2i(3, 1)).ok, "stun accepted vs %s" % Guard.STATE_NAMES[state])
		assert_eq(g.state, Guard.State.INCAPACITATED, "incapacitated")
		assert_eq(g.incapacitated_remaining, 2, "for 2 enemy phases")
		assert_true(not g.sees_player, "no longer sees")
		assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "2 AP spent")
		assert_eq(m.state.stun_charges, 0, "charge spent")


func test_stun_noise_radius_two_at_target() -> void:
	var m := room_mission(Vector2i(1, 1), [
		guard_spec(1, Vector2i(3, 1), Vector2i.RIGHT),
		guard_spec(2, Vector2i(5, 1), Vector2i.RIGHT), # 2 tiles from the target
		guard_spec(3, Vector2i(6, 1), Vector2i.RIGHT), # 3 tiles
	])
	m.use_equipment(STUN, Vector2i(3, 1))
	assert_eq(m.state.guards[1].state, Guard.State.INVESTIGATE, "guard 2 tiles away hears")
	assert_eq(m.state.guards[1].target, Vector2i(3, 1), "investigates the target tile")
	assert_eq(m.state.guards[2].state, Guard.State.PATROL, "guard 3 tiles away does not")
	assert_eq(m.state.guards[0].state, Guard.State.INCAPACITATED, "target does not hear its own stun")


func test_invalid_stuns_cost_nothing() -> void:
	var rules := preload("res://core/game_rules.gd").new()
	rules.stun_charges = 2
	var m := Mission.new(SCREENED, rules, [
		guard_spec(1, Vector2i(3, 1), Vector2i.RIGHT), # behind the wall
		guard_spec(2, Vector2i(1, 4), Vector2i.DOWN), # distance 3
		guard_spec(3, Vector2i(1, 3), Vector2i.DOWN), # distance 2, clear
	])
	var before := m.state.to_dict()
	assert_eq(m.use_equipment(STUN, Vector2i(1, 4)).code, ActionResult.Code.OUT_OF_RANGE, "distance 3 rejected")
	assert_eq(m.use_equipment(STUN, Vector2i(1, 2)).code, ActionResult.Code.INVALID_TARGET, "empty tile rejected")
	assert_eq(m.use_equipment(STUN, Vector2i(3, 1)).code, ActionResult.Code.NO_LINE_OF_SIGHT, "distance 2 but the wall blocks the line")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	assert_true(m.use_equipment(STUN, Vector2i(1, 3)).ok, "valid stun")
	m.end_turn()
	m.run_enemy_phase()
	before = m.state.to_dict()
	assert_eq(m.use_equipment(STUN, Vector2i(1, 3)).code, ActionResult.Code.INVALID_TARGET, "already incapacitated rejected")
	assert_eq(m.state.to_dict(), before, "nothing changed")


func test_stun_requires_line_of_sight_and_charges() -> void:
	# Player (1,2), guard (3,2): Manhattan 2 but the wall at (2,2) blocks the line.
	var rows := SCREENED.duplicate()
	rows[1] = "#.#.....#"
	rows[2] = "#S#.....#"
	var m := Mission.new(rows, null, [guard_spec(1, Vector2i(3, 2), Vector2i.RIGHT), guard_spec(2, Vector2i(1, 4), Vector2i.DOWN)])
	var before := m.state.to_dict()
	assert_eq(m.use_equipment(STUN, Vector2i(3, 2)).code, ActionResult.Code.NO_LINE_OF_SIGHT, "blocked line rejected")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	assert_true(m.use_equipment(STUN, Vector2i(1, 4)).ok, "clear stun at distance 2")
	before = m.state.to_dict()
	assert_eq(m.use_equipment(STUN, Vector2i(3, 2)).code, ActionResult.Code.NO_CHARGES, "no second charge")
	assert_eq(m.equipment_available(STUN).code, ActionResult.Code.NO_CHARGES, "reported as unavailable")
	assert_eq(m.state.to_dict(), before, "nothing changed")


# --- Takedown ----------------------------------------------------------------------------------

## Guard at (4,3) facing right; the rear tile is (3,3).
func _takedown_fixture(player: Vector2i, extra: Array = []) -> Mission:
	var guards := [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)]
	guards.append_array(extra)
	return room_mission(player, guards)


func test_takedown_from_behind() -> void:
	var m := _takedown_fixture(Vector2i(3, 3), [guard_spec(2, Vector2i(4, 4), Vector2i.DOWN)])
	var g: Guard = m.state.guards[0]
	var result := m.use_equipment(TAKEDOWN, Vector2i(4, 3))
	assert_true(result.ok, "takedown accepted")
	assert_eq(g.state, Guard.State.INCAPACITATED, "incapacitated")
	assert_eq(g.incapacitated_remaining, 3, "for 3 enemy phases")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "2 AP spent")
	assert_eq(m.state.guards[1].state, Guard.State.PATROL, "silent: adjacent guard heard nothing")
	assert_eq(count_events(m, "info"), 0, "no noise event")
	assert_eq(m.state.decoy_charges + m.state.stun_charges, 3, "no charges used")


func test_takedown_rejects_wrong_positions() -> void:
	# The front tile (5,3) is not listed: standing there is a capture since D-45 (test_capture.gd).
	for player in [Vector2i(4, 2), Vector2i(4, 4), Vector2i(3, 2), Vector2i(2, 3)]:
		var m := _takedown_fixture(player)
		var before := m.state.to_dict()
		assert_eq(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).code, ActionResult.Code.NOT_ELIGIBLE, "rejected from %s" % player)
		assert_eq(m.state.to_dict(), before, "nothing changed (%s)" % player)


## Eligibility per guard state (D-06 as revised in M3A.1), always from the rear tile.
func _takedown_in_state(state: Guard.State) -> Mission:
	var m := _takedown_fixture(Vector2i(3, 3))
	var g: Guard = m.state.guards[0]
	if state != Guard.State.PATROL:
		g.state = state
		g.target = Vector2i(6, 3)
		g.has_target = true
	if state == Guard.State.INCAPACITATED:
		g.incapacitated_remaining = 2
	return m


func test_takedown_eligible_in_patrol_investigate_and_search() -> void:
	for state in [Guard.State.PATROL, Guard.State.INVESTIGATE, Guard.State.SEARCH]:
		var m := _takedown_in_state(state)
		var g: Guard = m.state.guards[0]
		var result := m.use_equipment(TAKEDOWN, Vector2i(4, 3))
		assert_true(result.ok, "%s guard can be taken down from behind" % Guard.STATE_NAMES[state])
		assert_eq(g.state, Guard.State.INCAPACITATED, "%s: incapacitated" % Guard.STATE_NAMES[state])
		assert_eq(g.incapacitated_remaining, 3, "%s: 3 enemy phases" % Guard.STATE_NAMES[state])
		assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "%s: 2 AP" % Guard.STATE_NAMES[state])
		assert_eq(count_events(m, "info"), 0, "%s: silent" % Guard.STATE_NAMES[state])


func test_takedown_rejects_pursuing_and_incapacitated_guards() -> void:
	var pursuing := _takedown_in_state(Guard.State.PURSUE)
	var before := pursuing.state.to_dict()
	assert_eq(pursuing.use_equipment(TAKEDOWN, Vector2i(4, 3)).code, ActionResult.Code.NOT_ELIGIBLE, "PURSUE rejected")
	assert_eq(pursuing.state.to_dict(), before, "PURSUE: no AP spent, nothing changed")
	var down := _takedown_in_state(Guard.State.INCAPACITATED)
	before = down.state.to_dict()
	assert_eq(down.use_equipment(TAKEDOWN, Vector2i(4, 3)).code, ActionResult.Code.INVALID_TARGET, "INCAPACITATED rejected")
	assert_eq(down.state.to_dict(), before, "INCAPACITATED: no AP spent, nothing changed")


func test_previous_awareness_does_not_block_takedown() -> void:
	# The guard saw the player earlier (knowledge and detection turn set) but is searching now,
	# and the player has slipped behind it.
	var m := _takedown_in_state(Guard.State.SEARCH)
	var g: Guard = m.state.guards[0]
	g.detection_turn = 1
	g.target = Vector2i(5, 3)
	g.sees_player = true # stale flag from an earlier check; eligibility uses current vision
	assert_true(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).ok, "earlier awareness does not prevent a takedown")


func test_takedown_requires_player_outside_vision_cone() -> void:
	# With a 360-degree field of view the rear tile is inside the cone.
	var rules := GameRules.new()
	rules.vision_fov_degrees = 360.0
	var m := room_mission(Vector2i(3, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)], rules)
	# Setup: the 360-degree guard saw the player at spawn and is pursuing; put it in an otherwise
	# eligible state so that only the vision-cone rule can reject the takedown.
	m.state.guards[0].state = Guard.State.SEARCH
	m.state.guards[0].sees_player = false
	var before := m.state.to_dict()
	var result := m.use_equipment(TAKEDOWN, Vector2i(4, 3))
	assert_eq(result.code, ActionResult.Code.NOT_ELIGIBLE, "player inside the vision cone rejected")
	assert_true(result.message.contains("can see you"), "reason given")
	assert_eq(m.state.to_dict(), before, "no AP spent, nothing changed")


func test_takedown_rejects_other_invalid_cases() -> void:
	var m := _takedown_fixture(Vector2i(3, 3))
	var before := m.state.to_dict()
	assert_eq(m.use_equipment(TAKEDOWN, Vector2i(3, 4)).code, ActionResult.Code.INVALID_TARGET, "no guard on tile")
	m.state.ap = 1 # setup: spend AP without making noise next to the guard
	before = m.state.to_dict()
	assert_eq(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).code, ActionResult.Code.INSUFFICIENT_AP, "1 AP rejected")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).ok, "takedown next turn")
	m.state.ap = 3 # setup: AP is checked before the target, so restore it to isolate the target check
	before = m.state.to_dict()
	assert_eq(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).code, ActionResult.Code.INVALID_TARGET, "already incapacitated rejected")
	assert_eq(m.state.to_dict(), before, "nothing changed")


func test_valid_targets_match_validation() -> void:
	var m := room_mission(Vector2i(3, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT), guard_spec(2, Vector2i(3, 1), Vector2i.UP)])
	for item in [DECOY, STUN, TAKEDOWN]:
		var targets := m.valid_targets(item)
		for y in m.map.height:
			for x in m.map.width:
				var t := Vector2i(x, y)
				assert_eq(targets.has(t), m._actions.validate_equipment(item, t) == null, "item %d target %s" % [item, t])
	assert_eq(m.valid_targets(TAKEDOWN), [Vector2i(4, 3)] as Array[Vector2i], "only the guard whose rear tile the player occupies")
	assert_eq(m.valid_targets(STUN), [Vector2i(4, 3), Vector2i(3, 1)] as Array[Vector2i], "stun targets nearest first")
