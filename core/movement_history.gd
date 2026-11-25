extends RefCounted
## Turn-local movement rollback (M3A.1). Not a save-state system: it remembers only the player's
## position and AP before each *safe* movement of the current player phase.
##
## A movement is safe when every registered irreversibility probe returns the same snapshot
## before and after it, i.e. it changed nothing except the player's position and AP. Any other
## change (guard knowledge or behaviour, security communications, mission or inventory state)
## commits the movement and clears earlier history; undo never crosses such a boundary.
##
## Extension point: future systems (cameras, doors, facility alerts, AI commander directives,
## hidden-information reveals) either
##   - register a probe with `register_probe()` returning a comparable snapshot of their
##     authoritative state, so any movement that changes it becomes irreversible, or
##   - call `commit()` directly for explicit irreversible actions.
## Probes read authoritative state only; never event-log text or presentation.

## Probes: {name: String, snapshot: Callable, describe: Callable}.
var _probes: Array[Dictionary] = []
## Undo entries for the current player phase, oldest first: {pos, ap, action}.
var _entries: Array[Dictionary] = []
## Why the most recent boundary was committed (empty if none this turn). For the HUD.
var locked_reason: String = ""


## `snapshot` returns a value compared with `==`. `describe(before, after)` optionally explains
## a change in player-facing words; otherwise a generic reason is used.
func register_probe(probe_name: String, snapshot: Callable, describe: Callable = Callable()) -> void:
	_probes.append({"name": probe_name, "snapshot": snapshot, "describe": describe})


## Snapshot of every probe, taken immediately before a movement executes.
func capture() -> Array:
	var snapshot := []
	for probe in _probes:
		snapshot.append(probe["snapshot"].call())
	return snapshot


## Called after a *successful* movement. Records it if nothing irreversible changed, otherwise
## commits the boundary. Returns the reason the movement is locked in, or "" if it is undoable.
func after_movement(before: Array, entry: Dictionary) -> String:
	var after := capture()
	for i in _probes.size():
		if before[i] != after[i]:
			var describe: Callable = _probes[i]["describe"]
			var reason: String = describe.call(before[i], after[i]) if describe.is_valid() else "%s changed" % _probes[i]["name"]
			commit(reason)
			return reason
	_entries.append(entry)
	return ""


## Irreversible boundary: earlier movements can no longer be undone.
func commit(reason: String) -> void:
	_entries.clear()
	locked_reason = reason


## Turn end and restart.
func clear() -> void:
	_entries.clear()
	locked_reason = ""


func can_undo() -> bool:
	return not _entries.is_empty()


func size() -> int:
	return _entries.size()


func peek() -> Dictionary:
	return _entries.back()


func pop() -> Dictionary:
	return _entries.pop_back()
