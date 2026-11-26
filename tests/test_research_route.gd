extends "res://tests/test_case.gd"
## Automated replay of the research facility's reference route (M3C.1 acceptance criteria 8, 14):
## completed without equipment, never Confirmed Intrusion, identical on every replay, and the
## same route wins through the real main scene.

const MissionState = preload("res://core/mission_state.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")
const StealthRoute = preload("res://tests/stealth_route.gd")
const MAIN_SCENE := "res://scenes/main.tscn"


func _facility() -> Mission:
	return Mission.new(ResearchFacility.LAYOUT, null, ResearchFacility.GUARDS, ResearchFacility.CAMERAS)


func test_reference_route_completes_undetected_without_equipment() -> void:
	var m := _facility()
	var route: Array[String] = StealthRoute.RESEARCH_ROUTE
	var max_alert := 0
	for i in route.size():
		assert_eq(StealthRoute.play_route(m, route, 1, i), -1, "command %d (%s) accepted" % [i, route[i]])
		max_alert = maxi(max_alert, m.state.alert_level)
		assert_true(m.state.alert_level != MissionState.Alert.CONFIRMED, "never Confirmed Intrusion (command %d)" % i)
	assert_true(m.state.mission_complete, "mission complete")
	assert_true(m.state.files_acquired, "files acquired")
	assert_eq(count_events(m, "spotted") + count_events(m, "camera"), 0, "never seen")
	assert_eq([m.state.decoy_charges, m.state.stun_charges], [2, 1], "no equipment used")
	assert_eq(count_events(m, "incapacitated"), 0, "no takedowns")
	assert_true(max_alert <= MissionState.Alert.SUSPICIOUS, "at most Suspicious (%d)" % max_alert)


func test_route_replays_identically() -> void:
	var a := _facility()
	var b := _facility()
	StealthRoute.play_route(a, StealthRoute.RESEARCH_ROUTE)
	StealthRoute.play_route(b, StealthRoute.RESEARCH_ROUTE)
	assert_eq(a.state.to_dict(), b.state.to_dict(), "identical final state, including events")
	assert_eq(a.security_feed(), b.security_feed(), "identical security feed")


func test_route_wins_in_the_main_scene() -> void:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	assert_eq(main.level_id, "research", "the scene plays the research facility by default")
	assert_eq(StealthRoute.play_route(main.mission, StealthRoute.RESEARCH_ROUTE), -1, "route accepted in the scene")
	assert_true(main._status_label.text.contains("MISSION COMPLETE"), "victory banner")
	assert_true(main._alert_label.text.contains("ALERT 0") or main._alert_label.text.contains("ALERT 1"), "alert never confirmed")
	main.queue_free()
	await tree.process_frame


func test_primary_route_wins_without_intel() -> void:
	var m := _facility()
	assert_eq(StealthRoute.play_route(m, StealthRoute.RESEARCH_ROUTE), -1, "route accepted")
	assert_true(m.state.mission_complete, "victory without the optional objective (D-38)")
	assert_true(not m.state.intel_acquired, "intel not collected")


func test_intel_route_collects_intel_and_wins() -> void:
	var m := _facility()
	var route: Array[String] = StealthRoute.RESEARCH_INTEL_ROUTE
	assert_eq(StealthRoute.play_route(m, route), -1, "intel route accepted")
	assert_true(m.state.intel_acquired, "security intelligence collected")
	assert_true(m.state.mission_complete, "victory with the optional objective")
	assert_eq(count_events(m, "intel"), 1, "one intel event")
	assert_true(m.state.alert_level != MissionState.Alert.CONFIRMED, "never Confirmed Intrusion at the end")
