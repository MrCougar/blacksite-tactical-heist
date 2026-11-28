extends "res://tests/test_case.gd"
## Incapacitated state, duration boundaries, recovery, restart and determinism (D-11)
## (M3A acceptance criteria 10, 11, 12, 13, 15, 16, 17).

const ActionResult = preload("res://core/action_result.gd")
const StealthRoute = preload("res://tests/stealth_route.gd")

const DECOY := ActionSystem.Equipment.DECOY
const STUN := ActionSystem.Equipment.STUN
const TAKEDOWN := ActionSystem.Equipment.TAKEDOWN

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


func test_incapacitated_guard_does_not_move_or_see() -> void:
	# Patrolling guard at (3,1) with an eastward route; the player stuns it from (1,1).
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(3, 1), Vector2i.RIGHT, [Vector2i(7, 1), Vector2i(3, 1)])])
	var g: Guard = m.state.guards[0]
	m.use_equipment(STUN, Vector2i(3, 1))
	assert_eq(m.visible_tiles(g).size(), 0, "no vision overlay while incapacitated")
	g.facing = Vector2i.LEFT # even facing the player, it must not detect
	m.move(Vector2i.RIGHT, QUIET) # (2,1): directly in front, adjacent
	assert_true(not g.sees_player, "no detection while incapacitated")
	m.end_turn()
	m.run_enemy_phase()
	assert_eq(g.pos, Vector2i(3, 1), "did not move")
	assert_eq(count_events(m, "spotted"), 0, "never spotted")
	assert_true(not m.state.mission_failed, "no capture")


func test_incapacitated_guard_ignores_noise_and_reports() -> void:
	var m := room_mission(Vector2i(1, 1), [
		guard_spec(1, Vector2i(3, 1), Vector2i.RIGHT),
		guard_spec(2, Vector2i(6, 3), Vector2i.LEFT),
	])
	var ko: Guard = m.state.guards[0]
	m.use_equipment(STUN, Vector2i(3, 1))
	var knowledge := [ko.target, ko.has_target, ko.info_seq]
	m.move(Vector2i.RIGHT, WALK) # (2,1): adjacent walking noise; also enters G2's view
	assert_eq(m.state.guards[1].state, Guard.State.PURSUE, "G2 spotted the player and broadcast")
	assert_eq(ko.state, Guard.State.INCAPACITATED, "still incapacitated")
	assert_eq([ko.target, ko.has_target, ko.info_seq], knowledge, "heard nothing, received no report")


