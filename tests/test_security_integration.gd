extends "res://tests/test_case.gd"
## M3B integration on the playable security facility: structured security feed (M4-ready),
## hidden-position protection, rollback boundaries, restart and determinism
## (acceptance criteria 18, 20, 21, 22, 23).

const ActionResult = preload("res://core/action_result.gd")
const MissionState = preload("res://core/mission_state.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")

const StealthRoute = preload("res://tests/stealth_route.gd")

const FEED_KEYS := ["alert_from", "alert_to", "id", "phase", "pos", "reporter", "turn", "type"]


func _facility() -> Mission:
	return Mission.new(SecurityFacility.LAYOUT, null, SecurityFacility.GUARDS, SecurityFacility.CAMERAS)


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


## A deterministic, eventful sequence: door use, a camera sighting and a decoy.
func _messy(m: Mission) -> void:
	m.move(Vector2i.DOWN) # (1,2)
	m.move(Vector2i.DOWN) # (1,3)
	m.move(Vector2i.DOWN) # (1,4)
	_phase(m)
	m.move(Vector2i.DOWN) # (1,5)
	m.move(Vector2i.DOWN) # (1,6): in CAM1's view
	m.use_equipment(ActionSystem.Equipment.DECOY, Vector2i(4, 6))
	_phase(m)
	m.move(Vector2i.UP)
	m.move(Vector2i.UP)
	m.move(Vector2i.RIGHT) # into the wall at (2,4): rejected, part of the fixed sequence
	_phase(m)


func test_security_feed_is_structured_and_ordered() -> void:
	var m := _facility()
	_messy(m)
	var feed := m.security_feed()
	assert_true(feed.size() >= 3, "events recorded (%d)" % feed.size())
	var last_id := 0
	for e in feed:
		var keys: Array = e.keys()
		keys.sort()
		assert_eq(keys, FEED_KEYS, "structured fields only, no player-facing text (%s)" % e["type"])
		assert_true(e["id"] > last_id, "deterministic increasing order")
		last_id = e["id"]
	var types := feed.map(func(e: Dictionary) -> String: return e["type"])
	assert_true(types.has("camera_sighting"), "camera sighting present")
	assert_true(types.has("alert_change"), "alert change present")
	assert_true(not types.has("gear") and not types.has("incapacitated"), "player-only events excluded")


func test_feed_never_contains_unobserved_player_position() -> void:
	# Quiet movement in the unwatched west wing, then closing the corridor door with nobody near.
	var m := _facility()
	var visited: Array[Vector2i] = [m.state.player_pos]
	m.move(Vector2i.RIGHT, QUIET)
	visited.append(m.state.player_pos)
	_phase(m)
	m.move(Vector2i.RIGHT, QUIET)
	visited.append(m.state.player_pos)
	_phase(m)
	m.move(Vector2i.RIGHT, QUIET) # (4,1)
	visited.append(m.state.player_pos)
	_phase(m)
	m.move(Vector2i.DOWN, QUIET)
	visited.append(m.state.player_pos)
	_phase(m)
	m.move(Vector2i.DOWN, QUIET) # (4,3)
	visited.append(m.state.player_pos)
	_phase(m)
	m.move(Vector2i.DOWN, QUIET) # (4,4): next to the corridor door
	visited.append(m.state.player_pos)
	assert_true(m.interact_door(Vector2i(5, 4)).ok, "close the corridor door")
	var feed := m.security_feed()
	assert_eq(m.state.alert_level, MissionState.Alert.NORMAL, "precondition: never noticed")
	for e in feed:
		assert_true(e["pos"] == null or not visited.has(e["pos"]), "no hidden player position in %s" % e["type"])
	var doors := feed.filter(func(e: Dictionary) -> bool: return e["type"] == "door")
	assert_eq(doors.size(), 1, "the door change is security information")
	assert_eq(doors[0]["pos"], Vector2i(5, 4), "reported at the door, not the player")
	assert_eq(doors[0]["reporter"], "door sensor", "no actor identity")


func test_security_consequences_are_irreversible() -> void:
	var m := _facility()
	m.move(Vector2i.DOWN)
	m.move(Vector2i.DOWN)
	m.move(Vector2i.DOWN) # (1,4): safe
	_phase(m)
	m.move(Vector2i.DOWN) # (1,5): safe
	assert_eq(m.undo_depth(), 1, "safe move recorded")
	m.move(Vector2i.DOWN) # (1,6): CAM1 observes
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "locked by the camera observation")
	var alert := m.state.alert_level
	var events := m.state.events.size()
	m.undo_move()
	assert_eq([m.state.alert_level, m.state.events.size()], [alert, events], "undo attempts erase nothing")


func test_safe_rollback_still_works_on_the_facility() -> void:
	var m := _facility()
	var start := m.state.to_dict()
	m.move(Vector2i.RIGHT, QUIET)
	m.sprint(Vector2i.DOWN, 1)
	assert_eq(m.undo_depth(), 2, "two safe actions")
	m.undo_move()
	m.undo_move()
	assert_eq(m.state.to_dict(), start, "exact pre-action state, doors and cameras included")


func test_restart_restores_doors_cameras_alert_and_discovery() -> void:
	var fresh := _facility().state.to_dict()
	var m := _facility()
	_messy(m)
	assert_true(m.state.to_dict() != fresh, "precondition: state changed")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "precondition: confirmed intrusion")
	m.restart()
	assert_eq(m.state.to_dict(), fresh, "doors, cameras, alert, guards and events restored")
	assert_eq(m.map.door_state(Vector2i(10, 5)), MissionMap.DoorState.CLOSED, "map queries see restored doors")


func test_restart_restores_door_states() -> void:
	var m := _facility()
	m.state.player_pos = Vector2i(4, 4) # setup: stand by the corridor door
	m.interact_door(Vector2i(5, 4))
	assert_eq(m.map.door_state(Vector2i(5, 4)), MissionMap.DoorState.CLOSED, "closed by the player")
	m.restart()
	assert_eq(m.map.door_state(Vector2i(5, 4)), MissionMap.DoorState.OPEN, "restored to open")


func test_mission_completable_without_detection() -> void:
	var m := _facility()
	var route := StealthRoute.SECURITY_ROUTE
	for i in route.size():
		assert_eq(StealthRoute.play_route(m, route, 1, i), -1, "command %d (%s) accepted" % [i, route[i]])
		assert_true(m.state.alert_level != MissionState.Alert.CONFIRMED, "never confirmed intrusion (after command %d)" % i)
	assert_true(m.state.mission_complete, "mission complete")
	assert_eq(count_events(m, "spotted") + count_events(m, "camera"), 0, "never seen by guards or cameras")
	assert_eq([m.state.decoy_charges, m.state.stun_charges], [2, 1], "no equipment used")
	assert_eq(count_events(m, "incapacitated"), 0, "no takedowns")


func test_identical_sequences_are_deterministic() -> void:
	var a := _facility()
	var b := _facility()
	_messy(a)
	_messy(b)
	assert_eq(a.state.to_dict(), b.state.to_dict(), "identical outcomes, including events")
	assert_eq(a.security_feed(), b.security_feed(), "identical security feed")
