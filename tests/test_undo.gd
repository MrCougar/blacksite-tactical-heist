extends "res://tests/test_case.gd"
## M3A.1: 4 AP default budget and turn-local movement rollback (acceptance criteria 1-19).

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")

const DECOY := ActionSystem.Equipment.DECOY

## Tiny borderless layout: spawn (0,0), terminal (2,0), extraction (2,1).
const TINY: Array[String] = ["S.T", "..E"]


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


# --- AP budget ---------------------------------------------------------------------------------

func test_default_budget_is_four() -> void:
	assert_eq(GameRules.new().ap_per_turn, 4, "GameRules default")
	var m := Mission.new()
	assert_eq(m.state.ap, 4, "starting AP")
	m.move(Vector2i.RIGHT)
	_phase(m)
	assert_eq(m.state.ap, 4, "replenished AP")


func test_action_costs_unchanged() -> void:
	var r := GameRules.new()
	assert_eq([r.walk_cost, r.quiet_cost, r.sprint_cost, r.terminal_cost], [1, 2, 2, 2], "movement and terminal costs")
	assert_eq([r.decoy_cost, r.stun_cost, r.takedown_cost], [1, 2, 2], "equipment costs")
	assert_eq([r.move_patrol, r.move_investigate, r.move_pursue, r.move_search], [1, 1, 2, 2], "guard movement unchanged")
	assert_eq([r.vision_range, r.decoy_charges, r.stun_charges, r.stun_duration, r.takedown_duration], [5.0, 2, 1, 2, 3], "detection, inventory, durations unchanged")


func test_configurable_three_ap_budget() -> void:
	var m := room_mission(Vector2i(1, 1), [], rules_with_ap(LEGACY_AP))
	assert_eq(m.state.ap, 3, "3 AP start")
	for i in 3:
		assert_true(m.move(Vector2i.RIGHT).ok, "walk %d" % (i + 1))
	assert_eq(m.move(Vector2i.RIGHT).code, ActionResult.Code.INSUFFICIENT_AP, "fourth walk rejected")
	_phase(m)
	assert_eq(m.state.ap, 3, "replenished to 3")


# --- Safe movement rollback ----------------------------------------------------------------

func test_safe_walk_undo_restores_exact_state() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	var before := m.state.to_dict()
	assert_true(m.move(Vector2i.RIGHT).ok, "walk")
	assert_true(m.can_undo(), "undo available")
	assert_true(m.undo_move().ok, "undo accepted")
	assert_eq(m.state.to_dict(), before, "exact pre-action state")
	assert_true(not m.can_undo(), "history empty")


func test_sequential_undo_in_reverse_order() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m.move(Vector2i.RIGHT) # (2,1)
	m.move(Vector2i.DOWN) # (2,2)
	m.move(Vector2i.RIGHT) # (3,2)
	assert_eq(m.undo_depth(), 3, "three entries")
	m.undo_move()
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(2, 2), 2], "first undo")
	m.undo_move()
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(2, 1), 3], "second undo")
	m.undo_move()
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(1, 1), 4], "third undo")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "nothing left")


func test_quiet_move_undo_restores_two_ap() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m.move(Vector2i.RIGHT, QUIET)
	assert_eq(m.state.ap, 2, "quiet cost 2")
	m.undo_move()
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(1, 1), 4], "position and 2 AP restored")


func test_sprint_undo_restores_whole_action() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m.sprint(Vector2i.RIGHT, 3)
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(4, 1), 2], "sprinted 3 tiles for 2 AP")
	assert_eq(m.undo_depth(), 1, "one entry for the whole sprint")
	m.undo_move()
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(1, 1), 4], "entire sprint and its AP restored")


func test_backward_walk_is_not_undo() -> void:
	var walked := room_mission(Vector2i(1, 1), [])
	walked.move(Vector2i.RIGHT)
	walked.move(Vector2i.LEFT)
	assert_eq([walked.state.player_pos, walked.state.ap], [Vector2i(1, 1), 2], "walking back costs AP")
	assert_eq(walked.undo_depth(), 2, "both walks are separate undoable actions")
	var undone := room_mission(Vector2i(1, 1), [])
	undone.move(Vector2i.RIGHT)
	undone.undo_move()
	assert_eq([undone.state.player_pos, undone.state.ap], [Vector2i(1, 1), 4], "undo refunds")