func test_incapacitated_guard_cannot_capture() -> void:
	# Stun from (2,3) (two tiles in front: seen, not adjacent), then step into the front tile (3,3)
	# of the downed guard and stay there through an enemy phase (D-45 front-tile rule).
	var m := room_mission(Vector2i(2, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	assert_eq(m.state.guards[0].state, Guard.State.PURSUE, "precondition: pursuing")
	m.use_equipment(STUN, Vector2i(4, 3))
	m.move(Vector2i.RIGHT, WALK)
	assert_true(not m.state.mission_failed, "no capture on stepping in front of a downed guard")
	_phase(m)
	assert_true(not m.state.mission_failed, "incapacitated guard cannot capture")


func test_stun_duration_two_complete_enemy_phases() -> void:
	# Player (2,3), two tiles in front of the guard (4,3) facing left: it will see the player on recovery.
	var m := room_mission(Vector2i(2, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	m.use_equipment(STUN, Vector2i(4, 3))
	_phase(m) # enemy phase 1
	assert_eq(g.state, Guard.State.INCAPACITATED, "still out after phase 1")
	assert_eq(g.incapacitated_remaining, 1, "1 phase left")
	m.end_turn()
	m.run_enemy_phase() # enemy phase 2: recovers only after every activation
	assert_true(not m.state.mission_failed, "no capture during the final disabled phase")
	assert_eq(g.pos, Vector2i(4, 3), "no movement during the final disabled phase")
	assert_true(g.state == Guard.State.SEARCH or g.state == Guard.State.PURSUE, "active again after phase 2")
	assert_eq(g.state, Guard.State.PURSUE, "recovered guard sees the player in front of it")
	assert_eq(g.detection_turn, 2, "detection dated to recovery turn")
	assert_true(not m.state.mission_failed, "not adjacent: no capture on recovery")
	m.end_turn()
	m.run_enemy_phase() # player stayed: the pursuer steps up and faces them
	assert_true(m.state.mission_failed, "captured in the pursuer's first activation (no grace period, D-45)")


func test_takedown_duration_three_phases() -> void:
	var m := room_mission(Vector2i(3, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.use_equipment(TAKEDOWN, Vector2i(4, 3))
	for phase in 2:
		_phase(m)
		assert_eq(g.state, Guard.State.INCAPACITATED, "out after phase %d" % (phase + 1))
		assert_eq(g.incapacitated_remaining, 2 - phase, "remaining after phase %d" % (phase + 1))
	_phase(m)
	assert_eq(g.state, Guard.State.SEARCH, "recovers after phase 3")
	assert_eq(g.facing, Vector2i.RIGHT, "did not act in the recovery phase")
	_phase(m)
	assert_eq(g.facing, Vector2i.DOWN, "acts normally from the next phase (looks around)")


## Revised after the M5B playtest: the player may step over incapacitated guards (see
## test_downed_guards.gd); guards still cannot pass them.
func test_downed_guard_blocks_guards_but_not_the_player() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(2, 1), Vector2i.RIGHT)])
	m.use_equipment(TAKEDOWN, Vector2i(2, 1))
	m.state.ap = 3 # setup
	assert_true(m.sprint(Vector2i.RIGHT, 2).ok, "the player sprints over the taken-down guard")
	assert_eq(m.state.player_pos, Vector2i(3, 1), "past it")
	var c := Mission.new(CORRIDOR, null, [
		guard_spec(1, Vector2i(4, 2), Vector2i.LEFT),
		guard_spec(2, Vector2i(6, 2), Vector2i.LEFT, [Vector2i(1, 2)]),
	])
	c.state.guards[0].state = Guard.State.INCAPACITATED
	c.state.guards[0].incapacitated_remaining = 3
	for phase in 2:
		_phase(c)
		assert_eq(c.state.guards[1].pos.x >= 5, true, "patrolling guard cannot pass the incapacitated one (phase %d)" % phase)


func test_recovery_grants_no_hidden_information() -> void:
	# Guard faces right, player stuns it from behind at distance 2, then slips away out of sight.
	var m := room_mission(Vector2i(2, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m.use_equipment(STUN, Vector2i(4, 3))
	m.move(Vector2i.UP, WALK) # (2,2): walking noise, but the guard cannot hear
	_phase(m)
	m.move(Vector2i.UP, WALK) # (2,1)
	m.move(Vector2i.LEFT, WALK) # (1,1)
	m.end_turn()
	m.run_enemy_phase()
	assert_eq(g.state, Guard.State.SEARCH, "recovered into Search")
	assert_eq(g.target, Vector2i(4, 3), "searches its own surroundings")
	assert_true(g.target != m.state.player_pos, "no knowledge of the player's position")
	assert_true(not g.sees_player, "player unseen")
	assert_eq(count_events(m, "recover"), 1, "recovery logged")


func test_restart_restores_inventory_and_guards() -> void:
	var guards := [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT), guard_spec(2, Vector2i(3, 1), Vector2i.UP)]
	var fresh := room_mission(Vector2i(3, 3), guards).state.to_dict()
	var m := room_mission(Vector2i(3, 3), guards)
	assert_true(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).ok, "takedown G1")
	assert_true(m.use_equipment(STUN, Vector2i(3, 1)).ok, "stun G2")
	_phase(m)
	assert_true(m.use_equipment(DECOY, Vector2i(2, 3)).ok, "decoy")
	assert_eq([m.state.decoy_charges, m.state.stun_charges], [1, 0], "precondition: inventory spent")
	assert_true(m.state.to_dict() != fresh, "precondition: state changed")
	m.restart()
	assert_eq(m.state.to_dict(), fresh, "inventory, guard states, timers and events restored")


func test_equipment_is_optional_for_completion() -> void:
	var m := Mission.new()
	assert_eq(StealthRoute.play(m), -1, "reference route accepted")
	assert_true(m.state.mission_complete, "mission complete")
	assert_eq(m.state.decoy_charges, 2, "no decoy used")
	assert_eq(m.state.stun_charges, 1, "no stun used")
	assert_eq(count_events(m, "incapacitated"), 0, "no takedowns")


func test_identical_equipment_sequences_are_deterministic() -> void:
	var results: Array[Dictionary] = []
	for run in 2:
		var m := room_mission(Vector2i(3, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT, [Vector2i(7, 3), Vector2i(4, 3)]), guard_spec(2, Vector2i(6, 1), Vector2i.UP)])
		m.use_equipment(TAKEDOWN, Vector2i(4, 3))
		m.use_equipment(DECOY, Vector2i(3, 1))
		for i in 4:
			_phase(m)
		m.use_equipment(DECOY, Vector2i(1, 3))
		_phase(m)
		results.append(m.state.to_dict())
	assert_eq(results[1], results[0], "identical final state, including events")
