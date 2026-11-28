extends SceneTree
## Bootstrap generator for the M5A pixel-art assets (original work, no external sources).
## Paints PNG tilesets and sprite sheets into res://assets/art/ with shading, dithering and an
## outline pass. After generation the PNGs are the source of truth: repaint them in any pixel
## editor; rerun this only to reset them. Then import: "$GODOT_BIN" --headless --path . --import
##
## Usage: "$GODOT_BIN" --headless --path . --script res://tools/art/generate_art.gd
##
## Conventions: 32 px per grid tile; 3/4 top-down view, light from the top left. Layouts of every
## sheet are documented in scenes/art/art_atlas.gd (the drawing side reads them from there).

const OUT := Color("#07090d")
const SHADOW := Color("#0b0e14")
const D0 := Color("#10141c")
const D1 := Color("#161c26")
const D2 := Color("#1d2531")
const D3 := Color("#26303e")
const D4 := Color("#323e4f")
const D5 := Color("#44526a")
const HL := Color("#6a7a92")
const GLINT := Color("#c8d6e6")
const CYAN := Color("#2de2e6")
const CYAN_D := Color("#12808a")
const CRIMSON := Color("#ff3b5c")
const CRIMSON_D := Color("#8a1630")
const AMBER := Color("#ffb13b")
const AMBER_D := Color("#8f5a12")
const VIOLET := Color("#a46bff")
const VIOLET_D := Color("#4a2a8a")
const CLOTH := Color("#1a1f29")
const CLOTH_L := Color("#2a3140")
const SKIN_SHADOW := Color("#0d0f14")

## Facility themes (rows of floor.png and wall_face.png). Index 0 = corridors / thresholds.
const THEMES := ["corridor", "Security Office", "Server Room", "Research Lab", "Storage", "Atrium", "Break Room", "Loading Dock", "Maintenance", "Vehicle Bay"]
const STEEL0 := Color("#3b4452")
const STEEL1 := Color("#5b6676")
const STEEL2 := Color("#7f8a99")
const STEEL3 := Color("#a9b3bf")
const GREEN := Color("#58c78d")
const GREEN_D := Color("#1f5a3c")
const CRATE := Color("#3b3226")
const CRATE_L := Color("#4c4130")
const CRATE_D := Color("#2a231a")

const ROOT := "res://assets/art/"

var img: Image


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + "facility"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + "characters"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + "fx"))
	_save("facility/floor.png", _floor_sheet())
	_save("facility/ao.png", _ao_sheet())
	_save("facility/wall_cap.png", _wall_cap_sheet())
	_save("facility/wall_face.png", _wall_face_sheet())
	_save("facility/rack.png", _rack_sheet())
	_save("facility/door_front.png", _door_front_sheet())
	_save("facility/door_side.png", _door_side_sheet())
	_save("facility/props.png", _props_sheet())
	_save("facility/table.png", _table_sheet())
	_save("facility/machinery.png", _machinery_sheet())
	_save("facility/vehicle.png", _vehicle_sheet())
	_save("facility/extraction.png", _extraction_sheet())
	_save("characters/guard.png", _character_sheet(true))
	_save("characters/player.png", _character_sheet(false))
	_save("characters/camera.png", _camera_sheet())
	_save("fx/glow.png", _glow())
	_save("fx/shadow.png", _shadow())
	quit(0)


func _save(path: String, image: Image) -> void:
	var err := image.save_png(ROOT + path)
	print("%s %s (%dx%d)" % ["wrote" if err == OK else "FAILED", path, image.get_width(), image.get_height()])


# --- Primitives ------------------------------------------------------------------------------

func _new(w: int, h: int) -> void:
	img = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)


func px(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or c.a <= 0.0:
		return
	img.set_pixel(x, y, c if c.a >= 1.0 else img.get_pixel(x, y).blend(c))


func rect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in range(y, y + h):
		for i in range(x, x + w):
			px(i, j, c)


func hline(x0: int, x1: int, y: int, c: Color) -> void:
	for x in range(x0, x1 + 1):
		px(x, y, c)


func vline(x: int, y0: int, y1: int, c: Color) -> void:
	for y in range(y0, y1 + 1):
		px(x, y, c)


func line(a: Vector2i, b: Vector2i, c: Color) -> void:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in n + 1:
		var t := float(i) / maxf(n, 1)
		px(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)), c)


func ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(floori(cy - ry), ceili(cy + ry) + 1):
		for x in range(floori(cx - rx), ceili(cx + rx) + 1):
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				px(x, y, c)


## Vertical gradient between two colours with 2x2 ordered dithering at band edges.
func gradient(x: int, y: int, w: int, h: int, top: Color, bottom: Color) -> void:
	const BAYER := [0.0, 0.5, 0.75, 0.25]
	for j in h:
		var t := float(j) / maxf(h - 1, 1)
		for i in w:
			var thr: float = BAYER[(j % 2) * 2 + (i % 2)]
			var steps := 4.0
			var q := floorf(t * steps + thr) / steps
			px(x + i, y + j, top.lerp(bottom, clampf(q, 0.0, 1.0)))


static func hash2(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995) % 1000


## Outlines every transparent pixel that touches an opaque, non-outline pixel, inside `area`.
func outline(area: Rect2i, c: Color = OUT) -> void:
	var marks: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = Vector2i(x, y) + d
				if area.has_point(n) and img.get_pixel(n.x, n.y).a > 0.5 and img.get_pixel(n.x, n.y) != c:
					marks.append(Vector2i(x, y))
					break
	for m in marks:
		img.set_pixel(m.x, m.y, c)


# --- Shared environment -----------------------------------------------------------------

func _floor_tile(ox: int, oy: int, variant: int) -> void:
	rect(ox, oy, 32, 32, D1)
	for py in 2:
		for pxl in 2:
			var x0 := ox + pxl * 16
			var y0 := oy + py * 16
			hline(x0, x0 + 15, y0, D2)
			vline(x0, y0, y0 + 15, D2)
			hline(x0, x0 + 15, y0 + 15, SHADOW)
			vline(x0 + 15, y0, y0 + 15, SHADOW)
			var grate := variant == 1 and pxl == 1 and py == 0
			if grate:
				rect(x0 + 2, y0 + 2, 12, 12, OUT)
				for i in range(x0 + 3, x0 + 14, 2):
					vline(i, y0 + 2, y0 + 13, D2)
				line(Vector2i(x0 + 2, y0 + 10), Vector2i(x0 + 13, y0 + 6), VIOLET_D)
				line(Vector2i(x0 + 2, y0 + 12), Vector2i(x0 + 13, y0 + 8), CYAN_D)
			elif variant != 2:
				for j in 3:
					for i in 3:
						px(x0 + 4 + i * 4, y0 + 4 + j * 4, D0)
			else:
				for k in 5:
					var h := hash2(x0 + k * 7, y0 + k * 3)
					px(x0 + 2 + h % 12, y0 + 2 + (h / 12) % 12, D2 if k % 2 == 0 else D0)
	# Edge scuffs.
	for k in 4:
		var h := hash2(ox + k * 11, oy + variant * 5 + k)
		px(ox + 1 + h % 30, oy + 1 + (h / 30) % 30, D2)


