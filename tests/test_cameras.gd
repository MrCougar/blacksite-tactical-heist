extends "res://tests/test_case.gd"
## Security cameras (D-09): shared perception, reports without hidden tracking, duplicate
## suppression, doors, no capture, rollback (M3B acceptance criteria 8, 9, 10, 20).

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")

## Camera on the east wall at (8,3), facing west, default range 5 / FOV 90.
const CAM_EAST := {"id": 1, "pos": Vector2i(8, 3), "facing": Vector2i.LEFT}

## Closed door at (4,2) between the west and east rooms; spawn (3,2) next to it.
const DIVIDED: Array[String] = [
	"#########",
	"#...#...#",
	"#..SD...#",
	"#...#...#",
	"#...#...#",
	"#T..#..E#",
	"#########",
]


func _room(spawn: Vector2i, guards: Array, cameras: Array) -> Mission:
	var rows := ROOM.duplicate()
	rows[1] = "#.......#"
	var row: String = rows[spawn.y]
	rows[spawn.y] = row.substr(0, spawn.x) + "S" + row.substr(spawn.x + 1)
	return Mission.new(rows, null, guards, cameras)


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func test_camera_coverage_uses_shared_perception() -> void:
	var m := _room(Vector2i(1, 1), [], [CAM_EAST])
	var cam = m.state.cameras[0]
	var expected := Perception.visible_tiles(m.map, Vector2i(8, 3), Vector2i.LEFT, 5.0, 90.0)
	assert_eq(m.camera_tiles(cam), expected, "overlay = shared vision rule")
	for y in m.map.height:
		for x in m.map.width:
			var t := Vector2i(x, y)
			if m.map.tile_at(t) != MissionMap.Tile.WALL:
				assert_eq(m._security.camera_sees(cam, t), expected.has(t), "detection = overlay at %s" % t)
	assert_true(expected.has(Vector2i(3, 3)), "5 tiles straight ahead (inclusive)")
	assert_true(not expected.has(Vector2i(2, 3)), "6 tiles: out of range")


func test_camera_detection_escalates_and_reports() -> void:
	# Guard (2,5) faces down at the wall and never sees the player.
	var m := _room(Vector2i(1, 1), [guard_spec(1, Vector2i(2, 5), Vector2i.DOWN)], [CAM_EAST])
	var g: Guard = m.state.guards[0]
	assert_eq(m.state.alert_level, MissionState.Alert.NORMAL, "normal at start")
	m.move(Vector2i.RIGHT, QUIET) # (2,1): 6.3 from the camera
	m.end_turn()
	m.run_enemy_phase()
	m.move(Vector2i.RIGHT, QUIET) # (3,1): 5.39
	m.move(Vector2i.RIGHT, QUIET) # (4,1): 4.47, inside the cone
	assert_eq(count_events(m, "camera"), 1, "camera sighting")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "confirmed intrusion")
	assert_true(m.state.alert_reason.contains("CAM1"), "reason names the camera")
	assert_eq(g.state, Guard.State.INVESTIGATE, "guard investigates the camera report")
	assert_eq(g.target, Vector2i(4, 1), "reported location")
	assert_true(not g.sees_player, "a camera report is not guard detection")
	assert_eq(g.detection_turn, -1, "no detection turn: cannot enable capture")


func test_duplicate_observations_are_not_rereported() -> void:
	var m := _room(Vector2i(4, 1), [guard_spec(1, Vector2i(2, 5), Vector2i.DOWN)], [CAM_EAST])
	assert_eq(count_events(m, "camera"), 1, "seen at spawn")
	for i in 3:
		_phase(m) # perception re-evaluated many times; the player has not moved
	assert_eq(count_events(m, "camera"), 1, "unchanged observation not reported again")
	m.move(Vector2i.RIGHT, QUIET) # (5,1): a genuinely new observation
	assert_eq(count_events(m, "camera"), 2, "new location reported")
	assert_eq(m.state.guards[0].target, Vector2i(5, 1), "security knowledge updated")


func test_camera_reports_do_not_track_hidden_movement() -> void:
	var m := _room(Vector2i(4, 1), [guard_spec(1, Vector2i(2, 5), Vector2i.DOWN)], [CAM_EAST])
	var g: Guard = m.state.guards[0]
	assert_eq(g.target, Vector2i(4, 1), "report at spawn")
	m.move(Vector2i.LEFT, QUIET) # (3,1): out of camera view
	assert_true(not m.state.cameras[0].sees_player, "camera lost the player")
	assert_eq(g.target, Vector2i(4, 1), "guard knowledge did not follow the hidden player")
	assert_eq(count_events(m, "camera"), 1, "no report while unseen")
	_phase(m)
	m.move(Vector2i.RIGHT, QUIET) # back to (4,1): a new observation after losing sight
	assert_eq(count_events(m, "camera"), 2, "re-entering view is a new observation")


func test_doors_block_camera_vision() -> void:
	var cam := {"id": 1, "pos": Vector2i(8, 2), "facing": Vector2i.LEFT}
	var m := Mission.new(DIVIDED, null, [], [cam])
	assert_true(not m.state.cameras[0].sees_player, "closed door hides the player")
	m.interact_door(Vector2i(4, 2))
	assert_true(m.state.cameras[0].sees_player, "opening the door is evaluated immediately")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "camera escalated")
	m.interact_door(Vector2i(4, 2))
	assert_true(not m.state.cameras[0].sees_player, "closing the door blocks the camera again")


func test_cameras_never_capture() -> void:
	var m := _room(Vector2i(7, 3), [], [CAM_EAST]) # right in front of the camera
	for i in 6:
		_phase(m)
	assert_true(not m.state.mission_failed, "no capture by a camera")
	assert_eq(count_events(m, "camera"), 1, "one report for an unchanged observation")


func test_camera_observation_is_irreversible() -> void:
	var m := _room(Vector2i(2, 1), [], [CAM_EAST])
	m.move(Vector2i.DOWN, QUIET) # (2,2): safe
	assert_eq(m.undo_depth(), 1, "safe move recorded")
	m.move(Vector2i.RIGHT) # (3,2): 5.10 away, still out of range
	m.move(Vector2i.RIGHT) # (4,2): seen
	assert_true(m.state.cameras[0].sees_player, "camera sees the player")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "locked")
	assert_true(m.undo_locked_reason().contains("camera"), "reason names the camera")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "consequence stays")