func test_extraction_without_files_is_reversible() -> void:
	var m := Mission.new(TINY, null, [])
	m.move(Vector2i.DOWN)
	m.move(Vector2i.RIGHT)
	m.move(Vector2i.RIGHT) # (2,1) = extraction, no files
	assert_true(not m.state.mission_complete, "no victory")
	assert_true(m.undo_move().ok, "stepping onto extraction without files can be undone")


# --- Irreversible boundaries ---------------------------------------------------------------

func test_detection_cannot_be_undone() -> void:
	# Guard (7,3) facing left: (2,1) unseen, (3,1) seen.
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 3), Vector2i.LEFT)])
	m.move(Vector2i.RIGHT) # safe
	assert_eq(m.undo_depth(), 1, "safe walk recorded")
	var result := m.move(Vector2i.RIGHT) # spotted
	assert_true(result.message.contains("Locked in: G1 spotted you"), "feedback explains the lock")
	assert_true(not m.can_undo(), "nothing undoable, including the earlier safe walk")
	var before := m.state.to_dict()
	var undo := m.undo_move()
	assert_eq(undo.code, ActionResult.Code.NOTHING_TO_UNDO, "undo rejected")
	assert_true(undo.message.contains("spotted"), "reason given")
	assert_eq(m.state.to_dict(), before, "rejected undo changes nothing")


func test_noise_response_cannot_be_undone() -> void:
	var m := room_mission(Vector2i(3, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	m.move(Vector2i.RIGHT) # (4,1): heard
	assert_eq(m.state.guards[0].state, Guard.State.INVESTIGATE, "guard reacted")
	assert_true(not m.can_undo(), "locked")
	assert_true(m.undo_locked_reason().contains("G1 reacted"), "reason names the guard")


func test_pursuit_location_update_cannot_be_undone() -> void:
	# Guard (6,3) facing left already pursues the player at (2,3).
	var m := room_mission(Vector2i(2, 3), [guard_spec(1, Vector2i(6, 3), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_eq(g.state, Guard.State.PURSUE, "precondition: pursuing")
	m.move(Vector2i.UP) # (2,2): still in view; the guard's knowledge updates
	assert_eq(g.state, Guard.State.PURSUE, "still pursuing (no state change)")
	assert_eq(g.target, Vector2i(2, 2), "knowledge updated")
	assert_true(not m.can_undo(), "locked")
	assert_true(m.undo_locked_reason().contains("information about you changed"), "reason")


func test_sprint_with_mid_sprint_event_is_committed_whole() -> void:
	# Detection on step 2 stops the sprint.
	var seen := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 3), Vector2i.LEFT)])
	seen.sprint(Vector2i.RIGHT, 3)
	assert_eq(seen.state.player_pos, Vector2i(3, 1), "stopped on detection")
	assert_true(not seen.can_undo(), "whole sprint committed")
	# Noise heard on step 2 (no detection): the sprint completes and is committed whole.
	var heard := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 1), Vector2i.RIGHT)])
	heard.move(Vector2i.DOWN)
	heard.move(Vector2i.UP)
	heard.sprint(Vector2i.RIGHT, 3)
	assert_eq(heard.state.player_pos, Vector2i(4, 1), "sprint completed")
	assert_true(not heard.can_undo(), "sprint and earlier walks committed")
	assert_eq(heard.state.guards[0].state, Guard.State.INVESTIGATE, "noise consequence kept")


func test_equipment_locks_preceding_movement() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT)])
	m.move(Vector2i.DOWN)
	assert_true(m.use_equipment(DECOY, Vector2i(4, 2)).ok, "decoy")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "earlier walk locked")
	assert_eq(m.state.player_pos, Vector2i(1, 2), "position kept")
	assert_eq(m.undo_locked_reason(), "Equipment used", "reason")


func test_takedown_is_irreversible() -> void:
	var m := room_mission(Vector2i(2, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)])
	m.move(Vector2i.RIGHT, QUIET) # (3,3): directly behind the guard; silent, so safe
	assert_eq(m.undo_depth(), 1, "safe approach recorded")
	assert_true(m.use_equipment(ActionSystem.Equipment.TAKEDOWN, Vector2i(4, 3)).ok, "takedown")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "approach locked by the takedown")
	assert_eq(m.state.guards[0].state, Guard.State.INCAPACITATED, "takedown stands")


