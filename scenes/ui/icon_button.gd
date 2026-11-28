extends Button
## M5E compact HUD button: a vector icon (Icons) on the left, then its text (usually the key hint,
## e.g. "[Z]"). With no text the icon is centred. The full name is the tooltip. Never takes
## keyboard focus, so Enter / Space cannot trigger it behind the game's own key handling.

const Icons = preload("res://scenes/ui/icons.gd")
const Palette = preload("res://scenes/palette.gd")

const ICON_SPACE := 26.0

var icon_name := ""
## Colour of the icon when idle; hover, pressed and disabled states are derived from the theme.
var accent := Palette.TEXT


static func make(parent: Control, p_icon: String, p_text: String, tip: String, handler: Callable) -> Button:
	var b: Button = (load("res://scenes/ui/icon_button.gd") as GDScript).new()
	b.icon_name = p_icon
	b.text = p_text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(38, 36)
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _ready() -> void:
	_make_room()


## Text starts after the icon: per-button copies of the theme's styleboxes with a wider left margin.
func _make_room() -> void:
	if text.is_empty():
		return
	begin_bulk_theme_override()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := get_theme_stylebox(state)
		if box == null:
			continue
		var copy := box.duplicate() as StyleBox
		copy.content_margin_left = ICON_SPACE + 4.0
		add_theme_stylebox_override(state, copy)
	end_bulk_theme_override()


func _draw() -> void:
	if icon_name.is_empty():
		return
	var color := accent
	if disabled:
		color = Palette.WALL
	elif button_pressed or is_hovered():
		color = Palette.PLAYER
	var r := minf(size.y * 0.26, 9.0)
	var at := size / 2.0 if text.is_empty() else Vector2(ICON_SPACE / 2.0 + 5.0, size.y / 2.0)
	Icons.draw(self, icon_name, at, r, color)
