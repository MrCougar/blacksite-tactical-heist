extends "res://tests/test_case.gd"
## Discovery of incapacitated guards (D-11, M3B): by guards and cameras, incident-only reports,
## one incident per episode, priority below player observations, doors (criteria 17, 18, 19).

const MissionState = preload("res://core/mission_state.gd")

const STUN := ActionSystem.Equipment.STUN
const TAKEDOWN := ActionSystem.Equipment.TAKEDOWN

## Closed door at (4,2) between the west and east rooms.
const DIVIDED: Array[String] = [
	"#########",
	"#...#...#",
	"#..SD...#",
	"#...#...#",
	"#...#...#",
	"#T..#..E#",
	"#########",
]


func _room(spawn: Vector2i, guards: Array, cameras: Array = [], rules: GameRules = null) -> Mission:
	var rows := ROOM.duplicate()
	rows[1] = "#.......#"
	var row: String = rows[spawn.y]
	rows[spawn.y] = row.substr(0, spawn.x) + "S" + row.substr(spawn.x + 1)
	return Mission.new(rows, rules, guards, cameras)


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func _events_of(m: Mission, type: String) -> Array:
	return m.state.events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_guard_discovers_incapacitated_guard() -> void:
	# Player (1,1) stuns G1 at (2,2). G2 at (6,2) faces west and sees (2,2) but not the player.
	var m := _room(Vector2i(1, 1), [guard_spec(1, Vector2i(2, 2), Vector2i.DOWN), guard_spec(2, Vector2i(6, 2), Vector2i.LEFT)])
	var g2: Guard = m.state.guards[1]
	assert_true(not g2.sees_player, "precondition: player hidden from G2")
	assert_true(m.use_equipment(STUN, Vector2i(2, 2)).ok, "stun G1")
	var found := _events_of(m, "discovery")
	assert_eq(found.size(), 1, "discovered immediately after the incapacitation")
	assert_eq([found[0]["reporter"], found[0]["pos"]], ["G2", Vector2i(2, 2)], "incident location, not the player")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "confirmed intrusion")
	assert_eq(g2.state, Guard.State.INVESTIGATE, "G2 investigates the incident")
	assert_eq(g2.target, Vector2i(2, 2), "at the incapacitated guard's tile")
	assert_eq(g2.info_source, Guard.InfoSource.DISCOVERY, "knowledge source recorded")
	assert_true(not g2.sees_player, "discovery is not a sighting")


func test_camera_discovers_incapacitated_guard() -> void:
	# Camera (8,3) facing west, range 4: sees G1 at (4,3) but not the player behind it at (3,3).
	var cam := {"id": 1, "pos": Vector2i(8, 3), "facing": Vector2i.LEFT, "range": 4.0}
	var m := _room(Vector2i(3, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)], [cam])
	assert_true(not m.state.cameras[0].sees_player, "precondition: player hidden")
	m.use_equipment(TAKEDOWN, Vector2i(4, 3))
	var found := _events_of(m, "discovery")
	assert_eq(found.size(), 1, "camera discovery")
	assert_eq([found[0]["reporter"], found[0]["pos"]], ["CAM1", Vector2i(4, 3)], "camera reports the incident tile")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "confirmed intrusion")


func test_one_incident_per_episode_and_new_episode_after_recovery() -> void:
	var cam := {"id": 1, "pos": Vector2i(8, 3), "facing": Vector2i.LEFT, "range": 4.0}
	var m := _room(Vector2i(3, 3), [guard_spec(1, Vector2i(4, 3), Vector2i.RIGHT)], [cam])
	var g: Guard = m.state.guards[0]
	m.use_equipment(TAKEDOWN, Vector2i(4, 3)) # 3 enemy phases
	for i in 3:
		m._guards.update_perception() # re-evaluated repeatedly while the guard stays down
	_phase(m)
	m.move(Vector2i.UP, QUIET) # player actions re-run perception too
	m.move(Vector2i.DOWN, QUIET)
	_phase(m)
	assert_eq(_events_of(m, "discovery").size(), 1, "still one incident while incapacitated")
	_phase(m)
	assert_eq(g.state, Guard.State.SEARCH, "recovered")
	assert_true(m.use_equipment(TAKEDOWN, Vector2i(4, 3)).ok, "taken down again (searching, player behind)")
	assert_eq(_events_of(m, "discovery").size(), 2, "a new episode is a new incident")


