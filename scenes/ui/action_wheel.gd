extends Control
## M5E radial action wheel: movement modes and gear in segments, always centred on the screen (so
## the ring and its description never clip, whatever opened it or wherever the cursor is). Left click on a segment selects it; a click anywhere else, a
## right click, Esc or the wheel key closes it without acting. Covers the whole screen while open,
## so no click reaches the map behind it. Presentation only: the gameplay screen supplies the items
## (icon, label, cost, charges, availability) and performs the selection with its normal commands.

signal selected(id: String)
signal closed

const Icons = preload("res://scenes/ui/icons.gd")
const Palette = preload("res://scenes/palette.gd")

const OUTER := 118.0
const INNER := 46.0
const GAP := 0.035
## Caption font size, and the smallest it may shrink to so a long description fits the screen width.
const CAPTION_SIZE := 12
const CAPTION_MIN_SIZE := 9

## [{id, icon, label, info, detail, key, available, reason, active, accent}], clockwise from the
## left: three movement modes over the top, gear along the bottom.
var items: Array = []
var center := Vector2.ZERO
var hovered := -1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func is_open() -> bool:
	return visible


## Opens at the centre of the screen.
func open(p_items: Array) -> void:
	items = p_items
	visible = true
	# Godot does not resize hidden controls with their parent: the wheel spent its whole life hidden,
	# stayed 0 x 0 and so never received a mouse event (they all went to the map below). Cover the
	# parent explicitly every time it opens (also after window or interface-scale changes).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center = (size / 2.0).floor()
	hovered = index_at(get_local_mouse_position())
	queue_redraw()


func update_items(p_items: Array) -> void:
	items = p_items
	queue_redraw()


func close() -> void:
	if visible:
		visible = false
		hovered = -1
		closed.emit()


## Segment under a local point, or -1 for the hub and outside the ring.
func index_at(p: Vector2) -> int:
	var d := p - center
	if items.is_empty() or d.length() < INNER or d.length() > OUTER + 8.0:
		return -1
	var step := TAU / items.size()
	return int(fposmod(d.angle() + PI, TAU) / step) % items.size()


## Centre of segment `i` (local), e.g. for tests and for drawing.
func segment_center(i: int) -> Vector2:
	var step := TAU / items.size()
	return center + Vector2.from_angle(-PI + step * (i + 0.5)) * (INNER + OUTER) / 2.0


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		accept_event()
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var i := index_at(mb.position)
			if i >= 0:
				selected.emit(items[i]["id"])
			else:
				close()
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			close()
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		var i := index_at(mm.position)
		if i != hovered:
			hovered = i
			queue_redraw()


func _draw() -> void:
	if items.is_empty():
		return
	var font := get_theme_default_font()
	# Glass backdrop, outer ring and ticks.
	draw_circle(center, OUTER + 30.0, Color(0.0, 0.015, 0.03, 0.6))
	draw_arc(center, OUTER + 9.0, 0.0, TAU, 72, Color(Palette.PLAYER, 0.4), 1.0)
	for k in 48:
		var dir := Vector2.from_angle(TAU * k / 48.0)
		var long := k % 8 == 0
		draw_line(center + dir * (OUTER + 4.0), center + dir * (OUTER + (12.0 if long else 7.0)), Color(Palette.PLAYER, 0.6 if long else 0.3), 1.0)
	for i in items.size():
		_draw_segment(i, font)
	# Hub: the hovered action and its key.
	draw_circle(center, INNER - 6.0, Color(0.02, 0.03, 0.045, 0.97))
	draw_arc(center, INNER - 6.0, 0.0, TAU, 40, Color(Palette.PLAYER, 0.7), 1.5)
	var item: Dictionary = items[hovered] if hovered >= 0 else {}
	if item.is_empty():
		_text(font, center + Vector2(0, -2), "ACTIONS", 11, Palette.PLAYER)
		_text(font, center + Vector2(0, 12), "RMB / Esc", 9, Palette.TEXT.darkened(0.35))
	else:
		_text(font, center + Vector2(0, -2), String(item["label"]), 11, Palette.PLAYER if item["available"] else Palette.WALL)
		_text(font, center + Vector2(0, 12), "[%s]" % item["key"], 10, Palette.TEXT.darkened(0.2))
	# Caption below: what the hovered action does, or why it is unavailable.
	var caption := "Choose a mode or gear.  Click outside to close."
	var caption_color := Palette.TEXT.darkened(0.25)
	if not item.is_empty():
		caption = String(item["detail"]) if item["available"] else String(item["reason"])
		caption_color = Palette.TEXT if item["available"] else Palette.DANGER
	var cap_rect := caption_rect(font, caption)
	draw_rect(cap_rect, Color(0.02, 0.03, 0.045, 0.94))
	draw_rect(cap_rect, Color(Palette.PLAYER, 0.45), false, 1.0)
	_text(font, cap_rect.get_center() + Vector2(0, 4), caption, caption_font_size(font, caption), caption_color)


## Caption font size: the normal size, smaller only if the text would not fit the screen width.
func caption_font_size(font: Font, caption: String) -> int:
	var s := CAPTION_SIZE
	while s > CAPTION_MIN_SIZE and font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x + 32.0 > size.x:
		s -= 1
	return s


## Screen rectangle of the description box under the ring.
func caption_rect(font: Font, caption: String) -> Rect2:
	var w := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_font_size(font, caption)).x
	return Rect2(center + Vector2(-w / 2.0 - 10.0, OUTER + 18.0), Vector2(w + 20.0, 24.0))


func _draw_segment(i: int, font: Font) -> void:
	var item: Dictionary = items[i]
	var step := TAU / items.size()
	var a0 := -PI + step * i + GAP
	var a1 := -PI + step * (i + 1) - GAP
	var pts := PackedVector2Array()
	for k in 13:
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, k / 12.0)) * OUTER)
	for k in 13:
		pts.append(center + Vector2.from_angle(lerpf(a1, a0, k / 12.0)) * INNER)
	var accent: Color = item.get("accent", Palette.PLAYER)
	var available: bool = item["available"]
	var fill := Color(0.035, 0.055, 0.075, 0.95)
	if i == hovered:
		fill = accent.darkened(0.7) if available else Color(0.12, 0.04, 0.06, 0.95)
	elif not available:
		fill = Color(0.025, 0.03, 0.035, 0.92)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	var edge := Color(accent, 0.9 if i == hovered else 0.45) if available else Color(Palette.WALL, 0.6)
	draw_polyline(pts, edge, 2.5 if item["active"] else 1.2)
	if item["active"]:
		draw_arc(center, OUTER - 4.0, a0 + 0.06, a1 - 0.06, 10, accent, 3.0)
	var mid := center + Vector2.from_angle((a0 + a1) / 2.0) * (INNER + OUTER) / 2.0
	var color := (Palette.PLAYER if i == hovered else accent) if available else Palette.WALL
	Icons.draw(self, String(item["icon"]), mid + Vector2(0, -13), 8.0, color)
	_text(font, mid + Vector2(0, 9), String(item["label"]), 11, Palette.TEXT if available else Palette.WALL)
	_text(font, mid + Vector2(0, 22), String(item["info"]), 9, (accent.lightened(0.2) if available else Palette.DANGER.darkened(0.2)))


## Text centred horizontally on `at` (baseline at at.y).
func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(at.x - w / 2.0, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
