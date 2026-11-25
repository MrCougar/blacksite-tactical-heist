extends "res://tests/test_case.gd"
## Map data: dimensions, required tiles, reachability, layout validation.


func test_greybox_dimensions_and_objects() -> void:
	var m := Mission.new()
	assert_eq(m.load_error, "", "greybox layout loads")
	assert_eq(m.map.width, 12, "map width")
	assert_eq(m.map.height, 10, "map height")
	assert_eq(m.map.spawn, Vector2i(1, 1), "spawn tile")
	assert_eq(m.map.tile_at(m.map.terminal), MissionMap.Tile.TERMINAL, "terminal tile type")
	assert_eq(m.map.tile_at(m.map.extraction), MissionMap.Tile.EXTRACTION, "extraction tile type")


func test_terminal_and_extraction_reachable() -> void:
	var m := Mission.new()
	assert_true(terminal_access_tile(m) != Vector2i(-1, -1), "a terminal access tile is reachable from spawn")
	assert_true(not find_path(m.map, m.map.spawn, m.map.extraction).is_empty(), "extraction reachable from spawn")


func test_walkability_rules() -> void:
	var m := Mission.new()
	assert_true(not m.map.is_walkable(Vector2i(0, 0)), "wall not walkable")
	assert_true(not m.map.is_walkable(m.map.terminal), "terminal not walkable")
	assert_true(m.map.is_walkable(m.map.extraction), "extraction walkable")
	assert_true(not m.map.is_walkable(Vector2i(-1, 3)), "out of bounds not walkable")
	assert_true(not m.map.is_walkable(Vector2i(12, 3)), "out of bounds not walkable (x = width)")


func test_invalid_layouts_rejected() -> void:
	var map := MissionMap.new()
	assert_true(map.load_layout(["S.", "..."]) != "", "ragged rows rejected")
	assert_true(map.load_layout(["S.T", "..."]) != "", "missing extraction rejected")
	assert_true(map.load_layout(["SST", "..E"]) != "", "duplicate spawn rejected")
	assert_true(map.load_layout(["S?T", "..E"]) != "", "unknown character rejected")
	assert_eq(map.load_layout(["S.T", "..E"]), "", "minimal valid layout accepted")
