extends "res://tests/test_case.gd"
## Rotating cameras (D-36, D-40): sequence cycling at the end of the enemy phase, coverage and
## detection re-evaluated right after a rotation, next-facing preview, restart, stationary cameras
## unchanged, immediate detection during movement, player-phase undo unaffected.

const MissionState = preload("res://core/mission_state.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")

## Camera in the middle of ROOM at (4,3), cycling up -> down -> left.
const CAM_ROT := {"id": 1, "pos": Vector2i(4, 3), "facing": Vector2i.UP, "sequence": [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]}


func _room(spawn: Vector2i, cameras: Array) -> Mission:
	var rows := ROOM.duplicate()
	rows[1] = "#.......#"
	var row: String = rows[spawn.y]
	rows[spawn.y] = row.substr(0, spawn.x) + "S" + row.substr(spawn.x + 1)
	return Mission.new(rows, null, [], cameras)


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func test_sequence_cycles_one_step_per_enemy_phase() -> void:
	var m := _room(Vector2i(7, 1), [CAM_ROT])
	var cam = m.state.cameras[0]
	assert_true(cam.is_rotating(), "rotating camera")
	assert_eq([cam.facing, cam.next_facing()], [Vector2i.UP, Vector2i.DOWN], "starts on the first facing; next shown")
	var facings := []
	for i in 4:
		m.end_turn()
		assert_eq(cam.facing, facings[-1] if not facings.is_empty() else Vector2i.UP, "no rotation before the enemy phase runs")
		m.run_enemy_phase()
		facings.append(cam.facing)
	assert_eq(facings, [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN], "cycles through the sequence")
	assert_eq(cam.next_facing(), Vector2i.LEFT, "next facing follows the sequence")


func test_coverage_updates_after_rotation() -> void:
	var m := _room(Vector2i(7, 1), [CAM_ROT])
	var cam = m.state.cameras[0]
	var down := Perception.visible_tiles(m.map, cam.pos, Vector2i.DOWN, 5.0, 90.0)
	assert_eq(m.camera_next_tiles(cam), down, "preview of the next coverage")
	_phase(m)
	assert_eq(m.camera_tiles(cam), down, "coverage follows the new facing")


func test_rotation_detects_player_immediately() -> void:
	# The player hides behind the camera; the rotation at the end of the enemy phase turns it
	# toward them, and the sighting is evaluated at once (before the next player phase).
	var m := _room(Vector2i(4, 5), [CAM_ROT])
	var cam = m.state.cameras[0]
	m.end_turn()
	m.run_enemy_phase()
	assert_true(cam.sees_player, "camera sees the player right after rotating")
	assert_eq(count_events(m, "camera"), 1, "one camera report")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "camera sighting confirms the intrusion")
	assert_eq(m.state.phase, MissionState.Phase.PLAYER, "no capture by cameras; play continues")


func test_rotation_away_clears_sighting_without_new_report() -> void:
	var m := _room(Vector2i(4, 5), [CAM_ROT])
	var cam = m.state.cameras[0]
	_phase(m) # rotates to DOWN: sees player
	_phase(m) # rotates to LEFT: player out of view
	assert_true(not cam.sees_player, "no longer in view")
	assert_eq(count_events(m, "camera"), 1, "still a single report")


func test_movement_detection_stays_immediate() -> void:
	var m := _room(Vector2i(1, 4), [{"id": 1, "pos": Vector2i(4, 3), "facing": Vector2i.DOWN, "sequence": [Vector2i.DOWN, Vector2i.UP]}])
	m.move(Vector2i.RIGHT, WALK)
	assert_eq(count_events(m, "camera"), 0, "(2,4) is outside the cone")
	m.move(Vector2i.RIGHT, WALK)
	assert_eq(count_events(m, "camera"), 1, "seen during the player phase, at once")


func test_stationary_cameras_never_rotate() -> void:
	var m := _room(Vector2i(1, 1), [{"id": 1, "pos": Vector2i(8, 3), "facing": Vector2i.LEFT}])
	var cam = m.state.cameras[0]
	assert_true(not cam.is_rotating(), "no sequence")
	assert_eq(cam.next_facing(), Vector2i.LEFT, "next facing = current")
	for i in 3:
		_phase(m)
	assert_eq(cam.facing, Vector2i.LEFT, "unchanged")


func test_restart_resets_rotation() -> void:
	var m := _room(Vector2i(7, 1), [CAM_ROT])
	_phase(m)
	_phase(m)
	m.restart()
	var cam = m.state.cameras[0]
	assert_eq([cam.facing, cam.sequence_index], [Vector2i.UP, 0], "back to the first facing")


func test_player_phase_undo_is_unaffected() -> void:
	var m := _room(Vector2i(7, 1), [CAM_ROT])
	_phase(m)
	var cam = m.state.cameras[0]
	var facing: Vector2i = cam.facing
	m.move(Vector2i.LEFT, WALK)
	assert_true(m.can_undo(), "safe move can be undone with a rotating camera present")
	assert_true(m.undo_move().ok, "undo")
	assert_eq([m.state.player_pos, cam.facing], [Vector2i(7, 1), facing], "position restored; camera untouched in the player phase")


func test_invalid_sequences_are_rejected() -> void:
	# Validated by the security system's spawn directly, so no setup error is pushed to the log.
	var m := _room(Vector2i(7, 1), [])
	var one := [{"id": 1, "pos": Vector2i(4, 3), "facing": Vector2i.UP, "sequence": [Vector2i.UP]}]
	var four := [{"id": 1, "pos": Vector2i(4, 3), "facing": Vector2i.UP, "sequence": [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]}]
	var diag := [{"id": 1, "pos": Vector2i(4, 3), "facing": Vector2i.UP, "sequence": [Vector2i.UP, Vector2i(1, 1)]}]
	assert_true(m._security.spawn_cameras(one).contains("2 or 3"), "one facing rejected")
	assert_true(m._security.spawn_cameras(four).contains("2 or 3"), "four facings rejected")
	assert_true(m._security.spawn_cameras(diag).contains("non-cardinal"), "diagonal rejected")


func test_research_facility_mix() -> void:
	var m := Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)
	var rotating := 0
	for cam in m.state.cameras:
		if cam.is_rotating():
			rotating += 1
	assert_eq([m.state.cameras.size(), rotating], [5, 3], "three rotating, two stationary cameras (D-36)")
