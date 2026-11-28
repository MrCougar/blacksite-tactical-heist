extends Control
## Fullscreen tactical map (M5A). Draws the facility from authoritative mission state: a ground
## pass (floors, overlays), a depth-sorted object pass (walls, props, doors, cameras and characters,
## row by row) and an additive light layer. Levels with AREAS use layered pixel art throughout
## (EnvironmentArt); the test fixtures without AREAS keep placeholder shapes.
## Every state keeps a non-colour cue (GDD §10.4): sprite pose and direction, state icons over
## characters, door panel shapes, hover tooltips.
##
## Scaling (D-28) and navigation (M5A): drawing works in "design units" of TILE_SIZE (48) per
## tile under one transform (grid_origin + tile_px / TILE_SIZE). The map fits the safe area left
## by the HUD bars ("fit"); mouse wheel or +/- zoom in steps around the cursor, right or middle
## drag pans. tile_rect_px() and tile_at_point() are the only pixel <-> grid conversions.

const Camera = preload("res://core/camera.gd")
const Guard = preload("res://core/guard.gd")
const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")
const Palette = preload("res://scenes/palette.gd")
const Atlas = preload("res://scenes/art/art_atlas.gd")
const EnvironmentArt = preload("res://scenes/art/environment_art.gd")
const Animator = preload("res://scenes/art/animator.gd")
const KeyBindings = preload("res://scenes/ui/key_bindings.gd")

signal tile_clicked(tile: Vector2i)
## The hovered tile changed (NO_TILE when the mouse leaves the map); drives the move preview.
signal tile_hovered(tile: Vector2i)
## A short right click (no drag) at a local position: the HUD opens the action wheel or cancels
## targeting (M5E). Right and middle drags still pan.
signal context_clicked(at: Vector2)

const TILE_SIZE := 48
const NO_TILE := Vector2i(-1, -1)
## Pixel tile size limits for the fitted view; zoom steps go beyond the fit up to the last step.
const MIN_TILE_PX := 16
const MAX_TILE_PX := 64
const ZOOM_STEPS: Array[int] = [32, 48, 64, 96, 128]
## Smallest on-screen font size for map text.
const MIN_FONT_PX := 8
## Design units per art pixel (32 art px per tile).
const PX := TILE_SIZE / 32.0
const FACING_NAMES := {Vector2i.UP: "north", Vector2i.RIGHT: "east", Vector2i.DOWN: "south", Vector2i.LEFT: "west"}

var mission: Mission
## Equipment targeting overlay (set by the HUD; display only).
var targets: Array[Vector2i] = []
var cursor: Vector2i = NO_TILE
## Patrol preview overlay (D-29), toggled by the HUD. Presentation state only.
var show_patrols: bool = false
## Mouse movement preview (M5D, set by the HUD; display only): the path to the hovered tile and
## how many of its steps the remaining AP covers this turn.
var move_preview: Array[Vector2i] = []
var move_preview_reach: int = 0
## A path the mouse will not take because it crosses a guard's capture tile (M5E): drawn in red.
var move_hazard: Array[Vector2i] = []
## Screen distance a right or middle drag must cover before it pans (shorter = a click).
const DRAG_THRESHOLD := 6.0
## Enemy-phase activations shown by the patrol preview.
const FORECAST_ACTIVATIONS := 6
## Current on-screen tile size in pixels and the grid's top-left corner in local coordinates.
var tile_px: float = TILE_SIZE
var grid_origin: Vector2 = Vector2.ZERO

var _env: EnvironmentArt
var _light_layer: Control
var _blink: int = 0
## Presentation-only animation (M5B): visual positions, poses, door slides and effects.
var _anim := Animator.new()
var _ticks: int = 0
## Player movement mode for the animation (0 walk, 1 quiet, 2 sprint); set by the HUD.
var player_move_mode: int = 0
var _fit_px: float = TILE_SIZE
var _zoomed: bool = false
var _safe_top: float = 0.0
var _safe_bottom: float = 0.0
var _dragging: bool = false
var _drag_live: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _hover: Vector2i = NO_TILE


func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST # crisp pixel art
	tooltip_text = " " # enables _get_tooltip()
	resized.connect(_update_layout)
	# The window can change its pixel scale without changing this control's size (stretch mode).
	get_viewport().size_changed.connect(_update_layout)
	mouse_exited.connect(_on_mouse_exited)
	# Additive light pools above the map content (presentation only).
	_light_layer = Control.new()
	_light_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_light_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light_layer.material = add
	_light_layer.draw.connect(_draw_lights)
	add_child(_light_layer)
	# Rack LEDs blink.
	var timer := Timer.new()
	timer.wait_time = 0.2 # LED blink every 3 ticks; idle breathing poses in between
	timer.autostart = true
	timer.timeout.connect(_on_blink)
	add_child(timer)


## `areas` is the level's optional AREAS list (area names, styled areas).
func setup(p_mission: Mission, areas: Array = []) -> void:
	mission = p_mission
	_env = EnvironmentArt.new(mission.map, areas)
	_anim.reset(mission)
	custom_minimum_size = Vector2(mission.map.width, mission.map.height) * MIN_TILE_PX
	_update_layout()


## Screen space covered by HUD bars at the top and bottom; the fitted map avoids it.
func set_safe_area(top: float, bottom: float) -> void:
	_safe_top = top
	_safe_bottom = bottom
	_update_layout()


func _safe_rect() -> Rect2:
	return Rect2(0.0, _safe_top, size.x, maxf(size.y - _safe_top - _safe_bottom, 1.0))


## Fits the grid into the safe area unless zoomed. Tile sizes and the grid origin snap to the
## screen's physical pixels (multiples of 8 per tile), so the pixel art stays even at every
## resolution and window scale, not only at 1280 x 720.
func _update_layout() -> void:
	if mission == null:
		return
	var safe := _safe_rect()
	var w := mission.map.width
	var h := mission.map.height
	var fit := minf(safe.size.x / w, safe.size.y / h) if safe.size.x > 0 and safe.size.y > 0 else float(TILE_SIZE)
	_fit_px = _snap_tile(clampf(fit, MIN_TILE_PX, MAX_TILE_PX))
	if not _zoomed or tile_px <= _fit_px:
		_zoomed = false
		tile_px = _fit_px
	_clamp_origin(not _zoomed)
	queue_redraw()


