extends RefCounted
## Stationary security camera (M3B, D-09). Usually mounted on a wall tile; it never moves,
## captures or gets disabled. Vision uses the shared perception rule (D-04).

var id: int
var pos: Vector2i
var facing: Vector2i
var vision_range: float
var fov_degrees: float
## Rotating cameras (D-36): cardinal facings visited in order, one step at the end of each enemy
## phase. Empty for stationary cameras.
var sequence: Array[Vector2i] = []
var sequence_index: int = 0
## True if the camera saw the player at its most recent evaluation.
var sees_player: bool = false
## Last player position this camera reported (duplicate-report suppression).
var last_report: Vector2i
var has_report: bool = false


func label() -> String:
	return "CAM%d" % id


func is_rotating() -> bool:
	return sequence.size() >= 2


## Facing after the next rotation (the current facing for stationary cameras).
func next_facing() -> Vector2i:
	return sequence[(sequence_index + 1) % sequence.size()] if is_rotating() else facing


func rotate() -> void:
	if is_rotating():
		sequence_index = (sequence_index + 1) % sequence.size()
		facing = sequence[sequence_index]


func to_dict() -> Dictionary:
	return {
		"id": id, "pos": pos, "facing": facing, "range": vision_range, "fov": fov_degrees,
		"sees_player": sees_player, "last_report": last_report, "has_report": has_report,
		"sequence_index": sequence_index,
	}
