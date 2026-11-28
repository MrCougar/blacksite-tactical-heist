extends "res://tests/test_case.gd"
## The playable mission (24 x 18 research facility): loading, entity validity, population,
## areas, reachability and route redundancy, restart, rollback, determinism, fixtures, and
## responsiveness budgets (acceptance criteria 2-10, 13-15).

const ActionResult = preload("res://core/action_result.gd")
const GridNav = preload("res://core/grid_nav.gd")
const MissionState = preload("res://core/mission_state.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")
const GreyboxFacility = preload("res://levels/greybox_facility.gd")

## Generous per-operation budgets in milliseconds; measured values are ~1 ms (tools/measure_performance.gd).
const BUDGET_MS := 50.0


func _facility() -> Mission:
	return Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func _area_of(pos: Vector2i) -> String:
	for a in ResearchFacility.AREAS:
		var r: Rect2i = a["rect"]
		if r.has_point(pos):
			return a["name"]
	return ""


## Static reachability over guard-passable tiles (closed doors passable, locked not),
## optionally treating some tiles as removed.
func _reach(m: Mission, from: Vector2i, removed: Dictionary = {}) -> Dictionary:
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for d in GridNav.ORDER:
			var n: Vector2i = cur + d
			if not seen.has(n) and not removed.has(n) and m.map.is_guard_passable(n):
				seen[n] = true
				queue.append(n)
	return seen


func _goals_reachable(m: Mission, reach: Dictionary) -> bool:
	var terminal_ok := false
	for d in GridNav.ORDER:
		terminal_ok = terminal_ok or reach.has(m.map.terminal + d)
	return terminal_ok and reach.has(m.map.extraction)


func test_level_loads_with_intended_size_and_population() -> void:
	var m := _facility()
	assert_eq(m.load_error, "", "loads without errors")
	assert_eq([m.map.width, m.map.height], [24, 18], "24 x 18")
	assert_eq(m.state.guards.size(), 6, "six guards")
	assert_eq(m.state.cameras.size(), 5, "five cameras")
	assert_eq(m.map.doors.size(), 8, "eight doors")
	var states := m.map.doors.values()
	assert_true(states.has(MissionMap.DoorState.OPEN) and states.has(MissionMap.DoorState.CLOSED) and states.has(MissionMap.DoorState.LOCKED), "open, closed and locked doors")
	assert_eq(m.state.alert_level, MissionState.Alert.NORMAL, "normal at start")
	assert_eq(m.state.events.size(), 0, "nothing notices the player at spawn")


func test_entities_have_valid_positions() -> void:
	var m := _facility()
	var occupied := {m.map.spawn: "spawn"}
	for g in m.state.guards:
		assert_true(m.map.is_walkable(g.pos) and not m.map.is_door(g.pos), "%s starts on floor" % g.label())
		assert_true(not occupied.has(g.pos), "%s start tile is free" % g.label())
		occupied[g.pos] = g.label()
		assert_true(not g.sees_player, "%s does not see the spawn" % g.label())
	for c in m.state.cameras:
		assert_eq(m.map.tile_at(c.pos), MissionMap.Tile.WALL, "%s is wall-mounted" % c.label())
		# Guards against a camera mounted facing a wall; CAM3 is a deliberate short "curtain" (4 tiles).
		assert_true(m.camera_tiles(c).size() >= 3, "%s covers floor (%d tiles)" % [c.label(), m.camera_tiles(c).size()])
		assert_true(not c.sees_player, "%s does not see the spawn" % c.label())
	for door in m.map.doors:
		var walls := 0
		for d in GridNav.ORDER:
			walls += 1 if m.map.tile_at(door + d) == MissionMap.Tile.WALL else 0
		assert_eq(walls, 2, "door %s sits in a wall gap" % door)


func test_patrol_routes_are_valid_loops() -> void:
	var m := _facility()
	for g in m.state.guards:
		assert_true(g.route.size() >= 2, "%s has a route" % g.label())
		var home := _area_of(g.pos)
		assert_true(not home.is_empty(), "%s starts inside a named area" % g.label())
		var reach := _reach(m, g.pos)
		for wp in g.route:
			assert_true(m.map.is_walkable(wp) and not m.map.is_door(wp), "%s waypoint %s on floor" % [g.label(), wp])
			assert_true(reach.has(wp), "%s waypoint %s reachable" % [g.label(), wp])
			assert_eq(_area_of(wp), home, "%s patrols one area (%s)" % [g.label(), home])
	# Every guard keeps patrolling without stalls for a full cycle of enemy phases.
	for i in 30:
		_phase(m)
	for g in m.state.guards:
		assert_eq(g.state, Guard.State.PATROL, "%s still patrolling" % g.label())
		assert_eq(g.stalled, 0, "%s never stalled" % g.label())
	assert_eq(m.state.alert_level, MissionState.Alert.NORMAL, "idle player stays unnoticed")


