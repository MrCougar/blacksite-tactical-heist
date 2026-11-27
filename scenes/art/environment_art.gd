extends RefCounted
## M5A layered environment for the whole facility (levels with AREAS; fixtures without AREAS keep
## placeholder shapes). 3/4 top-down: floors, ambient occlusion, contact shadows and the extraction
## pad in a ground pass; walls (cap + south face), furniture, machinery, objective props and doors
## in a depth-sorted object pass (row by row, lower rows overlap higher ones); light pools in an
## additive pass. Every footprint stays on its grid tiles; map geometry never changes.
##
## Each area has a theme (floor, wall faces, furniture, ambient light). Obstacles inside an area are
## furniture: single tiles use the area's prop, multi-tile blocks a matching large prop.
## Static draw commands are built once (setup) and replayed; only doors, rack blink frames and
## objective states are evaluated per frame.

const MissionMap = preload("res://core/mission_map.gd")
const Atlas = preload("res://scenes/art/art_atlas.gd")

const TILE := 48.0 # map_view design units per tile
const PX := TILE / Atlas.ART_TILE # design units per art pixel
## Furniture for single-tile obstacles per area ("rack" is special: blinking, stacks seamlessly).
const AREA_PROPS := {"Security Office": Atlas.PROP_CONSOLE, "Research Lab": Atlas.PROP_BENCH, "Storage": Atlas.PROP_CRATES,
		"Atrium": Atlas.PROP_PILLAR, "Loading Dock": Atlas.PROP_CRATES, "Break Room": Atlas.PROP_CRATES}

var _map: MissionMap
var _areas: Array
var _styled := false
var _theme := {} # tile -> theme index
var _prop := {} # obstacle tile -> "rack" | prop cell | "big" (part of a multi-tile prop)
var _big: Array[Dictionary] = [] # {origin: Vector2i, size: Vector2i, tex, rise}
var _ground: Array = [] # [texture, dest, src] in draw order
var _rows: Array = [] # per row: [texture, dest, src] (static objects)
var _racks: Array = [] # per row: [dest] rack positions (blink frame chosen per draw)
var _lights: Array[Dictionary] = []


func _init(map: MissionMap, areas: Array) -> void:
	_map = map
	_areas = areas
	_styled = not areas.is_empty()
	if not _styled:
		return
	for y in map.height:
		for x in map.width:
			var p := Vector2i(x, y)
			_theme[p] = Atlas.THEMES.get(area_name(p), 0)
	_classify_obstacles()
	_build_static()
	_build_lights()


func styles(_p: Vector2i) -> bool:
	return _styled


func has_styled_area() -> bool:
	return _styled


## Name of the level area containing `p` ("" outside every area).
func area_name(p: Vector2i) -> String:
	for a in _areas:
		if (a["rect"] as Rect2i).has_point(p):
			return a["name"]
	return ""


## True for obstacles drawn as furniture or machinery rather than walls.
func is_prop(p: Vector2i) -> bool:
	return _prop.has(p)


## Tooltip noun for an obstacle tile.
func prop_name(p: Vector2i) -> String:
	var kind = _prop.get(p)
	if kind == null:
		return "Wall"
	if kind is String and kind == "rack":
		return "Server rack"
	if kind is String and kind == "big":
		for b in _big:
			if Rect2i(b["origin"], b["size"]).has_point(p):
				return b["name"]
	return {Atlas.PROP_CONSOLE: "Security console", Atlas.PROP_BENCH: "Lab bench", Atlas.PROP_CRATES: "Crates",
			Atlas.PROP_PILLAR: "Pillar"}.get(kind, "Equipment")


## Wall face decoration, deterministic per tile: mostly plain, restrained accents.
static func face_variant(p: Vector2i) -> int:
	var h := absi((p.x * 73856093) ^ (p.y * 19349663)) % 20
	if h <= 3:
		return 1
	if h <= 6:
		return 2
	if h <= 8:
		return 3
	return 0


# --- Classification and static draw lists ---------------------------------------------------

func _classify_obstacles() -> void:
	var seen := {}
	for a in _areas:
		var r: Rect2i = a["rect"]
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2i(x, y)
				if seen.has(p) or not _is_wall(p):
					continue
				var block := _component(p, r)
				for q in block:
					seen[q] = true
				var bounds := Rect2i(block[0], Vector2i.ONE)
				for q in block:
					bounds = bounds.expand(q).expand(q + Vector2i.ONE)
				var name: String = a["name"]
				if name == "Server Room":
					for q in block:
						_prop[q] = "rack"
				elif block.size() == 1:
					_prop[p] = AREA_PROPS.get(name, Atlas.PROP_CRATES)
				elif bounds.size == Vector2i(2, 1):
					_add_big(block, bounds, Atlas.TABLE, 12, "Table")
				elif bounds.size == Vector2i(4, 3):
					_add_big(block, bounds, Atlas.MACHINERY, 20, "Pump plant")
				elif bounds.size == Vector2i(3, 2):
					_add_big(block, bounds, Atlas.VEHICLE, 16, "Security van")
				else:
					for q in block:
						_prop[q] = AREA_PROPS.get(name, Atlas.PROP_CRATES)