## ao.png: 3 cells of 32 x 32 — ambient occlusion under a wall (top), beside a wall (left, right).
func _ao_sheet() -> Image:
	_new(96, 32)
	for y in 12:
		var a := 0.62 * pow(1.0 - y / 12.0, 1.6)
		hline(0, 31, y, Color(0, 0, 0, a))
	for x in 8:
		var a := 0.42 * pow(1.0 - x / 8.0, 1.6)
		vline(32 + x, 0, 31, Color(0, 0, 0, a))
		vline(95 - x, 0, 31, Color(0, 0, 0, a))
	return img


## wall_cap.png: 8 cells of 32 x 32, index = N(1) | E(2) | W(4) open sides (rim light / shade).
func _wall_cap_sheet() -> Image:
	_new(256, 32)
	for mask in 8:
		var ox := mask * 32
		rect(ox, 0, 32, 32, D2)
		# Two riveted plates with a seam.
		vline(ox + 16, 2, 29, SHADOW)
		vline(ox + 17, 2, 29, D3)
		for p in [Vector2i(4, 4), Vector2i(12, 4), Vector2i(4, 27), Vector2i(12, 27), Vector2i(20, 4), Vector2i(28, 4), Vector2i(20, 27), Vector2i(28, 27)]:
			px(ox + p.x, p.y, D5)
			px(ox + p.x + 1, p.y + 1, SHADOW)
		for k in 6:
			var h := hash2(ox + k * 13, k * 7)
			px(ox + 2 + h % 28, 2 + (h / 28) % 28, D3)
		if mask & 1:
			hline(ox, ox + 31, 0, D5)
			hline(ox, ox + 31, 1, D4)
		if mask & 4:
			vline(ox, 0, 31, D5)
			vline(ox + 1, 0, 31, D4)
		if mask & 2:
			vline(ox + 31, 0, 31, SHADOW)
			vline(ox + 30, 0, 31, D1)
	return img


## rack.png: 2 cells of 32 x 44 (blink frames). The rack stands on its tile and rises 12 px into
## the tile above: cap rows 0-11, front face rows 12-41, rows 42-43 empty (shadow drawn separately).
func _rack_sheet() -> Image:
	_new(64, 44)
	for f in 2:
		var ox := f * 32
		# Cap.
		rect(ox + 3, 0, 26, 12, D3)
		hline(ox + 3, ox + 28, 0, D5)
		vline(ox + 3, 0, 11, D4)
		vline(ox + 28, 0, 11, D2)
		for y in [3, 5, 7, 9]:
			hline(ox + 8, ox + 23, y, SHADOW)
		# Face frame and bay.
		rect(ox + 3, 12, 26, 30, D2)
		vline(ox + 3, 12, 41, D4)
		hline(ox + 3, ox + 28, 12, D5)
		rect(ox + 5, 14, 22, 26, OUT)
		var leds := [CYAN, VIOLET, CYAN, AMBER, VIOLET, CYAN]
		for u in 6:
			var y := 15 + u * 4
			rect(ox + 6, y, 20, 3, D1)
			hline(ox + 6, ox + 25, y, D3)
			rect(ox + 7, y + 1, 5, 1, D3)
			var lit := (u + f) % 3 != 0
			var c: Color = leds[u]
			px(ox + 21, y + 1, c if lit else D2)
			px(ox + 23, y + 1, leds[(u + 2) % 6] if (u + f + 1) % 2 == 0 else D2)
			px(ox + 25, y + 1, c.darkened(0.4))
		# Status bar on one unit.
		hline(ox + 14, ox + 19, 24, CYAN if f == 0 else CYAN_D)
		outline(Rect2i(ox, 0, 32, 44))
	return img


## door_front.png: 3 cells of 32 x 32 (open, closed, locked) for a door in a horizontal wall
## (passage north-south): lintel cap on top, sliding panel in the face, state light strip.
func _door_front_sheet() -> Image:
	_new(96, 32)
	for s in 3:
		var ox := s * 32
		var light: Color = [CYAN, AMBER, CRIMSON][s]
		# Lintel (cap) and frame.
		rect(ox, 0, 32, 10, D2)
		hline(ox, ox + 31, 0, D5)
		hline(ox, ox + 31, 1, D4)
		rect(ox, 10, 4, 22, D2)
		rect(ox + 28, 10, 4, 22, D2)
		vline(ox + 3, 10, 31, D4)
		vline(ox + 28, 10, 31, SHADOW)
		hline(ox + 4, ox + 27, 10, D5)
		hline(ox + 4, ox + 27, 11, light.darkened(0.35))
		if s == 0:
			# Open: panels retracted into the frame, dark passage with guide lights.
			rect(ox + 4, 12, 24, 20, D1)
			for y in [18, 26]:
				for x in [8, 15, 22]:
					px(ox + x, y, CYAN)
					px(ox + x + 1, y, CYAN_D)
			rect(ox + 4, 12, 3, 20, D3)
			rect(ox + 25, 12, 3, 20, D3)
			vline(ox + 4, 12, 31, D4)
		else:
			rect(ox + 4, 12, 24, 20, D3)
			hline(ox + 4, ox + 27, 12, D4)
			vline(ox + 15, 12, 31, OUT)
			vline(ox + 16, 12, 31, D2)
			hline(ox + 4, ox + 27, 22, SHADOW)
			hline(ox + 6, ox + 25, 15, light)
			hline(ox + 6, ox + 25, 16, light.darkened(0.45))
			if s == 2:
				for i in range(4, 27, 4):
					line(Vector2i(ox + i, 30), Vector2i(ox + i + 2, 26), CRIMSON_D)
				# Padlock glyph.
				rect(ox + 13, 18, 6, 5, CRIMSON)
				hline(ox + 14, ox + 17, 17, D5)
				px(ox + 13, 17, D5)
				px(ox + 18, 17, D5)
				px(ox + 15, 20, OUT)
				px(ox + 16, 20, OUT)
	return img


## door_side.png: 3 cells of 32 x 42 (open, closed, locked) for a door in a vertical wall
## (passage east-west): floor plus a sliding slab seen from the side; rises 10 px above the tile.
func _door_side_sheet() -> Image:
	_new(96, 42)
	for s in 3:
		var ox := s * 32
		var light: Color = [CYAN, AMBER, CRIMSON][s]
		_floor_tile(ox, 10, 0)
		if s == 0:
			for y in [4, 34]:
				rect(ox + 13, y, 6, 6, D3)
				hline(ox + 13, ox + 18, y, D5)
			for y in [18, 24, 30]:
				px(ox + 7, y, CYAN)
				px(ox + 24, y, CYAN)
		else:
			rect(ox + 13, 2, 6, 34, D3)
			vline(ox + 13, 2, 35, D5)
			vline(ox + 18, 2, 35, D2)
			hline(ox + 13, ox + 18, 2, HL)
			vline(ox + 15, 6, 31, light.darkened(0.3))
			vline(ox + 16, 6, 31, light)
			rect(ox + 13, 36, 6, 5, D1)
			px(ox + 15, 38, light)
			px(ox + 16, 38, light)
			if s == 2:
				rect(ox + 14, 16, 4, 4, CRIMSON)
				hline(ox + 14, ox + 17, 15, D5)
				px(ox + 15, 17, OUT)
		outline(Rect2i(ox, 0, 32, 42))
	return img


# --- Characters ------------------------------------------------------------------------------

