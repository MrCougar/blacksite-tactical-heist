# Blacksite: Tactical Heist — Testing Strategy

Status: M1 runner and suites implemented (2026-11-25). Later sections remain proposals for their milestones.

---

## 1. Goals

- Verify every rule in [GDD.md](GDD.md) with deterministic, headless, automated tests where feasible.
- Make each milestone independently verifiable against [ROADMAP.md](ROADMAP.md) acceptance criteria.
- Catch regressions in determinism, information hiding and mission solvability — the properties most likely to break silently.

---

## 2. Automated tests (Godot / GDScript)

### 2.1 Runner

- Framework (D-18, resolved): dependency-free in-repo runner `tests/run_tests.gd` (extends `SceneTree`). Each `tests/test_*.gd` extends `tests/test_case.gd`. Every method named `test_*` runs on a fresh instance and may `await`.
- Godot is located via the `GODOT_BIN` environment variable (see [README](../README.md#setup)).
- **Standard command** (from the project root):

  ```
  powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1
  ```

  Raw equivalent: `"$GODOT_BIN" --headless --path . --script res://tests/run_tests.gd`
- Exit code `0` only if all tests pass. A test fails if any assertion fails or if it makes no assertions, which catches tests aborted by a runtime error. The wrapper also fails the run on any `SCRIPT ERROR`/`Parse Error` line in Godot's output, because GDScript runtime errors do not propagate to the runner.
- Runner self-check (done in M1): a deliberate assertion failure and a deliberate runtime error each produced `FAIL` and exit code 1.

### 2.1.1 M1 suites

| File | Covers (ROADMAP M1 criteria) |
|---|---|
| `test_map.gd` | Map dimensions, unique objects, reachability, walkability, layout validation |
| `test_movement.gd` | 2, 3, 4, 5 |
| `test_turns.gd` | 6, 7, phase gating, configurable AP |
| `test_mission_rules.gd` | 8–14, determinism |
| `test_main_scene.gd` | 1, 15 (HUD text vs state), key mapping, echo suppression, enemy-phase input lock, victory banner |

### 2.2 Test categories

| Category | What it checks | From |
|---|---|---|
| Unit | AP costs, action validation, grid passability, door state, charge counts, timers | M1 |
| Scenario | Small ASCII-defined maps + command sequences → expected state/events (e.g. sprint crossing a cone, capture timing) | M1 |
| Determinism / replay | Same seed + commands → identical state hash across two runs | M1 |
| Information hiding | Moving the player's unperceived position does not change guard decisions or commander summary | M2 |
| Perception | Range/FOV/LOS tables, walls and closed doors blocking | M2 |
| Solvability | Automated search proves the mission is winnable with no stun/takedown; also used by DirectiveValidator | M3 |
| Config injection | Changing a balance value changes behavior without code changes | M1+ |
| Commander | Validator rejection cases, staleness, cadence bound, fallback paths (fake transport + fake clock) | M4 |

### 2.3 Conventions

- Core logic is tested directly without scenes.
- Test maps are text fixtures (e.g. `#` wall, `.` floor, `P` player, `G` guard, `T` terminal, `X` extraction, `D` door) so scenarios are readable in diffs.
- Every bug fix adds a regression test reproducing the original failure.

---

## 3. Backend tests (Python)

- Introduced in M4 with `pytest` (dependency added then, with approval).
- Gemini client is **mocked** for routine runs; no network or cost.
- Cases: request schema validation, response schema validation, unauthorized directive filtering, timeout/error responses, API key never present in responses or logs.
- Real Gemini calls only for an explicitly authorized manual integration check.

---

## 4. Manual verification

Checklists are kept per milestone and recorded in [PROGRESS.md](PROGRESS.md) with date and build.

- **M1:** launch from the editor (F5) or `"$GODOT_BIN" --path .`, then check:
  1. Window opens at 1280 × 720, is resizable, and the layout scales without clipping.
  2. Title, objective, map, right panel and event log are visible and legible.
  3. Player (P), walls, terminal (TERM) and extraction (LOCK/EXIT) can be told apart without relying on color.
  4. WASD and arrow keys each move one tile per press; holding a key does not repeat; AP display updates.
  5. Bumping a wall shows a `[DENIED]` message and AP is unchanged.
  6. End Turn (button and Enter) shows the enemy phase briefly, then AP returns to 3 and the turn counter goes up by one.
  7. Pressing E (or the button) away from the terminal is denied; from an adjacent tile it acquires the files (FILES ACQUIRED, terminal shows OK, extraction shows EXIT).
  8. Entering extraction without the files shows a message and does not win; with the files, the MISSION COMPLETE banner appears and input is locked.
  9. Restart (button and R) restores the initial screen, mid-mission and after victory.
- **M2:** guard states visually distinguishable without color; vision cones readable; capture feels consistent with stated rules.
- **M3:** equipment targeting previews; event log text; alert indicator includes text/icon.
- **M4:** play with backend off, on, and killed mid-mission — no stalls or errors.
- **M5:** accessibility pass (grayscale screenshot review), audio levels, full playtests.
- **M6:** exported build on a clean Windows machine; export content inspection.

---

## 5. Quality gates

| Gate | Requirement |
|---|---|
| Every change | Relevant tests pass headless |
| Milestone completion | Full suite passes; milestone manual checklist done; PROGRESS/CHANGELOG updated |
| Release | Full suite + manual regression on exported build + export content check |
