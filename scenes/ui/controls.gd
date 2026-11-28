extends RefCounted
## Controls and rules reference: the single source for the in-game controls panel (help_text())
## and the How to Play field manual (TABS, MANUAL via manual(), GROUPS for the Controls tab).
## Keyboard keys come from the active bindings (KeyBindings, remappable in Settings) and rule
## numbers from GameRules, so every reference shows the player's own keys and the real values.

const GameRules = preload("res://core/game_rules.gd")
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
		[["Left click"], "Move to a tile in the current mode (the path avoids red capture tiles)"],
		[["@undo"], "Undo movement"],
	], false],
	["ACTIONS AND GEAR", [
		[["@interact"], "Interact with what you face first: door, terminal, intel, or a guard you stand behind"],
		[["Left click"], "Use a closed door, the terminal, the intel or a guard you stand behind"],
		[["@wheel", "Right click"], "Action wheel: movement modes and gear"],
		[["@decoy"], "Throw a decoy"],
		[["@stun"], "Stun a guard"],
		[["@takedown"], "Takedown (choose the target)"],
		[["Enter"], "Confirm a target (or click the selected tile again)"],
		[["Esc", "Right click"], "Cancel targeting"],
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
		[["@hud"], "Show or hide the HUD"],
		[["@restart"], "Restart (asks first during a mission)"],
		[["Esc"], "Pause menu"],
	], false],
	["MAP SYMBOLS", [
		[["Red tile"], "Capture tile: directly in front of a guard"],
		[["Ring"], "Under a guard: its alert state"],
		[["?"], "Guard checking a disturbance"],
		[["!"], "Guard pursuing you"],
		[["Z"], "Guard down"],
		[["Hollow wedge"], "A camera's next facing"],
		[["HOLD"], "Guard holding an exit"],
	], true],
]

## Field manual tabs (How to Play). The last one shows GROUPS.
const TABS := ["MOVEMENT", "STEALTH", "GEAR", "CONTROLS"]

## Manual cards per tab: [heading, body, diagram]. In the body, {action} names the action's
## current key and {rule} a GameRules value (manual() fills both in). Diagrams: ManualDiagram kinds.
const MANUAL := {
	"MOVEMENT": [
		["ACTION POINTS", "You have {ap_per_turn} AP each turn. Unused AP is lost when you end the turn ({end_turn}); then every guard and camera acts.", "ap"],
		["MOVEMENT MODES", "Walk ({mode_walk}): {walk_cost} AP per tile, a little noise.\nQuiet ({mode_quiet}): {quiet_cost} AP per tile, silent.\nSprint ({mode_sprint}): {sprint_cost} AP for up to {sprint_max_tiles} tiles in a line, loud.", "modes"],
		["CLICK TO MOVE", "Click a tile to go there. Solid dots: this turn. Hollow dots: later turns. The path never crosses a red capture tile.", "path"],
		["DOORS, OBJECTIVES, UNDO", "Doors open and close for {door_cost} AP ({interact}). Download the files at the terminal ({terminal_cost} AP), then reach the lift.\nMovement can be undone ({undo}) until something reacts to you.", "objective"],
	],
	"STEALTH": [
		["VISION", "Guards see {vision_range} tiles ahead in a {vision_fov_degrees} degree cone and hear noise. A guard that spots you pursues.", "cone"],
		["CAPTURE TILE", "Never stand directly in front of an active guard: instant capture, whether you step there or it turns or walks up to you. Beside or behind a guard you are safe.", "front"],
		["CAMERAS AND ALERT", "Cameras cannot catch you, but they raise the alert and call guards. Suspicious calms after {alert_decay_phases} quiet enemy phases; a confirmed intrusion stays.", "alert"],
		["PATROL PREVIEW", "Patrol preview ({patrols}) shows each patrolling guard's next steps and turns. Cross behind them.", "patrol"],
	],
	"GEAR": [
		["ACTION WHEEL", "Right click or {wheel}: movement modes and gear with AP cost, charges left and availability. Click outside to close.", "wheel"],
		["DECOY", "{decoy_cost} AP, {decoy_charges} charges. Noise radius {decoy_noise} where it lands, range {decoy_range}: guards go and check.", "decoy"],
		["STUN", "{stun_cost} AP, {stun_charges} charge. Any active guard within {stun_range} tiles drops for {stun_duration} enemy phases. Noisy.", "stun"],
		["TAKEDOWN", "{takedown_cost} AP, silent. Stand directly behind an unaware guard, then press {interact} or click it: out for {takedown_duration} enemy phases.", "takedown"],
	],
}


## The cards of a manual tab with the current keys and rule values filled in: [heading, body, diagram].
static func manual(tab: String) -> Array:
	var values := {}
	var rules := GameRules.new()
	for prop in rules.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = rules.get(prop["name"])
			values[prop["name"]] = str(int(v)) if v is float else str(v)
	for a in KeyBindings.ACTIONS:
		values[a[0]] = KeyBindings.hint(a[0])
	var out := []
	for card in MANUAL.get(tab, []):
		out.append([card[0], (card[1] as String).format(values), card[2]])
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