## guard.png: 5 cells of 32 x 48 (down, up, right, left, down-and-out). player.png: 4 cells.
## Four rows: idle, stride, passing, opposite stride (see _with_walk_frames).
## Feet at y = 45, centred on x = 16 (the drawing side anchors there).
func _character_sheet(guard: bool) -> Image:
	var cells := 5 if guard else 4
	_new(32 * cells, 48)
	for d in 4:
		if d == 3:
			continue
		if guard:
			_guard(d * 32, d)
		else:
			_player(d * 32, d)
		outline(Rect2i(d * 32, 0, 32, 48))
	# Left = mirrored right.
	for y in 48:
		for x in 32:
			img.set_pixel(96 + x, y, img.get_pixel(64 + 31 - x, y))
	if guard:
		# Down and out: the front sprite laid on its side.
		# Crop the figure (rows 8-45), lay it on its side and scale it to fit the 32 px cell width.
		var body := img.get_region(Rect2i(4, 8, 24, 38))
		body.rotate_90(CLOCKWISE)
		body.resize(32, 20, Image.INTERPOLATE_NEAREST)
		img.blit_rect(body, Rect2i(0, 0, 32, 20), Vector2i(128, 26))
	return _with_walk_frames(img, cells)


## Adds walk frames below the base (idle) row (M5B): row 1 stride, row 2 passing (1 px body bob),
## row 3 opposite stride. Derived from the approved base sprites by shifting leg and body pixels,
## so repainting the base row and rerunning keeps the frames consistent. Non-walking cells
## (down-and-out) repeat the base pose.
func _with_walk_frames(base: Image, cells: int) -> Image:
	var sheet := Image.create_empty(base.get_width(), 48 * 4, false, Image.FORMAT_RGBA8)
	sheet.blit_rect(base, Rect2i(0, 0, base.get_width(), 48), Vector2i.ZERO)
	for col in cells:
		var cell := base.get_region(Rect2i(col * 32, 0, 32, 48))
		for f in range(1, 4):
			var frame := cell if col >= 4 else _walk_frame(cell, f, col >= 2)
			sheet.blit_rect(frame, Rect2i(0, 0, 32, 48), Vector2i(col * 32, f * 48))
	img = sheet
	for col in cells:
		for f in range(1, 4):
			outline(Rect2i(col * 32, f * 48, 32, 48))
	return img


func _walk_frame(cell: Image, f: int, side: bool) -> Image:
	var out := Image.create_empty(32, 48, false, Image.FORMAT_RGBA8)
	const LEGS := 33 # first leg row
	for y in 48:
		for x in 32:
			var sx := x
			var sy := y
			if f == 2 and y < LEGS:
				sy = y + 1 # body bob: upper body one pixel higher
			elif f != 2 and y >= LEGS:
				var left := x < 16
				if side:
					sx = x + (1 if left else -1) # legs spread fore and aft
				else:
					var down := left if f == 1 else not left
					sy = y - 1 if down else y + 1 # one leg reaches, the other lifts
			if sx >= 0 and sx < 32 and sy >= 0 and sy < 48:
				out.set_pixel(x, y, cell.get_pixel(sx, sy))
	return out


func _player(ox: int, d: int) -> void:
	var c := ox + 16
	# Legs and boots under the coat.
	rect(c - 3, 37, 2, 6, D0)
	rect(c + 1, 37, 2, 6, D0)
	rect(c - 4, 42, 3, 3, OUT)
	rect(c + 1, 42, 3, 3, OUT)
	# Long coat (tapered), lit on the left.
	for y in range(21, 40):
		var half := 5 + (y - 21) / 6
		if d == 2:
			half = 4 + (y - 21) / 7
		hline(c - half, c + half - 1, y, CLOTH)
		px(c - half, y, CLOTH_L)
	if d != 2:
		vline(c, 30, 39, OUT) # coat split
	if d == 0:
		vline(c - 1, 23, 38, CLOTH_L)
		px(c + 3, 28, CYAN_D)
	# Arms.
	if d == 2:
		rect(c + 1, 24, 3, 9, CLOTH_L)
		rect(c + 2, 32, 2, 2, D0)
	else:
		rect(c - 7, 24, 2, 10, CLOTH_L)
		rect(c + 5, 24, 2, 10, CLOTH)
		px(c - 7, 34, D0)
		px(c + 6, 34, D0)
	# Backpack seen from behind.
	if d == 1:
		rect(c - 4, 23, 8, 9, D2)
		hline(c - 4, c + 3, 23, D4)
		px(c + 2, 26, CYAN)
	# Hood.
	ellipse(c, 15, 6, 6.5, CLOTH)
	ellipse(c - 2, 12, 3, 3, CLOTH_L)
	if d == 0:
		ellipse(c, 16.5, 4, 3.5, SKIN_SHADOW)
		hline(c - 3, c + 2, 16, CYAN)
		px(c - 3, 16, GLINT)
		hline(c - 3, c + 2, 17, CYAN_D)
	elif d == 2:
		ellipse(c + 3, 16, 2.5, 3, SKIN_SHADOW)
		hline(c + 3, c + 5, 16, CYAN)
		px(c + 5, 16, GLINT)
	else:
		vline(c, 10, 19, OUT)
	# Scarf (the player's signature accent).
	hline(c - 4, c + 3, 20, CYAN_D)
	hline(c - 3, c + 2, 21, CYAN)
	if d == 1:
		rect(c - 1, 22, 2, 9, CYAN_D)
		px(c - 1, 31, CYAN)
	elif d == 2:
		line(Vector2i(c - 4, 21), Vector2i(c - 8, 26), CYAN_D)
		px(c - 8, 27, CYAN)
	else:
		rect(c + 2, 22, 2, 6, CYAN_D)


## camera.png: 4 cells of 24 x 24 (down, up, right, left): wall-mounted dome camera.
func _camera_sheet() -> Image:
	_new(96, 24)
	for d in 4:
		var ox := d * 24
		var cx := ox + 12
		var dir: Vector2i = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)][d]
		# Bracket toward the wall (opposite the facing).
		for w in [-1, 0, 1]:
			line(Vector2i(cx + w * absi(dir.y), 12 + w * absi(dir.x)), Vector2i(cx + w * absi(dir.y) - dir.x * 10, 12 + w * absi(dir.x) - dir.y * 10), D2 if w < 0 else D4)
		ellipse(cx, 12, 7, 6, D3)
		ellipse(cx - 1.5, 10.5, 4, 3, D4)
		px(cx - 3, 8, HL)
		px(cx - 2, 8, HL)
		hline(cx - 5, cx + 5, 15, D2)
		if d == 1:
			px(cx, 9, CRIMSON)
			px(cx + 1, 9, CRIMSON_D)
		else:
			var l := Vector2i(cx + dir.x * 4, 12 + dir.y * 4)
			ellipse(l.x + 0.5, l.y + 0.5, 3, 3, OUT)
			ellipse(l.x + 0.5, l.y + 0.5, 1.6, 1.6, CYAN_D)
			px(l.x, l.y, CYAN)
			px(l.x - 1, l.y - 1, GLINT)
			px(cx - dir.x * 3 - absi(dir.y) * 3, 12 - dir.y * 3 - absi(dir.x) * 3, CRIMSON)
		outline(Rect2i(ox, 0, 24, 24))
	return img


# --- Effects ---------------------------------------------------------------------------------

## glow.png: 64 x 64 soft white radial falloff (tinted and added by the light layer).
func _glow() -> Image:
	_new(64, 64)
	for y in 64:
		for x in 64:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(32, 32)) / 32.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return img


