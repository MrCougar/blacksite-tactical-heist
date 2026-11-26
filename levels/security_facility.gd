extends RefCounted
## M3B playable mission: the 12 x 10 greybox footprint with facility security added (doors and
## cameras). The original greybox_facility.gd stays unchanged as the regression fixture.
## Legend: '#' wall, '.' floor, 'S' spawn, 'T' terminal, 'E' extraction,
##         'O' open door, 'D' closed door, 'L' locked door.

const LAYOUT: Array[String] = [
	"############",
	"#S...#.....#",
	"#....#..T..#",
	"#.##.#.....#",
	"#.#..O.....#",
	"#.#..####LD#",
	"#....#.....#",
	"#.##.#.###.#",
	"#....#....E#",
	"############",
]

## Same patrols as the greybox fixture. G2 stays behind the closed door (10,5) unless it is
## sent elsewhere; guards can open unlocked doors, never the locked one at (9,5).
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

## Wall-mounted cameras (D-09). CAM1 watches the west wing's lower corridor (row 6).
## CAM2 watches G2's patrol lane; its range 4 leaves the column-10 approach to extraction dark.
const CAMERAS: Array[Dictionary] = [
	{"id": 1, "pos": Vector2i(0, 6), "facing": Vector2i.RIGHT},
	{"id": 2, "pos": Vector2i(5, 6), "facing": Vector2i.RIGHT, "range": 4.0},
]