func test_areas_are_distinct_and_purposeful() -> void:
	var m := _facility()
	var areas := ResearchFacility.AREAS
	assert_true(areas.size() >= 8 and areas.size() <= 10, "8-10 areas (%d)" % areas.size())
	var reach := _reach(m, m.map.spawn)
	var guarded := {}
	for g in m.state.guards:
		guarded[_area_of(g.pos)] = true
	for i in areas.size():
		var r: Rect2i = areas[i]["rect"]
		var floor_tiles := 0
		var obstacles := 0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var t := Vector2i(x, y)
				if m.map.tile_at(t) == MissionMap.Tile.WALL:
					obstacles += 1
				elif reach.has(t):
					floor_tiles += 1
				for j in range(i + 1, areas.size()):
					assert_true(not (areas[j]["rect"] as Rect2i).has_point(t), "%s and %s do not overlap" % [areas[i]["name"], areas[j]["name"]])
		assert_true(floor_tiles >= 15, "%s has reachable floor (%d)" % [areas[i]["name"], floor_tiles])
	assert_eq(_area_of(m.map.spawn), "Loading Dock", "spawn in the Loading Dock")
	assert_eq(_area_of(m.map.terminal), "Research Lab", "terminal in the Research Lab")
	assert_eq(_area_of(m.map.extraction), "Vehicle Bay", "extraction in the Vehicle Bay")
	assert_true(guarded.size() == 6, "six different areas are patrolled")


func test_objectives_reachable_by_multiple_routes() -> void:
	var m := _facility()
	assert_true(_goals_reachable(m, _reach(m, m.map.spawn)), "terminal and extraction reachable")
	# Removing any single door or one-tile gap keeps both objectives reachable.
	var connections: Array[Vector2i] = []
	for door in m.map.doors:
		connections.append(door)
	for gap in [Vector2i(3, 11), Vector2i(11, 11), Vector2i(21, 11), Vector2i(16, 9)]:
		assert_true(m.map.is_walkable(gap), "gap %s is open floor" % gap)
		connections.append(gap)
	for c in connections:
		assert_true(_goals_reachable(m, _reach(m, m.map.spawn, {c: true})), "objectives still reachable without %s" % c)


func test_restart_restores_everything() -> void:
	var fresh := _facility().state.to_dict()
	var m := _facility()
	m.state.player_pos = Vector2i(6, 8) # setup: next to the Storage/Atrium door
	m.interact_door(Vector2i(7, 8)) # close it
	m.move(Vector2i.UP)
	m.use_equipment(ActionSystem.Equipment.DECOY, Vector2i(4, 8))
	for i in 3:
		_phase(m)
	assert_true(m.state.to_dict() != fresh, "precondition: state changed")
	m.restart()
	assert_eq(m.state.to_dict(), fresh, "doors, guards, cameras, alert, inventory and events restored")


func test_rollback_respects_security_consequences() -> void:
	var m := _facility()
	m.move(Vector2i.RIGHT, QUIET) # (3,15): safe
	assert_eq(m.undo_depth(), 1, "safe move recorded")
	assert_true(m.undo_move().ok, "safe move undone")
	# Find the first floor tile just outside CAM1's coverage with a covered neighbour.
	var cam = m.state.cameras[0]
	var covered := m.camera_tiles(cam)
	var outside := Vector2i(-1, -1)
	var step := Vector2i.ZERO
	for y in m.map.height:
		for x in m.map.width:
			var t := Vector2i(x, y)
			if outside.x >= 0 or covered.has(t) or not m.map.is_walkable(t) or m.map.is_door(t):
				continue
			for d in GridNav.ORDER:
				if covered.has(t + d) and m.map.is_walkable(t + d) and not m.map.is_door(t + d):
					outside = t
					step = d
					break
	assert_true(outside.x >= 0, "precondition: a coverage edge exists")
	m.state.player_pos = outside # setup: stand at the edge of CAM1's coverage
	m._history.clear() # setup: clean rollback history at the new position
	m.move(step, QUIET) # into CAM1's view
	assert_true(cam.sees_player, "camera observed the player")
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "camera observation is irreversible")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "consequence stays")


func test_identical_sequences_are_deterministic() -> void:
	var results: Array[Dictionary] = []
	for run in 2:
		var m := _facility()
		m.move(Vector2i.RIGHT)
		m.move(Vector2i.UP)
		m.sprint(Vector2i.UP, 3)
		for i in 6:
			_phase(m)
			m.move(Vector2i.RIGHT, QUIET)
		results.append(m.state.to_dict())
	assert_eq(results[1], results[0], "identical outcomes")


func test_previous_levels_remain_available_as_fixtures() -> void:
	var g := Mission.new()
	assert_eq([g.load_error, g.map.width, g.map.height, g.state.guards.size(), g.map.doors.size()], ["", 12, 10, 2, 0], "greybox fixture (default Mission)")
	var s := Mission.new(SecurityFacility.LAYOUT, null, SecurityFacility.GUARDS, SecurityFacility.CAMERAS)
	assert_eq([s.load_error, s.map.width, s.state.cameras.size(), s.map.doors.size()], ["", 12, 2, 3], "security fixture")


func test_simulation_stays_responsive_on_the_large_map() -> void:
	var m := _facility()
	var worst := {}
	for i in 10:
		m.end_turn()
		var t := Time.get_ticks_usec()
		m.run_enemy_phase()
		worst["enemy phase"] = maxf(worst.get("enemy phase", 0.0), (Time.get_ticks_usec() - t) / 1000.0)
	var t2 := Time.get_ticks_usec()
	m.valid_targets(ActionSystem.Equipment.DECOY)
	worst["decoy targets"] = (Time.get_ticks_usec() - t2) / 1000.0
	var t3 := Time.get_ticks_usec()
	for g in m.state.guards:
		m.visible_tiles(g)
	for c in m.state.cameras:
		m.camera_tiles(c)
	worst["overlays"] = (Time.get_ticks_usec() - t3) / 1000.0
	for op in worst:
		assert_true(worst[op] < BUDGET_MS, "%s within %.0f ms (%.2f ms)" % [op, BUDGET_MS, worst[op]])
