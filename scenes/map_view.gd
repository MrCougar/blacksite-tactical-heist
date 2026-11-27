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

signal tile_clicked(tile: Vector2i)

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
## Enemy-phase activations shown by the patrol preview.
const FORECAST_ACTIVATIONS := 6
## Current on-screen tile size in pixels and the grid's top-left corner in local coordinates.
var tile_px: int = TILE_SIZE
var grid_origin: Vector2 = Vector2.ZERO

var _env: EnvironmentArt
var _light_layer: Control
var _blink: int = 0
var _player_facing: Vector2i = Vector2i.DOWN
var _last_player_pos: Vector2i = NO_TILE
var _fit_px: int = TILE_SIZE
var _zoomed: bool = false
var _safe_top: float = 0.0
var _safe_bottom: float = 0.0
var _dragging: bool = false
var _hover: Vector2i = NO_TILE


func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST # crisp pixel art
	tooltip_text = " " # enables _get_tooltip()
	resized.connect(_update_layout)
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
	timer.wait_time = 0.6
	timer.autostart = true
	timer.timeout.connect(_on_blink)
	add_child(timer)


## `areas` is the level's optional AREAS list (area names, styled areas).
func setup(p_mission: Mission, areas: Array = []) -> void:
	mission = p_mission
	_env = EnvironmentArt.new(mission.map, areas)
	custom_minimum_size = Vector2(mission.map.width, mission.map.height) * MIN_TILE_PX
	_update_layout()


## Screen space covered by HUD bars at the top and bottom; the fitted map avoids it.
func set_safe_area(top: float, bottom: float) -> void:
	_safe_top = top
	_safe_bottom = bottom
	_update_layout()


func _safe_rect() -> Rect2:
	return Rect2(0.0, _safe_top, size.x, maxf(size.y - _safe_top - _safe_bottom, 1.0))


## Fits the grid into the safe area (whole pixels, multiples of 8 for crisp art) unless zoomed.
func _update_layout() -> void:
	if mission == null:
		return
	var safe := _safe_rect()
	var w := mission.map.width
	var h := mission.map.height
	var fit := floori(minf(safe.size.x / w, safe.size.y / h)) if safe.size.x > 0 and safe.size.y > 0 else TILE_SIZE
	if fit >= MIN_TILE_PX:
		fit -= fit % 8
	_fit_px = clampi(fit, MIN_TILE_PX, MAX_TILE_PX)
	if not _zoomed or tile_px <= _fit_px:
		_zoomed = false
		tile_px = _fit_px
	_clamp_origin(not _zoomed)
	queue_redraw()


## Zoom one step in (+1) or out (-1), keeping the grid point under `anchor` fixed.
func zoom_step(direction: int, anchor: Vector2) -> void:
	if mission == null:
		return
	var levels: Array[int] = [_fit_px]
	for s in ZOOM_STEPS:
		if s > _fit_px:
			levels.append(s)
	var i := levels.find(tile_px)
	if i < 0:
		i = 0
	var next: int = levels[clampi(i + direction, 0, levels.size() - 1)]
	if next == tile_px:
		return
	var grid_point := (anchor - grid_origin) / tile_px
	tile_px = next
	_zoomed = next != _fit_px
	grid_origin = (anchor - grid_point * next).floor()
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
	grid_origin = (grid_origin + delta).floor()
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
	grid_origin = (_safe_rect().get_center() - (Vector2(tile) + Vector2(0.5, 0.5)) * tile_px).floor()
	_clamp_origin(false)
	queue_redraw()


## Centres axes where the grid fits; otherwise keeps at least one tile of the grid edge in view.
func _clamp_origin(center: bool) -> void:
	var safe := _safe_rect()
	var grid := Vector2(mission.map.width, mission.map.height) * tile_px
	for axis in 2:
		if center or grid[axis] <= safe.size[axis]:
			grid_origin[axis] = floorf(safe.position[axis] + (safe.size[axis] - grid[axis]) / 2.0)
		else:
			var low := safe.end[axis] - grid[axis] - tile_px
			var high := safe.position[axis] + tile_px
			grid_origin[axis] = clampf(grid_origin[axis], low, high)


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

## Left click picks equipment targets (mouse movement is deferred, D-24); wheel zooms; right or
## middle drag pans; hovering shows details in a tooltip.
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
			pan_by(motion.relative)
		var tile := tile_at_point(motion.position)
		if tile != _hover:
			_hover = tile
			queue_redraw()


func _on_mouse_exited() -> void:
	_dragging = false
	if _hover != NO_TILE:
		_hover = NO_TILE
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
		lines.append("Door · %s" % {MissionMap.DoorState.OPEN: "open", MissionMap.DoorState.CLOSED: "closed", MissionMap.DoorState.LOCKED: "locked"}[map.door_state(t)])
	elif t == map.terminal:
		lines.append("Terminal · research files" + (" (acquired)" if s.files_acquired else " · E, 2 AP, stand next to it"))
	elif map.has_intel and t == map.intel:
		lines.append("Security intelligence (optional)" + (" (collected)" if s.intel_acquired else " · I, 2 AP, stand next to it"))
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
	return "\n".join(lines)


func _on_blink() -> void:
	_blink = 1 - _blink
	if _env != null and _env.has_styled_area():
		queue_redraw()


func _scale() -> float:
	return float(tile_px) / TILE_SIZE