## Zoom one step in (+1) or out (-1), keeping the grid point under `anchor` fixed.
func zoom_step(direction: int, anchor: Vector2) -> void:
	if mission == null:
		return
	var levels: Array[float] = [_fit_px]
	for s in ZOOM_STEPS:
		var step := _snap_tile(s)
		if step > _fit_px:
			levels.append(step)
	var i := levels.find(tile_px)
	if i < 0:
		i = 0
	var next: float = levels[clampi(i + direction, 0, levels.size() - 1)]
	if next == tile_px:
		return
	var grid_point := (anchor - grid_origin) / tile_px
	tile_px = next
	_zoomed = next != _fit_px
	grid_origin = _snap_point(anchor - grid_point * next)
	_clamp_origin(not _zoomed)
	queue_redraw()


func reset_view() -> void:
	_zoomed = false
	_update_layout()


func is_zoomed() -> bool:
	return _zoomed


func pan_by(delta: Vector2) -> void:
	if not _zoomed:
		return
	grid_origin = _snap_point(grid_origin + delta)
	_clamp_origin(false)
	queue_redraw()


## Keeps `tile` comfortably on screen while zoomed (e.g. the player after moving).
func ensure_visible(tile: Vector2i) -> void:
	if not _zoomed or mission == null:
		return
	var safe := _safe_rect().grow(-2.0 * tile_px)
	var r := tile_rect_px(tile)
	if safe.size.x > 0 and safe.size.y > 0 and safe.encloses(r):
		return
	grid_origin = _snap_point(_safe_rect().get_center() - (Vector2(tile) + Vector2(0.5, 0.5)) * tile_px)
	_clamp_origin(false)
	queue_redraw()


## Centres axes where the grid fits; otherwise keeps at least one tile of the grid edge in view.
func _clamp_origin(center: bool) -> void:
	var safe := _safe_rect()
	var grid := Vector2(mission.map.width, mission.map.height) * tile_px
	for axis in 2:
		if center or grid[axis] <= safe.size[axis]:
			grid_origin[axis] = safe.position[axis] + (safe.size[axis] - grid[axis]) / 2.0
		else:
			var low := safe.end[axis] - grid[axis] - tile_px
			var high := safe.position[axis] + tile_px
			grid_origin[axis] = clampf(grid_origin[axis], low, high)
	grid_origin = _snap_point(grid_origin)


## Physical screen pixels per local unit (window stretch times any canvas scaling).
func _pixel_scale() -> float:
	var s := get_global_transform_with_canvas().get_scale().x
	if is_inside_tree():
		s *= get_viewport().get_final_transform().get_scale().x
	return maxf(s, 0.01)


## A tile size (local units) rounded down to a whole multiple of 8 physical pixels.
func _snap_tile(size_local: float) -> float:
	var s := _pixel_scale()
	var phys := floorf(size_local * s + 0.001)
	if phys >= 8.0:
		phys -= fmod(phys, 8.0)
	return maxf(phys, 1.0) / s


## A local point moved onto the physical pixel grid.
func _snap_point(point: Vector2) -> Vector2:
	var s := _pixel_scale()
	return (point * s + Vector2(0.001, 0.001)).floor() / s


## Pixel rectangle of a grid tile in this control's local coordinates.
func tile_rect_px(pos: Vector2i) -> Rect2:
	return Rect2(grid_origin + Vector2(pos) * tile_px, Vector2(tile_px, tile_px))


## Grid tile under a local point, or NO_TILE outside the map.
func tile_at_point(point: Vector2) -> Vector2i:
	if mission == null:
		return NO_TILE
	var tile := Vector2i(((point - grid_origin) / tile_px).floor())
	return tile if mission.map.in_bounds(tile) else NO_TILE


## Local rectangle covered by the whole grid.
func grid_rect_px() -> Rect2:
	return Rect2(grid_origin, Vector2(mission.map.width, mission.map.height) * tile_px)


static func state_color(state: Guard.State) -> Color:
	match state:
		Guard.State.PURSUE:
			return Palette.DANGER
		Guard.State.INVESTIGATE, Guard.State.SEARCH:
			return Palette.SUSPICION
		Guard.State.INCAPACITATED:
			return Palette.WALL.lightened(0.45)
	return Palette.TEXT


# --- Input -----------------------------------------------------------------------------------

## Left click picks equipment targets or moves (M5D, handled by the HUD); wheel zooms; right or
## middle drag pans; a short right click (no drag) is a context click (M5E action wheel); hovering
## shows details in a tooltip and the move preview.
func _gui_input(event: InputEvent) -> void:
	if mission == null:
		return
	var button := event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					zoom_step(1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1, button.position)
					accept_event()
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if button.pressed:
					_press_pos = button.position
					_drag_live = false
				elif button.button_index == MOUSE_BUTTON_RIGHT and _dragging and not _drag_live:
					context_clicked.emit(button.position)
				_dragging = button.pressed
				accept_event()
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					var tile := tile_at_point(button.position)
					if tile != NO_TILE:
						tile_clicked.emit(tile)
						accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		if _dragging:
			if not _drag_live and motion.position.distance_to(_press_pos) > DRAG_THRESHOLD:
				_drag_live = true
			if _drag_live:
				pan_by(motion.relative)
		var tile := tile_at_point(motion.position)
		if tile != _hover:
			_hover = tile
			tile_hovered.emit(tile)
			queue_redraw()


## Forgets the hovered tile and any drag (e.g. when the action wheel covers the map).
func clear_hover() -> void:
	_dragging = false
	_drag_live = false
	if _hover != NO_TILE:
		_hover = NO_TILE
		tile_hovered.emit(NO_TILE)
	queue_redraw()


func _on_mouse_exited() -> void:
	_dragging = false
	_drag_live = false
	if _hover != NO_TILE:
		_hover = NO_TILE
		tile_hovered.emit(NO_TILE)
		queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	return describe_tile(tile_at_point(at_position))


