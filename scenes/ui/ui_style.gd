extends RefCounted
## M5D shared interface style: one theme for the gameplay HUD and every menu, so the game keeps a
## single visual identity (dark glass panels, cyan neon edges, crimson danger accents).

const Palette = preload("res://scenes/palette.gd")

const PANEL_BG := Color(0.03, 0.045, 0.06, 0.9)
const EDGE := Color("#1f4450")
const CRIMSON := Color("#ff3b5c")


## Monospace display face for titles; falls back to the default font where none is installed.
static func title_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "Menlo", "monospace"])
	f.font_weight = 700
	return f


static func make_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", Palette.TEXT)
	t.set_color("font_color", "Button", Palette.TEXT)
	t.set_color("font_pressed_color", "Button", Palette.PLAYER)
	t.set_color("font_hover_pressed_color", "Button", Palette.PLAYER)
	t.set_color("font_disabled_color", "Button", Palette.WALL)
	t.set_font_size("font_size", "Button", 12)
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL_BG
	panel.border_color = EDGE
	panel.set_border_width_all(1)
	panel.set_content_margin_all(6)
	panel.content_margin_left = 12
	panel.content_margin_right = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	var tip := panel.duplicate() as StyleBoxFlat
	tip.border_color = Palette.PLAYER.darkened(0.3)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", Palette.TEXT)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#0d151c")
	normal.border_color = Color("#22404a")
	normal.set_border_width_all(1)
	normal.set_content_margin_all(4)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = Palette.PLAYER
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#123c42")
	pressed.border_color = Palette.PLAYER
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("#0a1015")
	disabled.border_color = Color("#18232b")
	var focus := StyleBoxFlat.new() # keyboard focus in menus: a cyan frame with a left bar
	focus.draw_center = false
	focus.border_color = Palette.PLAYER
	focus.set_border_width_all(1)
	focus.border_width_left = 4
	t.set_stylebox("focus", "CheckButton", focus)
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
	t.set_color("font_color", "OptionButton", Palette.TEXT)
	t.set_color("font_color", "CheckButton", Palette.TEXT)
	t.set_color("font_color", "PopupMenu", Palette.TEXT)
	t.set_color("font_hover_color", "PopupMenu", Palette.PLAYER)
	var popup := panel.duplicate() as StyleBoxFlat
	popup.bg_color = Color(0.03, 0.045, 0.06, 0.98)
	t.set_stylebox("panel", "PopupMenu", popup)
	var hl := StyleBoxFlat.new()
	hl.bg_color = Color("#123c42")
	t.set_stylebox("hover", "PopupMenu", hl)
	# Sliders: thin cyan track with a fill.
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#16242c")
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Palette.PLAYER.darkened(0.35)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var scroll := StyleBoxFlat.new()
	scroll.bg_color = Color("#0d151c")
	var grab := StyleBoxFlat.new()
	grab.bg_color = EDGE
	t.set_stylebox("scroll", "VScrollBar", scroll)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	return t


## Large menu button (focusable, for keyboard navigation in menus).
static func menu_button(parent: Control, text: String, handler: Callable, width: float = 300.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 40)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_font_override("font", title_font())
	b.add_theme_color_override("font_hover_color", Palette.PLAYER)
	b.add_theme_color_override("font_focus_color", Palette.PLAYER)
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


static func label(parent: Control, text: String, size: int = 15, color: Color = Palette.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## A key cap (bordered monospace chip) for controls references; `symbol` styles map-legend entries.
static func keycap(parent: Control, text: String, symbol: bool = false) -> PanelContainer:
	var accent := Palette.SUSPICION if symbol else Palette.PLAYER
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0d151c")
	style.border_color = accent.darkened(0.45)
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.set_corner_radius_all(3)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", style)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := label(cap, text, 13, accent)
	l.add_theme_font_override("font", title_font())
	parent.add_child(cap)
	return cap


static func title(parent: Control, text: String, size: int = 34, color: Color = Palette.PLAYER) -> Label:
	var l := label(parent, text, size, color)
	l.add_theme_font_override("font", title_font())
	return l
