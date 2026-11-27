extends "res://tests/test_case.gd"
## M5B animation layer: presentation only (never changes state), converges quickly with bounded
## lag, snaps on restart, turns events into short effects, slides doors, never gates input.

const Animator = preload("res://scenes/art/animator.gd")
const MAIN_SCENE := "res://scenes/main.tscn"

## Closed door at (4,2) between two rooms; spawn (3,2) next to it.
const DIVIDED: Array[String] = [
	"#########",
	"#...#...#",
	"#..SD...#",
	"#...#...#",
	"#...#...#",
	"#T..#..E#",
	"#########",
]


func _step(a: Animator, m: Mission, seconds: float, mode: int = 0) -> void:
	var t := 0.0
	while t < seconds:
		a.update(1.0 / 60.0, m, mode)
		t += 1.0 / 60.0


func test_animation_never_changes_state_and_converges() -> void:
	var m := room_mission(Vector2i(1, 1), [guard_spec(1, Vector2i(6, 4), Vector2i.LEFT, [Vector2i(6, 4), Vector2i(3, 4)])])
	var a := Animator.new()
	a.reset(m)
	m.move(Vector2i.RIGHT, WALK)
	var before: Dictionary = m.state.to_dict()
	_step(a, m, 0.05)
	assert_true(a.player["moving"], "walking between tiles")
	assert_true(a.player["pos"].x > 1.5 and a.player["pos"].x < 2.5, "mid-step (%s)" % a.player["pos"])
	_step(a, m, 0.3)
	assert_eq(a.player["pos"], Vector2(2.5, 1.5), "arrives on the authoritative tile within a third of a second")
	assert_eq(m.state.to_dict(), before, "animation never changes game state")
	m.end_turn()
	m.run_enemy_phase()
	_step(a, m, 0.5)
	assert_eq(a.guards[1]["pos"], Vector2(m.state.guards[0].pos) + Vector2(0.5, 0.5), "guards walk to their new tiles")


func test_lag_is_bounded_and_sprint_is_fast() -> void:
	var m := room_mission(Vector2i(1, 3), [])
	var a := Animator.new()
	a.reset(m)
	m.sprint(Vector2i.RIGHT, 3)
	a.update(0.0, m, 0)
	assert_eq(a.player["mode"], 2, "multi-tile move animates as a sprint")
	_step(a, m, 0.25)
	assert_eq(a.player["pos"], Vector2(4.5, 3.5), "3-tile sprint done in a quarter second")
	for i in 3:
		m.move(Vector2i.RIGHT, WALK)
	a.update(0.0, m, 0)
	assert_true(a.player["path"].size() <= Animator.MAX_LAG_TILES, "never more than %d tiles behind" % Animator.MAX_LAG_TILES)


func test_restart_snaps_everything() -> void:
	var m := room_mission(Vector2i(1, 1), [])
	var a := Animator.new()
	a.reset(m)
	m.move(Vector2i.RIGHT, WALK)
	m.move(Vector2i.RIGHT, WALK)
	_step(a, m, 0.05)
	m.restart()
	a.reset(m)
	assert_eq([a.player["pos"], a.player["path"].size(), a.effects.size()], [Vector2(1.5, 1.5), 0, 0], "snapped to the spawn, nothing pending")


func test_decoy_and_stun_effects() -> void:
	var m := room_mission(Vector2i(1, 3), [guard_spec(1, Vector2i(3, 3), Vector2i.RIGHT), guard_spec(2, Vector2i(5, 1), Vector2i.DOWN)])
	var a := Animator.new()
	a.reset(m)
	assert_true(m.use_equipment(ActionSystem.Equipment.DECOY, Vector2i(1, 1)).ok, "decoy")
	a.update(0.01, m, 0)
	var kinds := a.effects.map(func(e): return e["kind"])
	assert_true(kinds.has("throw") and kinds.has("noise"), "decoy throw and noise rings (%s)" % [kinds])
	assert_true(m.use_equipment(ActionSystem.Equipment.STUN, Vector2i(3, 3)).ok, "stun")
	a.update(0.01, m, 0)
	kinds = a.effects.map(func(e): return e["kind"])
	assert_true(kinds.has("bolt") and a.guards[1]["flicker"] > 0.0, "stun bolt and flicker")
	_step(a, m, 0.4)
	assert_eq(a.guards[1]["down"], 1.0, "stunned guard falls")
	assert_eq(m.state.to_dict()["guards"].size(), 2, "state untouched")


func test_capture_and_objective_feedback() -> void:
	var m := room_mission(Vector2i(4, 5), [guard_spec(1, Vector2i(4, 3), Vector2i.LEFT)])
	var a := Animator.new()
	a.reset(m)
	m.move(Vector2i.UP, WALK)
	m.move(Vector2i.LEFT, WALK)
	m.move(Vector2i.UP, WALK)
	a.update(0.01, m, 0)
	assert_true(a.effects.any(func(e): return e["kind"] == "pop"), "detection pop")
	assert_true(not a.vignette.is_empty(), "alert escalation pulse")
	m.end_turn()
	m.run_enemy_phase()
	m.end_turn()
	m.run_enemy_phase()
	assert_true(m.state.mission_failed, "captured")
	a.update(0.01, m, 0)
	assert_true(a.shake > 0.0 and a.vignette["color"] == "danger", "capture shake and red pulse")
	var w := room_mission(Vector2i(2, 5), [])
	var b := Animator.new()
	b.reset(w)
	assert_true(w.interact_terminal().ok, "files")
	b.update(0.01, w, 0)
	assert_true(b.effects.any(func(e): return e["kind"] == "collect" and e["text"] == "+ FILES"), "collection feedback")


func test_doors_slide() -> void:
	var m := Mission.new(DIVIDED)
	var a := Animator.new()
	a.reset(m)
	assert_eq(a.doors[Vector2i(4, 2)]["closed"], 1.0, "starts closed")
	assert_true(m.interact_door(Vector2i(4, 2)).ok, "open")
	_step(a, m, 0.1)
	var mid: float = a.doors[Vector2i(4, 2)]["closed"]
	assert_true(mid > 0.0 and mid < 1.0, "mid-slide (%f)" % mid)
	_step(a, m, 0.2)
	assert_eq(a.doors[Vector2i(4, 2)]["closed"], 0.0, "fully open")
	assert_eq(m.map.door_state(Vector2i(4, 2)), MissionMap.DoorState.OPEN, "state changed at once")


func test_input_is_never_gated_by_animation() -> void:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	var start: Vector2i = main.mission.state.player_pos
	for i in 2:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_W
		e.pressed = true
		main._unhandled_input(e)
	assert_eq(main.mission.state.player_pos, start + Vector2i.UP * 2, "both key presses applied immediately")
	main.queue_free()
	await tree.process_frame