## shadow.png: 32 x 12 soft contact-shadow ellipse.
func _shadow() -> Image:
	_new(32, 12)
	for y in 12:
		for x in 32:
			var dx := (x + 0.5 - 16.0) / 15.0
			var dy := (y + 0.5 - 6.0) / 5.5
			var d := sqrt(dx * dx + dy * dy)
			if d < 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0.6 * clampf((1.0 - d) * 2.2, 0.0, 1.0)))
	return img


# --- Facility-wide sheets (M5A rollout) -------------------------------------------------------

## floor.png: one row per theme (THEMES), 3 variants of 32 x 32 each.
func _floor_sheet() -> Image:
	_new(96, 32 * THEMES.size())
	for t in THEMES.size():
		for v in 3:
			_floor_theme(v * 32, t * 32, t, v)
	return img


func _speckle(ox: int, oy: int, count: int, light: Color, dark: Color, salt: int) -> void:
	for k in count:
		var h := hash2(ox + k * 17 + salt, oy + k * 7 + salt * 3)
		px(ox + 1 + h % 30, oy + 1 + (h / 30) % 30, light if k % 2 == 0 else dark)


func _floor_theme(ox: int, oy: int, t: int, v: int) -> void:
	match t:
		2:
			_floor_tile(ox, oy, v)
		0: # corridor: metal grating
			rect(ox, oy, 32, 32, D1)
			for y in range(oy + 3, oy + 29, 3):
				hline(ox + 3, ox + 28, y, SHADOW)
				hline(ox + 3, ox + 28, y + 1, D2)
			hline(ox, ox + 31, oy, D3)
			vline(ox, oy, oy + 31, D3)
			hline(ox, ox + 31, oy + 31, SHADOW)
			vline(ox + 31, oy, oy + 31, SHADOW)
			if v == 1:
				rect(ox + 15, oy + 15, 2, 2, CYAN_D)
				px(ox + 15, oy + 15, CYAN)
			elif v == 2:
				_speckle(ox, oy, 4, D3, D0, 5)
		1: # Security Office: carpet tiles
			for y in 32:
				for x in 32:
					var quad := ((x / 16) + (y / 16)) % 2
					var c := Color("#171d2a") if quad == 0 else Color("#141824")
					if (x + y) % 4 == 0:
						c = c.lightened(0.06)
					if x % 16 == 0 or y % 16 == 0:
						c = Color("#10141d")
					px(ox + x, oy + y, c)
			if v == 2:
				ellipse(ox + 20, oy + 21, 4, 2.5, Color(0, 0, 0, 0.25))
		3: # Research Lab: clean tiles with cyan safety markings
			rect(ox, oy, 32, 32, Color("#232b35"))
			for i in [0, 16]:
				hline(ox, ox + 31, oy + i, Color("#181e26"))
				vline(ox + i, oy, oy + 31, Color("#181e26"))
				hline(ox + 1, ox + 31, oy + i + 1, Color("#2c3642"))
				vline(ox + i + 1, oy + 1, oy + 31, Color("#2c3642"))
			if v == 1:
				hline(ox, ox + 31, oy + 28, CYAN_D)
				hline(ox, ox + 31, oy + 29, Color(CYAN_D, 0.5))
			elif v == 2:
				rect(ox + 13, oy + 13, 6, 6, OUT)
				for i in range(ox + 14, ox + 19, 2):
					vline(i, oy + 14, oy + 17, D3)
		4: # Storage: concrete with aisle markings
			rect(ox, oy, 32, 32, Color("#1d2025"))
			_speckle(ox, oy, 40, Color("#24282e"), Color("#181a1e"), 11)
			if v == 1:
				vline(ox + 3, oy, oy + 31, AMBER_D)
				vline(ox + 4, oy, oy + 31, Color(AMBER_D, 0.6))
			elif v == 2:
				line(Vector2i(ox + 6, oy + 4), Vector2i(ox + 14, oy + 12), Color("#15171b"))
				line(Vector2i(ox + 14, oy + 12), Vector2i(ox + 13, oy + 20), Color("#15171b"))
		5: # Atrium: polished stone with reflections
			rect(ox, oy, 32, 32, Color("#1a1f28"))
			hline(ox, ox + 31, oy + 31, Color("#11151c"))
			vline(ox + 31, oy, oy + 31, Color("#11151c"))
			for i in 3:
				line(Vector2i(ox + 4 + i * 2, oy + 28), Vector2i(ox + 22 + i * 2, oy + 6), Color("#212733"))
			if v == 1:
				hline(ox, ox + 30, oy + 16, VIOLET_D)
				for x in range(ox + 3, ox + 31, 8):
					px(x, oy + 16, VIOLET)
		6: # Break Room: warm checker tiles
			for y in 32:
				for x in 32:
					px(ox + x, oy + y, Color("#231d1d") if ((x / 8) + (y / 8)) % 2 == 0 else Color("#1a1617"))
			if v == 1:
				_speckle(ox, oy, 5, Color("#2e2622"), Color("#141112"), 3)
			elif v == 2:
				ellipse(ox + 12, oy + 18, 5, 3, Color(0, 0, 0, 0.3))
		7: # Loading Dock: concrete, hazard bands, tyre marks
			rect(ox, oy, 32, 32, Color("#22252a"))
			_speckle(ox, oy, 30, Color("#292d33"), Color("#1b1d21"), 7)
			if v == 1:
				for y in range(12, 20):
					for x in 32:
						px(ox + x, oy + y, AMBER_D if ((x + y) / 4) % 2 == 0 else Color("#15171a"))
			elif v == 2:
				for x in [9, 10, 21, 22]:
					for y in range(0, 32, 2):
						px(ox + x, oy + y, Color("#191b1f"))
		8: # Maintenance: diamond plate
			rect(ox, oy, 32, 32, Color("#1f242c"))
			for y in range(1, 32, 6):
				var shift := 3 if (y / 6) % 2 == 1 else 0
				for x in range(1 + shift, 31, 6):
					px(ox + x, oy + y, Color("#2d3440"))
					px(ox + x + 1, oy + y + 1, Color("#151920"))
			if v == 1:
				hline(ox, ox + 31, oy + 26, CRIMSON_D)
				hline(ox, ox + 31, oy + 27, Color("#151920"))
			elif v == 2:
				for p in [Vector2i(4, 4), Vector2i(27, 4), Vector2i(4, 27), Vector2i(27, 27)]:
					px(ox + p.x, oy + p.y, D5)
		9: # Vehicle Bay: asphalt with painted lanes
			rect(ox, oy, 32, 32, Color("#15171b"))
			_speckle(ox, oy, 36, Color("#1c1f24"), Color("#101215"), 9)
			if v >= 1:
				var lane := AMBER_D if v == 1 else CYAN_D
				for y in range(0, 32):
					if (y / 5) % 2 == 0:
						px(ox + 15, oy + y, lane)
						px(ox + 16, oy + y, lane)


## wall_face.png: one row per theme (THEMES), 4 variants of 32 x 18: 0 plain, 1-3 theme accents.
func _wall_face_sheet() -> Image:
	_new(128, 18 * THEMES.size())
	for t in THEMES.size():
		for v in 4:
			_face(v * 32, t * 18, t, v)
	return img


