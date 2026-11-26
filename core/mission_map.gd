extends RefCounted
## Static facility layout. Integer grid coordinates (Vector2i, x = column, y = row) are authoritative.
## Layout legend: '#' wall, '.' floor, 'S' player spawn (floor), 'T' terminal, 'E' extraction,
## doors (M3B, D-10): 'O' open, 'D' closed, 'L' locked; 'I' optional security-intelligence
## cabinet (M3C.2, D-38): impassable, used from an orthogonally adjacent tile, does not block sight.
## Door *states* are live game state: `doors` is the same Dictionary object as MissionState.doors,
## so walkability and opacity queries always reflect the current door states.

enum Tile { FLOOR, WALL, TERMINAL, EXTRACTION, DOOR, INTEL }
enum DoorState { OPEN, CLOSED, LOCKED }

const DOOR_CHARS := {"O": DoorState.OPEN, "D": DoorState.CLOSED, "L": DoorState.LOCKED}

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var width: int = 0
var height: int = 0
var spawn: Vector2i
var terminal: Vector2i
var extraction: Vector2i
## Optional secondary objective (D-38); has_intel is false when the layout has none.
var intel: Vector2i = Vector2i(-1, -1)
var has_intel: bool = false
## Door states from the layout (restored on restart).
var initial_doors: Dictionary = {}
## Live door states, bound to MissionState.doors by the Mission.
var doors: Dictionary = {}
var _tiles: Array[Tile] = []


## Parses a layout. Returns an empty string on success, otherwise an error description.
func load_layout(rows: Array) -> String:
	if rows.is_empty():
		return "Layout is empty."
	var w: int = (rows[0] as String).length()
	var tiles: Array[Tile] = []
	var door_states := {}
	var found := {"S": [], "T": [], "E": []}
	var intel_tiles: Array[Vector2i] = []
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
				"I":
					tiles.append(Tile.INTEL)
					intel_tiles.append(Vector2i(x, y))
				"O", "D", "L":
					tiles.append(Tile.DOOR)
					door_states[Vector2i(x, y)] = DOOR_CHARS[c]
				_:
					return "Unknown tile '%s' at (%d, %d)." % [c, x, y]
			if found.has(c):
				found[c].append(Vector2i(x, y))
	for key in found:
		if found[key].size() != 1:
			return "Layout must contain exactly one '%s', found %d." % [key, found[key].size()]
	if intel_tiles.size() > 1:
		return "Layout may contain at most one 'I', found %d." % intel_tiles.size()
	has_intel = intel_tiles.size() == 1
	intel = intel_tiles[0] if has_intel else Vector2i(-1, -1)
	width = w
	height = rows.size()
	_tiles = tiles
	initial_doors = door_states
	doors = door_states.duplicate()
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


## Player and noise passability: floor, extraction and open doors.
func is_walkable(pos: Vector2i) -> bool:
	var tile := tile_at(pos)
	if not in_bounds(pos):
		return false
	if tile == Tile.DOOR:
		return door_state(pos) == DoorState.OPEN
	return tile == Tile.FLOOR or tile == Tile.EXTRACTION


func is_door(pos: Vector2i) -> bool:
	return tile_at(pos) == Tile.DOOR


## Door state at `pos` (LOCKED for anything that is not a door, so callers fail safe).
func door_state(pos: Vector2i) -> DoorState:
	return doors.get(pos, DoorState.LOCKED)


## Guard passability: walkable tiles plus closed (unlocked) doors, which a guard can open.
func is_guard_passable(pos: Vector2i) -> bool:
	return is_walkable(pos) or (is_door(pos) and door_state(pos) == DoorState.CLOSED)


## Vision blockers: walls and closed or locked doors (the terminal does not block sight).
func is_opaque(pos: Vector2i) -> bool:
	var tile := tile_at(pos)
	return tile == Tile.WALL or (tile == Tile.DOOR and door_state(pos) != DoorState.OPEN)


static func is_orthogonally_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1
