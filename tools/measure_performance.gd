extends SceneTree
## Developer tool (M3C.1): times the simulation hot paths on each level. Not part of the
## regression suite. Usage: "$GODOT_BIN" --headless --path . --script res://tools/measure_performance.gd
## Reports mean and max milliseconds over repeated runs.

const Mission = preload("res://core/mission.gd")
const ActionSystem = preload("res://core/action_system.gd")
const GridNav = preload("res://core/grid_nav.gd")
const Perception = preload("res://core/perception.gd")
const GreyboxFacility = preload("res://levels/greybox_facility.gd")
const SecurityFacility = preload("res://levels/security_facility.gd")
const ResearchFacility = preload("res://levels/research_facility.gd")

const LEVELS := {"greybox": GreyboxFacility, "security": SecurityFacility, "research": ResearchFacility}


func _initialize() -> void:
	print("%-10s %-34s %9s %9s" % ["level", "operation", "mean ms", "max ms"])
	for name in LEVELS:
		_measure(name, LEVELS[name])
	quit(0)


func _new(level) -> Mission:
	return Mission.new(level.LAYOUT, null, level.GUARDS, level.CAMERAS)


func _report(level_name: String, op: String, samples: Array[float]) -> void:
	var total := 0.0
	var worst := 0.0
	for t in samples:
		total += t
		worst = maxf(worst, t)
	print("%-10s %-34s %9.3f %9.3f" % [level_name, op, total / samples.size(), worst])


func _time(callable: Callable, runs: int) -> Array[float]:
	var samples: Array[float] = []
	for i in runs:
		var t := Time.get_ticks_usec()
		callable.call()
		samples.append((Time.get_ticks_usec() - t) / 1000.0)
	return samples


func _measure(level_name: String, level) -> void:
	_report(level_name, "build mission (incl. initial perception)", _time(func() -> void: _new(level), 20))
	var m := _new(level)
	_report(level_name, "update_perception (guards+cameras+discovery)", _time(func() -> void: m._guards.update_perception(), 200))
	# Enemy phases with the player idle at spawn (patrols, possible door opening).
	var phase_samples: Array[float] = []
	for i in 40:
		m.end_turn()
		var t := Time.get_ticks_usec()
		m.run_enemy_phase()
		phase_samples.append((Time.get_ticks_usec() - t) / 1000.0)
	_report(level_name, "enemy phase (all guard activations)", phase_samples)
	var far := _farthest_tile(m)
	_report(level_name, "find_path spawn -> farthest tile", _time(func() -> void: GridNav.find_path(m.map, m.map.spawn, far), 50))
	var fresh := _new(level)
	_report(level_name, "valid_targets(DECOY) full scan", _time(func() -> void: fresh.valid_targets(ActionSystem.Equipment.DECOY), 50))
	_report(level_name, "overlay tiles (all guards+cameras)", _time(func() -> void: _overlays(fresh), 50))


func _overlays(m: Mission) -> void:
	for g in m.state.guards:
		m.visible_tiles(g)
	for c in m.state.cameras:
		m.camera_tiles(c)


func _farthest_tile(m: Mission) -> Vector2i:
	var dist := GridNav.distances(m.map, m.map.spawn, 999)
	var best := m.map.spawn
	for t in dist:
		if dist[t] > dist[best]:
			best = t
	return best
