extends "res://tests/test_case.gd"
## D-28 responsive map scaling in the real main scene (research facility): fit at 1280 x 720
## without clipping or overlap, grid alignment and mouse targeting across sizes, unchanged
## logical grid (M3C.1 acceptance criteria 11 and 12).

const MAIN_SCENE := "res://scenes/main.tscn"

## Smallest tile size considered readable at the 1280 x 720 baseline.
const MIN_READABLE_TILE_PX := 24


func _launch() -> Control:
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.enemy_phase_delay = 0.0
	tree.root.add_child(main)
	return main


func _close(main: Control) -> void:
	main.queue_free()
	await tree.process_frame


func _check_alignment(view, context: String) -> void:
	var grid: Rect2 = view.grid_rect_px()
	assert_true(Rect2(Vector2.ZERO, view.size).encloses(grid), "%s: grid inside the map area (grid %s, area %s)" % [context, grid, view.size])
	var mismatches := 0
	for y in view.mission.map.height:
		for x in view.mission.map.width:
			var t := Vector2i(x, y)
			var r: Rect2 = view.tile_rect_px(t)
			if view.tile_at_point(r.get_center()) != t or view.tile_at_point(r.position + Vector2(0.5, 0.5)) != t \
					or view.tile_at_point(r.end - Vector2(0.5, 0.5)) != t:
				mismatches += 1
	assert_eq(mismatches, 0, "%s: every tile's centre and corners map back to that tile" % context)
	assert_eq(view.tile_at_point(grid.position - Vector2(1, 1)), view.NO_TILE, "%s: outside the grid is no tile" % context)
	assert_eq(view.tile_at_point(grid.end + Vector2(1, 1)), view.NO_TILE, "%s: past the grid is no tile" % context)


func test_map_fits_baseline_window_without_overlap() -> void:
	# Headless runs do not create the project-sized window; emulate the 1280 x 720 baseline.
	var previous := tree.root.size
	tree.root.size = Vector2i(1280, 720)
	var main := _launch()
	await tree.process_frame
	await tree.process_frame
	var view = main._map_view
	assert_eq([view.mission.map.width, view.mission.map.height], [24, 18], "research facility loaded")
	assert_true(view.tile_px >= MIN_READABLE_TILE_PX, "readable tile size (%d px)" % view.tile_px)
	var map_area: Rect2 = view.get_global_rect()
	var grid_global := Rect2(map_area.position + view.grid_rect_px().position, view.grid_rect_px().size)
	assert_true(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(grid_global), "map inside the 1280 x 720 window (%s)" % grid_global)
	# M5A / M5E: the map is fullscreen and the HUD floats over it; at the default (fitted) zoom the
	# grid stays clear of the status row, the system buttons and the command row.
	for bar in [main._status_panel, main._system_bar, main._command_bar]:
		assert_true(not grid_global.intersects((bar as Control).get_global_rect()), "fitted map clear of %s" % (bar as Control).get_global_rect())
	_check_alignment(view, "1280x720")
	var whole: Rect2 = main.get_global_rect()
	for element in main._hud.get_children():
		if (element as Control).visible:
			assert_true(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses((element as Control).get_global_rect()), "HUD element inside the window (%s)" % (element as Control).get_global_rect())
	assert_eq(view.get_global_rect().size, Vector2(1280, 720), "map is the fullscreen view")
	assert_eq(whole.size, Vector2(1280, 720), "scene fills the baseline window")
	await _close(main)
	tree.root.size = previous


func test_resizing_preserves_grid_alignment_and_logical_grid() -> void:
	var main := _launch()
	await tree.process_frame
	var view = main._map_view
	var before: Dictionary = view.mission.state.to_dict()
	for size in [Vector2(954, 524), Vector2(1400, 900), Vector2(640, 360), Vector2(500, 700), Vector2(1900, 600)]:
		view.size = size
		_check_alignment(view, "%dx%d" % [size.x, size.y])
		assert_eq([view.mission.map.width, view.mission.map.height], [24, 18], "logical grid unchanged at %s" % size)
	assert_eq(view.mission.state.to_dict(), before, "resizing changes no game state")
	await _close(main)


func test_mouse_targeting_stays_accurate_after_resize() -> void:
	var main := _launch()
	await tree.process_frame
	var view = main._map_view
	view.size = Vector2(700, 480) # smaller than the baseline area
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.pressed = true
	main._unhandled_input(event) # decoy targeting from the spawn
	var targets: Array[Vector2i] = view.targets
	assert_true(targets.size() >= 3, "decoy targets available")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for pick in [targets[targets.size() - 1], targets[1]]:
		click.position = view.tile_rect_px(pick).get_center()
		view._gui_input(click)
		assert_eq(view.cursor, pick, "click on %s selects exactly that tile" % pick)
	await _close(main)


func test_zoom_and_pan_keep_picking_accurate() -> void:
	var main := _launch()
	var view = main._map_view
	view.size = Vector2(1280, 720)
	var fit: float = view.tile_px
	var anchor: Vector2 = view.tile_rect_px(Vector2i(12, 9)).get_center()
	view.zoom_step(1, anchor)
	assert_true(view.tile_px > fit and view.is_zoomed(), "zoomed in (%d -> %d px)" % [fit, view.tile_px])
	assert_eq(view.tile_at_point(anchor), Vector2i(12, 9), "the tile under the cursor stays under the cursor")
	view.zoom_step(1, anchor) # larger than the window on both axes (an axis that fits stays centred)
	var before: Vector2 = view.grid_origin
	view.pan_by(Vector2(-40, -25))
	assert_eq(view.grid_origin, before + Vector2(-40, -25), "drag pans the map")
	for t in [Vector2i(0, 0), Vector2i(12, 9), Vector2i(23, 17)]:
		var r: Rect2 = view.tile_rect_px(t)
		assert_eq(view.tile_at_point(r.get_center()), t, "picking stays exact after zoom and pan (%s)" % t)
	view.reset_view()
	assert_eq([view.tile_px, view.is_zoomed()], [fit, false], "0 / Home returns to the fitted map")
	view.pan_by(Vector2(100, 100))
	assert_eq(view.tile_px, fit, "no panning while fitted")
	await _close(main)


func test_tooltip_replaces_entity_labels() -> void:
	var main := _launch()
	var view = main._map_view
	var g = view.mission.state.guards[0]
	var text: String = view.describe_tile(g.pos)
	assert_true(text.contains("G1") and text.contains("PATROL") and text.contains("facing"), "guard details on hover (%s)" % text)
	var cam = view.mission.state.cameras[2]
	assert_true(view.describe_tile(cam.pos).contains("CAM3") and view.describe_tile(cam.pos).contains("rotating"), "camera details on hover")
	assert_true(view.describe_tile(Vector2i(7, 2)).contains("locked"), "door state on hover")
	assert_true(view.describe_tile(view.mission.state.player_pos).contains("You"), "player on hover")
	assert_true(view.describe_tile(Vector2i(10, 3)).contains("SERVER ROOM") and view.describe_tile(Vector2i(10, 3)).contains("rack"), "area and props named")
	assert_eq(view.describe_tile(view.NO_TILE), "", "no tooltip outside the map")
	await _close(main)