func _face(ox: int, oy: int, t: int, v: int) -> void:
	gradient(ox, oy, 32, 16, D3, D0)
	hline(ox, ox + 31, oy, D5)
	hline(ox, ox + 31, oy + 1, D4)
	for rx in [0, 8, 16, 24]:
		vline(ox + rx, oy + 2, oy + 15, D3)
		vline(ox + rx + 1, oy + 2, oy + 15, SHADOW)
	hline(ox, ox + 31, oy + 16, OUT)
	hline(ox, ox + 31, oy + 17, OUT)
	if v == 0:
		return
	var accents := {
		0: ["strip_c", "strip_v", "warning"], 1: ["monitors", "strip_c", "warning"], 2: ["strip_c", "strip_v", "warning"],
		3: ["window", "strip_c", "chem"], 4: ["shelf", "warning", "strip_a"], 5: ["ad", "strip_v", "strip_c"],
		6: ["vending", "strip_a", "coffee"], 7: ["shutter", "hazard", "beacon"], 8: ["pipes", "gauge", "strip_r"],
		9: ["charger", "tools", "strip_a"],
	}
	var kind: String = accents[t][v - 1]
	match kind:
		"strip_c", "strip_v", "strip_a", "strip_r":
			var c: Color = {"strip_c": CYAN, "strip_v": VIOLET, "strip_a": AMBER, "strip_r": CRIMSON}[kind]
			hline(ox, ox + 31, oy + 7, c)
			hline(ox, ox + 31, oy + 6, Color(c.darkened(0.5), 0.8))
			hline(ox, ox + 31, oy + 8, Color(c.darkened(0.5), 0.8))
		"warning":
			rect(ox + 10, oy + 4, 12, 6, AMBER_D)
			for i in range(0, 12, 3):
				line(Vector2i(ox + 10 + i, oy + 9), Vector2i(ox + 12 + i, oy + 4), OUT)
			rect(ox + 10, oy + 4, 12, 1, AMBER)
			for y in [11, 13]:
				hline(ox + 6, ox + 25, oy + y, OUT)
		"monitors":
			for sx in [3, 17]:
				rect(ox + sx, oy + 3, 12, 9, OUT)
				rect(ox + sx + 1, oy + 4, 10, 7, Color("#0b2a30"))
				for y in [5, 7, 9]:
					hline(ox + sx + 2, ox + sx + 2 + (y * 3 + sx) % 7, oy + y, CYAN_D)
				px(ox + sx + 8, oy + 5, CYAN)
		"window":
			rect(ox + 1, oy + 3, 30, 10, D4)
			rect(ox + 2, oy + 4, 28, 8, Color("#0e1a22"))
			line(Vector2i(ox + 6, oy + 11), Vector2i(ox + 12, oy + 4), CYAN_D)
			line(Vector2i(ox + 9, oy + 11), Vector2i(ox + 15, oy + 4), Color(CYAN_D, 0.5))
			vline(ox + 16, oy + 4, oy + 11, D3)
		"chem":
			hline(ox + 3, ox + 28, oy + 12, D4)
			var cols := [AMBER_D, VIOLET_D, CYAN_D, AMBER_D, VIOLET_D]
			for i in 5:
				var c: Color = cols[i]
				rect(ox + 5 + i * 5, oy + 7, 3, 5, c)
				px(ox + 5 + i * 5, oy + 6, GLINT.darkened(0.4))
				px(ox + 6 + i * 5, oy + 8, c.lightened(0.4))
		"shelf":
			for y in [7, 13]:
				hline(ox + 2, ox + 29, oy + y, D4)
			for b in [[3, 3, 7], [11, 4, 5], [19, 2, 8], [5, 9, 6], [14, 10, 9], [25, 9, 4]]:
				rect(ox + b[0], oy + b[1], b[2], 7 - (b[1] % 3) - (2 if b[1] > 6 else 0), CRATE)
				hline(ox + b[0], ox + b[0] + b[2] - 1, oy + b[1], CRATE_L)
			px(ox + 21, oy + 4, AMBER)
		"ad":
			rect(ox + 1, oy + 3, 30, 11, VIOLET_D)
			rect(ox + 2, oy + 4, 28, 9, Color("#120c22"))
			for i in 4:
				hline(ox + 4, ox + 10 + i * 4, oy + 5 + i * 2, VIOLET if i % 2 == 0 else Color(VIOLET, 0.6))
			ellipse(ox + 24, oy + 8, 3, 3, Color(CRIMSON, 0.8))
		"vending":
			rect(ox + 5, oy + 2, 22, 14, Color("#2a1c22"))
			rect(ox + 7, oy + 4, 12, 10, Color("#1a2a33"))
			for y in [5, 8, 11]:
				for x in range(8, 18, 3):
					px(ox + x, oy + y, [AMBER, CRIMSON, CYAN][(x + y) % 3])
			vline(ox + 22, oy + 3, oy + 14, CRIMSON)
			vline(ox + 23, oy + 3, oy + 14, CRIMSON_D)
			rect(ox + 20, oy + 10, 4, 2, OUT)
		"coffee":
			rect(ox + 10, oy + 4, 12, 11, D4)
			hline(ox + 10, ox + 21, oy + 4, D5)
			rect(ox + 13, oy + 9, 6, 4, OUT)
			rect(ox + 15, oy + 11, 2, 2, GLINT.darkened(0.3))
			px(ox + 19, oy + 6, AMBER)
		"shutter":
			rect(ox + 2, oy + 2, 28, 14, D2)
			for y in range(oy + 3, oy + 15, 2):
				hline(ox + 2, ox + 29, y, D3)
			hline(ox + 2, ox + 29, oy + 15, D4)
			rect(ox + 14, oy + 13, 4, 2, AMBER_D)
		"hazard":
			for y in range(4, 12):
				for x in range(2, 30):
					px(ox + x, oy + y, AMBER_D if ((x + y) / 3) % 2 == 0 else OUT)
		"beacon":
			rect(ox + 13, oy + 3, 6, 4, D4)
			rect(ox + 14, oy + 4, 4, 2, AMBER)
			vline(ox + 16, oy + 7, oy + 12, D4)
		"pipes":
			for y in [4, 10]:
				hline(ox, ox + 31, oy + y, D5)
				hline(ox, ox + 31, oy + y + 1, D4)
				hline(ox, ox + 31, oy + y + 2, D2)
			ellipse(ox + 16, oy + 8, 3, 3, CRIMSON_D)
			ellipse(ox + 16, oy + 8, 1.5, 1.5, CRIMSON)
		"gauge":
			for gx in [10, 22]:
				ellipse(ox + gx, oy + 8, 4, 4, OUT)
				ellipse(ox + gx, oy + 8, 3, 3, GLINT.darkened(0.45))
				line(Vector2i(ox + gx, oy + 8), Vector2i(ox + gx + 2, oy + 6), AMBER)
		"charger":
			rect(ox + 10, oy + 3, 12, 10, D4)
			hline(ox + 10, ox + 21, oy + 3, D5)
			rect(ox + 12, oy + 5, 8, 3, OUT)
			hline(ox + 12, ox + 17, oy + 6, CYAN)
			vline(ox + 15, oy + 13, oy + 15, D1)
		"tools":
			rect(ox + 3, oy + 3, 26, 11, D2)
			line(Vector2i(ox + 6, oy + 12), Vector2i(ox + 10, oy + 5), D5)
			line(Vector2i(ox + 14, oy + 12), Vector2i(ox + 14, oy + 5), D5)
			ellipse(ox + 22, oy + 8, 3, 3, D4)
			px(ox + 26, oy + 5, AMBER_D)


