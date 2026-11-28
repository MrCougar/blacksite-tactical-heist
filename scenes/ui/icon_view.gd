extends Control
## M5E: a vector icon (Icons) as a small control, or AP pips when `pips_max` > 0.

const Icons = preload("res://scenes/ui/icons.gd")
const Palette = preload("res://scenes/palette.gd")

var icon_name := ""
var color := Palette.PLAYER
## AP pips: filled for `pips`, hollow up to `pips_max`.
var pips := 0
var pips_max := 0


static func make(parent: Control, p_icon: String, p_color: Color, side: float = 22.0) -> Control:
	var v: Control = (load("res://scenes/ui/icon_view.gd") as GDScript).new()
	v.icon_name = p_icon
	v.color = p_color
	v.custom_minimum_size = Vector2(side, side)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


func set_pips(value: int, maximum: int) -> void:
	if value != pips or maximum != pips_max:
		pips = value
		pips_max = maximum
		custom_minimum_size.x = maximum * 11.0
		queue_redraw()


func _draw() -> void:
	if pips_max > 0:
		for i in pips_max:
			var r := Rect2(Vector2(i * 11.0 + 1.0, size.y / 2.0 - 7.0), Vector2(8.0, 14.0))
			if i < pips:
				draw_rect(r, color)
			else:
				draw_rect(r.grow(-0.5), Color(color, 0.45), false, 1.0)
		return
	if not icon_name.is_empty():
		Icons.draw(self, icon_name, size / 2.0, minf(size.x, size.y) * 0.42, color)