func _component(start: Vector2i, area: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [start]
	var head := 0
	while head < out.size():
		var cur := out[head]
		head += 1
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var n: Vector2i = cur + d
			if area.has_point(n) and _is_wall(n) and not out.has(n):
				out.append(n)
	return out


func _add_big(block: Array[Vector2i], bounds: Rect2i, tex: Texture2D, rise: int, name: String) -> void:
	for q in block:
		_prop[q] = "big"
	_big.append({"origin": bounds.position, "size": bounds.size, "tex": tex, "rise": rise, "name": name})


func _build_static() -> void:
	_rows.resize(_map.height)
	_racks.resize(_map.height)
	for y in _map.height:
		_rows[y] = []
		_racks[y] = []
	for y in _map.height:
		for x in _map.width:
			var p := Vector2i(x, y)
			var rect := Rect2(Vector2(p) * TILE, Vector2(TILE, TILE))
			_build_ground(p, rect)
			_build_object(p, rect)
	for b in _big:
		var o: Vector2i = b["origin"]
		var size := Vector2(b["size"]) * Atlas.ART_TILE + Vector2(0, b["rise"])
		var tex: Texture2D = b["tex"]
		_rows[o.y].append([tex, Rect2(Vector2(o) * TILE - Vector2(0, b["rise"] * PX), size * PX), Rect2(Vector2.ZERO, size)])


func _build_ground(p: Vector2i, rect: Rect2) -> void:
	var tile := _map.tile_at(p)
	if _map.is_door(p) or (tile == MissionMap.Tile.WALL and not _prop.has(p)):
		return
	var h := absi((p.x * 83492791) ^ (p.y * 2654435761)) % 9
	var variant := 1 if h == 8 else (2 if h == 7 else 0) # accents stay occasional
	var theme: int = _theme[p]
	if theme == 0 and _is_wall(p + Vector2i.UP) and _is_wall(p + Vector2i.DOWN) or theme == 0 and _is_wall(p + Vector2i.LEFT) and _is_wall(p + Vector2i.RIGHT):
		variant = 1 # thresholds in wall gaps carry a guide light
	_ground.append([Atlas.FLOOR, rect, Rect2(variant * 32, theme * 32, 32, 32)])
	if _is_wall(p + Vector2i.UP) and not _prop.has(p + Vector2i.UP):
		_ground.append([Atlas.AO, rect, Atlas.cell(0, 32, 32)])
	if _is_wall(p + Vector2i.LEFT) and not _prop.has(p + Vector2i.LEFT):
		_ground.append([Atlas.AO, rect, Atlas.cell(1, 32, 32)])
	if _is_wall(p + Vector2i.RIGHT) and not _prop.has(p + Vector2i.RIGHT):
		_ground.append([Atlas.AO, rect, Atlas.cell(2, 32, 32)])
	if _prop.has(p) and not (_prop[p] is String and _prop[p] == "big"):
		_ground.append([Atlas.SHADOW, Rect2(rect.position.x, rect.end.y - 10 * PX, 32 * PX, 12 * PX), Rect2(0, 0, 32, 12)])
	elif _prop.has(p) and _is_bottom_of_big(p):
		_ground.append([Atlas.SHADOW, Rect2(rect.position.x - 4 * PX, rect.end.y - 8 * PX, 40 * PX, 12 * PX), Rect2(0, 0, 32, 12)])


func _build_object(p: Vector2i, rect: Rect2) -> void:
	if _map.is_door(p) or not _is_wall(p):
		return
	if _prop.has(p):
		var kind = _prop[p]
		if kind is String:
			if kind == "rack":
				_racks[p.y].append(Rect2(rect.position - Vector2(0, 12 * PX), Vector2(32, 44) * PX))
		else:
			_rows[p.y].append([Atlas.PROPS, Rect2(rect.position - Vector2(0, 16 * PX), Vector2(32, 48) * PX), Atlas.cell(int(kind), 32, 48)])
		return
	var mask := 0
	if _open(p + Vector2i.UP):
		mask |= 1
	if _open(p + Vector2i.RIGHT):
		mask |= 2
	if _open(p + Vector2i.LEFT):
		mask |= 4
	if _open(p + Vector2i.DOWN):
		var facing_theme: int = _theme[p + Vector2i.DOWN]
		_rows[p.y].append([Atlas.WALL_CAP, Rect2(rect.position, Vector2(32, 14) * PX), Atlas.cell(mask, 32, 14)])
		_rows[p.y].append([Atlas.WALL_FACE, Rect2(rect.position + Vector2(0, 14 * PX), Vector2(32, 18) * PX), Rect2(face_variant(p) * 32, facing_theme * 18, 32, 18)])
	else:
		_rows[p.y].append([Atlas.WALL_CAP, rect, Atlas.cell(mask, 32, 32)])


func _is_bottom_of_big(p: Vector2i) -> bool:
	return _prop.has(p + Vector2i.DOWN) == false


func _build_lights() -> void:
	for a in _areas:
		var r: Rect2i = a["rect"]
		var theme: int = Atlas.THEMES.get(a["name"], 0)
		var color: Color = Atlas.AMBIENT[theme]
		for fx in [0.25, 0.75]:
			_lights.append({"pos": Vector2(r.position.x + r.size.x * fx, r.get_center().y), "radius": 2.6, "color": Color(color, 0.13)})
	for p in _prop:
		var kind = _prop[p]
		var center := Vector2(p) + Vector2(0.5, 0.9)
		if kind is String and kind == "rack":
			_lights.append({"pos": center, "radius": 1.0, "color": Color(Atlas.VIOLET if (p.x + p.y) % 2 == 0 else Atlas.CYAN, 0.30)})
		elif kind is int and kind == Atlas.PROP_CONSOLE:
			_lights.append({"pos": Vector2(p) + Vector2(0.5, 0.3), "radius": 1.3, "color": Color(Atlas.CYAN, 0.35)})
		elif kind is int and kind == Atlas.PROP_BENCH:
			_lights.append({"pos": Vector2(p) + Vector2(0.5, 0.4), "radius": 1.1, "color": Color(Atlas.VIOLET, 0.3)})
		elif kind is int and kind == Atlas.PROP_PILLAR:
			_lights.append({"pos": Vector2(p) + Vector2(0.5, 0.3), "radius": 1.2, "color": Color(Atlas.VIOLET, 0.28)})
	for b in _big:
		var c := Vector2(b["origin"]) + Vector2(b["size"]) * 0.5
		match b["name"]:
			"Pump plant":
				_lights.append({"pos": c + Vector2(0.4, 0.4), "radius": 1.8, "color": Color(Atlas.CRIMSON, 0.3)})
			"Security van":
				_lights.append({"pos": c + Vector2(0, -0.6), "radius": 1.4, "color": Color(Atlas.CRIMSON, 0.25)})
				_lights.append({"pos": c + Vector2(0, 1.2), "radius": 1.6, "color": Color(Atlas.AMBER, 0.28)})
			"Table":
				_lights.append({"pos": c, "radius": 1.6, "color": Color(Atlas.AMBER, 0.25)})
	for y in _map.height:
		for x in _map.width:
			var p := Vector2i(x, y)
			if _is_wall(p) and not _prop.has(p) and _open(p + Vector2i.DOWN):
				var v := face_variant(p)
				var neon := {1: Atlas.CYAN, 2: Atlas.VIOLET}
				if v in neon and _theme[p + Vector2i.DOWN] in [0, 2]:
					_lights.append({"pos": Vector2(p) + Vector2(0.5, 0.75), "radius": 1.0, "color": Color(neon[v], 0.28)})


# --- Drawing ---------------------------------------------------------------------------------

## Ground pass: floors, occlusion, contact shadows, extraction pad.
func draw_ground(canvas: CanvasItem, files_acquired: bool) -> void:
	for c in _ground:
		canvas.draw_texture_rect_region(c[0], c[1], c[2])
	var e := _map.extraction
	canvas.draw_texture_rect_region(Atlas.EXTRACTION, Rect2(Vector2(e) * TILE, Vector2(TILE, TILE)), Atlas.cell(1 if files_acquired else 0, 32, 32))


## Object pass for one row (call top to bottom, before that row's characters).
## `doors` (optional, M5B animation): door tile -> {closed: 0..1}; values between 0 and 1 slide the panels.
func draw_row(canvas: CanvasItem, y: int, phase: int, files_acquired: bool, intel_acquired: bool, doors: Dictionary = {}) -> void:
	for c in _rows[y]:
		canvas.draw_texture_rect_region(c[0], c[1], c[2])
	for dest in _racks[y]:
		canvas.draw_texture_rect_region(Atlas.RACK, dest, Atlas.cell(phase, 32, 44))
	var t := _map.terminal
	if t.y == y:
		_draw_prop(canvas, t, Atlas.PROP_TERMINAL + (1 if files_acquired else 0))
	if _map.has_intel and _map.intel.y == y:
		_draw_prop(canvas, _map.intel, Atlas.PROP_LOCKER + (1 if intel_acquired else 0))
	for d in _map.doors:
		if d.y == y:
			_draw_door(canvas, d, doors[d]["closed"] if doors.has(d) else -1.0)


func _draw_prop(canvas: CanvasItem, p: Vector2i, cell_index: int) -> void:
	var rect := Rect2(Vector2(p) * TILE, Vector2(TILE, TILE))
	canvas.draw_texture_rect(Atlas.SHADOW, Rect2(rect.position.x, rect.end.y - 10 * PX, 32 * PX, 12 * PX), false)
	canvas.draw_texture_rect_region(Atlas.PROPS, Rect2(rect.position - Vector2(0, 16 * PX), Vector2(32, 48) * PX), Atlas.cell(cell_index, 32, 48))


## Door sprite; while `closed` is strictly between 0 and 1 the panels are mid-slide (M5B): the open
## frame is drawn and the closed panel is cropped to the travelled distance.
func _draw_door(canvas: CanvasItem, p: Vector2i, closed: float = -1.0) -> void:
	var rect := Rect2(Vector2(p) * TILE, Vector2(TILE, TILE))
	var state: int = {MissionMap.DoorState.OPEN: 0, MissionMap.DoorState.CLOSED: 1, MissionMap.DoorState.LOCKED: 2}[_map.door_state(p)]
	var sliding := closed > 0.0 and closed < 1.0
	var side := _is_wall(p + Vector2i.UP) and _is_wall(p + Vector2i.DOWN)
	if side:
		var top := rect.position - Vector2(0, 10 * PX)
		canvas.draw_texture_rect_region(Atlas.DOOR_SIDE, Rect2(top, Vector2(32, 42) * PX), Atlas.cell(0 if sliding else state, 32, 42))
		if sliding:
			# The slab slides out of the north wall pocket.
			var h := maxf(1.0, roundf(34.0 * closed))
			canvas.draw_texture_rect_region(Atlas.DOOR_SIDE, Rect2(top + Vector2(13, 2) * PX, Vector2(6, h) * PX), Rect2(32 + 13, 2 + 34 - h, 6, h))
	else:
		canvas.draw_texture_rect_region(Atlas.DOOR_FRONT, rect, Atlas.cell(0 if sliding else state, 32, 32))
		if sliding:
			# Two panels slide in from the jambs.
			var w := maxf(1.0, roundf(12.0 * closed))
			canvas.draw_texture_rect_region(Atlas.DOOR_FRONT, Rect2(rect.position + Vector2(4, 12) * PX, Vector2(w, 20) * PX), Rect2(32 + 16 - w, 12, w, 20))
			canvas.draw_texture_rect_region(Atlas.DOOR_FRONT, Rect2(rect.position + Vector2(28 - w, 12) * PX, Vector2(w, 20) * PX), Rect2(32 + 16, 12, w, 20))


## Additive light pools: static lights, door state lights, objective beacons.
func draw_lights(canvas: CanvasItem, files_acquired: bool, intel_acquired: bool) -> void:
	for light in _lights:
		_pool(canvas, light["pos"], light["radius"], light["color"])
	for p in _map.doors:
		var color: Color = {MissionMap.DoorState.OPEN: Atlas.CYAN, MissionMap.DoorState.CLOSED: Atlas.AMBER,
				MissionMap.DoorState.LOCKED: Atlas.CRIMSON}[_map.door_state(p)]
		_pool(canvas, Vector2(p) + Vector2(0.5, 0.5), 1.3, Color(color, 0.38))
	_pool(canvas, Vector2(_map.terminal) + Vector2(0.5, 0.3), 1.5, Color(Atlas.GREEN, 0.22 if files_acquired else 0.45))
	if _map.has_intel:
		_pool(canvas, Vector2(_map.intel) + Vector2(0.5, 0.3), 1.3, Color(Atlas.GREEN if intel_acquired else Atlas.VIOLET, 0.35))
	_pool(canvas, Vector2(_map.extraction) + Vector2(0.5, 0.5), 1.5, Color(Atlas.GREEN if files_acquired else Atlas.CRIMSON, 0.4))


static func _pool(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var half := Vector2(radius, radius) * TILE
	canvas.draw_texture_rect(Atlas.GLOW, Rect2(center * TILE - half, half * 2.0), false, color)


func _is_wall(p: Vector2i) -> bool:
	return not _map.in_bounds(p) or _map.tile_at(p) == MissionMap.Tile.WALL


func _open(p: Vector2i) -> bool:
	return _map.in_bounds(p) and _map.tile_at(p) != MissionMap.Tile.WALL
