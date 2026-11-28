extends Control
## M5E field-manual illustrations (How to Play): small tactical diagrams drawn with the game's own
## character sprites, map colours, capture-tile marking and vector icons. Presentation only.

const Atlas = preload("res://scenes/art/art_atlas.gd")
const Icons = preload("res://scenes/ui/icons.gd")
const Palette = preload("res://scenes/palette.gd")

## One of: ap, modes, path, objective, cone, front, alert, patrol, wheel, decoy, stun, takedown.
var kind := ""
## Tile size of the mini grids.
const T := 22.0

var _origin := Vector2.ZERO


static func make(parent: Control, p_kind: String) -> Control:
	var d: Control = (load("res://scenes/ui/manual_diagram.gd") as GDScript).new()
	d.kind = p_kind
	d.custom_minimum_size = Vector2(186, 112)
	d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(d)
	return d


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.025, 0.035, 0.95))
	draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.PLAYER, 0.25), false, 1.0)
	var font := get_theme_default_font()
	match kind:
		"ap":
			for i in 4:
				var r := Rect2(Vector2(28 + i * 26, 30), Vector2(18, 30))
				if i < 3:
					draw_rect(r, Palette.PLAYER)
				else:
					draw_rect(r, Color(Palette.PLAYER, 0.5), false, 1.5)
			_text(font, Vector2(28, 82), "3 / 4 AP", 12, Palette.TEXT)
			Icons.draw(self, "end_turn", Vector2(150, 45), 11.0, Palette.PLAYER)
			_text(font, Vector2(128, 82), "END TURN", 10, Palette.TEXT.darkened(0.3))
		"modes":
			_grid(8, 3)
			var rows := [["walk", 1, 1, Palette.PLAYER], ["quiet", 1, 0, Palette.PLAYER], ["sprint", 3, 3, Palette.SUSPICION]]
			for y in 3:
				Icons.draw(self, String(rows[y][0]), _center(Vector2i(0, y)), 7.0, rows[y][3])
				for x in int(rows[y][1]):
					draw_circle(_center(Vector2i(2 + x, y)), 3.0, Palette.PLAYER)
				if int(rows[y][2]) > 0:
					var at := _center(Vector2i(1 + int(rows[y][1]), y))
					draw_arc(at, T * 0.45 * int(rows[y][2]) * 0.6 + 4.0, -0.6, 0.6, 8, Color(rows[y][3], 0.7), 1.5)
				_text(font, _center(Vector2i(6, y)) + Vector2(-4, 4), ["1 AP", "2 AP", "2 AP"][y], 10, Palette.TEXT.darkened(0.2))
		"path":
			_grid(8, 4)
			_capture_tile(Vector2i(4, 2))
			_sprite(Atlas.GUARD, Vector2i.UP, Vector2i(4, 3))
			var path := [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(6, 2)]
			for i in path.size():
				if i < 4:
					draw_circle(_center(path[i]), 3.0, Palette.PLAYER)
				else:
					draw_arc(_center(path[i]), 3.0, 0.0, TAU, 10, Palette.SUSPICION, 1.5)
			draw_arc(_center(path[path.size() - 1]), 8.0, 0.0, TAU, 16, Palette.SUSPICION, 1.5)
			_sprite(Atlas.PLAYER, Vector2i.RIGHT, Vector2i(0, 1))
		"objective":
			_grid(7, 3)
			draw_rect(_tile(Vector2i(1, 0)).grow(-3), Color(Palette.PLAYER, 0.25))
			draw_rect(_tile(Vector2i(1, 0)).grow(-3), Palette.PLAYER, false, 1.5)
			Icons.draw(self, "objective", _center(Vector2i(1, 0)), 6.0, Palette.PLAYER)
			draw_rect(_tile(Vector2i(6, 2)).grow(-3), Color(Palette.OBJECTIVE, 0.3))
			draw_rect(_tile(Vector2i(6, 2)).grow(-3), Palette.OBJECTIVE, false, 1.5)
			Icons.draw(self, "end_turn", _center(Vector2i(6, 2)), 6.0, Palette.OBJECTIVE)
			_text(font, _tile(Vector2i(0, 0)).position + Vector2(0, -3), "TERMINAL", 8, Palette.PLAYER)
			_text(font, _tile(Vector2i(5, 2)).position + Vector2(-4, T + 10), "EXTRACTION", 8, Palette.OBJECTIVE)
			draw_line(_center(Vector2i(4, 0)) - Vector2(0, T * 0.45), _center(Vector2i(4, 0)) + Vector2(0, T * 0.45), Palette.WALL.lightened(0.35), 6.0)
			for p in [Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(5, 2)]:
				draw_circle(_center(p), 2.5, Color(Palette.PLAYER, 0.7))
			_sprite(Atlas.PLAYER, Vector2i.UP, Vector2i(1, 1))
		"cone":
			_grid(8, 5)
			var g := Vector2i(1, 2)
			for x in range(1, 7):
				for y in range(-x, x + 1):
					var t := g + Vector2i(x, y)
					if t.y >= 0 and t.y < 5 and Vector2(x, y).length() <= 5.0:
						draw_rect(_tile(t).grow(-1), Color(Palette.SUSPICION, 0.2))
			_capture_tile(g + Vector2i.RIGHT)
			_sprite(Atlas.GUARD, Vector2i.RIGHT, g)
		"front":
			_grid(5, 3)
			var g := Vector2i(2, 1)
			for safe in [Vector2i(1, 1), Vector2i(2, 0), Vector2i(2, 2)]:
				draw_rect(_tile(safe).grow(-3), Color(Palette.OBJECTIVE, 0.85), false, 1.5)
			_capture_tile(Vector2i(3, 1))
			_text(font, _tile(Vector2i(4, 1)).position + Vector2(-2, 14), "NO", 9, Palette.DANGER)
			_text(font, _tile(Vector2i(0, 1)).position + Vector2(-1, 14), "SAFE", 8, Palette.OBJECTIVE)
			_sprite(Atlas.GUARD, Vector2i.RIGHT, g)
			_sprite(Atlas.PLAYER, Vector2i.RIGHT, Vector2i(1, 1))
		"alert":
			Icons.draw(self, "camera", Vector2(size.x / 2.0, 24), 10.0, Palette.SUSPICION)
			var chips := [["[ - ] NORMAL", Palette.TEXT], ["[ ! ] SUSPICIOUS", Palette.SUSPICION], ["[!!!] CONFIRMED", Palette.DANGER]]
			for i in 3:
				var r := Rect2(Vector2(10, 46 + i * 21), Vector2(size.x - 20, 18))
				draw_rect(r, Color(chips[i][1], 0.12))
				draw_rect(r, Color(chips[i][1], 0.7), false, 1.0)
				_text(font, r.position + Vector2(8, 13), chips[i][0], 10, chips[i][1])
		"patrol":
			_grid(8, 3)
			var g := Vector2i(1, 1)
			for i in range(1, 6):
				var p := g + Vector2i(i, 0)
				draw_arc(_center(p), 4.0, 0.0, TAU, 10, Palette.SUSPICION, 1.5)
				_text(font, _center(p) + Vector2(-3, -7), str(i), 8, Palette.SUSPICION)
			var tip := _center(Vector2i(6, 1))
			draw_polyline(PackedVector2Array([tip + Vector2(0, 9), tip + Vector2(-5, 3), tip + Vector2(5, 3), tip + Vector2(0, 9)]), Palette.SUSPICION, 1.5)
			_sprite(Atlas.GUARD, Vector2i.RIGHT, g)
			_sprite(Atlas.PLAYER, Vector2i.DOWN, Vector2i(3, 2))
		"wheel":
			var c := size / 2.0
			var names := ["walk", "quiet", "sprint", "decoy", "stun", "takedown"]
			for i in 6:
				var a0 := -PI + TAU / 6.0 * i + 0.05
				var a1 := -PI + TAU / 6.0 * (i + 1) - 0.05
				var pts := PackedVector2Array()
				for k in 7:
					pts.append(c + Vector2.from_angle(lerpf(a0, a1, k / 6.0)) * 50.0)
				for k in 7:
					pts.append(c + Vector2.from_angle(lerpf(a1, a0, k / 6.0)) * 20.0)
				draw_colored_polygon(pts, Color(0.04, 0.07, 0.09, 0.95) if i != 1 else Palette.PLAYER.darkened(0.7))
				pts.append(pts[0])
				var accent := Palette.PLAYER if i < 3 else Palette.SUSPICION
				draw_polyline(pts, Color(accent, 0.7), 1.0)
				Icons.draw(self, names[i], c + Vector2.from_angle((a0 + a1) / 2.0) * 35.0, 6.0, accent)
		"decoy":
			_grid(8, 4)
			var at := Vector2i(5, 1)
			for k in 3:
				draw_arc(_center(at), 8.0 + k * 10.0, 0.0, TAU, 24, Color(Palette.SUSPICION, 0.6 - 0.15 * k), 1.5)
			Icons.draw(self, "decoy", _center(at), 6.0, Palette.SUSPICION)
			_sprite(Atlas.PLAYER, Vector2i.RIGHT, Vector2i(1, 2))
			_sprite(Atlas.GUARD, Vector2i.UP, Vector2i(6, 3))
			_text(font, _center(Vector2i(6, 3)) + Vector2(8, -16), "?", 12, Palette.SUSPICION)
		"stun":
			_grid(6, 3)
			_sprite(Atlas.PLAYER, Vector2i.RIGHT, Vector2i(1, 1))
			draw_dashed_line(_center(Vector2i(1, 1)) + Vector2(8, 0), _center(Vector2i(3, 1)) - Vector2(8, 0), Palette.PLAYER, 1.5, 4.0)
			Icons.draw(self, "stun", _center(Vector2i(2, 1)) - Vector2(0, 14), 7.0, Palette.PLAYER)
			draw_texture_rect_region(Atlas.GUARD, Rect2(_center(Vector2i(3, 1)) - Vector2(11, 26), Vector2(22, 33)), Atlas.cell(4, 32, 48), Color(0.75, 0.75, 0.8))
			_text(font, _center(Vector2i(3, 1)) + Vector2(10, -14), "Z", 11, Palette.PLAYER)
		"takedown":
			_grid(6, 3)
			_capture_tile(Vector2i(4, 1))
			_sprite(Atlas.GUARD, Vector2i.RIGHT, Vector2i(3, 1))
			_sprite(Atlas.PLAYER, Vector2i.RIGHT, Vector2i(2, 1))
			Icons.draw(self, "takedown", _center(Vector2i(2, 1)) - Vector2(0, 30), 7.0, Palette.PLAYER)


