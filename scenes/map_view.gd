extends Control
## Draws the facility grid from authoritative mission state using placeholder shapes.
## Every element carries a shape, pattern or text label in addition to color (GDD §10.4).
## Vision overlays come from Mission.visible_tiles(), the same rule used for detection.
##
## Responsive scaling (D-28): drawing code works in "design units" of TILE_SIZE (48) per tile.
## _draw() applies one transform (grid_origin offset + tile_px / TILE_SIZE scale) computed from
## this control's current size, so the whole map fits the available area at any window size.
## Text is drawn in screen space with a minimum size for legibility. The authoritative grid never
## changes; tile_rect_px() and tile_at_point() are the only pixel <-> grid conversions.

const Camera = preload("res://core/camera.gd")
const Guard = preload("res://core/guard.gd")
const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")
const Palette = preload("res://scenes/palette.gd")

signal tile_clicked(tile: Vector2i)

const TILE_SIZE := 48
const NO_TILE := Vector2i(-1, -1)
## Pixel tile size limits; the map scales between them to fit the available area.
const MIN_TILE_PX := 16
const MAX_TILE_PX := 64
## Smallest on-screen font size for tags and labels.
const MIN_FONT_PX := 8
const STATE_TAGS := {
	Guard.State.PATROL: "PAT",
	Guard.State.INVESTIGATE: "INV",
	Guard.State.PURSUE: "PUR",
	Guard.State.SEARCH: "SRCH",
	Guard.State.INCAPACITATED: "KO",
}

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


func _ready() -> void:
	clip_contents = true
	resized.connect(_update_layout)


func setup(p_mission: Mission) -> void:
	mission = p_mission
	custom_minimum_size = Vector2(mission.map.width, mission.map.height) * MIN_TILE_PX
	_update_layout()


## Fits the grid into the current size: whole-pixel tiles (crisp alignment), centred.
func _update_layout() -> void:
	if mission == null:
		return
	var w := mission.map.width
	var h := mission.map.height
	var fit := floori(minf(size.x / w, size.y / h)) if size.x > 0 and size.y > 0 else TILE_SIZE
	tile_px = clampi(fit, MIN_TILE_PX, MAX_TILE_PX)
	grid_origin = ((size - Vector2(w, h) * tile_px) / 2.0).floor()
	queue_redraw()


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


## Mouse is used only to pick equipment targets; mouse movement is deferred to M5 (D-24).
func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or mission == null:
		return
	var tile := tile_at_point(click.position)
	if tile != NO_TILE:
		tile_clicked.emit(tile)
		accept_event()


func _scale() -> float:
	return float(tile_px) / TILE_SIZE


func _draw() -> void:
	if mission == null:
		return
	draw_set_transform(grid_origin, 0.0, Vector2(_scale(), _scale()))
	var map := mission.map
	var font := get_theme_default_font()
	for y in map.height:
		for x in map.width:
			var pos := Vector2i(x, y)
			var rect := _tile_rect(pos)
			if map.tile_at(pos) == MissionMap.Tile.WALL:
				draw_rect(rect, Palette.WALL)
				draw_rect(rect.grow(-3), Palette.WALL.darkened(0.25), false, 2.0)
			else:
				draw_rect(rect, Palette.FLOOR)
				draw_rect(rect, Palette.BACKGROUND, false, 1.0)
	for door in map.doors:
		_draw_door(map, door, font)
	for cam in mission.state.cameras:
		_draw_camera_coverage(cam)
	for g in mission.state.guards:
		_draw_vision(g)
	_draw_terminal(map, font)
	_draw_extraction(map, font)
	if map.has_intel:
		_draw_intel(map, font)
	if show_patrols:
		for g in mission.state.guards:
			_draw_forecast(g, font)
	for g in mission.state.guards:
		_draw_target(g, font)
	for g in mission.state.guards:
		_draw_guard(g, font)
	for cam in mission.state.cameras:
		_draw_camera(cam, font)
	_draw_player(font)
	_draw_targeting()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Doors (D-10): open = two jambs and a dashed panel; closed = solid panel; locked = solid panel
