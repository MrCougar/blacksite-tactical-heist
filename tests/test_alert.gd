extends "res://tests/test_case.gd"
## Facility alert (D-08): start, Suspicious on noise response, decay timing, Confirmed on
## sighting, persistence, search budget, no knowledge granted (M3B acceptance criteria 2-7).

const MissionState = preload("res://core/mission_state.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")

const NORMAL := MissionState.Alert.NORMAL
const SUSPICIOUS := MissionState.Alert.SUSPICIOUS
const CONFIRMED := MissionState.Alert.CONFIRMED


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func test_alert_starts_normal() -> void:
	assert_eq(Mission.new().state.alert_level, NORMAL, "greybox fixture")
	var s := Mission.new(SecurityFacility.LAYOUT, null, SecurityFacility.GUARDS, SecurityFacility.CAMERAS)
	assert_eq(s.state.alert_level, NORMAL, "security facility")
	assert_eq(s.state.alert_reason, "", "no reason yet")


func test_noise_response_raises_suspicious() -> void:
	var m := room_mission(Vector2i(3, 1), [guard_spec(1, Vector2i(5, 1), Vector2i.RIGHT)])
	m.move(Vector2i.RIGHT) # (4,1): heard
	assert_eq(m.state.alert_level, SUSPICIOUS, "suspicious")
	assert_true(m.state.alert_reason.contains("G1 heard a disturbance"), "reason recorded")
	var alerts := m.state.events.filter(func(e: Dictionary) -> bool: return e["type"] == "alert_change")
	assert_eq(alerts.size(), 1, "one alert change event")
	assert_eq([alerts[0]["alert_from"], alerts[0]["alert_to"]], [NORMAL, SUSPICIOUS], "transition recorded")


func test_unheard_noise_does_not_raise_alert() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT)])
	m.sprint(Vector2i.RIGHT, 1) # radius 4 from (2,1): the guard is 7 tiles away
	assert_eq(m.state.alert_level, NORMAL, "no guard responded")


func test_suspicious_decays_after_two_quiet_phases() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m._security.on_noise_response("test", Vector2i(3, 3)) # incident during the player phase
	assert_eq(m.state.alert_level, SUSPICIOUS, "suspicious")
	_phase(m)
	assert_eq([m.state.alert_level, m.state.alert_quiet_phases], [SUSPICIOUS, 0], "the incident's own cycle does not count")
	_phase(m)
	assert_eq([m.state.alert_level, m.state.alert_quiet_phases], [SUSPICIOUS, 1], "first quiet phase")
	_phase(m)
	assert_eq(m.state.alert_level, NORMAL, "normal after two consecutive quiet phases")
	assert_eq(m.state.alert_reason, "", "reason cleared")


func test_new_incident_resets_decay() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m._security.on_noise_response("test", Vector2i(3, 3))
	_phase(m)
	_phase(m)
	assert_eq(m.state.alert_quiet_phases, 1, "one quiet phase counted")
	m._security.on_noise_response("test", Vector2i(4, 4)) # another qualifying incident
	assert_eq(m.state.alert_quiet_phases, 0, "counter reset")
	_phase(m)
	_phase(m)
	assert_eq(m.state.alert_level, SUSPICIOUS, "still suspicious one phase short")
	_phase(m)
	assert_eq(m.state.alert_level, NORMAL, "decays after a fresh quiet period")


func test_active_search_blocks_decay() -> void:
	# Guard searching its own tile (look-around 3 activations); player far away (> 5 tiles).
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT)])
	var g: Guard = m.state.guards[0]
	m._security.on_noise_response("test", Vector2i(6, 4))
	g.state = Guard.State.SEARCH
	g.target = g.pos
	g.has_target = true
	var phases := 0
	while g.state == Guard.State.SEARCH and phases < 10:
		_phase(m)
		phases += 1
		assert_eq(m.state.alert_level, SUSPICIOUS, "no decay while searching (phase %d)" % phases)
	assert_eq(g.state, Guard.State.PATROL, "search ended")
	_phase(m)
	assert_eq(m.state.alert_level, SUSPICIOUS, "one quiet phase after the search")
	_phase(m)
	assert_eq(m.state.alert_level, NORMAL, "decayed after two quiet phases")


func test_sighting_confirms_intrusion_until_restart() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(7, 3), Vector2i.LEFT)])
	m.sprint(Vector2i.RIGHT, 2) # spotted at (3,1)
	assert_eq(m.state.alert_level, CONFIRMED, "confirmed by a guard sighting")
	assert_true(m.state.alert_reason.contains("G1 spotted an intruder"), "reason")
	m.state.guards[0].state = Guard.State.INCAPACITATED # setup: freeze the guard so the player survives
	m.state.guards[0].incapacitated_remaining = 99
	for i in 6:
		_phase(m)
	assert_eq(m.state.alert_level, CONFIRMED, "confirmed intrusion persists")
	m.restart()
	assert_eq(m.state.alert_level, NORMAL, "restart restores normal")


func test_noise_does_not_lower_confirmed() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	m._security.on_guard_sighting("test", Vector2i(2, 2))
	m._security.on_noise_response("test", Vector2i(3, 3))
	assert_eq(m.state.alert_level, CONFIRMED, "stays confirmed")


func test_confirmed_intrusion_extends_search_to_five() -> void:
	for level in [NORMAL, CONFIRMED]:
		for state in [Guard.State.SEARCH, Guard.State.INVESTIGATE]:
			var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT)])
			var g: Guard = m.state.guards[0]
			if level == CONFIRMED:
				m._security.on_guard_sighting("test", Vector2i(2, 2))
			g.state = state
			g.target = g.pos
			g.has_target = true
			var looks := 0
			while g.state == state and looks < 10:
				_phase(m)
				looks += 1
			var expected := 5 if level == CONFIRMED else 3
			assert_eq(looks, expected, "%s at alert %d looks around %d times" % [Guard.STATE_NAMES[state], level, expected])


func test_escalation_grants_no_knowledge() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.RIGHT), guard_spec(2, Vector2i(6, 1), Vector2i.DOWN)])
	var before := m.state.guards.map(func(g: Guard) -> Dictionary: return g.to_dict())
	m._security.escalate(CONFIRMED, "test escalation")
	var after := m.state.guards.map(func(g: Guard) -> Dictionary: return g.to_dict())
	assert_eq(after, before, "guard knowledge unchanged by the alert level")
	assert_eq([m.rules.vision_range, m.rules.move_patrol, m.rules.move_pursue], [5.0, 1, 2], "no vision or movement change")
