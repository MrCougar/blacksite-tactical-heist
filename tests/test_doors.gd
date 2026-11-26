extends "res://tests/test_case.gd"
## Doors (D-10): player interaction, environmental effects, guard door handling and pathfinding
## (M3B acceptance criteria 11-16).

const ActionResult = preload("res://core/action_result.gd")
const GridNav = preload("res://core/grid_nav.gd")

const OPEN := MissionMap.DoorState.OPEN
const CLOSED := MissionMap.DoorState.CLOSED
const LOCKED := MissionMap.DoorState.LOCKED

## West room x 1-3, east room x 5-7, divided by wall column x 4 with a closed door at (4,2)
## and a locked door at (4,4). Spawn (3,2) is next to the closed door.
const DIVIDED: Array[String] = [
	"#########",
	"#...#...#",
	"#..SD...#",
	"#...#...#",
	"#...L...#",
	"#T..#..E#",
	"#########",
]

## As DIVIDED, but the (4,2) door starts open.
const DIVIDED_OPEN: Array[String] = [
	"#########",
	"#...#...#",
	"#..SO...#",
	"#...#...#",
	"#...L...#",
	"#T..#..E#",
	"#########",
]


func _phase(m: Mission) -> void:
	m.end_turn()
	m.run_enemy_phase()


func _door(m: Mission, pos: Vector2i) -> int:
	return m.map.door_state(pos)


# --- Player interaction ------------------------------------------------------------------

func test_door_interaction_costs_exactly_one_ap() -> void:
	var m := Mission.new(DIVIDED, null, [])
	assert_eq(_door(m, Vector2i(4, 2)), CLOSED, "starts closed")
	assert_true(m.interact_door(Vector2i(4, 2)).ok, "open")
	assert_eq(_door(m, Vector2i(4, 2)), OPEN, "now open")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 1, "1 AP")
	assert_true(m.interact_door(Vector2i(4, 2)).ok, "close")
	assert_eq(_door(m, Vector2i(4, 2)), CLOSED, "closed again")
	assert_eq(m.state.ap, m.rules.ap_per_turn - 2, "1 AP each")
	assert_eq(count_events(m, "door"), 2, "door events logged")


func test_invalid_door_interactions_cost_nothing() -> void:
	var m := Mission.new(DIVIDED, null, [])
	var before := m.state.to_dict()
	assert_eq(m.interact_door(Vector2i(4, 4)).code, ActionResult.Code.NOT_ADJACENT, "two tiles away")
	assert_eq(m.interact_door(Vector2i(4, 1)).code, ActionResult.Code.INVALID_TARGET, "a wall is not a door")
	assert_eq(m.interact_door(Vector2i(2, 2)).code, ActionResult.Code.INVALID_TARGET, "a floor tile is not a door")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	m.move(Vector2i.DOWN) # (3,3): diagonal to (4,2), adjacent to nothing
	m.move(Vector2i.DOWN) # (3,4): next to the locked door
	before = m.state.to_dict()
	assert_eq(m.interact_door(Vector2i(4, 2)).code, ActionResult.Code.NOT_ADJACENT, "diagonal/far rejected")
	assert_eq(m.interact_door(Vector2i(4, 4)).code, ActionResult.Code.LOCKED, "locked door cannot be opened")
	assert_eq(_door(m, Vector2i(4, 4)), LOCKED, "still locked")
	assert_eq(m.state.to_dict(), before, "nothing changed")


func test_door_interaction_needs_ap_and_player_phase() -> void:
	var m := Mission.new(DIVIDED, null, [])
	m.state.ap = 0 # setup: standing next to the door with no AP left
	var before := m.state.to_dict()
	assert_eq(m.interact_door(Vector2i(4, 2)).code, ActionResult.Code.INSUFFICIENT_AP, "no AP")
	assert_eq(m.state.to_dict(), before, "nothing changed")
	m.end_turn()
	before = m.state.to_dict()
	assert_eq(m.interact_door(Vector2i(4, 2)).code, ActionResult.Code.NOT_PLAYER_PHASE, "enemy phase")
	assert_eq(m.state.to_dict(), before, "nothing changed")


func test_occupied_doorway_cannot_be_closed() -> void:
	var m := Mission.new(DIVIDED_OPEN, null, [guard_spec(1, Vector2i(4, 2), Vector2i.RIGHT)])
	var before := m.state.to_dict()
	assert_eq(m.interact_door(Vector2i(4, 2)).code, ActionResult.Code.OCCUPIED, "guard in the doorway")
	assert_eq(m.state.to_dict(), before, "no AP, door still open")


func test_player_door_noise_radius_two() -> void:
	# Guard (5,3) faces away; player at (3,2). After opening, the path to (5,3) is (4,2),(5,2),(5,3)
	# = 3 from the player's tile: not heard. A guard at (2,1) is 2 away: heard.
	var m := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(5, 3), Vector2i.RIGHT), guard_spec(2, Vector2i(2, 1), Vector2i.LEFT)])
	m.interact_door(Vector2i(4, 2))
	assert_eq(m.state.guards[0].state, Guard.State.PATROL, "3 tiles away: not heard")
	assert_eq(m.state.guards[1].state, Guard.State.INVESTIGATE, "2 tiles away: heard")
	assert_eq(m.state.guards[1].target, Vector2i(3, 2), "noise at the acting character's tile")


# --- Environmental effects ---------------------------------------------------------------

