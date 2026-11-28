extends SceneTree
## Generates the Blacksite application icon (original pixel art, CC BY 4.0 like the other assets):
## a hooded operative with a glowing cyan visor on a dark rounded tile with a neon edge, a red
## capture-tile bracket and a camera LED. Drawn as 32 px and 16 px masters, scaled with nearest
## filtering to every Windows icon size, and packed into a multi-size .ico (PNG entries).
## Usage: "$GODOT_BIN" --headless --path . --script res://tools/art/generate_icon.gd

const OUT_DIR := "res://assets/icon/"
const BG_TOP := Color("#121c27")
const BG_BOTTOM := Color("#070b10")
const EDGE := Color("#12808a")
const EDGE_LIT := Color("#2de2e6")
const HOOD := Color("#2f3a50")
const HOOD_LIT := Color("#4d5d7a")
const HOOD_DARK := Color("#1a2130")
const FACE := Color("#04060a")
const VISOR := Color("#2de2e6")
const VISOR_HOT := Color("#d4fdff")
const GLOW := Color(0.18, 0.89, 0.9, 0.28)
const CRIMSON := Color("#ff3b5c")
const CRIMSON_D := Color("#8a1630")

var img: Image


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var big := _master(32)
	var small := _master(16)
	var sizes := {16: small, 32: big, 48: _scaled(small, 48), 64: _scaled(big, 64), 128: _scaled(big, 128), 256: _scaled(big, 256)}
	var entries: Array = []
	for s in [16, 32, 48, 64, 128, 256]:
		var image: Image = sizes[s]
		image.save_png(OUT_DIR + "icon_%d.png" % s)
		entries.append([s, image.save_png_to_buffer()])
	_write_ico(OUT_DIR + "blacksite.ico", entries)
	print("wrote icon_16..256.png and blacksite.ico")
	quit(0)


func _scaled(src: Image, size: int) -> Image:
	var out := src.duplicate() as Image
	out.resize(size, size, Image.INTERPOLATE_NEAREST)
	return out


## Pixel-art master at 32 px (full detail) or 16 px (simplified for small sizes).
func _master(n: int) -> Image:
	img = Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var k := n / 32.0
	var r := 4 if n == 32 else 2
	# Rounded tile with a vertical gradient and a neon edge, lit from the top left.
	for y in n:
		var c := BG_TOP.lerp(BG_BOTTOM, float(y) / (n - 1))
		for x in n:
			if _inside(x, y, n, r):
				img.set_pixel(x, y, c)
	for y in n:
		for x in n:
			if _inside(x, y, n, r) and not _inside_inset(x, y, n, r):
				img.set_pixel(x, y, EDGE_LIT if (x + y) < n * 0.75 else EDGE)
	# Hood and shoulders.
	_ellipse(15.5 * k + 0.5 * (1.0 - k), 15.0 * k, 8.5 * k, 9.5 * k, HOOD)
	for y in range(roundi(22 * k), n - 1):
		var t := float(y - 22 * k) / maxf(1.0, n - 1 - 22 * k)
		var half := (6.0 + 4.5 * t) * k
		for x in range(floori(16 * k - half), ceili(16 * k + half)):
			_px(x, y, HOOD)
	# Shading: lit left rim, dark right rim.
	for y in n:
		for x in n:
			if img.get_pixel(x, y) == HOOD:
				if x > 0 and img.get_pixel(x - 1, y) != HOOD and img.get_pixel(x - 1, y) != HOOD_LIT:
					img.set_pixel(x, y, HOOD_LIT)
				elif x < n - 1 and img.get_pixel(x + 1, y) != HOOD and img.get_pixel(x + 1, y) != HOOD_DARK and img.get_pixel(x + 1, y) != HOOD_LIT:
					img.set_pixel(x, y, HOOD_DARK)
	# Face opening and the visor.
	_ellipse(16.0 * k, 16.5 * k, 5.0 * k + 0.3, 6.0 * k + 0.3, FACE)
	var vy := roundi(15 * k)
	for x in range(roundi(12 * k), roundi(20 * k)):
		_px(x, vy, VISOR)
		if n == 32:
			_px(x, vy + 1, VISOR)
			_blend(x, vy - 1, GLOW)
			_blend(x, vy + 2, GLOW)
	_px(roundi(13 * k), vy, VISOR_HOT)
	if n == 32:
		_px(14, vy, VISOR_HOT)
	# Capture-tile bracket (bottom right) and a camera LED (top right).
	var b := n - (6 if n == 32 else 4)
	var arm := 4 if n == 32 else 2
	for i in arm + 1:
		_px(b - arm + i, b, CRIMSON)
		_px(b, b - arm + i, CRIMSON)
	_px(b - arm, b, CRIMSON_D)
	_px(b, b - arm, CRIMSON_D)
	var led := Vector2i(n - (7 if n == 32 else 4), 6 if n == 32 else 3)
	_px(led.x, led.y, CRIMSON)
	if n == 32:
		_blend(led.x - 1, led.y, Color(CRIMSON, 0.35))
		_blend(led.x + 1, led.y, Color(CRIMSON, 0.35))
	return img


func _inside(x: int, y: int, n: int, r: int) -> bool:
	var cx := clampf(x + 0.5, r, n - r)
	var cy := clampf(y + 0.5, r, n - r)
	return Vector2(x + 0.5, y + 0.5).distance_to(Vector2(cx, cy)) <= r


func _inside_inset(x: int, y: int, n: int, r: int) -> bool:
	return x > 0 and y > 0 and x < n - 1 and y < n - 1 and _inside(x - 1, y, n, r) and _inside(x + 1, y, n, r) and _inside(x, y - 1, n, r) and _inside(x, y + 1, n, r)


func _px(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a > 0.0:
		img.set_pixel(x, y, c)


func _blend(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a > 0.0:
		img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


func _ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_px(x, y, c)


## ICO container with PNG-compressed entries (Windows Vista and later).
func _write_ico(path: String, entries: Array) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_16(0)
	f.store_16(1)
	f.store_16(entries.size())
	var offset := 6 + 16 * entries.size()
	for e in entries:
		var s: int = e[0]
		var data: PackedByteArray = e[1]
		f.store_8(0 if s >= 256 else s)
		f.store_8(0 if s >= 256 else s)
		f.store_8(0)
		f.store_8(0)
		f.store_16(1)
		f.store_16(32)
		f.store_32(data.size())
		f.store_32(offset)
		offset += data.size()
	for e in entries:
		f.store_buffer(e[1])
	f.close()