## props.png: 8 cells of 32 x 48, standing on their tile (rows 16-47) and rising up to 16 px:
## 0 security console, 1 lab bench, 2 crate stack, 3 pillar, 4 terminal, 5 terminal (files taken),
## 6 intelligence locker, 7 intelligence locker (collected).
func _props_sheet() -> Image:
	_new(256, 48)
	_console(0)
	_bench(32)
	_crates(64)
	_pillar(96)
	_terminal(128, false)
	_terminal(160, true)
	_locker(192, false)
	_locker(224, true)
	for c in 8:
		outline(Rect2i(c * 32, 0, 32, 48))
	return img


func _console(ox: int) -> void:
	rect(ox + 2, 24, 28, 8, D4)
	hline(ox + 2, ox + 29, 24, D5)
	rect(ox + 2, 32, 28, 13, D2)
	vline(ox + 2, 32, 44, D3)
	hline(ox + 4, ox + 27, 38, SHADOW)
	vline(ox + 16, 33, 44, SHADOW)
	for sx in [4, 17]:
		rect(ox + sx, 9, 12, 10, OUT)
		rect(ox + sx + 1, 10, 10, 8, Color("#0b2a30"))
		for y in [11, 13, 15]:
			hline(ox + sx + 2, ox + sx + 3 + (y + sx) % 6, y, CYAN_D)
		px(ox + sx + 8, 11, CYAN)
		rect(ox + sx + 5, 19, 2, 5, D3)
	rect(ox + 9, 26, 14, 3, D1)
	for x in range(ox + 10, ox + 22, 2):
		px(x, 27, D3)


func _bench(ox: int) -> void:
	rect(ox + 1, 24, 30, 8, Color("#3a4656"))
	hline(ox + 1, ox + 30, 24, Color("#4d5b6e"))
	rect(ox + 1, 32, 30, 13, D2)
	vline(ox + 16, 33, 44, SHADOW)
	hline(ox + 3, ox + 13, 38, D3)
	hline(ox + 19, ox + 29, 38, D3)
	# Flask with violet liquid.
	rect(ox + 7, 14, 2, 4, GLINT.darkened(0.5))
	ellipse(ox + 8, 21, 3.5, 3.5, Color(GLINT.darkened(0.55), 0.9))
	ellipse(ox + 8, 22, 2.5, 2, VIOLET)
	px(ox + 7, 19, GLINT)
	# Microscope.
	rect(ox + 14, 21, 6, 3, D4)
	line(Vector2i(ox + 15, 21), Vector2i(ox + 18, 12), D5)
	rect(ox + 17, 11, 3, 3, D4)
	# Readout.
	rect(ox + 22, 15, 7, 8, OUT)
	rect(ox + 23, 16, 5, 6, Color("#0b2a30"))
	hline(ox + 23, ox + 26, 18, CYAN)
	hline(ox + 23, ox + 25, 20, CYAN_D)


func _crates(ox: int) -> void:
	# Lower crate.
	rect(ox + 2, 27, 28, 6, CRATE_L)
	rect(ox + 2, 33, 28, 13, CRATE)
	for y in [37, 41]:
		hline(ox + 2, ox + 29, y, CRATE_D)
	for x in [2, 29]:
		vline(ox + x, 27, 45, D4)
	rect(ox + 12, 35, 8, 5, AMBER_D)
	hline(ox + 12, ox + 19, 35, AMBER)
	# Upper crate.
	rect(ox + 6, 12, 20, 6, CRATE_L)
	rect(ox + 6, 18, 20, 9, CRATE)
	hline(ox + 6, ox + 25, 22, CRATE_D)
	vline(ox + 6, 12, 26, D4)
	vline(ox + 25, 12, 26, D4)
	px(ox + 9, 20, AMBER)
	px(ox + 10, 20, AMBER_D)


func _pillar(ox: int) -> void:
	rect(ox + 8, 42, 16, 5, D2)
	hline(ox + 8, ox + 23, 42, D4)
	for y in range(6, 42):
		hline(ox + 10, ox + 21, y, D3)
		px(ox + 10, y, D5)
		px(ox + 11, y, D4)
		px(ox + 21, y, D1)
	ellipse(ox + 15.5, 6, 7, 3, D4)
	ellipse(ox + 14.5, 5, 4, 1.5, HL)
	for y in [20, 21]:
		hline(ox + 10, ox + 21, y, VIOLET)
	hline(ox + 10, ox + 21, 19, VIOLET_D)
	hline(ox + 10, ox + 21, 22, VIOLET_D)


func _terminal(ox: int, taken: bool) -> void:
	rect(ox + 4, 31, 24, 15, D2)
	vline(ox + 4, 31, 45, D3)
	for y in [35, 38, 41]:
		hline(ox + 7, ox + 18, y, SHADOW)
	rect(ox + 3, 25, 26, 6, D4)
	hline(ox + 3, ox + 28, 25, D5)
	rect(ox + 5, 5, 22, 19, D3)
	rect(ox + 6, 6, 20, 17, OUT)
	rect(ox + 7, 7, 18, 15, Color("#0a2418"))
	if taken:
		line(Vector2i(ox + 10, 14), Vector2i(ox + 13, 18), GREEN)
		line(Vector2i(ox + 13, 18), Vector2i(ox + 21, 9), GREEN)
		line(Vector2i(ox + 11, 14), Vector2i(ox + 13, 17), GREEN_D)
	else:
		for i in 4:
			hline(ox + 9, ox + 12 + (i * 5) % 11, 9 + i * 3, GREEN if i % 2 == 0 else GREEN_D)
		rect(ox + 9, 20, 14, 1, GREEN_D)
		hline(ox + 9, ox + 16, 20, GREEN)
	px(ox + 24, 34, AMBER if not taken else GREEN)
	rect(ox + 9, 27, 14, 2, D1)


func _locker(ox: int, collected: bool) -> void:
	rect(ox + 5, 6, 22, 40, D3)
	vline(ox + 5, 6, 45, D5)
	vline(ox + 26, 6, 45, D1)
	rect(ox + 5, 4, 22, 3, D4)
	hline(ox + 5, ox + 26, 4, HL)
	for y in [16, 26, 36]:
		hline(ox + 6, ox + 25, y, OUT)
	for y in [11, 21, 31, 41]:
		hline(ox + 12, ox + 19, y, D5)
	rect(ox + 20, 8, 4, 4, OUT)
	px(ox + 21, 9, GREEN if collected else CRIMSON)
	px(ox + 22, 9, GREEN_D if collected else CRIMSON_D)
	rect(ox + 8, 8, 6, 3, VIOLET_D)
	px(ox + 9, 9, VIOLET)
	if collected:
		# Top drawer pulled out, empty folder tabs visible.
		rect(ox + 4, 17, 24, 5, D4)
		hline(ox + 4, ox + 27, 17, D5)
		rect(ox + 8, 15, 4, 2, AMBER_D)
		rect(ox + 16, 15, 4, 2, GLINT.darkened(0.5))


## table.png: 64 x 44 break-room table over two tiles (rows 12-43), rising 12 px, stools included.
func _table_sheet() -> Image:
	_new(64, 44)
	rect(4, 14, 56, 14, Color("#3a3330"))
	hline(4, 59, 14, Color("#4c4440"))
	vline(4, 14, 27, Color("#4c4440"))
	rect(4, 28, 56, 5, Color("#2a2422"))
	for x in [8, 54]:
		rect(x, 33, 3, 8, D1)
	for sx in [20, 40]:
		ellipse(sx, 39, 5, 3, D3)
		ellipse(sx - 1, 38, 3, 1.5, D4)
		vline(sx, 41, 43, D1)
	rect(14, 17, 3, 3, GLINT.darkened(0.3))
	px(15, 17, OUT)
	rect(46, 18, 3, 3, GLINT.darkened(0.3))
	rect(26, 18, 10, 6, OUT)
	rect(27, 19, 8, 4, CYAN_D)
	px(28, 20, CYAN)
	rect(38, 21, 6, 3, AMBER_D)
	outline(Rect2i(0, 0, 64, 44))
	return img


