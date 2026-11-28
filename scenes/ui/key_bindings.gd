extends RefCounted
## M5D keyboard bindings through Godot's InputMap (M5E: patrol preview on P, action wheel on Q,
## HUD toggle on V). Each remappable action has one primary key the
## player can change (Settings > Controls) and optional fixed alternates (arrow keys, F1, keypad).
## Esc, Enter, Tab and the restart confirmation's Y / N are fixed and cannot be bound.
## A key can belong to only one action: rebinding to a key already in use is refused.
## Presentation only: the gameplay screen maps actions to the same commands as before.

## [action, label, default primary key, fixed alternate keys]
const ACTIONS := [
	["move_up", "Move up", KEY_W, [KEY_UP]],
	["move_down", "Move down", KEY_S, [KEY_DOWN]],
	["move_left", "Move left", KEY_A, [KEY_LEFT]],
	["move_right", "Move right", KEY_D, [KEY_RIGHT]],
	["mode_walk", "Walk mode", KEY_1, []],
	["mode_quiet", "Quiet mode", KEY_2, []],
	["mode_sprint", "Sprint mode (again: length)", KEY_3, []],
	["interact", "Interact", KEY_E, []],
	["decoy", "Decoy", KEY_F, []],
	["stun", "Stun", KEY_G, []],
	["takedown", "Takedown", KEY_T, []],
	["end_turn", "End turn", KEY_SPACE, []],
	["undo", "Undo movement", KEY_Z, []],
	["patrols", "Patrol preview", KEY_P, []],
	["wheel", "Action wheel", KEY_Q, []],
	["hud", "Show / hide HUD", KEY_V, []],
	["comms", "Security comms", KEY_L, []],
	["help", "Controls panel", KEY_H, [KEY_F1]],
	["restart", "Restart", KEY_R, []],
	["zoom_in", "Zoom in", KEY_EQUAL, [KEY_KP_ADD]],
	["zoom_out", "Zoom out", KEY_MINUS, [KEY_KP_SUBTRACT]],
	["zoom_fit", "Fit the map", KEY_0, [KEY_KP_0, KEY_HOME]],
]
## Keys with fixed meanings (menus, targeting, confirmations); never bindable.
const RESERVED: Array[Key] = [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_Y, KEY_N]
## Keys a player may not bind at all (modifiers alone, system keys).
const UNBINDABLE: Array[Key] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK, KEY_PRINT, KEY_PAUSE, KEY_MENU, KEY_UNKNOWN, KEY_NONE]
## Short, readable names where Godot's own are long or unclear.
const KEY_NAMES := {
	KEY_EQUAL: "+", KEY_MINUS: "-", KEY_KP_ADD: "Num +", KEY_KP_SUBTRACT: "Num -", KEY_KP_0: "Num 0",
	KEY_UP: "Up", KEY_DOWN: "Down", KEY_LEFT: "Left", KEY_RIGHT: "Right", KEY_ESCAPE: "Esc",
	KEY_PAGEUP: "Page Up", KEY_PAGEDOWN: "Page Down", KEY_BACKSPACE: "Backspace",
}
const PREFIX := "bs_"


## Registers every action with its default keys (idempotent; keeps current bindings).
static func ensure_registered() -> void:
	for entry in ACTIONS:
		if not InputMap.has_action(PREFIX + entry[0]):
			InputMap.add_action(PREFIX + entry[0])
			_set_keys(entry[0], entry[2])


## Applies saved primary keys ({action: keycode}); invalid or conflicting entries keep the default.
## Returns the overrides that were accepted.
static func apply(saved: Dictionary) -> Dictionary:
	reset_all()
	var wanted := {}
	for action in saved:
		var code: Variant = saved[action]
		if action is String and not _entry(action).is_empty() and code is int:
			wanted[action] = int(code)
	# Free the overridden actions' default keys first, so saved swaps (W <-> S) apply cleanly.
	for action in wanted:
		_set_keys(action, KEY_NONE)
	var accepted := {}
	for action in wanted:
		if rebind(action, wanted[action]).is_empty():
			accepted[action] = wanted[action]
	# A refused entry falls back to its default; if even that is taken, use all defaults.
	for action in wanted:
		if not accepted.has(action) and not rebind(action, _entry(action)[2]).is_empty():
			reset_all()
			return {}
	return overrides()


static func reset_all() -> void:
	ensure_registered()
	for entry in ACTIONS:
		_set_keys(entry[0], entry[2])


## Sets an action's primary key. Returns "" on success, else why it was refused (nothing changes).
static func rebind(action: String, code: int) -> String:
	var entry := _entry(action)
	if entry.is_empty():
		return "Unknown action."
	if code <= 0 or code & KEY_MODIFIER_MASK != 0 or code in UNBINDABLE or OS.get_keycode_string(code).is_empty():
		return "That key cannot be bound."
	if code in RESERVED:
		return "%s is reserved for menus and confirmations." % key_name(code)
	var owner := action_for_key(code)
	if not owner.is_empty() and owner != action:
		return "%s is already used by %s." % [key_name(code), label(owner)]
	_set_keys(action, code)
	return ""


## The action (without prefix) a key press triggers, or "" if none. Modifiers are ignored, so
## Ctrl+Z still reaches the action bound to Z.
static func action_for_event(event: InputEventKey) -> String:
	ensure_registered()
	for entry in ACTIONS:
		if event.is_action(PREFIX + entry[0]):
			return entry[0]
	return ""


static func action_for_key(code: int) -> String:
	for entry in ACTIONS:
		if code in keys(entry[0]):
			return entry[0]
	return ""


## All keys of an action, primary first.
static func keys(action: String) -> Array[int]:
	ensure_registered()
	var out: Array[int] = []
	for e in InputMap.action_get_events(PREFIX + action):
		if e is InputEventKey:
			out.append(int((e as InputEventKey).physical_keycode))
	return out


static func primary(action: String) -> int:
	var k := keys(action)
	return k[0] if not k.is_empty() else KEY_NONE


static func is_default(action: String) -> bool:
	return primary(action) == _entry(action)[2]


## Current primary keys that differ from the defaults ({action: keycode}), for saving.
static func overrides() -> Dictionary:
	var out := {}
	for entry in ACTIONS:
		if not is_default(entry[0]):
			out[entry[0]] = primary(entry[0])
	return out


## Display name of a physical key on the player's keyboard layout.
static func key_name(code: int) -> String:
	if KEY_NAMES.has(code):
		return KEY_NAMES[code]
	var shown := DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() != "headless" else code
	var text := OS.get_keycode_string(shown if shown != KEY_NONE else code)
	return text if not text.is_empty() else "?"


## Primary key name for HUD labels, e.g. "E".
static func hint(action: String) -> String:
	return key_name(primary(action))


## All key names of an action, e.g. ["H", "F1"].
static func key_names(action: String) -> Array[String]:
	var out: Array[String] = []
	for k in keys(action):
		out.append(key_name(k))
	return out


static func label(action: String) -> String:
	var entry := _entry(action)
	return entry[1] if not entry.is_empty() else action


static func _entry(action: String) -> Array:
	for entry in ACTIONS:
		if entry[0] == action:
			return entry
	return []


static func _set_keys(action: String, primary_key: int) -> void:
	var name := PREFIX + action
	InputMap.action_erase_events(name)
	var all: Array = [primary_key] if primary_key != KEY_NONE else []
	all.append_array(_entry(action)[3])
	for code in all:
		var e := InputEventKey.new()
		e.physical_keycode = code
		InputMap.action_add_event(name, e)