## Contextual details for a tile (hover tooltip): what is there and who watches it.
func describe_tile(t: Vector2i) -> String:
	if mission == null or t == NO_TILE:
		return ""
	var map := mission.map
	var s := mission.state
	var lines: PackedStringArray = []
	var key := KeyBindings.hint("interact")
	var area := _env.area_name(t) if _env != null else ""
	if not area.is_empty():
		lines.append(area.to_upper())
	if s.player_pos == t:
		lines.append("You" + (" (captured)" if s.mission_failed else ""))
	for g in s.guards:
		if g.pos == t:
			var line := "%s · %s · facing %s" % [g.label(), g.state_name(), FACING_NAMES.get(g.facing, "?")]
			if g.state == Guard.State.INCAPACITATED:
				line += " · down for %d enemy phase%s" % [g.incapacitated_remaining, "" if g.incapacitated_remaining == 1 else "s"]
			elif g.has_target and (g.state == Guard.State.INVESTIGATE or g.state == Guard.State.SEARCH):
				line += " · %s (%d, %d)" % ["holding exit" if g.info_source == Guard.InfoSource.COMMAND else "checking", g.target.x, g.target.y]
			lines.append(line)
	for cam in s.cameras:
		if cam.pos == t:
			var line := "%s · facing %s" % [cam.label(), FACING_NAMES.get(cam.facing, "?")]
			if cam.is_rotating():
				line += " · rotating, next %s" % FACING_NAMES.get(cam.next_facing(), "?")
			if cam.sees_player:
				line += " · SEES YOU"
			lines.append(line)
	if map.is_door(t):
		lines.append("Door · %s" % {MissionMap.DoorState.OPEN: "open · %s or click to close, 1 AP" % key, MissionMap.DoorState.CLOSED: "closed · %s or click to open, 1 AP" % key, MissionMap.DoorState.LOCKED: "locked"}[map.door_state(t)])
	elif t == map.terminal:
		lines.append("Terminal · research files" + (" (acquired)" if s.files_acquired else " · %s or click, 2 AP, stand next to it" % key))
	elif map.has_intel and t == map.intel:
		lines.append("Security intelligence (optional)" + (" (collected)" if s.intel_acquired else " · %s or click, 2 AP, stand next to it" % key))
	elif t == map.extraction:
		lines.append("Extraction" + ("" if s.files_acquired else " · needs the research files"))
	elif map.tile_at(t) == MissionMap.Tile.WALL:
		lines.append(_env.prop_name(t) if _env != null and _env.has_styled_area() else "Wall")
	var watchers: PackedStringArray = []
	for g in s.guards:
		if g.state != Guard.State.INCAPACITATED and mission.visible_tiles(g).has(t):
			watchers.append(g.label())
	for cam in s.cameras:
		if mission.camera_tiles(cam).has(t):
			watchers.append(cam.label())
	if not watchers.is_empty():
		lines.append("Watched by " + ", ".join(watchers))
	if mission.capture_tiles().has(t):
		lines.append("CAPTURE TILE · directly in front of a guard: stepping here is an instant capture")
	return "\n".join(lines)


func _on_blink() -> void:
	_ticks += 1
	if _ticks % 3 == 0:
		_blink = 1 - _blink
	queue_redraw()


## Advances the presentation-only animation; redraws while anything moves or fades.
func _process(delta: float) -> void:
	if mission != null and _anim.update(delta, mission, player_move_mode):
		queue_redraw()


## Snaps all animation to the current state (restart).
func reset_animation() -> void:
	if mission != null:
		_anim.reset(mission)
		queue_redraw()


## Draw origin including the presentation-only screen shake (picking always uses grid_origin).
func _view_origin() -> Vector2:
	return grid_origin + _anim.shake_offset() * _scale()

func _scale() -> float:
	return tile_px / TILE_SIZE


