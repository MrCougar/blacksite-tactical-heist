extends RefCounted
## Vision rules (D-04). The single source for both detection and the displayed vision overlay.
## - Range: Euclidean distance between tile centres, inclusive.
## - Field of view: angle from the facing direction, cone boundary inclusive.
## - Occlusion: symmetric supercover line between tile centres; any opaque tile touched blocks,
##   including both tiles beside an exact corner crossing ("solid corners block").

const MissionMap = preload("res://core/mission_map.gd")

const EPSILON := 0.000001


static func can_see(map: MissionMap, from: Vector2i, facing: Vector2i, target: Vector2i, vision_range: float, fov_degrees: float) -> bool:
	if target == from or not map.in_bounds(target):
		return false
	var offset := Vector2(target - from)
	if offset.length() > vision_range + EPSILON:
		return false
	var cos_half_fov := cos(deg_to_rad(fov_degrees / 2.0))
	if offset.normalized().dot(Vector2(facing)) < cos_half_fov - EPSILON:
		return false
	return line_clear(map, from, target)


## Every non-wall tile visible from `from` (used by the presentation overlay).
static func visible_tiles(map: MissionMap, from: Vector2i, facing: Vector2i, vision_range: float, fov_degrees: float) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	var reach := ceili(vision_range)
	for y in range(from.y - reach, from.y + reach + 1):
		for x in range(from.x - reach, from.x + reach + 1):
			var tile := Vector2i(x, y)
			if map.tile_at(tile) != MissionMap.Tile.WALL and can_see(map, from, facing, tile, vision_range, fov_degrees):
				tiles.append(tile)
	return tiles


## True if no opaque tile lies strictly between `a` and `b`. Symmetric: line_clear(a, b) == line_clear(b, a).
static func line_clear(map: MissionMap, a: Vector2i, b: Vector2i) -> bool:
	var nx := absi(b.x - a.x)
	var ny := absi(b.y - a.y)
	var sx := signi(b.x - a.x)
	var sy := signi(b.y - a.y)
	var p := a
	var ix := 0
	var iy := 0
	while ix < nx or iy < ny:
		var decision := (1 + 2 * ix) * ny - (1 + 2 * iy) * nx
		if decision == 0:
			# The line passes exactly through a tile corner: both side tiles are touched.
			if is_opaque(map, p + Vector2i(sx, 0)) or is_opaque(map, p + Vector2i(0, sy)):
				return false
			p += Vector2i(sx, sy)
			ix += 1
			iy += 1
		elif decision < 0:
			p.x += sx
			ix += 1
		else:
			p.y += sy
			iy += 1
		if p != b and is_opaque(map, p):
			return false
	return true


## Walls block vision. The terminal is impassable but does not block sight. Closed doors arrive in M3.
static func is_opaque(map: MissionMap, pos: Vector2i) -> bool:
	return map.tile_at(pos) == MissionMap.Tile.WALL
