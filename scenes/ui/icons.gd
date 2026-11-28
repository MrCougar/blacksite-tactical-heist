extends RefCounted
## M5E vector icons for the HUD, the action wheel, the briefing and the field manual. Drawn with
## plain lines and polygons (no font glyphs, no assets), so they stay crisp at every scale and
## share one style: thin neon strokes on dark glass.

const NAMES := ["walk", "quiet", "sprint", "decoy", "stun", "takedown", "undo", "patrols", "wheel",
		"menu", "comms", "help", "end_turn", "hud", "objective", "interact", "confirm", "cancel",
		"guard", "camera", "door", "alert", "ap"]


## Draws icon `name` centred on `c`, fitting a square of half-size `r`.
static func draw(ci: CanvasItem, name: String, c: Vector2, r: float, color: Color) -> void:
	var w := maxf(1.5, r * 0.2)
	match name:
		"walk":
			_chevron(ci, c, r * 0.55, color, w)
		"quiet":
			_chevron(ci, c + Vector2(r * 0.3, 0), r * 0.5, color, w)
			for i in 3:
				ci.draw_circle(c + Vector2(-r * (0.85 - 0.3 * i), r * 0.35), w * 0.5, color)
		"sprint":
			_chevron(ci, c + Vector2(-r * 0.3, 0), r * 0.5, color, w)
			_chevron(ci, c + Vector2(r * 0.35, 0), r * 0.5, color, w)
		"decoy":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.25), Vector2(r * 0.4, r * 0.5)), color)
			for i in 2:
				ci.draw_arc(c + Vector2(-r * 0.4, 0), r * (0.45 + 0.4 * i), -PI / 3.0, PI / 3.0, 8, color, w)
		"stun":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.2, -r), c + Vector2(-r * 0.55, r * 0.1),
					c + Vector2(-r * 0.05, r * 0.1), c + Vector2(-r * 0.25, r), c + Vector2(r * 0.55, -r * 0.15),
					c + Vector2(r * 0.05, -r * 0.15)]), color)
		"takedown":
			ci.draw_arc(c, r * 0.85, 0.0, TAU, 20, color, w)
			ci.draw_line(c + Vector2(-r, -r) * 0.4, c + Vector2(r, r) * 0.4, color, w)
			ci.draw_line(c + Vector2(r, -r) * 0.4, c + Vector2(-r, r) * 0.4, color, w)
		"undo":
			ci.draw_arc(c, r * 0.65, PI * 0.9, PI * 2.4, 14, color, w)
			var tip := c + Vector2(cos(PI * 0.9), sin(PI * 0.9)) * r * 0.65
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.4, -r * 0.05), tip + Vector2(r * 0.3, -r * 0.1), tip + Vector2(-r * 0.05, r * 0.45)]), color)
		"patrols":
			ci.draw_arc(c + Vector2(0, r * 0.55), r * 0.95, -PI * 0.78, -PI * 0.22, 10, color, w)
			ci.draw_arc(c - Vector2(0, r * 0.55), r * 0.95, PI * 0.22, PI * 0.78, 10, color, w)
			ci.draw_circle(c, r * 0.25, color)
		"wheel":
			ci.draw_arc(c, r * 0.8, 0.0, TAU, 20, color, w)
			for i in 3:
				var a := TAU * i / 3.0 - PI / 2.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.25, c + Vector2(cos(a), sin(a)) * r * 0.8, color, w)
			ci.draw_circle(c, r * 0.18, color)
		"menu":
			for i in 3:
				var y := c.y + r * (-0.55 + 0.55 * i)
				ci.draw_line(Vector2(c.x - r * 0.75, y), Vector2(c.x + r * 0.75, y), color, w)
		"comms":
			var box := Rect2(c + Vector2(-r * 0.8, -r * 0.65), Vector2(r * 1.6, r * 1.05))
			ci.draw_rect(box, color, false, w)
			ci.draw_line(Vector2(box.position.x + r * 0.35, box.end.y), Vector2(box.position.x + r * 0.15, c.y + r * 0.85), color, w)
			for i in 2:
				ci.draw_line(Vector2(box.position.x + r * 0.35, box.position.y + r * (0.35 + 0.35 * i)), Vector2(box.end.x - r * 0.35, box.position.y + r * (0.35 + 0.35 * i)), color, maxf(1.0, w * 0.7))
		"help":
			ci.draw_arc(c + Vector2(0, -r * 0.3), r * 0.4, PI, TAU + PI * 0.35, 10, color, w)
			ci.draw_line(c + Vector2(r * 0.15, -r * 0.0), c + Vector2(0, r * 0.3), color, w)
			ci.draw_circle(c + Vector2(0, r * 0.7), w * 0.6, color)
		"end_turn":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, -r * 0.65), c + Vector2(r * 0.35, 0), c + Vector2(-r * 0.6, r * 0.65)]), color)
			ci.draw_rect(Rect2(c + Vector2(r * 0.45, -r * 0.65), Vector2(r * 0.25, r * 1.3)), color)
		"hud":
			_brackets(ci, Rect2(c - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), r * 0.45, color, w)
			ci.draw_circle(c, r * 0.18, color)
		"objective":
			var d := PackedVector2Array([c + Vector2(0, -r * 0.8), c + Vector2(r * 0.8, 0), c + Vector2(0, r * 0.8), c + Vector2(-r * 0.8, 0), c + Vector2(0, -r * 0.8)])
			ci.draw_polyline(d, color, w)
			ci.draw_circle(c, r * 0.22, color)
		"interact":
			ci.draw_arc(c, r * 0.75, 0.0, TAU, 18, color, w)
			ci.draw_circle(c, r * 0.3, color)
		"confirm":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.65, 0), c + Vector2(-r * 0.15, r * 0.5), c + Vector2(r * 0.7, -r * 0.55)]), color, w * 1.2)
		"cancel":
			ci.draw_line(c + Vector2(-r, -r) * 0.55, c + Vector2(r, r) * 0.55, color, w * 1.2)
			ci.draw_line(c + Vector2(r, -r) * 0.55, c + Vector2(-r, r) * 0.55, color, w * 1.2)
		"guard":
			ci.draw_circle(c + Vector2(0, -r * 0.45), r * 0.3, color)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, r * 0.85), c + Vector2(-r * 0.45, -r * 0.05), c + Vector2(r * 0.45, -r * 0.05), c + Vector2(r * 0.6, r * 0.85)]), color)
		"camera":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.35), Vector2(r * 1.05, r * 0.7)), color)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.3, -r * 0.15), c + Vector2(r * 0.85, -r * 0.45), c + Vector2(r * 0.85, r * 0.45), c + Vector2(r * 0.3, r * 0.15)]), color)
		"door":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.55, -r * 0.85), Vector2(r * 1.1, r * 1.7)), color, false, w)
			ci.draw_circle(c + Vector2(r * 0.25, r * 0.1), w * 0.6, color)
		"alert":
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.85), c + Vector2(r * 0.9, r * 0.75), c + Vector2(-r * 0.9, r * 0.75), c + Vector2(0, -r * 0.85)]), color, w)
			ci.draw_line(c + Vector2(0, -r * 0.3), c + Vector2(0, r * 0.25), color, w)
			ci.draw_circle(c + Vector2(0, r * 0.5), w * 0.55, color)
		"ap":
			for i in 4:
				ci.draw_rect(Rect2(c + Vector2(-r * 0.9 + r * 0.48 * i, -r * 0.45), Vector2(r * 0.34, r * 0.9)), color)


static func _chevron(ci: CanvasItem, c: Vector2, r: float, color: Color, w: float) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.6, -r), c + Vector2(r * 0.6, 0), c + Vector2(-r * 0.6, r)]), color, w)


static func _brackets(ci: CanvasItem, rect: Rect2, arm: float, color: Color, w: float) -> void:
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sx := 1.0 if corner.x == rect.position.x else -1.0
		var sy := 1.0 if corner.y == rect.position.y else -1.0
		ci.draw_line(corner, corner + Vector2(sx * arm, 0), color, w)
		ci.draw_line(corner, corner + Vector2(0, sy * arm), color, w)