func test_objective_locks_preceding_movement() -> void:
	var m := Mission.new(TINY, null, [])
	m.move(Vector2i.RIGHT) # (1,0), next to the terminal
	assert_true(m.interact_terminal().ok, "files acquired")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "earlier walk locked")
	assert_eq(m.undo_locked_reason(), "Research files acquired", "reason")


func test_safe_movement_after_boundary_is_reversible() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT)])
	m.move(Vector2i.DOWN) # locked by the decoy
	m.use_equipment(DECOY, Vector2i(4, 2)) # AP 2, charge 1, guard investigates
	var after_decoy := m.state.to_dict()
	m.move(Vector2i.DOWN) # (1,3) safe
	assert_eq(m.undo_depth(), 1, "only the post-boundary walk")
	assert_true(m.undo_move().ok, "undo the post-boundary walk")
	assert_eq(m.state.to_dict(), after_decoy, "back exactly to the boundary")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "cannot cross the boundary")
	assert_eq(m.state.decoy_charges, 1, "charge not refunded")
	assert_eq(m.state.guards[0].state, Guard.State.INVESTIGATE, "guard response not erased")


func test_end_turn_clears_history() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m.move(Vector2i.RIGHT)
	m.end_turn()
	assert_eq(m.undo_move().code, ActionResult.Code.NOT_PLAYER_PHASE, "unavailable in the enemy phase")
	m.run_enemy_phase()
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "previous turn's movement gone")
	assert_eq(m.state.player_pos, Vector2i(2, 1), "position kept")


# --- Abuse and validation ------------------------------------------------------------------

func test_invalid_actions_create_no_entries() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m.move(Vector2i.LEFT) # wall
	m.move(Vector2i(1, 1)) # diagonal
	m.sprint(Vector2i.UP, 2) # wall
	m.sprint(Vector2i.RIGHT, 5) # bad distance
	assert_eq(m.undo_depth(), 0, "no entries")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "nothing to undo")


func test_undo_never_exceeds_budget() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	for i in 4:
		m.move(Vector2i.RIGHT if i % 2 == 0 else Vector2i.LEFT)
	assert_eq(m.state.ap, 0, "budget spent")
	for i in 10:
		m.undo_move()
		assert_true(m.state.ap <= m.rules.ap_per_turn, "AP within budget after undo %d" % (i + 1))
	assert_eq(m.state.ap, 4, "exactly the budget after undoing everything")
	assert_eq(m.state.player_pos, Vector2i(1, 1), "back at the start")


func test_restart_clears_rollback_state() -> void:
	var m := room_mission(Vector2i(3, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	m.move(Vector2i.RIGHT) # heard: locked
	m.move(Vector2i.DOWN)
	m.restart()
	assert_eq(m.undo_depth(), 0, "no entries")
	assert_eq(m.undo_locked_reason(), "", "no lock reason")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "nothing to undo")


func test_undo_unavailable_after_victory_and_defeat() -> void:
	var won := Mission.new(TINY, null, [])
	won.move(Vector2i.RIGHT)
	won.interact_terminal() # 3 of 4 AP used
	won.move(Vector2i.DOWN)
	_phase(won)
	won.move(Vector2i.RIGHT) # onto extraction with the files
	assert_true(won.state.mission_complete, "won")
	assert_eq(won.undo_move().code, ActionResult.Code.MISSION_OVER, "no undo after victory")
	# Defeat: newly detected adjacent, then one more turn standing still.
	var lost := room_mission(Vector2i(4, 5), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	lost.move(Vector2i.UP)
	lost.move(Vector2i.LEFT)
	lost.move(Vector2i.UP)
	_phase(lost)
	_phase(lost)
	assert_true(lost.state.mission_failed, "captured")
	assert_eq(lost.undo_move().code, ActionResult.Code.MISSION_OVER, "no undo after defeat")


func test_undo_sequences_are_deterministic() -> void:
	var results: Array[Dictionary] = []
	for run in 2:
		var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT, [Vector2i(6, 1), Vector2i(6, 4)])])
		m.move(Vector2i.RIGHT)
		m.sprint(Vector2i.DOWN, 2)
		m.undo_move()
		m.move(Vector2i.DOWN, QUIET)
		m.undo_move()
		m.undo_move()
		m.use_equipment(DECOY, Vector2i(3, 2))
		m.move(Vector2i.DOWN)
		m.undo_move()
		_phase(m)
		m.move(Vector2i.RIGHT)
		results.append(m.state.to_dict())
	assert_eq(results[1], results[0], "identical outcome")
