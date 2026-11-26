extends RefCounted
## Handcrafted 12 x 10 greybox facility (D-19). Map data only; no presentation.
## Legend: '#' wall, '.' floor, 'S' player spawn, 'T' research terminal, 'E' extraction.

const LAYOUT: Array[String] = [
	"############",
	"#S...#.....#",
	"#....#..T..#",
	"#.##.#.....#",
	"#.#........#",
	"#.#..####..#",
	"#....#.....#",
	"#.##.#.###.#",
	"#....#....E#",
	"############",
]

## The greybox is the regression fixture: no doors or cameras (M3B adds them in security_facility.gd).
const CAMERAS: Array[Dictionary] = []

## Guards (M2). Positions are grid coordinates; routes are waypoints visited in order, looping.
## G1 circles the terminal room clockwise; G2 sweeps the lower east corridor.
const GUARDS: Array[Dictionary] = [
	{
		"id": 1,
		"pos": Vector2i(6, 1),
		"facing": Vector2i.RIGHT,
		"route": [Vector2i(10, 1), Vector2i(10, 3), Vector2i(6, 3), Vector2i(6, 1)],
	},
	{
		"id": 2,
		"pos": Vector2i(8, 6),
		"facing": Vector2i.LEFT,
		"route": [Vector2i(6, 6), Vector2i(10, 6)],
	},
]
