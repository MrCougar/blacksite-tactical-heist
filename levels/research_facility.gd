extends RefCounted
## M3C.1 playable mission: a 24 x 18 research facility (D-28 scaling). The earlier
## greybox_facility.gd (M1–M2) and security_facility.gd (M3B) stay as regression fixtures.
## Legend: '#' wall/obstacle, '.' floor, 'S' spawn, 'T' terminal, 'E' extraction,
##         'O' open door, 'D' closed door, 'L' locked door, 'I' security intelligence (optional, M3C.2).
##
## Areas (3 x 3 bands):
##   North:  Security Office (INTEL, desk) | Server Room (rack rows)       | Research Lab (benches, TERMINAL)
##   Middle: Storage (crate stacks)        | Atrium (pillars)              | Break Room (tables)
##   South:  Loading Dock (SPAWN)          | Maintenance ring (pipe block) | Vehicle Bay (vehicle, EXTRACTION)
## Connections: 8 doors plus gaps at (3,11), (11,11), (21,11) and (16,9). The Research Lab has two
## entrances (Break Room door (20,6), Server Room door (16,3)); the Server Room is entered from the
## Atrium through (9,6); the Security Office is reachable only through Storage, because its Server
## Room door (7,2) is locked. No single door or gap is
## required to reach the terminal or extraction (verified by test).

const LAYOUT: Array[String] = [
	"########################",
	"#......#........#......#",
	"#......L..#..#..#...T..#",
	"#..I#..#..#..#..D......#",
	"#......#..#..#..#.#..#.#",
	"#......#........#......#",
	"##D######D##########D###",
	"#..#.#.#........#......#",
	"#......O..#..#..#.##...#",
	"#.#.#..#...............#",
	"#......#..#..#..#......#",
	"###.#######.#########.##",
	"#......#........#......#",
	"#......#..####..#.###..#",
	"#......O..####..D.###..#",
	"#.S....#..####..#......#",
	"#......#........#.....E#",
	"########################",
]

## Functional areas (inclusive rectangles, x1..x2 / y1..y2) for documentation, HUD and tests.
const AREAS: Array[Dictionary] = [
	{"name": "Security Office", "rect": Rect2i(1, 1, 6, 5)},
	{"name": "Server Room", "rect": Rect2i(8, 1, 8, 5)},
	{"name": "Research Lab", "rect": Rect2i(17, 1, 6, 5)},
	{"name": "Storage", "rect": Rect2i(1, 7, 6, 4)},
	{"name": "Atrium", "rect": Rect2i(8, 7, 8, 4)},
	{"name": "Break Room", "rect": Rect2i(17, 7, 6, 4)},
	{"name": "Loading Dock", "rect": Rect2i(1, 12, 6, 5)},
	{"name": "Maintenance", "rect": Rect2i(8, 12, 8, 5)},
	{"name": "Vehicle Bay", "rect": Rect2i(17, 12, 6, 5)},
]

## Six guards (M3C.2 patrol variety, D-37). Route entries are tiles or {pos, wait, look}:
## wait = enemy phases to pause, look = facings turned through while paused (one per phase).
const GUARDS: Array[Dictionary] = [
	# Research Lab: loop round the benches, scanning the lab from the north-east corner.
	{"id": 1, "pos": Vector2i(17, 1), "facing": Vector2i.RIGHT,
		"route": [{"pos": Vector2i(22, 1), "look": [Vector2i.DOWN, Vector2i.LEFT]}, Vector2i(22, 5),
			{"pos": Vector2i(17, 5), "wait": 1}, Vector2i(17, 1)]},
	# Break Room: back and forth along the top row and down the east side, pausing at the ends.
	{"id": 2, "pos": Vector2i(17, 7), "facing": Vector2i.RIGHT, "pingpong": true,
		"route": [{"pos": Vector2i(17, 7), "wait": 1}, Vector2i(22, 7), {"pos": Vector2i(22, 10), "look": [Vector2i.LEFT]}]},
	# Atrium: loop round the pillars, checking the west door from the south-west corner.
	{"id": 3, "pos": Vector2i(15, 10), "facing": Vector2i.LEFT,
		"route": [{"pos": Vector2i(8, 10), "look": [Vector2i.UP, Vector2i.RIGHT]}, Vector2i(8, 7), Vector2i(15, 7), Vector2i(15, 10)]},
	# Maintenance: back and forth along the north and east sides of the ring.
	{"id": 4, "pos": Vector2i(8, 16), "facing": Vector2i.UP, "pingpong": true,
		"route": [{"pos": Vector2i(8, 12), "wait": 1}, Vector2i(15, 12), {"pos": Vector2i(15, 16), "wait": 1}]},
	# Vehicle Bay: loop round the vehicle, pausing to watch the bay at the south-east corner.
	{"id": 5, "pos": Vector2i(21, 15), "facing": Vector2i.LEFT,
		"route": [Vector2i(17, 15), Vector2i(17, 12), Vector2i(21, 12), {"pos": Vector2i(21, 15), "wait": 2}]},
	# Server Room: loop through the aisles, looking down the east aisle from the north-east corner.
	{"id": 6, "pos": Vector2i(8, 5), "facing": Vector2i.UP,
		"route": [Vector2i(8, 1), {"pos": Vector2i(15, 1), "look": [Vector2i.DOWN]}, Vector2i(15, 5), Vector2i(8, 5)]},
]

## Five wall cameras (D-09 defaults: range 5, FOV 90 unless set). Three rotate (D-36): their
## `sequence` advances one step at the end of every enemy phase.
const CAMERAS: Array[Dictionary] = [
	{"id": 1, "pos": Vector2i(5, 17), "facing": Vector2i.UP}, # stationary: Loading Dock, watches the Maintenance door
	# Rotating, on the Storage / Security Office wall: alternates between the two rooms.
	{"id": 2, "pos": Vector2i(4, 6), "facing": Vector2i.DOWN, "sequence": [Vector2i.DOWN, Vector2i.UP]},
	# Rotating, on the Atrium / Server Room wall (short range keeps the Maintenance gap approach dark).
	{"id": 3, "pos": Vector2i(11, 6), "facing": Vector2i.DOWN, "range": 3.0, "sequence": [Vector2i.DOWN, Vector2i.UP]},
	{"id": 4, "pos": Vector2i(23, 10), "facing": Vector2i.LEFT, "range": 4.0}, # stationary: Break Room floor and the gap to the Vehicle Bay
	# Rotating, on the Maintenance / Vehicle Bay wall.
	{"id": 5, "pos": Vector2i(16, 16), "facing": Vector2i.RIGHT, "sequence": [Vector2i.RIGHT, Vector2i.LEFT]},
]
