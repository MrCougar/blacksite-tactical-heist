extends "res://tests/test_case.gd"
## Vision (D-04): Euclidean range, inclusive cone boundary, symmetric occlusion, solid corners
## (acceptance criterion 4).

const OPEN: Array[String] = [
	"#############",
	"#S..........#",
	"#...........#",
	"#...........#",
	"#...........#",
	"#...........#",
	"#...........#",
	"#...........#",
	"#...........#",
	"#T.........E#",
	"#############",
]

const WALLED: Array[String] = [
	"#########",
	"#S......#",
	"#.......#",
	"#...#...#",
	"#.......#",
	"#T.....E#",
	"#########",
]


func _sees(map: MissionMap, from: Vector2i, facing: Vector2i, target: Vector2i) -> bool:
	return Perception.can_see(map, from, facing, target, 5.0, 90.0)


func _map(rows: Array[String]) -> MissionMap:
	var map := MissionMap.new()
	map.load_layout(rows)
	return map


func test_range_is_euclidean_and_inclusive() -> void:
	var map := _map(OPEN)
	var eye := Vector2i(6, 3)
	assert_true(_sees(map, eye, Vector2i.DOWN, Vector2i(6, 8)), "straight ahead at distance 5 visible")
	assert_true(not _sees(map, eye, Vector2i.DOWN, Vector2i(6, 9)), "distance 6 not visible")
	assert_true(_sees(map, eye, Vector2i.DOWN, Vector2i(9, 7)), "(3,4) offset: Euclidean 5.0 visible")
	assert_true(not _sees(map, eye, Vector2i.DOWN, Vector2i(10, 7)), "(4,4) offset: 5.66 > 5 not visible")


func test_cone_boundary_inclusive() -> void:
	var map := _map(OPEN)
	var eye := Vector2i(6, 3)
	assert_true(_sees(map, eye, Vector2i.DOWN, Vector2i(9, 6)), "exact 45 degrees (boundary) visible")
	assert_true(_sees(map, eye, Vector2i.DOWN, Vector2i(3, 6)), "boundary visible on the other side")
	assert_true(not _sees(map, eye, Vector2i.DOWN, Vector2i(9, 5)), "outside the cone not visible")
	assert_true(not _sees(map, eye, Vector2i.DOWN, Vector2i(7, 3)), "beside the guard not visible")
	assert_true(not _sees(map, eye, Vector2i.DOWN, Vector2i(6, 2)), "behind the guard not visible")
	assert_true(_sees(map, eye, Vector2i.DOWN, Vector2i(6, 4)), "adjacent in front visible")


func test_configured_range_and_fov_are_used() -> void:
	var map := _map(OPEN)
	var eye := Vector2i(6, 3)
	assert_true(not Perception.can_see(map, eye, Vector2i.DOWN, Vector2i(6, 8), 4.0, 90.0), "range 4 excludes distance 5")
	assert_true(Perception.can_see(map, eye, Vector2i.DOWN, Vector2i(9, 5), 5.0, 120.0), "wider FOV includes 56 degrees")


func test_walls_occlude() -> void:
	var map := _map(WALLED)
	assert_true(not _sees(map, Vector2i(2, 3), Vector2i.RIGHT, Vector2i(6, 3)), "wall between blocks sight")
	assert_true(_sees(map, Vector2i(2, 3), Vector2i.RIGHT, Vector2i(3, 3)), "tile before the wall visible")
	assert_true(_sees(map, Vector2i(2, 2), Vector2i.RIGHT, Vector2i(6, 2)), "parallel row unaffected")


func test_solid_corners_block() -> void:
	var map := _map(WALLED)
	# The only wall is (4,3). A line passing exactly through one of its corners is blocked even
	# though the other side tile is open.
	assert_true(not Perception.line_clear(map, Vector2i(3, 3), Vector2i(4, 4)), "diagonal neighbours beside the wall corner blocked")
	assert_true(not Perception.line_clear(map, Vector2i(4, 4), Vector2i(3, 3)), "same pair reversed blocked")
	assert_true(not Perception.line_clear(map, Vector2i(2, 2), Vector2i(4, 4)), "long diagonal grazing the wall corner blocked")
	assert_true(not Perception.line_clear(map, Vector2i(5, 2), Vector2i(3, 4)), "anti-diagonal through the wall blocked")
	assert_true(Perception.line_clear(map, Vector2i(5, 2), Vector2i(6, 3)), "diagonal neighbours with open corners clear")
	assert_true(Perception.line_clear(map, Vector2i(2, 2), Vector2i(4, 1)), "unobstructed line clear")


func test_line_of_sight_is_symmetric() -> void:
	var m := Mission.new()
	var floors: Array[Vector2i] = []
	for y in m.map.height:
		for x in m.map.width:
			if m.map.tile_at(Vector2i(x, y)) != MissionMap.Tile.WALL:
				floors.append(Vector2i(x, y))
	var asymmetric := 0
	for a in floors:
		for b in floors:
			if Perception.line_clear(m.map, a, b) != Perception.line_clear(m.map, b, a):
				asymmetric += 1
	assert_eq(asymmetric, 0, "line_clear symmetric for all %d floor-tile pairs" % (floors.size() * floors.size()))


func test_overlay_matches_detection() -> void:
	var m := Mission.new()
	for g in m.state.guards:
		var tiles := m.visible_tiles(g)
		for y in m.map.height:
			for x in m.map.width:
				var t := Vector2i(x, y)
				if m.map.tile_at(t) == MissionMap.Tile.WALL:
					continue
				var detect := Perception.can_see(m.map, g.pos, g.facing, t, m.rules.vision_range, m.rules.vision_fov_degrees)
				assert_eq(tiles.has(t), detect, "%s overlay vs detection at %s" % [g.label(), t])
