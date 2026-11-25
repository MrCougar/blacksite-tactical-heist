extends Control
## Draws the facility grid from authoritative mission state using placeholder shapes.
## Every element carries a shape or text label in addition to color (GDD §10.4).

const Mission = preload("res://core/mission.gd")
const MissionMap = preload("res://core/mission_map.gd")
const Palette = preload("res://scenes/palette.gd")

const TILE_SIZE := 48

var mission: Mission


func setup(p_mission: Mission) -> void:
	mission = p_mission
	custom_minimum_size = Vector2(mission.map.width, mission.map.height) * TILE_SIZE
	queue_redraw()


func _draw() -> void:
	if mission == null:
		return
	var map := mission.map
	var font := get_theme_default_font()
	for y in map.height:
		for x in map.width:
			var pos := Vector2i(x, y)
			var rect := Rect2(Vector2(pos) * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))
			match map.tile_at(pos):
				MissionMap.Tile.WALL:
					draw_rect(rect, Palette.WALL)
					draw_rect(rect.grow(-3), Palette.WALL.darkened(0.25), false, 2.0)
				_:
					draw_rect(rect, Palette.FLOOR)
					draw_rect(rect, Palette.BACKGROUND, false, 1.0)
	_draw_terminal(map, font)
	_draw_extraction(map, font)
	_draw_player(font)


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
	draw_circle(rect.get_center(), TILE_SIZE * 0.34, Palette.PLAYER)
	draw_arc(rect.get_center(), TILE_SIZE * 0.34, 0.0, TAU, 32, Palette.BACKGROUND, 2.0)
	_draw_label(font, rect, "P", Palette.BACKGROUND)


func _tile_rect(pos: Vector2i) -> Rect2:
	return Rect2(Vector2(pos) * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))


func _draw_label(font: Font, rect: Rect2, text: String, color: Color) -> void:
	var font_size := 12 if text.length() > 2 else 18
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := rect.get_center() + Vector2(-text_size.x / 2.0, font.get_ascent(font_size) / 2.0 - 1.0)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
