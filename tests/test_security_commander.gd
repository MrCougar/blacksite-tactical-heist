extends "res://tests/test_case.gd"
## Deterministic security commander (M4): complementary roles instead of convergence, authorized
## information only, validation with broadcast fallback, unchanged guard rules, determinism.

const MissionState = preload("res://core/mission_state.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
const SecurityCommander = preload("res://core/security_commander.gd")
const DirectiveValidator = preload("res://core/directive_validator.gd")

const LOADING_DOCK_CAMERA_TILE := Vector2i(3, 13) # CAM1 coverage, no guard sees it at the start
const STORAGE_CAMERA_TILE := Vector2i(4, 8) # CAM2 coverage


func _facility(enabled: bool = true) -> Mission:
	var rules := GameRules.new()
	rules.commander_enabled = enabled
	return Mission.new(ResearchFacility.LAYOUT, rules, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)


## Setup shortcut: place the intruder on a watched tile and let perception run (camera report).
func _expose(m: Mission, tile: Vector2i) -> void:
	m.state.player_pos = tile
	m._guards.update_perception()


func _roles(m: Mission) -> Dictionary:
	var out := {"investigate": [], "intercept": [], "patrol": [], "other": []}
	for g in m.state.guards:
		if g.state == Guard.State.PATROL:
			out["patrol"].append(g.id)
		elif g.state == Guard.State.INVESTIGATE and g.info_source == Guard.InfoSource.COMMAND:
			out["intercept"].append(g.id)
		elif g.state == Guard.State.INVESTIGATE:
			out["investigate"].append(g.id)
		else:
			out["other"].append(g.id)
	return out


func test_camera_sighting_assigns_complementary_roles() -> void:
	var m := _facility()
	_expose(m, STORAGE_CAMERA_TILE)
	assert_eq(count_events(m, "camera"), 1, "camera report")
	var roles := _roles(m)
	assert_eq(roles["investigate"].size(), 2, "two investigators, not everyone")
	for id in roles["investigate"]:
		assert_eq(m.state.guards[id - 1].target, STORAGE_CAMERA_TILE, "investigators go to the reported tile")
	assert_true(roles["intercept"].size() >= 1, "at least one interceptor")
	for id in roles["intercept"]:
		var post: Vector2i = m.state.guards[id - 1].target
		assert_true(post != STORAGE_CAMERA_TILE and SecurityCommander.is_chokepoint(m.map, post), "interceptor holds an exit")
	assert_true(roles["patrol"].size() >= 2, "other guards keep patrolling (%s)" % [roles])
	assert_eq(count_events(m, "info"), roles["investigate"].size() + roles["intercept"].size(), "one dispatch message per assignment")
	assert_eq(m.state.alert_level, MissionState.Alert.CONFIRMED, "alert rules unchanged")


func test_broadcast_fallback_sends_everyone() -> void:
	var m := _facility(false)
	_expose(m, LOADING_DOCK_CAMERA_TILE)
	var roles := _roles(m)
	assert_eq(roles["investigate"].size(), 6, "commander disabled: every guard converges (pre-M4 behaviour)")


func test_distant_areas_stay_guarded() -> void:
	# The lure problem: an incident in the Loading Dock used to empty the Research Lab.
	var broadcast := _facility(false)
	_expose(broadcast, LOADING_DOCK_CAMERA_TILE)
	assert_eq(broadcast.state.guards[0].state, Guard.State.INVESTIGATE, "broadcast: lab guard G1 leaves")
	var commanded := _facility()
	_expose(commanded, LOADING_DOCK_CAMERA_TILE)
	assert_eq(commanded.state.guards[0].state, Guard.State.PATROL, "commander: lab guard G1 keeps its patrol")
	assert_eq(commanded.state.guards[0].route_index, broadcast.state.guards[0].route_index, "patrol progress untouched")


func test_guard_sighting_counts_the_spotter() -> void:
	var m := _facility()
	var g3 = m.state.guards[2]
	var tile := Vector2i(-1, -1)
	for t in m.visible_tiles(g3):
		if m.map.is_walkable(t) and m.state.cameras.all(func(c): return not m.camera_tiles(c).has(t)) \
				and m.state.guards.all(func(o): return o == g3 or not m.visible_tiles(o).has(t)):
			tile = t
			break
	assert_true(tile != Vector2i(-1, -1), "found a tile only G3 sees")
	_expose(m, tile)
	assert_eq(g3.state, Guard.State.PURSUE, "spotter pursues (unchanged rule)")
	assert_eq(_roles(m)["investigate"].size(), 1, "spotter + one investigator = two on the incident")


func test_discovery_sends_one_investigator_and_no_interceptors() -> void:
	var m := _facility()
	var view := SecurityCommander.view_guards(m.state.guards)
	var plan := SecurityCommander.plan({"pos": Vector2i(12, 9), "priority": SecurityCommander.DISCOVERY_PRIORITY}, view, m.map, m.rules)
	assert_eq(plan.size(), 1, "one responder")
	assert_eq(plan[0]["role"], SecurityCommander.INVESTIGATE, "investigates the reported guard's tile")


func test_engaged_guards_are_never_reassigned() -> void:
	var m := _facility()
	var view := SecurityCommander.view_guards(m.state.guards)
	view[0]["state"] = Guard.State.PURSUE
	view[1]["state"] = Guard.State.SEARCH
	view[2]["state"] = Guard.State.INVESTIGATE
	view[2]["task"] = Vector2i(1, 1)
	view[2]["task_priority"] = SecurityCommander.SIGHTING_PRIORITY
	var plan := SecurityCommander.plan({"pos": Vector2i(12, 9), "priority": SecurityCommander.DISCOVERY_PRIORITY}, view, m.map, m.rules)
	for a in plan:
		assert_true(not [1, 2, 3].has(a["guard_id"]), "pursuing, searching and sighting investigators keep their task")
	plan = SecurityCommander.plan({"pos": Vector2i(12, 9), "priority": SecurityCommander.SIGHTING_PRIORITY}, view, m.map, m.rules)
	for a in plan:
		assert_true(not [1, 2].has(a["guard_id"]), "pursuing and searching guards are never reassigned")


func test_plan_uses_no_hidden_information() -> void:
	var m := _facility()
	var incident := {"pos": Vector2i(12, 9), "priority": SecurityCommander.SIGHTING_PRIORITY}
	var view := SecurityCommander.view_guards(m.state.guards)
	var before := SecurityCommander.plan(incident, view, m.map, m.rules)
	m.state.player_pos = Vector2i(22, 16) # anywhere else: the plan must not change
	var after := SecurityCommander.plan(incident, SecurityCommander.view_guards(m.state.guards), m.map, m.rules)
	assert_eq(after, before, "independent of the player's true position")
	assert_eq(view[0].keys(), ["id", "pos", "state", "task", "task_priority"], "view holds facility-known fields only")
	# An undiscovered takedown is invisible to the commander.
	var g = m.state.guards[0]
	m._guards.incapacitate(g, 3, "test")
	var hidden: Dictionary = SecurityCommander.view_guards(m.state.guards)[0]
	assert_eq([hidden["state"], hidden["task_priority"]], [Guard.State.PATROL, 0], "hidden takedown looks like a patrol")
	g.ko_discovered = true
	assert_eq(SecurityCommander.view_guards(m.state.guards)[0]["state"], Guard.State.INCAPACITATED, "known once discovered")


func test_exits_are_doors_and_wall_gaps() -> void:
	var m := _facility()
	assert_eq(SecurityCommander.exits(m.map, Vector2i(12, 9), 3), [Vector2i(16, 9), Vector2i(11, 11), Vector2i(9, 6), Vector2i(7, 8)] as Array[Vector2i],
			"Atrium exits: Break Room gap (on the extraction route) first, then by distance")
	assert_true(not SecurityCommander.is_chokepoint(m.map, Vector2i(9, 2)), "an aisle with a short detour is not a chokepoint")


func test_validator_rejects_bad_plans() -> void:
	var m := _facility()
	var view := SecurityCommander.view_guards(m.state.guards)
	var sighting := {"pos": Vector2i(12, 9), "priority": SecurityCommander.SIGHTING_PRIORITY}
	var discovery := {"pos": Vector2i(12, 9), "priority": SecurityCommander.DISCOVERY_PRIORITY}
	var inv := func(id: int, target := Vector2i(12, 9)) -> Dictionary: return {"guard_id": id, "role": "investigate", "target": target}
	var icp := func(id: int, target: Vector2i) -> Dictionary: return {"guard_id": id, "role": "intercept", "target": target}
	var cases := [
		[[inv.call(9)], sighting, "unknown guard"],
		[[inv.call(1), inv.call(1)], sighting, "assigned twice"],
		[[{"guard_id": 1, "role": "guard", "target": Vector2i(12, 9)}], sighting, "unknown role"],
		[[inv.call(1, Vector2i(13, 9))], sighting, "not the reported tile"],
		[[icp.call(1, Vector2i(12, 8))], sighting, "not a chokepoint"],
		[[icp.call(1, Vector2i(16, 9))], discovery, "only answers player sightings"],
		[[inv.call(1), inv.call(2), inv.call(3)], sighting, "too many investigators"],
		[[{"guard_id": 1}], sighting, "malformed"],
	]
	for c in cases:
		var why := DirectiveValidator.validate(c[0], c[1], view, m.map, m.rules)
		assert_true(why.contains(c[2]), "rejected: %s (got '%s')" % [c[2], why])
	view[0]["state"] = Guard.State.PURSUE
	assert_true(DirectiveValidator.validate([inv.call(1)], sighting, view, m.map, m.rules).contains("not available"), "pursuing guard refused")
	var wall := {"pos": Vector2i(0, 0), "priority": SecurityCommander.SIGHTING_PRIORITY}
	assert_true(DirectiveValidator.validate([inv.call(2, Vector2i(0, 0))], wall, view, m.map, m.rules).contains("not passable"), "wall target refused")
	var own := SecurityCommander.plan(sighting, SecurityCommander.view_guards(m.state.guards), m.map, m.rules)
	assert_eq(DirectiveValidator.validate(own, sighting, SecurityCommander.view_guards(m.state.guards), m.map, m.rules), "", "the commander's own plans validate")


func test_dispatch_is_an_irreversible_boundary() -> void:
	var m := _facility()
	# Walk the intruder into CAM1's coverage from the spawn: the report and dispatch commit history.
	m.move(Vector2i.UP, WALK)
	m.move(Vector2i.UP, WALK)
	assert_true(count_events(m, "camera") == 1 and count_events(m, "info") >= 2, "seen and dispatched while moving")
	assert_true(not m.can_undo(), "dispatched guards: earlier movement cannot be undone")


func test_coordinated_response_is_deterministic() -> void:
	var a := _facility()
	var b := _facility()
	for m in [a, b]:
		_expose(m, STORAGE_CAMERA_TILE)
		for i in 6:
			m.end_turn()
			m.run_enemy_phase()
	assert_eq(a.state.to_dict(), b.state.to_dict(), "identical state, events and dispatches")