## A cols x rows floor grid centred in the control.
func _grid(cols: int, rows: int) -> void:
	_origin = ((size - Vector2(cols, rows) * T) / 2.0).floor()
	for y in rows:
		for x in cols:
			var r := _tile(Vector2i(x, y))
			draw_rect(r, Palette.FLOOR.darkened(0.25))
			draw_rect(r, Palette.BACKGROUND, false, 1.0)


func _tile(t: Vector2i) -> Rect2:
	return Rect2(_origin + Vector2(t) * T, Vector2(T, T))


func _center(t: Vector2i) -> Vector2:
	return _tile(t).get_center()


## Same marking as the map's capture tiles (red fill, hatching, corner brackets).
func _capture_tile(t: Vector2i) -> void:
	var r := _tile(t).grow(-2)
	draw_rect(r, Color(Palette.DANGER, 0.2))
	for k in range(1, 4):
		var o := r.size.x * k / 2.0
		draw_line(r.position + Vector2(minf(o, r.size.x), maxf(0.0, o - r.size.x)), r.position + Vector2(maxf(0.0, o - r.size.x), minf(o, r.size.y)), Color(Palette.DANGER, 0.4), 1.0)
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if corner.x == r.position.x else -1.0
		var sy := 1.0 if corner.y == r.position.y else -1.0
		draw_line(corner, corner + Vector2(sx * 5, 0), Palette.DANGER, 1.5)
		draw_line(corner, corner + Vector2(0, sy * 5), Palette.DANGER, 1.5)


## A character sprite (the game's own sheets) standing on tile `t`, facing `facing`.
func _sprite(tex: Texture2D, facing: Vector2i, t: Vector2i) -> void:
	var feet := _center(t) + Vector2(0, T * 0.42)
	draw_texture_rect_region(tex, Rect2(feet - Vector2(11, 33), Vector2(22, 33)), Atlas.cell(Atlas.facing_cell(facing), 32, 48))


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
