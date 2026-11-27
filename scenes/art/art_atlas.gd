extends RefCounted
## M5A art assets (PNG, res://assets/art/) and their sheet layouts. 32 art px per grid tile.
## The PNGs were bootstrapped by tools/art/generate_art.gd and may be repainted freely as long
## as these layouts are kept.

const ART_TILE := 32

## Facility themes: row index in floor.png and wall_face.png. Areas not listed use 0 (corridor).
const THEMES := {"Security Office": 1, "Server Room": 2, "Research Lab": 3, "Storage": 4, "Atrium": 5,
		"Break Room": 6, "Loading Dock": 7, "Maintenance": 8, "Vehicle Bay": 9}

## floor.png: row = theme, 3 variants of 32 x 32.
const FLOOR := preload("res://assets/art/facility/floor.png")
## ao.png: cells 0 under a wall (top), 1 wall on the left, 2 wall on the right (32 x 32, alpha).
const AO := preload("res://assets/art/facility/ao.png")
## wall_cap.png: 8 cells (32 x 32), index = N(1) | E(2) | W(4) sides open to floor.
const WALL_CAP := preload("res://assets/art/facility/wall_cap.png")
## wall_face.png: row = theme of the room the face looks into, 4 variants (0 plain, 1-3 accents) of 32 x 18.
const WALL_FACE := preload("res://assets/art/facility/wall_face.png")
## rack.png: 2 blink frames (32 x 44); rises 12 px above its tile.
const RACK := preload("res://assets/art/facility/rack.png")
## door_front.png / door_side.png: cells 0 open, 1 closed, 2 locked (32 x 32 / 32 x 42).
const DOOR_FRONT := preload("res://assets/art/facility/door_front.png")
const DOOR_SIDE := preload("res://assets/art/facility/door_side.png")
## props.png: 32 x 48 cells standing on their tile, rising 16 px (see PROP_*).
const PROPS := preload("res://assets/art/facility/props.png")
const PROP_CONSOLE := 0
const PROP_BENCH := 1
const PROP_CRATES := 2
const PROP_PILLAR := 3
const PROP_TERMINAL := 4 # 5 = files taken
const PROP_LOCKER := 6 # 7 = collected
## Multi-tile props: footprint in tiles and rise in art px.
const TABLE := preload("res://assets/art/facility/table.png") # 2 x 1, rise 12
const MACHINERY := preload("res://assets/art/facility/machinery.png") # 4 x 3, rise 20
const VEHICLE := preload("res://assets/art/facility/vehicle.png") # 3 x 2, rise 16
## extraction.png: floor pad, cells 0 locked, 1 ready (32 x 32).
const EXTRACTION := preload("res://assets/art/facility/extraction.png")
## guard.png: down, up, right, left, down-and-out; player.png: down, up, right, left (32 x 48,
## feet at y = 45). camera.png: down, up, right, left (24 x 24).
const GUARD := preload("res://assets/art/characters/guard.png")
const PLAYER := preload("res://assets/art/characters/player.png")
const CAMERA := preload("res://assets/art/characters/camera.png")
## glow.png: soft radial light (64 x 64, added by the light layer); shadow.png: contact shadow.
const GLOW := preload("res://assets/art/fx/glow.png")
const SHADOW := preload("res://assets/art/fx/shadow.png")

const CYAN := Color("#2de2e6")
const CRIMSON := Color("#ff3b5c")
const AMBER := Color("#ffb13b")
const VIOLET := Color("#a46bff")
const GREEN := Color("#58c78d")
## Ambient lamp colour per theme (restrained; the room's character).
const AMBIENT := {0: Color("#2de2e6"), 1: Color("#2de2e6"), 2: Color("#2de2e6"), 3: Color("#bfefff"), 4: Color("#ffb13b"),
		5: Color("#a46bff"), 6: Color("#ffb13b"), 7: Color("#ffb13b"), 8: Color("#ff3b5c"), 9: Color("#2de2e6")}


## Sheet cell index for a facing (down, up, right, left).
static func facing_cell(facing: Vector2i) -> int:
	match facing:
		Vector2i.UP:
			return 1
		Vector2i.RIGHT:
			return 2
		Vector2i.LEFT:
			return 3
	return 0


static func cell(index: int, w: int, h: int, y: int = 0) -> Rect2:
	return Rect2(index * w, y, w, h)