# --- Drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	if mission == null:
		return
	draw_set_transform(_view_origin(), 0.0, Vector2(_scale(), _scale()))
	var map := mission.map
	var font := get_theme_default_font()
	var styled := _env != null and _env.has_styled_area()
	var s := mission.state
	# Ground pass.
	if styled:
		_env.draw_ground(self, s.files_acquired)
	else:
		for y in map.height:
			for x in map.width:
				var rect := _tile_rect(Vector2i(x, y))
				if map.tile_at(Vector2i(x, y)) == MissionMap.Tile.WALL:
					draw_rect(rect, Palette.WALL)
					draw_rect(rect.grow(-3), Palette.WALL.darkened(0.25), false, 2.0)
				else:
					draw_rect(rect, Palette.FLOOR)
					draw_rect(rect, Palette.BACKGROUND, false, 1.0)
		for door in map.doors:
			_draw_flat_door(map, door)
	for cam in s.cameras:
		_draw_camera_coverage(cam)
	for g in s.guards:
		_draw_vision(g)
	_draw_capture_tiles()
	if styled:
		_draw_objective_hints(map)
	else:
		_draw_terminal(map, font)
		_draw_extraction(map, font)
		if map.has_intel:
			_draw_intel(map, font)
	if show_patrols:
		for g in mission.state.guards:
			_draw_forecast(g, font)
	for g in mission.state.guards:
		_draw_target(g, font)
	_draw_targeting()
	# Object pass, row by row: lower rows overlap higher ones (layered 3/4 depth). Characters are
	# drawn at their animated positions, in the row they are entering.
	var actors: Array = []
	for g in s.guards:
		actors.append([_actor_row(_anim.guards[g.id]["pos"]), _anim.guards[g.id]["pos"].x, 0, g])
	# The player (1) draws after a downed guard on the same tile (0): they may stand over one.
	actors.append([_actor_row(_anim.player["pos"]), _anim.player["pos"].x, 1, null])
	actors.sort_custom(func(a, b): return [a[0], a[1], a[2]] < [b[0], b[1], b[2]])
	var next_actor := 0
	for y in map.height:
		if styled:
			_env.draw_row(self, y, _blink, s.files_acquired, s.intel_acquired, _anim.doors)
		for cam in s.cameras:
			if cam.pos.y == y:
				_draw_camera(cam)
		while next_actor < actors.size() and actors[next_actor][0] == y:
			if actors[next_actor][3] == null:
				_draw_player()
			else:
				_draw_guard(actors[next_actor][3])
			next_actor += 1
	# Top overlays: effects, contextual state icons, camera next facing, targeting cursor, hover.
	_draw_effects(font)
	for g in s.guards:
		_draw_state_icon(g, font)
	for cam in mission.state.cameras:
		_draw_camera_overlay(cam, font)
	if styled:
		_draw_objective_beacons(map)
	_draw_cursor()
	_draw_move_preview()
	_draw_move_hazard()
	if _hover != NO_TILE:
		_draw_brackets(_tile_rect(_hover).grow(-2), Color(Palette.PLAYER, 0.7), 8.0, 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_vignette()
	_light_layer.queue_redraw()


func _draw_lights() -> void:
	if _env == null or mission == null:
		return
	if not _env.has_styled_area():
		return
	_light_layer.draw_set_transform(_view_origin(), 0.0, Vector2(_scale(), _scale()))
	_env.draw_lights(_light_layer, mission.state.files_acquired, mission.state.intel_acquired)
	# The player's own faint cyan glow helps locate them in the dark (follows the animation).
	var p: Vector2 = _anim.player["pos"] + Vector2(0, 0.1)
	_glow(p, 0.9, Color(Palette.DANGER if mission.state.mission_failed else Atlas.CYAN, 0.22 * _anim.player["alpha"]))
	# Effect flashes.
	for e in _anim.effects:
		var k := _effect_progress(e)
		if k < 0.0:
			continue
		match e["kind"]:
			"impact":
				_glow(e["at"], 0.9, Color(1, 1, 1, 0.6 * (1.0 - k)))
			"bolt":
				_glow(e["at"], 0.8, Color(Atlas.CYAN, 0.7 * (1.0 - k)))
			"collect":
				_glow(e["at"], 1.4, Color(Atlas.GREEN, 0.5 * (1.0 - k)))
			"beam":
				_glow(e["at"], 1.6, Color(Atlas.CYAN, 0.6 * sin(k * PI)))
			"ring":
				_glow(e["at"], 1.0, Color(Palette.DANGER, 0.45 * (1.0 - k)))


func _glow(center: Vector2, radius: float, color: Color) -> void:
	_light_layer.draw_texture_rect(Atlas.GLOW, Rect2((center - Vector2(radius, radius)) * TILE_SIZE, Vector2(radius, radius) * 2.0 * TILE_SIZE), false, color)


## Placeholder doors outside styled areas: open = jambs and a dashed panel; closed = solid panel;
## locked = solid panel with a cross bar and a box (state also in the tooltip).
func _draw_flat_door(map: MissionMap, pos: Vector2i) -> void:
	var rect := _tile_rect(pos)
	var c := rect.get_center()
	var vertical := map.tile_at(pos + Vector2i.UP) == MissionMap.Tile.WALL and map.tile_at(pos + Vector2i.DOWN) == MissionMap.Tile.WALL
	var half := Vector2(0, TILE_SIZE * 0.42) if vertical else Vector2(TILE_SIZE * 0.42, 0)
	var color := Palette.TEXT.darkened(0.2)
	match map.door_state(pos):
		MissionMap.DoorState.OPEN:
			draw_rect(Rect2(c - half - Vector2(3, 3), Vector2(6, 6)), color)
			draw_rect(Rect2(c + half - Vector2(3, 3), Vector2(6, 6)), color)
			draw_dashed_line(c - half, c + half, Color(color, 0.6), 1.5, 4.0)
		MissionMap.DoorState.CLOSED:
			draw_line(c - half, c + half, Palette.WALL.lightened(0.35), 8.0)
			draw_line(c - half, c + half, Palette.BACKGROUND, 1.0)
		MissionMap.DoorState.LOCKED:
			draw_line(c - half, c + half, Palette.WALL.lightened(0.35), 8.0)
			var across := Vector2(half.y, half.x) * 0.45
			draw_line(c - across, c + across, Palette.DANGER, 3.0)
			draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Palette.DANGER, false, 2.0)


## Camera coverage (same rule as camera detection): faint tint with horizontal scan lines.
## Rotating cameras (D-36) also outline, dashed, the tiles they will cover after the next rotation.
func _draw_camera_coverage(cam: Camera) -> void:
	var color := Palette.DANGER if cam.sees_player else Palette.SUSPICION.lerp(Palette.TEXT, 0.4)
	var now := mission.camera_tiles(cam)
	for tile in now:
		var rect := _tile_rect(tile).grow(-2)
		var on_art := _env != null and _env.styles(tile)
		draw_rect(rect, Color(color, (0.12 if not cam.sees_player else 0.2) * (0.5 if on_art else 1.0)))
		for i in 3:
			var y := rect.position.y + rect.size.y * (0.25 + 0.25 * i)
			draw_line(Vector2(rect.position.x + 4, y), Vector2(rect.end.x - 4, y), Color(color, 0.35), 1.0)
	if not cam.is_rotating():
		return
	var next_color := Color(Palette.SUSPICION, 0.85)
	for tile in mission.camera_next_tiles(cam):
		if now.has(tile):
			continue
		var r := _tile_rect(tile).grow(-5)
		var corners := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], next_color, 2.0, 4.0)


## Wall-mounted camera sprite turned to its facing; tinted red while it sees the player.
func _draw_camera(cam: Camera) -> void:
	var c := _tile_rect(cam.pos).get_center()
	var tint := Color(1.0, 0.55, 0.6) if cam.sees_player else Color.WHITE
	draw_texture_rect_region(Atlas.CAMERA, Rect2(c - Vector2(12, 12) * PX, Vector2(24, 24) * PX), Atlas.cell(Atlas.facing_cell(cam.facing), 24, 24), tint)