## machinery.png: 128 x 116 maintenance plant over 4 x 3 tiles (rows 20-115), rising 20 px.
func _machinery_sheet() -> Image:
	_new(128, 116)
	# Base plinth.
	rect(4, 100, 120, 14, D2)
	hline(4, 123, 100, D4)
	# Boiler (horizontal cylinder).
	var bands := [D5, D4, D4, D3, D3, D2]
	for y in range(26, 66):
		var c: Color = bands[clampi((y - 26) / 7, 0, 5)]
		hline(10, 86, y, c)
	ellipse(10, 46, 6, 20, D4)
	ellipse(86, 46, 6, 20, D3)
	for x in range(22, 80, 14):
		vline(x, 27, 64, D2)
	rect(40, 34, 16, 8, AMBER_D)
	hline(40, 55, 34, AMBER)
	# Pump unit.
	rect(10, 68, 78, 32, D2)
	hline(10, 87, 68, D4)
	for y in range(74, 96, 4):
		hline(16, 60, y, SHADOW)
	for gx in [70, 80]:
		ellipse(gx, 78, 4, 4, OUT)
		ellipse(gx, 78, 3, 3, GLINT.darkened(0.45))
		line(Vector2i(gx, 78), Vector2i(gx + 2, 76), AMBER)
	rect(66, 88, 18, 3, CRIMSON_D)
	hline(66, 83, 88, CRIMSON)
	# Pipes up the back.
	for px0 in [96, 110]:
		rect(px0, 4, 8, 98, D4)
		vline(px0, 4, 101, D5)
		vline(px0 + 7, 4, 101, D2)
		for y in range(12, 100, 18):
			rect(px0 - 1, y, 10, 3, D5)
	line(Vector2i(87, 40), Vector2i(96, 40), D4)
	line(Vector2i(87, 41), Vector2i(96, 41), D2)
	ellipse(100, 58, 4, 4, CRIMSON_D)
	ellipse(100, 58, 2, 2, CRIMSON)
	ellipse(114, 30, 4, 4, CRIMSON_D)
	ellipse(114, 30, 2, 2, CRIMSON)
	outline(Rect2i(0, 0, 128, 116))
	return img


## vehicle.png: 96 x 80 armoured security van over 3 x 2 tiles (rows 16-79), rising 16 px, facing
## south, seen from above at the game's 3/4 angle (final visual polish): a ribbed cargo roof with
## rack, comms unit and light bar; a sloped windshield with the crew's headrests; a short hood; a lit
## front with grille, LED headlights, indicators, bumper and plate; wheels at the corners, mirrors
## and a contact shadow. Same size and anchor as before, so placement and geometry are unchanged.
func _vehicle_sheet() -> Image:
	_new(96, 80)
	var body_l := Color("#506179")
	var body := Color("#3a475d")
	var body_d := Color("#283244")
	var body_dd := Color("#1b222e")
	var glass_top := Color("#0f242c")
	var glass_bottom := Color("#1d4a55")
	# Contact shadow on the bay floor.
	ellipse(48, 72, 45, 7, Color(0, 0, 0, 0.45))
	# Wheels: rear pair at the cargo box, front pair under the cab, tread and rim highlights.
	for wx in [6, 85]:
		for wy in [17, 53]:
			rect(wx, wy, 5, 15, OUT)
			for t in range(wy + 1, wy + 14, 3):
				hline(wx + 1, wx + 3, t, D1)
			vline(wx + (3 if wx < 48 else 1), wy + 4, wy + 10, D4)
	# Silhouette: cargo box (rows 3-43) a little narrower than the cab (rows 43-74), rounded corners.
	rect(12, 3, 72, 42, body_d)
	rect(11, 4, 74, 40, body_d)
	rect(10, 43, 76, 31, body_d)
	rect(9, 45, 78, 28, body_d)
	# Cargo roof: lit from the top left, dithered falloff, bevelled edges.
	gradient(13, 5, 70, 37, body_l, body)
	hline(13, 82, 4, HL)
	vline(12, 5, 41, body_l)
	vline(83, 5, 41, body_dd)
	hline(12, 83, 42, body_dd)
	# Ribs, seams and rivets.
	for sy in [13, 22, 31]:
		hline(15, 80, sy, body_dd)
		hline(15, 80, sy + 1, Color(body_l, 0.6))
	for rx in range(17, 80, 7):
		px(rx, 7, body_dd)
		px(rx, 39, body_dd)
	# Roof rack rails with cross bars.
	for rx in [18, 76]:
		vline(rx, 8, 37, STEEL2)
		vline(rx + 1, 8, 37, STEEL0)
	for cy in [9, 36]:
		hline(18, 77, cy, Color(STEEL0, 0.8))
	# Rooftop comms unit: fan, vents and an antenna with a red tip.
	rect(35, 16, 26, 13, OUT)
	rect(36, 17, 24, 11, D3)
	hline(36, 59, 17, D5)
	vline(36, 17, 27, D4)
	ellipse(43, 22.5, 4, 4, OUT)
	ellipse(43, 22.5, 3, 3, D4)
	line(Vector2i(41, 22), Vector2i(45, 22), D2)
	line(Vector2i(43, 20), Vector2i(43, 24), D2)
	for vy in range(19, 27, 2):
		hline(50, 57, vy, D1)
	vline(68, 7, 18, STEEL2)
	vline(69, 8, 18, STEEL0)
	px(68, 6, CRIMSON)
	px(69, 6, CRIMSON_D)
	# Livery: crimson stripes along both roof edges, cyan trim at the rear edge.
	for sx in [14, 81]:
		vline(sx, 6, 41, CRIMSON_D)
	vline(14, 6, 20, CRIMSON)
	hline(15, 80, 5, CYAN_D)
	# Light bar on the cab roof: red and cyan halves with a glint.
	rect(29, 40, 38, 6, OUT)
	rect(30, 41, 17, 4, CRIMSON_D)
	rect(30, 41, 17, 2, CRIMSON)
	rect(49, 41, 17, 4, CYAN_D)
	rect(49, 41, 17, 2, CYAN)
	hline(31, 64, 41, Color(GLINT, 0.55))
	vline(47, 41, 44, OUT)
	vline(48, 41, 44, OUT)
	# Windshield: sloped (wider at the bottom), framed by the A-pillars, crew headrests inside.
	for y in range(46, 58):
		var inset := (57 - y) / 3
		hline(12 + inset, 83 - inset, y, body_dd)
		hline(15 + inset, 80 - inset, y, glass_top.lerp(glass_bottom, (y - 46) / 11.0))
	for hx in [34, 61]:
		ellipse(hx, 50.5, 5, 3, Color("#081217"))
		hline(hx - 3, hx + 3, 48, Color("#16303a"))
	line(Vector2i(22, 57), Vector2i(32, 47), Color(CYAN, 0.5))
	line(Vector2i(25, 57), Vector2i(35, 47), Color(CYAN, 0.25))
	line(Vector2i(64, 57), Vector2i(71, 50), Color(GLINT, 0.3))
	vline(47, 46, 57, Color(body_dd, 0.6))
	# Side mirrors on short arms.
	for mx in [5, 87]:
		rect(mx, 45, 4, 5, body_d)
		hline(mx, mx + 3, 45, body_l)
		px(mx + (1 if mx < 48 else 2), 47, CYAN_D)
		px(mx + (3 if mx < 48 else 0), 47, body_dd)
	# Hood: short, with a lit crest and the wipers at the glass edge.
	gradient(11, 58, 74, 7, body_l, body)
	hline(11, 84, 58, body_dd)
	line(Vector2i(28, 58), Vector2i(44, 57), STEEL0)
	line(Vector2i(51, 58), Vector2i(67, 57), STEEL0)
	hline(36, 59, 61, Color(GLINT, 0.25))
	vline(10, 59, 64, body)
	vline(85, 59, 64, body_dd)
	# Front face: grille with a badge, LED headlights, amber indicators.
	rect(10, 65, 76, 7, body_d)
	hline(10, 85, 65, body)
	rect(34, 66, 28, 5, OUT)
	for gy in [67, 69]:
		hline(35, 60, gy, D2)
	px(47, 66, CYAN)
	px(48, 66, CYAN)
	for hx in [13, 66]:
		rect(hx, 66, 17, 4, OUT)
		rect(hx + 1, 67, 15, 2, Color("#8eeef2"))
		hline(hx + 1, hx + 15, 67, GLINT)
		px(hx + (1 if hx < 48 else 15), 68, CYAN)
	rect(11, 66, 2, 4, AMBER)
	rect(83, 66, 2, 4, AMBER)
	px(11, 66, Color("#ffe2a6"))
	px(84, 66, Color("#ffe2a6"))
	# Bumper with a highlight, tow points and the plate.
	rect(9, 72, 78, 3, body_dd)
	hline(9, 86, 72, D5)
	rect(42, 72, 12, 3, STEEL2)
	hline(43, 52, 73, STEEL0)
	px(20, 73, OUT)
	px(75, 73, OUT)
	outline(Rect2i(0, 0, 96, 80))
	return img

