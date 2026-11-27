extends RefCounted
## M5D controls reference: the single source for the in-game controls panel (help_text()) and the
## How to Play screen (GROUPS, rules()). Keyboard keys come from the active bindings (KeyBindings,
## remappable in Settings), so every reference shows the player's own keys.

const KeyBindings = preload("res://scenes/ui/key_bindings.gd")

## Control groups: [title, [[keys, action], ...], legend]. In keys, "@action" stands for all keys
## of a binding, "^action" for its primary key only; other strings are shown as written (mouse,
## map symbols). Use entry_keys() to resolve them. Legend groups list map symbols instead of keys.
const GROUPS := [
	["MOVEMENT", [
		[["^move_up", "^move_left", "^move_down", "^move_right"], "Move one tile (arrow keys work too)"],
		[["@mode_walk"], "Walk mode: 1 AP per tile"],
		[["@mode_quiet"], "Quiet mode: 2 AP per tile, silent"],
		[["@mode_sprint"], "Sprint mode: 2 AP for up to 3 tiles in a straight line, loud (again: length)"],
		[["Left click"], "Move to a tile in the current mode (the path shows on hover)"],
		[["@undo"], "Undo movement"],
	], false],
	["ACTIONS AND GEAR", [
		[["@interact"], "Interact with what you face first: door, terminal, intel"],
		[["Left click"], "Use a closed door, the terminal or the intel next to you"],
		[["@decoy"], "Throw a decoy"],
		[["@stun"], "Stun a guard"],
		[["@takedown"], "Takedown"],
		[["Enter"], "Confirm a target (Tab or movement keys choose, Esc cancels)"],
		[["@end_turn"], "End the turn"],
	], false],
	["VIEW AND INFORMATION", [
		[["Wheel", "^zoom_in", "^zoom_out"], "Zoom"],
		[["Right drag", "Middle drag"], "Pan the map"],
		[["@zoom_fit"], "Fit the map"],
		[["Hover"], "Details of a tile, guard or camera"],
		[["@patrols"], "Patrol preview"],
		[["@comms"], "Security comms"],
		[["@help"], "Controls panel"],
		[["@restart"], "Restart (asks first during a mission)"],
		[["Esc"], "Pause menu"],
	], false],
	["MAP SYMBOLS", [
		[["Ring"], "Under a guard: its alert state"],
		[["?"], "Guard checking a disturbance"],
		[["!"], "Guard pursuing you"],
		[["Z"], "Guard down"],
		[["Hollow wedge"], "A camera's next facing"],
		[["HOLD"], "Guard holding an exit"],
	], true],
]

## Rules for How to Play: [heading, body]. Body lines become separate paragraphs; {action} names the
## action's current key (rules()).
const RULES := [
	["THE MISSION", "Download the research files at the terminal (2 AP), then reach the extraction lift.\nThe security intelligence on the way is optional."],
	["TURNS AND ACTION POINTS", "Each turn you have 4 action points (AP). Unused AP is lost when you end the turn; then every guard and camera acts.\nWalk: 1 AP per tile.   Quiet: 2 AP per tile, silent.   Sprint: 2 AP for up to 3 tiles in a straight line, loud."],
	["GUARDS AND CAMERAS", "Guards see 5 tiles ahead in a 90 degree cone and hear noise.\nA guard that has spotted you pursues. If it starts its move next to you after you had a turn to react, you are captured.\nCameras cannot catch you, but they raise the alert and call guards to where they saw you."],
	["FACILITY ALERT", "NORMAL, then SUSPICIOUS, then CONFIRMED INTRUSION.\nSUSPICIOUS calms back to NORMAL after two quiet enemy phases; CONFIRMED INTRUSION stays."],
	["GEAR", "Decoy: makes noise where it lands and draws guards away.\nStun: drops a guard for 2 enemy phases (noisy).\nTakedown: from directly behind an unaware guard, drops it for 3 (silent).\nDowned guards can be found by their colleagues. You can step over them."],
	["DOORS AND UNDO", "Doors open and close for 1 AP ({interact}).\nMovement can be undone ({undo}) until something reacts to you, or you use gear, an objective or end the turn."],
]


## RULES with the current keys filled in.
static func rules() -> Array:
	var hints := {}
	for a in KeyBindings.ACTIONS:
		hints[a[0]] = KeyBindings.hint(a[0])
	var out := []
	for rule in RULES:
		out.append([rule[0], (rule[1] as String).format(hints)])
	return out


## Key cap texts of a GROUPS entry, from the active bindings.
static func entry_keys(entry: Array) -> Array[String]:
	var out: Array[String] = []
	for item in entry[0]:
		var text: String = item
		if text.begins_with("@"):
			out.append_array(KeyBindings.key_names(text.substr(1)))
		elif text.begins_with("^"):
			out.append(KeyBindings.hint(text.substr(1)))
		else:
			out.append(text)
	return out


## Compact text for the in-game controls panel: one heading per group, entries run together.
static func help_text() -> String:
	var lines: PackedStringArray = []
	for group in GROUPS:
		var entries: PackedStringArray = []
		for entry in group[1]:
			entries.append("[%s] %s" % ["/".join(PackedStringArray(entry_keys(entry))), entry[1]])
		lines.append("%s\n%s" % [group[0], "    ".join(entries)])
	return "\n".join(lines)