## Hollow wedge for a rotating camera's next facing (D-36) and a "!" while it sees the player.
func _draw_camera_overlay(cam: Camera, font: Font) -> void:
	var c := _tile_rect(cam.pos).get_center()
	var color := Palette.DANGER if cam.sees_player else Palette.SUSPICION
	if cam.is_rotating():
		var n := Vector2(cam.next_facing())
		var ns := Vector2(-n.y, n.x)
		draw_polyline(PackedVector2Array([c + n * 24.0, c + n * 15.0 + ns * 6.0, c + n * 15.0 - ns * 6.0, c + n * 24.0]), color, 2.0)
	if cam.sees_player:
		_draw_icon(font, c - Vector2(0, 26), "!", Palette.DANGER)


## Valid targets: dashed cyan frame with a dot (ground level).
func _draw_targeting() -> void:
	for tile in targets:
		var rect := _tile_rect(tile).grow(-4)
		var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], Palette.PLAYER, 1.5, 4.0)
		draw_circle(rect.get_center() + Vector2(0, 14), 2.5, Palette.PLAYER)


## Mouse movement preview: dots along the path, solid within this turn's AP, hollow beyond;
## the destination gets a ring (cyan if reachable this turn, amber otherwise).
func _draw_move_preview() -> void:
	if move_preview.is_empty():
		return
	for i in move_preview.size():
		var c := _tile_rect(move_preview[i]).get_center()
		if i < move_preview_reach:
			draw_circle(c, 3.5, Color(Palette.PLAYER, 0.9))
		else:
			draw_arc(c, 3.5, 0.0, TAU, 12, Color(Palette.SUSPICION, 0.9), 1.5)
	var end := _tile_rect(move_preview[move_preview.size() - 1]).get_center()
	var reachable := move_preview_reach >= move_preview.size()
	draw_arc(end, 11.0, 0.0, TAU, 24, Palette.PLAYER if reachable else Palette.SUSPICION, 2.0)


## Capture tiles (D-45, M5E): the tile directly in front of each active guard. A faint red fill,
## diagonal hatching and red corner brackets, distinct from the vision cone's plain tint.
func _draw_capture_tiles() -> void:
	for t in mission.capture_tiles():
		var r := _tile_rect(t).grow(-5)
		draw_rect(r, Color(Palette.DANGER, 0.16))
		var side := r.size.x
		for k in range(1, 6):
			var o := side * k / 3.0
			var a := r.position + Vector2(minf(o, side), maxf(0.0, o - side))
			var b := r.position + Vector2(maxf(0.0, o - side), minf(o, side))
			draw_line(a, b, Color(Palette.DANGER, 0.35), 1.5)
		_draw_brackets(r, Color(Palette.DANGER, 0.9), 8.0, 2.0)


## A route the mouse refuses (it crosses a capture tile): red crosses along it, a red X at the end.
func _draw_move_hazard() -> void:
	if move_hazard.is_empty():
		return
	for i in move_hazard.size():
		var c := _tile_rect(move_hazard[i]).get_center()
		draw_line(c - Vector2(3, 3), c + Vector2(3, 3), Color(Palette.DANGER, 0.8), 1.5)
		draw_line(c - Vector2(3, -3), c + Vector2(3, -3), Color(Palette.DANGER, 0.8), 1.5)
	var end := _tile_rect(move_hazard[move_hazard.size() - 1]).get_center()
	draw_arc(end, 12.0, 0.0, TAU, 24, Palette.DANGER, 2.0)
	draw_line(end - Vector2(7, 7), end + Vector2(7, 7), Palette.DANGER, 2.5)
	draw_line(end - Vector2(7, -7), end + Vector2(7, -7), Palette.DANGER, 2.5)


## Selected target: solid frame with corner brackets (above everything).
func _draw_cursor() -> void:
	if cursor == NO_TILE:
		return
	var r := _tile_rect(cursor).grow(-1)
	draw_rect(r, Palette.PLAYER, false, 3.0)
	_draw_brackets(r, Palette.PLAYER, 10.0, 3.0)


func _draw_brackets(r: Rect2, color: Color, arm: float, width: float) -> void:
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if c.x == r.position.x else -1.0
		var sy := 1.0 if c.y == r.position.y else -1.0
		draw_line(c, c + Vector2(sx * arm, 0), color, width)
		draw_line(c, c + Vector2(0, sy * arm), color, width)


## Tint plus a state-specific pattern: patrol = plain, investigate/search = dots, pursue = hatching.
func _draw_vision(g: Guard) -> void:
	var color := state_color(g.state)
	for tile in mission.visible_tiles(g):
		var rect := _tile_rect(tile)
		# On pixel-art tiles a light fill and a stronger edge keep the artwork visible.
		var on_art := _env != null and _env.styles(tile)
		var fill := (0.2 if g.state == Guard.State.PATROL else 0.24) * (0.4 if on_art else 1.0)
		draw_rect(rect.grow(-1), Color(color, fill))
		draw_rect(rect.grow(-2), Color(color, 0.6 if on_art else 0.35), false, 1.5 if on_art else 1.0)
		match g.state:
			Guard.State.PURSUE:
				for i in 3:
					var o := TILE_SIZE * (0.25 + 0.25 * i)
					draw_line(rect.position + Vector2(o, 0), rect.position + Vector2(0, o), Color(color, 0.5), 1.5)
			Guard.State.INVESTIGATE, Guard.State.SEARCH:
				draw_circle(rect.get_center(), 2.5, Color(color, 0.6))


## Investigation/search destination: dashed amber frame with "?" ("HOLD" for interception posts).
func _draw_target(g: Guard, font: Font) -> void:
	if not g.has_target or g.state == Guard.State.PATROL or g.state == Guard.State.PURSUE or g.state == Guard.State.INCAPACITATED:
		return
	var rect := _tile_rect(g.target).grow(-8)
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], Palette.SUSPICION, 2.0, 4.0)
	if g.info_source == Guard.InfoSource.COMMAND:
		_draw_label(font, rect, "HOLD", Palette.SUSPICION, 10)
	else:
		_draw_label(font, rect, "?", Palette.SUSPICION, 18)


## Row in which an animated character is drawn: the lower of the rows it is between.
func _actor_row(pos: Vector2) -> int:
	return clampi(ceili(pos.y - 0.5 - 0.001), 0, mission.map.height - 1)