## with a cross bar. Each also carries a text tag (OPEN / SHUT / LOCKED).
func _draw_door(map: MissionMap, pos: Vector2i, font: Font) -> void:
	var rect := _tile_rect(pos)
	var c := rect.get_center()
	# Panel runs across the passage: vertical when walls are above and below.
	var vertical := map.tile_at(pos + Vector2i.UP) == MissionMap.Tile.WALL and map.tile_at(pos + Vector2i.DOWN) == MissionMap.Tile.WALL
	var half := Vector2(0, TILE_SIZE * 0.42) if vertical else Vector2(TILE_SIZE * 0.42, 0)
	var state: MissionMap.DoorState = map.door_state(pos)
	var tag := "OPEN"
	var color := Palette.TEXT.darkened(0.2)
	match state:
		MissionMap.DoorState.OPEN:
			draw_rect(Rect2(c - half - Vector2(3, 3), Vector2(6, 6)), color)
			draw_rect(Rect2(c + half - Vector2(3, 3), Vector2(6, 6)), color)
			draw_dashed_line(c - half, c + half, Color(color, 0.6), 1.5, 4.0)
		MissionMap.DoorState.CLOSED:
			tag = "SHUT"
			draw_line(c - half, c + half, Palette.WALL.lightened(0.35), 8.0)
			draw_line(c - half, c + half, Palette.BACKGROUND, 1.0)
		MissionMap.DoorState.LOCKED:
			tag = "LOCKED"
			color = Palette.DANGER
			draw_line(c - half, c + half, Palette.WALL.lightened(0.35), 8.0)
			var across := Vector2(half.y, half.x) * 0.45
			draw_line(c - across, c + across, color, 3.0)
			draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), color, false, 2.0)
	_draw_label(font, Rect2(rect.position, Vector2(TILE_SIZE, 12)), tag, color, 9)


## Camera coverage (same rule as camera detection): faint tint with horizontal scan lines.
## Rotating cameras (D-36) also outline, dashed, the tiles they will cover after the next rotation.
func _draw_camera_coverage(cam: Camera) -> void:
	var color := Palette.DANGER if cam.sees_player else Palette.SUSPICION.lerp(Palette.TEXT, 0.4)
	var now := mission.camera_tiles(cam)
	for tile in now:
		var rect := _tile_rect(tile).grow(-2)
		draw_rect(rect, Color(color, 0.12 if not cam.sees_player else 0.2))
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


## Camera: diamond body on its wall tile, facing wedge, id and "CAM" tag.
func _draw_camera(cam: Camera, font: Font) -> void:
	var rect := _tile_rect(cam.pos)
	var c := rect.get_center()
	var color := Palette.DANGER if cam.sees_player else Palette.SUSPICION
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11), c + Vector2(11, 0), c + Vector2(0, 11), c + Vector2(-11, 0)]), Palette.BACKGROUND)
	draw_polyline(PackedVector2Array([c + Vector2(0, -11), c + Vector2(11, 0), c + Vector2(0, 11), c + Vector2(-11, 0), c + Vector2(0, -11)]), color, 2.0)
	var f := Vector2(cam.facing)
	var side := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([c + f * 20.0, c + f * 12.0 + side * 6.0, c + f * 12.0 - side * 6.0]), color)
	var tag := "CAM"
	if cam.is_rotating():
		# Hollow wedge: the facing after the next enemy phase (D-36).
		var n := Vector2(cam.next_facing())
		var ns := Vector2(-n.y, n.x)
		draw_polyline(PackedVector2Array([c + n * 21.0, c + n * 12.0 + ns * 6.0, c + n * 12.0 - ns * 6.0, c + n * 21.0]), color, 2.5)
		tag = "ROT"
	_draw_label(font, Rect2(c - Vector2(11, 11), Vector2(22, 22)), "C%d" % cam.id, color, 10)
	_draw_label(font, Rect2(rect.position, Vector2(TILE_SIZE, 12)), tag, color, 9)


