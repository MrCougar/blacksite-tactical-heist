extends Control
## Draws the facility grid from authoritative mission state using placeholder shapes.
## Every element carries a shape, pattern or text label in addition to color (GDD §10.4).
## Vision overlays come from Mission.visible_tiles(), the same rule used for detection.

const Guard = preload("res://core/guard.gd")
const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")
const Palette = preload("res://scenes/palette.gd")

signal tile_clicked(tile: Vector2i)

const TILE_SIZE := 48
const NO_TILE := Vector2i(-1, -1)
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


func setup(p_mission: Mission) -> void:
	mission = p_mission
	custom_minimum_size = Vector2(mission.map.width, mission.map.height) * TILE_SIZE
	queue_redraw()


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
	var tile := Vector2i((click.position / TILE_SIZE).floor())
	if mission.map.in_bounds(tile):
		tile_clicked.emit(tile)
		accept_event()


func _draw() -> void:
	if mission == null:
		return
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
	for g in mission.state.guards:
		_draw_vision(g)
	_draw_terminal(map, font)
	_draw_extraction(map, font)
	for g in mission.state.guards:
		_draw_target(g, font)
	for g in mission.state.guards:
		_draw_guard(g, font)
	_draw_player(font)
	_draw_targeting()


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


func _tile_rect(pos: Vector2i) -> Rect2:
	return Rect2(Vector2(pos) * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))


func _draw_label(font: Font, rect: Rect2, text: String, color: Color, font_size: int = -1) -> void:
	if font_size < 0:
		font_size = 12 if text.length() > 2 else 18
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := rect.get_center() + Vector2(-text_size.x / 2.0, font.get_ascent(font_size) / 2.0 - 1.0)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
