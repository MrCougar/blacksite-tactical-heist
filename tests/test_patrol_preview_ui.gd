extends "res://tests/test_case.gd"
## Patrol preview controls (D-29) and rotating-camera presentation (D-36) in the main scene.

const MapView = preload("res://scenes/map_view.gd")
const MAIN_SCENE := "res://scenes/main.tscn"


func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	tree.root.size = Vector2i(1280, 720)
	return main


func _key(main: Control, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func test_p_toggles_preview_without_changing_state() -> void:
	var main := _launch()
	var m = main.mission
	var before: Dictionary = m.state.to_dict()
	assert_true(not main._map_view.show_patrols, "off by default")
	_key(main, KEY_P)
	assert_true(main._map_view.show_patrols and main._patrols_button.button_pressed, "P turns it on (M5E; Q opens the action wheel)")
	await tree.process_frame # draws the overlay once
	assert_eq(m.state.to_dict(), before, "preview is presentation only")
	main._patrols_button.emit_signal("pressed")
	assert_true(not main._map_view.show_patrols, "button turns it off")
	main._begin_targeting(ActionSystem.Equipment.DECOY) # may be refused; either way P keeps working
	_key(main, KEY_P)
	assert_true(main._map_view.show_patrols, "available in any mode")
	main.queue_free()
	await tree.process_frame


func test_preview_survives_enemy_phase_and_restart() -> void:
	var main := _launch()
	_key(main, KEY_P)
	main._on_end_turn_pressed()
	await tree.process_frame
	assert_true(main._map_view.show_patrols, "stays on through the enemy phase")
	main.restart_mission()
	await tree.process_frame
	assert_eq(main.mission.state.turn, 1, "restarted")
	main.queue_free()
	await tree.process_frame


func test_waypoint_tags() -> void:
	var g := Guard.new()
	g.route = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)] as Array[Vector2i]
	g.route_wait = [0, 2, 1] as Array[int]
	g.route_look = [[], [], [Vector2i.UP, Vector2i.DOWN]]
	assert_eq([MapView.waypoint_tag(g, 0), MapView.waypoint_tag(g, 1), MapView.waypoint_tag(g, 2)], ["", "WAIT 2", "LOOK 2"], "behaviour tags")