func test_discovery_never_overrides_player_observations() -> void:
	# The camera discovers stunned G1 at (2,2). G2 is pursuing (sees the player), G3 searches a
	# last-known position, G4 investigates a sighting report, G5 patrols.
	var cam := {"id": 1, "pos": Vector2i(0, 2), "facing": Vector2i.RIGHT, "range": 3.0}
	var m := _room(Vector2i(1, 4), [
		guard_spec(1, Vector2i(2, 2), Vector2i.DOWN),
		guard_spec(2, Vector2i(3, 4), Vector2i.LEFT),
		guard_spec(3, Vector2i(7, 1), Vector2i.UP),
		guard_spec(4, Vector2i(7, 3), Vector2i.RIGHT),
		guard_spec(5, Vector2i(6, 1), Vector2i.UP),
	], [cam])
	var gs := m.state.guards
	assert_true(gs[1].sees_player and gs[1].state == Guard.State.PURSUE, "precondition: G2 pursues")
	gs[2].state = Guard.State.SEARCH
	gs[2].target = Vector2i(5, 3)
	gs[2].has_target = true
	gs[2].info_source = Guard.InfoSource.SIGHTING
	gs[3].state = Guard.State.INVESTIGATE
	gs[3].target = Vector2i(5, 5)
	gs[3].has_target = true
	gs[3].info_source = Guard.InfoSource.SIGHTING
	# G2's initial sighting broadcast made G5 investigate the player's tile; return it to patrol.
	gs[4].state = Guard.State.PATROL
	gs[4].has_target = false
	gs[4].info_source = Guard.InfoSource.NONE
	m._guards.incapacitate(gs[0], 2, "stunned") # setup: incapacitate without moving anyone
	m._guards.update_perception()
	assert_eq(_events_of(m, "discovery").size(), 1, "discovered by the camera")
	assert_eq([gs[1].state, gs[1].target], [Guard.State.PURSUE, m.state.player_pos], "pursuit unaffected")
	assert_eq(gs[2].target, Vector2i(5, 3), "search of the last known position kept")
	assert_eq(gs[3].target, Vector2i(5, 5), "investigation of a sighting report kept")
	assert_eq([gs[4].state, gs[4].target], [Guard.State.INVESTIGATE, Vector2i(2, 2)], "patrolling guard responds to the incident")


func test_door_opening_reveals_incapacitated_guard() -> void:
	# G1 lies incapacitated in the west room. G2 patrols west from the east room through the door.
	var m := Mission.new(DIVIDED, null, [
		guard_spec(1, Vector2i(2, 2), Vector2i.DOWN),
		guard_spec(2, Vector2i(5, 2), Vector2i.LEFT, [Vector2i(5, 5)]),
	])
	m.state.player_pos = Vector2i(7, 1) # setup: player behind G2, never in view
	m._guards.incapacitate(m.state.guards[0], 3, "stunned")
	m._guards.update_perception()
	assert_eq(_events_of(m, "discovery").size(), 0, "hidden behind the closed door")
	m.state.guards[1].route = [Vector2i(2, 1)] as Array[Vector2i] # setup: send G2 west through the door
	_phase(m)
	assert_eq(m.map.door_state(Vector2i(4, 2)), MissionMap.DoorState.OPEN, "G2 opened the door")
	assert_eq(_events_of(m, "discovery").size(), 1, "discovery evaluated right after the door changed")


func test_discovery_reports_only_incident_information() -> void:
	var m := _room(Vector2i(1, 1), [guard_spec(1, Vector2i(2, 2), Vector2i.DOWN), guard_spec(2, Vector2i(6, 2), Vector2i.LEFT)])
	m.use_equipment(STUN, Vector2i(2, 2))
	for e in m.security_feed():
		if e["type"] == "discovery" or (e["type"] == "report" and e["reporter"] == "G2"):
			assert_eq(e["pos"], Vector2i(2, 2), "incident tile only")
		assert_true(e["pos"] != m.state.player_pos, "the hidden player's tile never appears (%s)" % e["type"])
	var incap := _events_of(m, "incapacitated")
	assert_eq(incap.size(), 1, "the stun itself is logged for the player")
	assert_true(not incap[0]["authorized"], "but is not security information until discovered")