## extraction.png: 2 cells of 32 x 32 (floor-level lift pad): 0 locked (crimson), 1 ready (green).
func _extraction_sheet() -> Image:
	_new(64, 32)
	for s in 2:
		var ox := s * 32
		var c := CRIMSON if s == 0 else GREEN
		var cd := CRIMSON_D if s == 0 else GREEN_D
		rect(ox, 0, 32, 32, Color("#1a1f26"))
		rect(ox + 2, 2, 28, 28, Color("#20262f"))
		for i in range(2, 30, 4):
			for e in [Vector2i(i, 2), Vector2i(i, 29), Vector2i(2, i), Vector2i(29, i)]:
				px(ox + e.x, e.y, c if (i / 4) % 2 == 0 else cd)
				px(ox + e.x + (1 if e.y == 2 or e.y == 29 else 0), e.y + (1 if e.x == 2 or e.x == 29 else 0), cd)
		ellipse(ox + 16, 16, 9, 9, D2)
		ellipse(ox + 16, 16, 7, 7, Color("#1a1f26"))
		if s == 1:
			for y in range(10, 22):
				var half := (y - 10) + 1 if y < 15 else 1 # upward arrow: tip at the top
				hline(ox + 16 - half, ox + 15 + half, y, c)
		else:
			rect(ox + 13, 14, 6, 5, c)
			hline(ox + 14, ox + 17, 12, D5)
			px(ox + 13, 13, D5)
			px(ox + 18, 13, D5)
	return img


## d: 0 down (front), 1 up (back), 2 right (side). Light steel armour with crimson accents.
func _guard(ox: int, d: int) -> void:
	var c := ox + 16
	# Legs and boots.
	if d == 2:
		rect(c - 3, 34, 3, 9, STEEL0)
		rect(c, 34, 3, 9, STEEL1)
		rect(c - 4, 42, 4, 3, OUT)
		rect(c + 1, 42, 4, 3, D1)
	else:
		rect(c - 4, 34, 3, 9, STEEL0)
		rect(c + 1, 34, 3, 9, STEEL1)
		vline(c - 4, 34, 41, STEEL1)
		px(c - 3, 37, STEEL2)
		px(c + 2, 37, STEEL2)
		rect(c - 5, 42, 4, 3, D1)
		rect(c + 1, 42, 4, 3, D1)
	# Torso armour.
	var tw := 5 if d == 2 else 6
	rect(c - tw, 21, tw * 2, 14, STEEL1)
	vline(c - tw, 21, 34, STEEL2)
	vline(c + tw - 1, 21, 34, STEEL0)
	if d == 0:
		rect(c - 4, 23, 8, 7, STEEL2)
		hline(c - 4, c + 3, 23, STEEL3)
		rect(c - 1, 25, 2, 2, CRIMSON)
		hline(c - 5, c + 4, 32, D2)
		px(c, 32, CRIMSON_D)
	elif d == 1:
		rect(c - 4, 22, 8, 9, STEEL0)
		hline(c - 4, c + 3, 22, STEEL2)
		px(c + 2, 24, CRIMSON)
		hline(c - 3, c + 2, 28, CRIMSON_D)
	else:
		rect(c - 2, 23, 5, 7, STEEL2)
		hline(c - 2, c + 2, 23, STEEL3)
		hline(c - 5, c + 4, 32, D2)
	# Shoulder pads with crimson stripes.
	if d == 2:
		ellipse(c - 1, 23, 4, 3, STEEL2)
		hline(c - 4, c + 1, 21, STEEL3)
		hline(c - 3, c + 1, 24, CRIMSON)
	else:
		ellipse(c - 7, 23, 3, 3, STEEL2)
		ellipse(c + 7, 23, 3, 3, STEEL1)
		hline(c - 9, c - 6, 21, STEEL3)
		hline(c - 9, c - 5, 24, CRIMSON)
		hline(c + 5, c + 9, 24, CRIMSON_D)
	# Arms and rifle (dark gunmetal for contrast).
	if d == 0:
		rect(c - 9, 25, 3, 8, STEEL0)
		rect(c + 6, 25, 3, 8, STEEL0)
		line(Vector2i(c - 8, 32), Vector2i(c + 8, 27), D3)
		line(Vector2i(c - 8, 33), Vector2i(c + 8, 28), OUT)
		px(c + 9, 27, D4)
	elif d == 1:
		rect(c - 9, 25, 3, 8, STEEL0)
		rect(c + 6, 25, 3, 8, STEEL0)
		line(Vector2i(c - 6, 22), Vector2i(c + 5, 33), D2)
	else:
		rect(c, 25, 3, 6, STEEL0)
		rect(c + 1, 28, 11, 2, D3)
		hline(c + 1, c + 11, 30, OUT)
		px(c + 12, 28, D4)
		px(c + 13, 28, D4)
	# Helmet.
	ellipse(c, 15, 5.5, 6, STEEL1)
	ellipse(c - 1, 13, 3, 3, STEEL2)
	px(c - 2, 11, STEEL3)
	px(c - 1, 11, STEEL3)
	hline(c - 3, c + 3, 20, D2)
	if d == 0:
		rect(c - 4, 15, 9, 2, CRIMSON)
		hline(c - 4, c + 4, 17, CRIMSON_D)
		px(c - 3, 15, GLINT)
	elif d == 1:
		hline(c - 3, c + 3, 17, STEEL0)
		px(c, 18, CRIMSON)
	else:
		rect(c + 2, 15, 4, 2, CRIMSON)
		px(c + 5, 15, GLINT)
