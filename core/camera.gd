extends RefCounted
## Stationary security camera (M3B, D-09). Usually mounted on a wall tile; it never moves,
## captures or gets disabled. Vision uses the shared perception rule (D-04).

var id: int
var pos: Vector2i
var facing: Vector2i
var vision_range: float
var fov_degrees: float
## True if the camera saw the player at its most recent evaluation.
var sees_player: bool = false
## Last player position this camera reported (duplicate-report suppression).
var last_report: Vector2i
var has_report: bool = false


func label() -> String:
	return "CAM%d" % id


func to_dict() -> Dictionary:
	return {
		"id": id, "pos": pos, "facing": facing, "range": vision_range, "fov": fov_degrees,
		"sees_player": sees_player, "last_report": last_report, "has_report": has_report,
	}
