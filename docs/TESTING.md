# Blacksite: Tactical Heist — Testing Strategy

Status: **Proposed** (M0, 2026-11-25). No tests exist yet; the runner is built in M1.

---

## 1. Goals

- Verify every rule in [GDD.md](GDD.md) with deterministic, headless, automated tests where feasible.
- Make each milestone independently verifiable against [ROADMAP.md](ROADMAP.md) acceptance criteria.
- Catch regressions in determinism, information hiding and mission solvability — the properties most likely to break silently.

---

## 2. Automated tests (Godot / GDScript)

### 2.1 Runner

- Framework: **[D-18]**. Recommendation: a small in-repo headless runner (`tests/run_tests.gd`, extends `SceneTree`) to avoid a third-party dependency; adopting GUT requires explicit approval.
- Proposed command (Godot is not on PATH; see [CLAUDE.md](../CLAUDE.md)):

  ```
  "<GODOT_CONSOLE_EXE>" --headless --path . --script res://tests/run_tests.gd
  ```

- Exit code `0` only if all tests pass; failures print test name, expectation and actual value.
- Verified in M0: `--headless --script` executes against this project (exit 0).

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

- **M1:** launch, move with each mode, AP display, end turn, terminal, extraction, restart.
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