## Character sprite with its feet near the bottom of its (animated) tile, plus a contact shadow.
## `pos` is the visual centre in tile units; `crouch` < 1 squashes the sprite (quiet movement).
func _draw_actor(tex: Texture2D, cell_index: int, row: int, pos: Vector2, tint: Color = Color.WHITE, crouch: float = 1.0) -> void:
	var feet := Vector2(pos.x * TILE_SIZE, (pos.y + 0.5) * TILE_SIZE - 4.0 * PX)
	draw_texture_rect(Atlas.SHADOW, Rect2(feet - Vector2(12, 4) * PX, Vector2(24, 8) * PX), false, Color(1, 1, 1, tint.a))
	var h := 48.0 * crouch
	draw_texture_rect_region(tex, Rect2(feet - Vector2(16, h - 3.0) * PX, Vector2(32, h) * PX), Atlas.cell(cell_index, 32, 48, row * 48), tint)


func _feet_ring(pos: Vector2, color: Color, width: float) -> void:
	var c := Vector2(pos.x * TILE_SIZE, (pos.y + 0.5) * TILE_SIZE - 4.0 * PX)
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * 14.0, sin(a) * 5.0) * PX)
	draw_polyline(pts, color, width)


## Guard: armoured officer walking along its path, turning, falling and getting up (M5B); a
## state ring only when not patrolling (state icons and details: _draw_state_icon, tooltip).
func _draw_guard(g: Guard) -> void:
	var a: Dictionary = _anim.guards[g.id]
	var pos: Vector2 = a["pos"]
	if a["lunge_t"] > 0.0:
		pos += a["lunge"] * sin(a["lunge_t"] / 0.25 * PI)
	if g.state != Guard.State.PATROL and g.state != Guard.State.INCAPACITATED:
		_feet_ring(pos, state_color(g.state), 2.0)
	var down: float = a["down"]
	var tint := Color.WHITE
	if a["flicker"] > 0.0 and int(_anim.time * 30.0) % 2 == 0:
		tint = Color(0.6, 1.0, 1.0) # stun flicker
	if down < 1.0:
		var standing := Color(tint, 1.0 - down)
		_draw_actor(Atlas.GUARD, Atlas.facing_cell(a["facing"]), _anim.frame(a) if down == 0.0 else 0, pos, standing, 1.0 - 0.15 * down)
	if down > 0.0:
		_draw_actor(Atlas.GUARD, 4, 0, pos, Color(0.6, 0.6, 0.65, down))


## Contextual icon above a guard: "?" investigating or searching, "!" pursuing, "Z" down.
func _draw_state_icon(g: Guard, font: Font) -> void:
	var glyph := ""
	match g.state:
		Guard.State.INVESTIGATE, Guard.State.SEARCH:
			glyph = "?"
		Guard.State.PURSUE:
			glyph = "!"
		Guard.State.INCAPACITATED:
			glyph = "Z"
	if glyph.is_empty():
		return
	var pos: Vector2 = _anim.guards[g.id]["pos"]
	var above := Vector2(pos.x * TILE_SIZE, (pos.y + 0.5) * TILE_SIZE - (4.0 + 50.0) * PX)
	if g.state == Guard.State.INCAPACITATED:
		above.y = (pos.y - 0.5) * TILE_SIZE + 6.0
	_draw_icon(font, above, glyph, state_color(g.state))


## Diamond badge with a glyph, centred on `at` (design units); `size` scales it (pop effects).
func _draw_icon(font: Font, at: Vector2, glyph: String, color: Color, size: float = 1.0) -> void:
	var r := 9.0 * size
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
	draw_colored_polygon(pts, Color(Palette.BACKGROUND, 0.92))
	pts.append(pts[0])
	draw_polyline(pts, color, 2.0)
	_draw_label(font, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), glyph, color, roundi(12 * size))


## Player: hooded operative walking, creeping (crouched, quiet mode) or sprinting (afterimages);
## a thin cyan ring (red after capture); rises away in the extraction beam. Presentation only.
func _draw_player() -> void:
	var a: Dictionary = _anim.player
	var failed := mission.state.mission_failed
	var pos: Vector2 = a["pos"]
	if a["lunge_t"] > 0.0:
		pos += a["lunge"] * sin(a["lunge_t"] / 0.2 * PI)
	var alpha: float = a["alpha"]
	if mission.state.mission_complete:
		pos.y -= (1.0 - alpha) * 0.6
	var crouch := 0.9 if player_move_mode == 1 and not failed else 1.0
	var cell := Atlas.facing_cell(a["facing"])
	var row := _anim.frame(a)
	if a["moving"] and a["mode"] == 2:
		var back := -Vector2(a["facing"])
		for k in [2, 1]:
			_draw_actor(Atlas.PLAYER, cell, row, pos + back * 0.22 * k, Color(0.5, 1.0, 1.0, 0.18 * (3 - k) * alpha))
	_feet_ring(pos, Color(Palette.DANGER if failed else Palette.PLAYER, alpha), 1.5)
	_draw_actor(Atlas.PLAYER, cell, row, pos, Color(1.0, 0.6, 0.6, alpha) if failed else Color(1, 1, 1, alpha), crouch)


## Progress 0..1 of an effect (negative while delayed).
func _effect_progress(e: Dictionary) -> float:
	var t: float = e["t"] - e.get("delay", 0.0)
	return t / e["dur"] if t >= 0.0 else -1.0


