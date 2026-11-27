extends "res://tests/test_case.gd"
## M5D mouse movement (D-24): clicks move with the same commands, validation and AP as the
## keyboard; paths stop at the AP limit, at refusals and when anything reacts; sprint is a straight
## line; clicking an adjacent closed door uses it; hover previews the path.

const MAIN_SCENE := "res://scenes/main.tscn"
const MainScript = preload("res://scenes/main.gd")

## Closed door at (4,2); spawn (3,2) next to it.
const DIVIDED: Array[String] = [
	"#########",
	"#...#...#",
	"#..SD...#",
	"#...#...#",
	"#...#...#",
	"#T..#..E#",
	"#########",
]


func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.level_id = "greybox" # spawn (1,1)
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _close(main: Control) -> void:
	main.queue_free()
	await tree.process_frame


func test_click_walks_the_shortest_path_step_by_step() -> void:
	var main := _launch()
	var m: Mission = main.mission
	main._click_move(Vector2i(3, 2))
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(3, 2), 1], "three walked tiles, 1 AP each")
	assert_eq(m.undo_depth(), 3, "each step is an ordinary, undoable move")
	var q := _launch()
	q._select_mode(MainScript.Mode.QUIET)
	q._click_move(Vector2i(3, 1))
	assert_eq([q.mission.state.player_pos, q.mission.state.ap], [Vector2i(3, 1), 0], "quiet: 2 AP per tile")
	await _close(main)
	await _close(q)


func test_click_beyond_ap_stops_and_explains() -> void:
	var main := _launch()
	var m: Mission = main.mission
	main._on_map_tile_hovered(Vector2i(1, 8))
	assert_eq([main._map_view.move_preview.size(), main._map_view.move_preview_reach], [7, 4], "preview: 7 tiles, 4 this turn")
	main._click_move(Vector2i(1, 8))
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(1, 5), 0], "walked as far as the AP allows")
	assert_true(main._log_label.text.contains("Out of AP: 3 tiles to go"), "explained")
	await _close(main)


func test_sprint_click_is_a_straight_line() -> void:
	var main := _launch()
	var m: Mission = main.mission
	main._select_mode(MainScript.Mode.SPRINT)
	var before: Dictionary = m.state.to_dict()
	main._click_move(Vector2i(2, 2))
	assert_eq(m.state.to_dict(), before, "diagonal sprint refused, nothing changed")
	assert_true(main._log_label.text.contains("straight line"), "refusal explained")
	main._click_move(Vector2i(4, 1))
	assert_eq([m.state.player_pos, m.state.ap], [Vector2i(4, 1), m.rules.ap_per_turn - m.rules.sprint_cost], "one sprint of 3 tiles")
	await _close(main)


func test_blocked_and_off_turn_clicks_change_nothing() -> void:
	var main := _launch()
	var m: Mission = main.mission
	var before: Dictionary = m.state.to_dict()
	main._click_move(Vector2i(5, 1)) # wall
	main._click_move(Vector2i(8, 2)) # the terminal, far away
	assert_eq(m.state.to_dict(), before, "unreachable tiles refused")
	main._on_map_tile_hovered(Vector2i(5, 1))
	assert_true(main._map_view.move_preview.is_empty(), "no preview for a wall")
	main.enemy_phase_delay = 10.0
	main._on_end_turn_pressed()
	var during: Dictionary = m.state.to_dict()
	main._click_move(Vector2i(2, 1))
	assert_eq(m.state.to_dict(), during, "no movement in the enemy phase")
	await _close(main)


func test_click_on_adjacent_closed_door_opens_it() -> void:
	var main := _launch()
	main.mission = Mission.new(DIVIDED) # logic-only swap (the map view keeps the old mission)
	var m: Mission = main.mission
	main._click_move(Vector2i(4, 2))
	assert_eq([m.map.door_state(Vector2i(4, 2)), m.state.ap], [MissionMap.DoorState.OPEN, m.rules.ap_per_turn - m.rules.door_cost], "door opened like E")
	main._click_move(Vector2i(5, 2))
	assert_eq(m.state.player_pos, Vector2i(5, 2), "then walk through")
	await _close(main)


func test_click_path_stops_when_something_reacts() -> void:
	var main := _launch()
	main.mission = room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(5, 3), Vector2i.UP)])
	var m: Mission = main.mission
	assert_eq(count_events(m, "spotted"), 0, "setup: unseen at the start")
	main._click_move(Vector2i(5, 1))
	assert_true(count_events(m, "spotted") >= 1, "setup: the guard sees the player on the way")
	assert_true(m.state.player_pos != Vector2i(5, 1), "movement stopped at the sighting (%s)" % m.state.player_pos)
	assert_true(main._log_label.text.contains("Stopped"), "explained")
	await _close(main)


func test_click_and_keys_give_identical_state() -> void:
	var by_mouse := _launch()
	var by_keys := _launch()
	var path: Array[Vector2i] = by_mouse.click_path(Vector2i(4, 4))
	var steps: int = by_mouse.affordable_steps(path)
	assert_true(steps > 0 and steps < path.size(), "setup: a path longer than this turn's AP")
	by_mouse._click_move(Vector2i(4, 4))
	var pos := Vector2i(1, 1)
	for t in path.slice(0, steps):
		by_keys._move(t - pos)
		pos = t
	assert_eq(by_mouse.mission.state.to_dict(), by_keys.mission.state.to_dict(), "same commands, same result (ROADMAP M5 criterion 6)")
	await _close(by_mouse)
	await _close(by_keys)