## Valid targets: dashed cyan frame with a dot. Selected target: solid frame with corner brackets.
func _draw_targeting() -> void:
	for tile in targets:
		var rect := _tile_rect(tile).grow(-4)
		var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], Palette.PLAYER, 1.5, 4.0)
		draw_circle(rect.get_center() + Vector2(0, 14), 2.5, Palette.PLAYER)
	if cursor != NO_TILE:
		var r := _tile_rect(cursor).grow(-1)
		draw_rect(r, Palette.PLAYER, false, 3.0)
		var arm := 10.0
		for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			var sx := 1.0 if c.x == r.position.x else -1.0
			var sy := 1.0 if c.y == r.position.y else -1.0
			draw_line(c - Vector2(sx, sy) * 3.0, c + Vector2(sx * arm, -sy * 3.0), Palette.PLAYER, 3.0)
			draw_line(c - Vector2(sx, sy) * 3.0, c + Vector2(-sx * 3.0, sy * arm), Palette.PLAYER, 3.0)


## Tint plus a state-specific pattern: patrol = plain, investigate/search = dots, pursue = hatching.
func _draw_vision(g: Guard) -> void:
	var color := state_color(g.state)
	for tile in mission.visible_tiles(g):
		var rect := _tile_rect(tile)
		draw_rect(rect.grow(-1), Color(color, 0.2 if g.state == Guard.State.PATROL else 0.24))
		draw_rect(rect.grow(-2), Color(color, 0.35), false, 1.0)
		match g.state:
			Guard.State.PURSUE:
				for i in 3:
					var o := TILE_SIZE * (0.25 + 0.25 * i)
					draw_line(rect.position + Vector2(o, 0), rect.position + Vector2(0, o), Color(color, 0.5), 1.5)
			Guard.State.INVESTIGATE, Guard.State.SEARCH:
				draw_circle(rect.get_center(), 2.5, Color(color, 0.6))


## Investigation/search destination: dashed amber frame with "?".
func _draw_target(g: Guard, font: Font) -> void:
	if not g.has_target or g.state == Guard.State.PATROL or g.state == Guard.State.PURSUE:
		return
	var rect := _tile_rect(g.target).grow(-8)
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], Palette.SUSPICION, 2.0, 4.0)
	# Interception posts assigned by the security commander (M4) read HOLD instead of "?".
	if g.info_source == Guard.InfoSource.COMMAND:
		_draw_label(font, rect, "HOLD", Palette.SUSPICION, 10)
	else:
		_draw_label(font, rect, "?", Palette.SUSPICION, 18)


## Guard: square body with id, a facing wedge, and a state tag at the top of the tile.
func _draw_guard(g: Guard, font: Font) -> void:
	var rect := _tile_rect(g.pos)
	var center := rect.get_center()
	var color := state_color(g.state)
	var body := Rect2(center - Vector2(13, 13), Vector2(26, 26))
	draw_rect(body, Palette.BACKGROUND)
	draw_rect(body, color, false, 2.5)
	var f := Vector2(g.facing)
	var side := Vector2(-f.y, f.x)
	var tip := center + f * 22.0
	draw_colored_polygon(PackedVector2Array([tip, center + f * 14.0 + side * 7.0, center + f * 14.0 - side * 7.0]), color)
	_draw_label(font, body, str(g.id), color, 15)
	var tag: String = STATE_TAGS[g.state]
	if g.state == Guard.State.INCAPACITATED:
		# Crossed-out body plus remaining enemy phases.
		draw_line(body.position, body.end, color, 2.0)
		draw_line(Vector2(body.end.x, body.position.y), Vector2(body.position.x, body.end.y), color, 2.0)
		tag = "KO %d" % g.incapacitated_remaining
	_draw_label(font, Rect2(rect.position, Vector2(TILE_SIZE, 12)), tag, color, 9)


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


func _draw_player(font: Font) -> void:
	var rect := _tile_rect(mission.state.player_pos)
	var color := Palette.DANGER if mission.state.mission_failed else Palette.PLAYER
	draw_circle(rect.get_center(), TILE_SIZE * 0.34, color)
	draw_arc(rect.get_center(), TILE_SIZE * 0.34, 0.0, TAU, 32, Palette.BACKGROUND, 2.0)
	_draw_label(font, rect, "X" if mission.state.mission_failed else "P", Palette.BACKGROUND)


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