## Short visual effects (M5B): detection pops and rings, decoy throw and noise, stun bolt,
## takedown impact, dust, collection feedback, extraction beam.
func _draw_effects(font: Font) -> void:
	for e in _anim.effects:
		var k := _effect_progress(e)
		if k < 0.0:
			continue
		var at: Vector2 = e["at"] * TILE_SIZE
		match e["kind"]:
			"pop":
				var bounce := 1.0 + 0.5 * sin(minf(k * 2.0, 1.0) * PI)
				_draw_icon(font, at - Vector2(0, (0.5 + 0.2 * k) * TILE_SIZE + 26.0), e["glyph"], Palette.DANGER, bounce)
			"ring":
				var color := Palette.DANGER if e["color"] == "danger" else Palette.SUSPICION
				draw_arc(at, (0.2 + 0.8 * k) * TILE_SIZE, 0.0, TAU, 32, Color(color, 1.0 - k), 3.0)
			"throw":
				var from: Vector2 = e["from"] * TILE_SIZE
				var p := from.lerp(at, k) - Vector2(0, sin(k * PI) * 0.6 * TILE_SIZE)
				draw_circle(p, 5.0, Palette.BACKGROUND)
				draw_circle(p, 2.5, Atlas.CYAN if int(k * 10.0) % 2 == 0 else Atlas.AMBER)
			"noise":
				for i in 3:
					var kk := k - i * 0.2
					if kk > 0.0 and kk < 1.0:
						draw_arc(at, (0.3 + 2.2 * kk) * TILE_SIZE, 0.0, TAU, 40, Color(Palette.SUSPICION, 0.7 * (1.0 - kk)), 2.0)
			"bolt":
				var from: Vector2 = e["from"] * TILE_SIZE - Vector2(0, 0.4 * TILE_SIZE)
				var to := at - Vector2(0, 0.4 * TILE_SIZE)
				var pts := PackedVector2Array([from])
				var n := 7
				for i in range(1, n):
					var base := from.lerp(to, float(i) / n)
					var side := (to - from).orthogonal().normalized() * (8.0 if (i + int(_anim.time * 40.0)) % 2 == 0 else -8.0)
					pts.append(base + side)
				pts.append(to)
				draw_polyline(pts, Color(Atlas.CYAN, 1.0 - k), 3.0)
				draw_polyline(pts, Color(1, 1, 1, 0.8 * (1.0 - k)), 1.0)
			"impact":
				for i in 8:
					var d := Vector2.from_angle(TAU * i / 8.0)
					draw_line(at - Vector2(0, 0.4 * TILE_SIZE) + d * (6.0 + 18.0 * k), at - Vector2(0, 0.4 * TILE_SIZE) + d * (12.0 + 26.0 * k), Color(1, 1, 1, 1.0 - k), 2.0)
			"dust":
				for i in 5:
					var d := Vector2(cos(TAU * i / 5.0) * 1.6, -absf(sin(TAU * i / 5.0)) * 0.5)
					draw_circle(at + Vector2(0, 0.35 * TILE_SIZE) + d * 14.0 * k, 4.0 * (1.0 - k) + 1.0, Color(0.55, 0.6, 0.68, 0.5 * (1.0 - k)))
			"collect":
				for i in 10:
					var x := (i - 4.5) * 4.0
					var y := -k * (30.0 + (i % 3) * 14.0)
					draw_rect(Rect2(at + Vector2(x, y - 0.3 * TILE_SIZE), Vector2(3, 3)), Color(Atlas.GREEN, 1.0 - k))
				_draw_label(font, Rect2(at - Vector2(TILE_SIZE, (0.9 + 0.6 * k) * TILE_SIZE), Vector2(TILE_SIZE * 2.0, 16)), e["text"], Color(Atlas.GREEN, 1.0 - k * k), 14)
			"beam":
				var w := TILE_SIZE * 0.5 * sin(k * PI)
				draw_rect(Rect2(at.x - w / 2.0, at.y - 4.0 * TILE_SIZE, w, 4.0 * TILE_SIZE + 0.4 * TILE_SIZE), Color(Atlas.CYAN, 0.35 * sin(k * PI)))
				draw_rect(Rect2(at.x - w / 6.0, at.y - 4.0 * TILE_SIZE, w / 3.0, 4.0 * TILE_SIZE + 0.4 * TILE_SIZE), Color(1, 1, 1, 0.5 * sin(k * PI)))


## Screen-edge pulse for alert escalation and capture (screen space).
func _draw_vignette() -> void:
	var v := _anim.vignette
	if v.is_empty():
		return
	var k: float = v["t"] / v["dur"]
	var color := Palette.DANGER if v["color"] == "danger" else Palette.SUSPICION
	var strength := sin(minf(k * 3.0, 1.0) * PI * 0.5) * (1.0 - k)
	var band := 10.0
	for i in 6:
		var c := Color(color, 0.28 * strength * (1.0 - i / 6.0))
		var inset := i * band
		draw_rect(Rect2(inset, inset, size.x - inset * 2.0, band), c)
		draw_rect(Rect2(inset, size.y - inset - band, size.x - inset * 2.0, band), c)
		draw_rect(Rect2(inset, inset + band, band, size.y - (inset + band) * 2.0), c)
		draw_rect(Rect2(size.x - inset - band, inset + band, band, size.y - (inset + band) * 2.0), c)


## Objective reach hints on the art: a green frame when the player can use the terminal or the
## intelligence locker from where they stand (same rule as the interaction).
func _draw_objective_hints(map: MissionMap) -> void:
	if not mission.state.files_acquired and mission.can_reach_terminal():
		_draw_brackets(_tile_rect(map.terminal).grow(-2), Palette.OBJECTIVE, 10.0, 2.5)
	if map.has_intel and not mission.state.intel_acquired and mission.can_reach_intel():
		_draw_brackets(_tile_rect(map.intel).grow(-2), Palette.OBJECTIVE, 10.0, 2.5)


## Small green chevrons over objectives that are still pending (shape, not only colour; details in
## the tooltip and the objective line).
func _draw_objective_beacons(map: MissionMap) -> void:
	var s := mission.state
	var pending: Array[Vector2i] = []
	if not s.files_acquired:
		pending.append(map.terminal)
	elif s.player_pos != map.extraction:
		pending.append(map.extraction)
	if map.has_intel and not s.intel_acquired:
		pending.append(map.intel)
	for t in pending:
		var top := _tile_rect(t).position + Vector2(TILE_SIZE / 2.0, -16.0 * PX if t != map.extraction else 6.0)
		var pts := PackedVector2Array([top + Vector2(-7, -6), top + Vector2(0, 1), top + Vector2(7, -6), top + Vector2(0, -2)])
		draw_colored_polygon(pts, Palette.OBJECTIVE)
		pts.append(pts[0])
		draw_polyline(pts, Palette.BACKGROUND, 1.0)