# --- Drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	if mission == null:
		return
	draw_set_transform(grid_origin, 0.0, Vector2(_scale(), _scale()))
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
	# Object pass, row by row: lower rows overlap higher ones (layered 3/4 depth).
	_update_player_facing()
	for y in map.height:
		if styled:
			_env.draw_row(self, y, _blink, s.files_acquired, s.intel_acquired)
		for cam in mission.state.cameras:
			if cam.pos.y == y:
				_draw_camera(cam)
		for x in map.width:
			for g in mission.state.guards:
				if g.pos == Vector2i(x, y):
					_draw_guard(g)
			if mission.state.player_pos == Vector2i(x, y):
				_draw_player()
	# Top overlays: contextual state icons, camera next facing, targeting cursor, hover.
	for g in mission.state.guards:
		_draw_state_icon(g, font)
	for cam in mission.state.cameras:
		_draw_camera_overlay(cam, font)
	if styled:
		_draw_objective_beacons(map)
	_draw_cursor()
	if _hover != NO_TILE:
		_draw_brackets(_tile_rect(_hover).grow(-2), Color(Palette.PLAYER, 0.7), 8.0, 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_light_layer.queue_redraw()


func _draw_lights() -> void:
	if _env == null or mission == null:
		return
	if not _env.has_styled_area():
		return
	_light_layer.draw_set_transform(grid_origin, 0.0, Vector2(_scale(), _scale()))
	_env.draw_lights(_light_layer, mission.state.files_acquired, mission.state.intel_acquired)
	# The player's own faint cyan glow helps locate them in the dark.
	var p := Vector2(mission.state.player_pos) + Vector2(0.5, 0.6)
	_light_layer.draw_texture_rect(Atlas.GLOW, Rect2((p - Vector2(0.9, 0.9)) * TILE_SIZE, Vector2(1.8, 1.8) * TILE_SIZE), false,
			Color(Palette.DANGER if mission.state.mission_failed else Atlas.CYAN, 0.22))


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


## Character sprite standing on its tile (feet near the tile's bottom edge), with a contact shadow.
func _draw_actor(tex: Texture2D, cell_index: int, pos: Vector2i, tint: Color = Color.WHITE) -> void:
	var rect := _tile_rect(pos)
	var feet := Vector2(rect.get_center().x, rect.end.y - 4.0 * PX)
	draw_texture_rect(Atlas.SHADOW, Rect2(feet - Vector2(12, 4) * PX, Vector2(24, 8) * PX), false)
	draw_texture_rect_region(tex, Rect2(feet - Vector2(16, 45) * PX, Vector2(32, 48) * PX), Atlas.cell(cell_index, 32, 48), tint)


func _feet_ring(pos: Vector2i, color: Color, width: float) -> void:
	var rect := _tile_rect(pos)
	var c := Vector2(rect.get_center().x, rect.end.y - 4.0 * PX)
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * 14.0, sin(a) * 5.0) * PX)
	draw_polyline(pts, color, width)


## Guard: armoured officer sprite facing its direction; a state ring only when not patrolling;
## knocked-out guards lie down (state icons and details: _draw_state_icon, tooltip).
func _draw_guard(g: Guard) -> void:
	if g.state != Guard.State.PATROL and g.state != Guard.State.INCAPACITATED:
		_feet_ring(g.pos, state_color(g.state), 2.0)
	if g.state == Guard.State.INCAPACITATED:
		_draw_actor(Atlas.GUARD, 4, g.pos, Color(0.6, 0.6, 0.65))
	else:
		_draw_actor(Atlas.GUARD, Atlas.facing_cell(g.facing), g.pos)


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
	var rect := _tile_rect(g.pos)
	var above := Vector2(rect.get_center().x, rect.end.y - (4.0 + 50.0) * PX)
	if g.state == Guard.State.INCAPACITATED:
		above.y = rect.position.y + 6.0
	_draw_icon(font, above, glyph, state_color(g.state))


## Diamond badge with a glyph, centred on `at` (design units).
func _draw_icon(font: Font, at: Vector2, glyph: String, color: Color) -> void:
	var r := 9.0
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
	draw_colored_polygon(pts, Color(Palette.BACKGROUND, 0.92))
	pts.append(pts[0])
	draw_polyline(pts, color, 2.0)
	_draw_label(font, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), glyph, color, 12)


func _update_player_facing() -> void:
	var pos := mission.state.player_pos
	if _last_player_pos != NO_TILE and pos != _last_player_pos:
		var d := pos - _last_player_pos
		_player_facing = Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	_last_player_pos = pos


## Player: hooded operative (cyan visor and scarf) facing the last move, on a thin cyan ring
## (red after capture). Facing is presentation only.
func _draw_player() -> void:
	var failed := mission.state.mission_failed
	_feet_ring(mission.state.player_pos, Palette.DANGER if failed else Palette.PLAYER, 1.5)
	_draw_actor(Atlas.PLAYER, Atlas.facing_cell(_player_facing), mission.state.player_pos, Color(1.0, 0.6, 0.6) if failed else Color.WHITE)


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
	var screen := Rect2(grid_origin + rect.position * k, rect.size * k)
	var px := maxi(roundi(font_size * k), MIN_FONT_PX)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var baseline := screen.get_center() + Vector2(-text_size.x / 2.0, font.get_ascent(px) / 2.0 - 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(font, baseline.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	draw_set_transform(grid_origin, 0.0, Vector2(k, k))
