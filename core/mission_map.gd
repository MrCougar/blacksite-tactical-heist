extends RefCounted
## Static facility layout. Integer grid coordinates (Vector2i, x = column, y = row) are authoritative.
## Layout legend: '#' wall, '.' floor, 'S' player spawn (floor), 'T' terminal, 'E' extraction.

enum Tile { FLOOR, WALL, TERMINAL, EXTRACTION }

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var width: int = 0
var height: int = 0
var spawn: Vector2i
var terminal: Vector2i
var extraction: Vector2i
var _tiles: Array[Tile] = []


## Parses a layout. Returns an empty string on success, otherwise an error description.
func load_layout(rows: Array) -> String:
	if rows.is_empty():
		return "Layout is empty."
	var w: int = (rows[0] as String).length()
	var tiles: Array[Tile] = []
	var found := {"S": [], "T": [], "E": []}
	for y in rows.size():
		var row := rows[y] as String
		if row.length() != w:
			return "Row %d has length %d, expected %d." % [y, row.length(), w]
		for x in w:
			var c := row[x]
			match c:
				"#":
					tiles.append(Tile.WALL)
				".", "S":
					tiles.append(Tile.FLOOR)
				"T":
					tiles.append(Tile.TERMINAL)
				"E":
					tiles.append(Tile.EXTRACTION)
				_:
					return "Unknown tile '%s' at (%d, %d)." % [c, x, y]
			if found.has(c):
				found[c].append(Vector2i(x, y))
	for key in found:
		if found[key].size() != 1:
			return "Layout must contain exactly one '%s', found %d." % [key, found[key].size()]
	width = w
	height = rows.size()
	_tiles = tiles
	spawn = found["S"][0]
	terminal = found["T"][0]
	extraction = found["E"][0]
	return ""


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width and pos.y < height


## Out-of-bounds positions are reported as walls.
func tile_at(pos: Vector2i) -> Tile:
	if not in_bounds(pos):
		return Tile.WALL
	return _tiles[pos.y * width + pos.x]


func is_walkable(pos: Vector2i) -> bool:
	var tile := tile_at(pos)
	return in_bounds(pos) and (tile == Tile.FLOOR or tile == Tile.EXTRACTION)


static func is_orthogonally_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1