func _draw_terminal(map: MissionMap, font: Font) -> void:
	var rect := _tile_rect(map.terminal).grow(-6)
	var acquired := mission.state.files_acquired
	draw_rect(rect, Palette.BACKGROUND)
	draw_rect(rect, Palette.OBJECTIVE, false, 3.0)
	# Hint ring when the player stands orthogonally adjacent and can access it.
	if not acquired and mission.can_reach_terminal():
		draw_rect(_tile_rect(map.terminal).grow(-1), Palette.OBJECTIVE.lightened(0.3), false, 2.0)
	_draw_label(font, rect, "OK" if acquired else "TERM", Palette.OBJECTIVE)


## Optional intelligence cabinet (D-38): framed cabinet with drawer handles; "INTEL", then "OK".
func _draw_intel(map: MissionMap, font: Font) -> void:
	var tile_rect := _tile_rect(map.intel)
	var rect := tile_rect.grow(-4)
	var acquired := mission.state.intel_acquired
	var color := Palette.OBJECTIVE.darkened(0.35) if acquired else Palette.OBJECTIVE.lerp(Palette.PLAYER, 0.5)
	draw_rect(tile_rect, Palette.WALL.darkened(0.1))
	draw_rect(rect, Palette.BACKGROUND)
	draw_rect(rect, color, false, 2.0)
	for y in [rect.position.y + 7.0, rect.end.y - 7.0]:
		draw_line(Vector2(rect.get_center().x - 6.0, y), Vector2(rect.get_center().x + 6.0, y), color, 2.0)
	if not acquired and mission.can_reach_intel():
		draw_rect(tile_rect.grow(-1), color.lightened(0.3), false, 2.0)
	_draw_label(font, rect, "OK" if acquired else "INTEL", color, 10)


## Patrol preview (D-29): the next FORECAST_ACTIVATIONS scheduled activations of a patrolling guard
## (numbered positions, look facings) and its next waypoint with that waypoint's behaviour. Guards
## that are not patrolling are marked OFF ROUTE: their movement is not predictable from the schedule.
func _draw_forecast(g: Guard, font: Font) -> void:
	var color := state_color(Guard.State.PATROL)
	if g.state != Guard.State.PATROL:
		_draw_label(font, Rect2(_tile_rect(g.pos).position + Vector2(0, TILE_SIZE - 12), Vector2(TILE_SIZE, 12)), "OFF ROUTE", state_color(g.state), 8)
		return
	if g.route.is_empty():
		return
	var steps := mission.forecast(g, FORECAST_ACTIVATIONS)
	var points := PackedVector2Array([_tile_rect(g.pos).get_center()])
	var numbers := {}
	for i in steps.size():
		var e: Dictionary = steps[i]
		var p: Vector2i = e["pos"]
		var center := _tile_rect(p).get_center()
		if points[points.size() - 1] != center:
			points.append(center)
		if not numbers.has(p):
			numbers[p] = []
		numbers[p].append(str(i + 1))
		if e["kind"] == "look":
			var f := Vector2(e["facing"])
			draw_line(center, center + f * 18.0, Color(color, 0.8), 2.0)
	for i in points.size() - 1:
		draw_dashed_line(points[i], points[i + 1], Color(color, 0.7), 2.0, 5.0)
	for p in numbers:
		var r := _tile_rect(p)
		_draw_label(font, Rect2(r.position + Vector2(TILE_SIZE * 0.5, TILE_SIZE - 14), Vector2(TILE_SIZE * 0.5, 14)), ",".join(numbers[p]), color, 9)
	var wp: Vector2i = g.route[g.route_index]
	var wc := _tile_rect(wp).get_center()
	draw_polyline(PackedVector2Array([wc + Vector2(0, -20), wc + Vector2(20, 0), wc + Vector2(0, 20), wc + Vector2(-20, 0), wc + Vector2(0, -20)]), Color(color, 0.9), 1.5)
	_draw_label(font, Rect2(_tile_rect(wp).position + Vector2(0, TILE_SIZE - 14), Vector2(TILE_SIZE * 0.5, 14)), "W%d" % g.id, color, 9)
	var behaviour := waypoint_tag(g, g.route_index)
	if not behaviour.is_empty():
		_draw_label(font, Rect2(_tile_rect(wp).position + Vector2(0, 10), Vector2(TILE_SIZE, 12)), behaviour, color, 8)


## Scheduled behaviour at a waypoint (D-37): "WAIT n", "LOOK n" or "" when the guard walks on.
static func waypoint_tag(g: Guard, index: int) -> String:
	var looks: int = g.route_look[index].size()
	var wait: int = g.route_wait[index]
	if looks > 0:
		return "LOOK %d" % maxi(looks, wait)
	return "WAIT %d" % wait if wait > 0 else ""


func _draw_extraction(map: MissionMap, font: Font) -> void:
	var rect := _tile_rect(map.extraction).grow(-5)
	var unlocked := mission.state.files_acquired
	var color := Palette.OBJECTIVE if unlocked else Palette.OBJECTIVE.darkened(0.45)
	# Dashed outline distinguishes extraction from the terminal's solid frame.
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], color, 2.0, 5.0)
	if mission.state.player_pos != map.extraction:
		_draw_label(font, rect, "EXIT" if unlocked else "LOCK", color)


## Tile rectangle in design units (TILE_SIZE per tile); the draw transform maps it to pixels.
func _tile_rect(pos: Vector2i) -> Rect2:
	return Rect2(Vector2(pos) * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))


## Labels are drawn in screen space so small maps keep legible text (MIN_FONT_PX).
func _draw_label(font: Font, rect: Rect2, text: String, color: Color, font_size: int = -1) -> void:
	if font_size < 0:
		font_size = 12 if text.length() > 2 else 18
	var k := _scale()
	var screen := Rect2(_view_origin() + rect.position * k, rect.size * k)
	var px := maxi(roundi(font_size * k), MIN_FONT_PX)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var baseline := screen.get_center() + Vector2(-text_size.x / 2.0, font.get_ascent(px) / 2.0 - 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(font, baseline.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	draw_set_transform(_view_origin(), 0.0, Vector2(k, k))
