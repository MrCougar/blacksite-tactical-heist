extends RefCounted
## M3C.1 playable mission: a 24 x 18 research facility (D-28 scaling). The earlier
## greybox_facility.gd (M1–M2) and security_facility.gd (M3B) stay as regression fixtures.
## Legend: '#' wall/obstacle, '.' floor, 'S' spawn, 'T' terminal, 'E' extraction,
##         'O' open door, 'D' closed door, 'L' locked door.
##
## Areas (3 x 3 bands):
##   North:  Security Office (desk block)  | Server Room (rack rows)       | Research Lab (benches, TERMINAL)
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
	"#..##..#..#..#..D......#",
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

## Six guards, each looping one area clockwise or counter-clockwise.
const GUARDS: Array[Dictionary] = [
	{"id": 1, "pos": Vector2i(17, 1), "facing": Vector2i.RIGHT, # Research Lab, around the benches
		"route": [Vector2i(22, 1), Vector2i(22, 5), Vector2i(17, 5), Vector2i(17, 1)]},
	{"id": 2, "pos": Vector2i(17, 7), "facing": Vector2i.RIGHT, # Break Room
		"route": [Vector2i(22, 7), Vector2i(22, 10), Vector2i(17, 10), Vector2i(17, 7)]},
	{"id": 3, "pos": Vector2i(15, 10), "facing": Vector2i.LEFT, # Atrium, around the pillars
		"route": [Vector2i(8, 10), Vector2i(8, 7), Vector2i(15, 7), Vector2i(15, 10)]},
	{"id": 4, "pos": Vector2i(8, 16), "facing": Vector2i.UP, # Maintenance ring
		"route": [Vector2i(8, 12), Vector2i(15, 12), Vector2i(15, 16), Vector2i(8, 16)]},
	{"id": 5, "pos": Vector2i(21, 15), "facing": Vector2i.LEFT, # Vehicle Bay, around the vehicle
		"route": [Vector2i(17, 15), Vector2i(17, 12), Vector2i(21, 12), Vector2i(21, 15)]},
	{"id": 6, "pos": Vector2i(8, 5), "facing": Vector2i.UP, # Server Room aisles
		"route": [Vector2i(8, 1), Vector2i(15, 1), Vector2i(15, 5), Vector2i(8, 5)]},
]

## Five fixed wall cameras (D-09 defaults: range 5, FOV 90 unless set).
const CAMERAS: Array[Dictionary] = [
	{"id": 1, "pos": Vector2i(5, 17), "facing": Vector2i.UP}, # Loading Dock, watches the Maintenance door
	{"id": 2, "pos": Vector2i(0, 8), "facing": Vector2i.RIGHT}, # Storage aisles
	{"id": 3, "pos": Vector2i(11, 6), "facing": Vector2i.DOWN, "range": 3.0}, # Atrium centre aisle (short range leaves the Maintenance gap approach dark)
	{"id": 4, "pos": Vector2i(23, 10), "facing": Vector2i.LEFT, "range": 4.0}, # Break Room floor and the gap to the Vehicle Bay
	{"id": 5, "pos": Vector2i(16, 16), "facing": Vector2i.RIGHT}, # Vehicle Bay floor, short of extraction
]
