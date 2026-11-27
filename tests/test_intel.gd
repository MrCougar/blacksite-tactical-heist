extends "res://tests/test_case.gd"
## Optional security intelligence (D-38, D-40): adjacency, AP cost, single collection, irreversible
## for movement rollback, restart, victory unaffected; HUD, banner and results in the main scene.

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")
const StealthRoute = preload("res://tests/stealth_route.gd")
const MAIN_SCENE := "res://scenes/main.tscn"

## Intel cabinet at (3,2); the player starts at (1,1), diagonal tile (2,1), adjacent tile (2,2).
const OFFICE: Array[String] = [
	"#########",
	"#S......#",
	"#..I....#",
	"#.......#",
	"#.......#",
	"#T.....E#",
	"#########",
]


func test_map_parses_intel() -> void:
	var m := Mission.new(OFFICE)
	assert_eq([m.load_error, m.map.has_intel, m.map.intel], ["", true, Vector2i(3, 2)], "intel tile")
	assert_true(not m.map.is_walkable(Vector2i(3, 2)), "cabinet is not walkable")
	var two := OFFICE.duplicate()
	two[3] = "#..I....#"
	assert_true(MissionMap.new().load_layout(two).contains("at most one 'I'"), "at most one cabinet")
	assert_true(not Mission.new(ROOM).map.has_intel, "levels without intel")


func test_requires_orthogonal_adjacency() -> void:
	var m := Mission.new(OFFICE)
	assert_eq(m.interact_intel().code, ActionResult.Code.NOT_ADJACENT, "far away")
	m.move(Vector2i.RIGHT, WALK)
	var ap := m.state.ap
	var r := m.interact_intel()
	assert_eq([r.code, m.state.ap, m.state.intel_acquired], [ActionResult.Code.NOT_ADJACENT, ap, false], "diagonal refused, nothing spent")


func test_collects_for_two_ap_once() -> void:
	var m := Mission.new(OFFICE)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.DOWN, WALK)
	assert_eq(m.state.ap, 2, "two AP left")
	var r := m.interact_intel()
	assert_true(r.ok, "collected")
	assert_eq([m.state.ap, m.state.intel_acquired, count_events(m, "intel")], [0, true, 1], "2 AP, flag, event")
	var again := m.interact_intel()
	assert_eq([again.code, m.state.ap, count_events(m, "intel")], [ActionResult.Code.ALREADY_ACQUIRED, 0, 1], "second attempt refused before the AP check")
	m.end_turn()
	m.run_enemy_phase()
	assert_eq(m.interact_intel().code, ActionResult.Code.ALREADY_ACQUIRED, "still refused next turn")
	assert_eq(m.state.ap, m.rules.ap_per_turn, "nothing spent")


func test_insufficient_ap_rejected() -> void:
	var m := Mission.new(OFFICE)
	m.move(Vector2i.DOWN, WALK) # (1,2)
	m.move(Vector2i.DOWN, WALK) # (1,3)
	m.move(Vector2i.RIGHT, WALK) # (2,3)
	m.move(Vector2i.UP, WALK) # (2,2), 0 AP
	var r := m.interact_intel()
	assert_eq([r.code, m.state.intel_acquired], [ActionResult.Code.INSUFFICIENT_AP, false], "needs 2 AP")


func test_rejected_outside_player_phase_and_after_end() -> void:
	var m := Mission.new(OFFICE)
	m.end_turn()
	assert_eq(m.interact_intel().code, ActionResult.Code.NOT_PLAYER_PHASE, "enemy phase")
	var none := Mission.new(ROOM)
	assert_true(not none.interact_intel().ok, "no cabinet in the level")


func test_collection_is_an_irreversible_boundary() -> void:
	var m := Mission.new(OFFICE)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.DOWN, WALK)
	assert_true(m.can_undo(), "moves undoable before")
	m.interact_intel()
	assert_true(not m.can_undo(), "earlier moves locked after collecting (D-40)")
	assert_true(not m.undo_locked_reason().is_empty(), "lock explained")
	assert_true(not m.undo_move().ok, "undo refused")
	assert_true(m.state.intel_acquired, "intel kept")


func test_restart_clears_intel() -> void:
	var m := Mission.new(OFFICE)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.DOWN, WALK)
	m.interact_intel()
	m.restart()
	assert_eq([m.state.intel_acquired, count_events(m, "intel")], [false, 0], "reset")
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.DOWN, WALK)
	assert_true(m.interact_intel().ok, "collectable again after restart")


func test_intel_does_not_satisfy_primary_objective() -> void:
	var m := Mission.new(OFFICE)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.DOWN, WALK)
	m.interact_intel()
	assert_true(not m.state.files_acquired and not m.state.mission_complete, "files still required")


# --- Main scene ------------------------------------------------------------------------------

func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _key(main: Control, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func _log_text(main: Control) -> String:
	return "\n".join(main._log)


func test_scene_win_with_intel_shows_status_and_results() -> void:
	var main := _launch()
	assert_true(main._intel_label.visible and main._intel_label.text.contains("NOT COLLECTED"), "HUD shows the optional objective")
	assert_true(main._objective_label.text.contains("Optional: INTEL"), "objective line mentions it")
	var route: Array[String] = StealthRoute.RESEARCH_INTEL_ROUTE
	var n := route.find("N")
	assert_eq(StealthRoute.play_route(main.mission, route, n), -1, "approach accepted")
	assert_true(main._interact_button.text.contains("Collect intel"), "E is offered for the intel (%s)" % main._interact_button.text)
	_key(main, KEY_E)
	assert_true(main.mission.state.intel_acquired, "E collects")
	assert_true(main._intel_label.text.contains("COLLECTED") and not main._intel_label.text.contains("NOT"), "HUD updated")
	assert_true(not main._interact_button.text.contains("intel"), "no longer offered once collected")
	assert_true(_log_text(main).contains("[INTEL]"), "intel event logged")
	assert_eq(StealthRoute.play_route(main.mission, route, -1, n + 1), -1, "rest of the route accepted")
	assert_true(main._status_label.text.contains("MISSION COMPLETE") and main._status_label.text.contains("intel collected"), "victory banner with intel")
	assert_true(_log_text(main).contains("[RESULT] Files extracted. Optional intel: collected"), "results line")
	main.queue_free()
	await tree.process_frame


func test_scene_win_without_intel_and_restart() -> void:
	var main := _launch()
	assert_eq(StealthRoute.play_route(main.mission, StealthRoute.RESEARCH_ROUTE), -1, "primary route")
	assert_true(main._status_label.text.contains("intel not collected"), "victory banner without intel")
	assert_true(_log_text(main).contains("Optional intel: not collected"), "results line")
	assert_eq(_log_text(main).count("[RESULT]"), 1, "results logged once")
	_key(main, KEY_R)
	assert_true(main._intel_label.text.contains("NOT COLLECTED"), "restart resets HUD")
	assert_true(not _log_text(main).contains("[RESULT]"), "log cleared on restart")
	main.queue_free()
	await tree.process_frame


func test_scene_interaction_denied_away_from_objects() -> void:
	var main := _launch()
	assert_true(main._interact_button.disabled, "nothing to interact with at the spawn")
	main._on_interact_pressed()
	assert_true(_log_text(main).contains("[DENIED] Nothing to interact with here"), "explained when nothing is adjacent")
	main.queue_free()
	await tree.process_frame