func test_doors_block_movement_vision_and_noise() -> void:
	# Guard (6,2) faces left toward the closed door; the player stands at (3,2) beyond it.
	var m := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(6, 2), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_eq(m.move(Vector2i.RIGHT).code, ActionResult.Code.BLOCKED, "closed door blocks movement")
	assert_true(not g.sees_player, "closed door blocks vision")
	assert_true(not GridNav.distances(m.map, Vector2i(3, 2), 5).has(Vector2i(5, 2)), "closed door blocks noise")
	m.interact_door(Vector2i(4, 2))
	assert_true(g.sees_player, "vision updates immediately when the door opens")
	assert_true(GridNav.distances(m.map, Vector2i(3, 2), 5).has(Vector2i(5, 2)), "open door passes noise")
	var o := Mission.new(DIVIDED_OPEN, null, [])
	assert_true(o.move(Vector2i.RIGHT).ok, "open door allows movement")
	assert_eq(o.state.player_pos, Vector2i(4, 2), "standing in the doorway")


func test_closing_a_door_breaks_line_of_sight_immediately() -> void:
	var m := Mission.new(DIVIDED_OPEN, null, [guard_spec(1, Vector2i(6, 2), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	assert_true(g.sees_player, "seen through the open door")
	m.interact_door(Vector2i(4, 2))
	assert_true(not g.sees_player, "closing the door hides the player at once")
	assert_eq(g.state, Guard.State.SEARCH, "guard lost sight and searches")


# --- Guards and doors --------------------------------------------------------------------

func test_guard_opens_door_then_enters() -> void:
	# Patrolling guard (5,2) heading west through the closed door at (4,2), 1 tile per activation.
	var m := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(5, 2), Vector2i.LEFT, [Vector2i(2, 2)])])
	m.state.player_pos = Vector2i(7, 1) # setup: player behind the guard, never in view
	var g: Guard = m.state.guards[0]
	_phase(m)
	assert_eq(g.pos, Vector2i(5, 2), "opening costs the whole 1-tile allowance")
	assert_eq(_door(m, Vector2i(4, 2)), OPEN, "door opened by the guard")
	assert_eq(count_events(m, "door"), 1, "guard door event")
	_phase(m)
	assert_eq(g.pos, Vector2i(4, 2), "entered the doorway next activation")
	_phase(m)
	assert_eq(g.pos, Vector2i(3, 2), "moved on")
	assert_eq(_door(m, Vector2i(4, 2)), OPEN, "guards leave doors open")


func test_pursuing_guard_opens_and_enters_in_one_activation() -> void:
	# Two-tile allowance: open (1) + enter (1).
	var m := Mission.new(DIVIDED, null, [guard_spec(1, Vector2i(5, 2), Vector2i.LEFT)])
	var g: Guard = m.state.guards[0]
	g.state = Guard.State.PURSUE # setup: chasing a last-known position beyond the door
	g.target = Vector2i(2, 2)
	g.has_target = true
	m.state.player_pos = Vector2i(7, 1) # setup: player behind the guard, never in view
	m.end_turn()
	m.run_enemy_phase()
	assert_eq(_door(m, Vector2i(4, 2)), OPEN, "opened")
	assert_eq(g.pos, Vector2i(4, 2), "and entered within the same activation")


func test_locked_door_is_impassable_for_guards() -> void:
	# Both doors in the dividing wall are locked: the west room is unreachable for guards.
	var rows := DIVIDED.duplicate()
	rows[2] = "#..SL...#"
	var m := Mission.new(rows, null, [guard_spec(1, Vector2i(5, 2), Vector2i.LEFT, [Vector2i(2, 2)])])
	m.state.player_pos = Vector2i(7, 1)
	var g: Guard = m.state.guards[0]
	assert_true(GridNav.find_path(m.map, Vector2i(5, 2), Vector2i(2, 2)).is_empty(), "no path through locked doors")
	for i in 4:
		_phase(m)
		assert_true(g.pos.x >= 5, "never crosses (phase %d)" % (i + 1))
	assert_eq(_door(m, Vector2i(4, 2)), LOCKED, "still locked")
	assert_eq(_door(m, Vector2i(4, 4)), LOCKED, "still locked")


func test_pathfinding_counts_door_opening_cost() -> void:
	# Closed door costs 2 (open + enter). Equal-cost alternatives resolve deterministically.
	var m := Mission.new(DIVIDED, null, [])
	var through := GridNav.find_path(m.map, Vector2i(5, 2), Vector2i(3, 2))
	assert_eq(through, [Vector2i(4, 2), Vector2i(3, 2)] as Array[Vector2i], "path through the closed door")
	m.state.doors[Vector2i(4, 2)] = LOCKED
	assert_true(GridNav.find_path(m.map, Vector2i(5, 2), Vector2i(3, 2)).is_empty(), "locked: unreachable")


func test_door_interaction_is_irreversible() -> void:
	var m := Mission.new(DIVIDED, null, [])
	m.move(Vector2i.LEFT)
	m.move(Vector2i.RIGHT) # back next to the door, both safe
	assert_eq(m.undo_depth(), 2, "two safe moves")
	m.interact_door(Vector2i(4, 2))
	assert_eq(m.undo_move().code, ActionResult.Code.NOTHING_TO_UNDO, "earlier moves locked")
	assert_eq(m.undo_locked_reason(), "Door state changed", "reason")
	m.move(Vector2i.RIGHT) # into the doorway: safe
	assert_true(m.undo_move().ok, "safe move after the door can be undone")
	assert_eq(_door(m, Vector2i(4, 2)), OPEN, "undo does not revert the door")
