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
| `test_mission_rules.gd` | 8–14, determinism (greybox without guards since M5E: the scripted walks ignore guards) |
| `test_main_scene.gd` | 1, 15 (HUD text vs state), key mapping, echo suppression, enemy-phase input lock, victory banner; M2: movement-mode keys, sprint length, guard list, defeat banner, restart after capture |

### 2.1.2 M2 suites

| File | Covers (ROADMAP M2 criteria) |
|---|---|
| `test_perception.gd` | 4: Euclidean range, inclusive cone boundary, occlusion, solid corners, configuration, LOS symmetry over all greybox floor pairs, overlay = detection |
| `test_noise.gd` | 6, 7: radii, path distance vs walls, terminal noise, location-only knowledge |
| `test_movement_modes.gd` | 3 (player vs guard occupancy), 8: quiet and sprint costs, validation before charging, stop on detection, per-step noise |
| `test_guards.gd` | 2, 3, 5, 9, 10, 11: patrol sequence, invariants, head-on corridor, path tie-break, pursuit, search/reacquire, search budget, unreachable fallback, reports, stale info, hidden-position independence |
| `test_capture.gd` | D-45 (M5E): immediate front-tile capture on a player step (same turn as detection), in every active state; no capture from sides, rear or diagonals; side approach and takedown from behind; guard turning, walking up or recovering into contact; capture stops the enemy phase and a sprint; lock and restart |
| `test_stealth_and_replay.gd` | 15, 16, 17: reference undetected route, determinism (two sequences, full state + events), restart after progress and after capture |

### 2.1.3 M3A suites

| File | Covers (ROADMAP M3A criteria) |
|---|---|
| `test_equipment.gd` | 2, 3, 4, 6, 7, 8, 9: inventory, costs, decoy radius and location-only noise, every decoy/stun/takedown rejection path with unchanged state, stun vs all active states, stun noise, silent takedown, valid-target list = validator |
| `test_incapacitation.gd` | 10–13, 15–17: no movement/vision/hearing/reports/capture, exact 2- and 3-phase durations with the final-phase boundary, blocking, recovery without hidden information, restart, equipment-free completion, determinism |
| `test_targeting_ui.gd` | 5, 14 and HUD: cancel changes nothing, movement/End Turn blocked, Enter only confirms, keyboard cycling, mouse selection, unavailable equipment, charge display, restart during targeting |

**Mutation checks (M3A):** recovery ticking before activations (1 test failed), takedown ignoring awareness (1 failed), decoy without line of sight (1 failed), incapacitated guards still hearing/receiving reports (6 failed). Each was reverted; 103/103 pass.

### 2.1.4 M3A.1 suites and test changes

| File | Covers (ROADMAP M3A.1 criteria) |
|---|---|
| `test_undo.gd` | 1–19: budget and costs, configurable 3 AP, safe/sequential/quiet/sprint undo, backward walk vs undo, extraction without files, every irreversible boundary, post-boundary undo, turn end, invalid actions, AP bound, restart, victory/defeat, determinism |
| `test_undo_ui.gd` | 18 and HUD: Z (Ctrl+Z also reaches it) and button, status text, targeting, equipment lock reason, enemy phase, restart, defeat |
| `test_equipment.gd` (amendment) | 21: takedown eligibility checked separately for Patrol, Investigate, Search (accepted) and Pursue, Incapacitated (rejected, no AP), earlier awareness, vision-cone requirement (360° cone) |
| `test_undo.gd` (amendment) | 21: a takedown locks the preceding (silent) approach |

**Existing tests modified for the 4 AP default: 26**, in three categories. No assertion was removed or weakened.
1. **Cost arithmetic (14 tests).** Expected remaining AP was hard-coded as `3 − cost`. It is now `rules.ap_per_turn − cost`, which checks the same cost at any budget. Affected: `test_turns` (2), `test_movement` (2), `test_movement_modes` (2), `test_noise` (1), `test_equipment` (3), `test_main_scene` (3), `test_targeting_ui` (1).
2. **AP-exhaustion setups (5 tests).** These scenarios drain AP to an exact remainder (0 or 1) with a fixed number of actions. They now run on an explicit 3 AP budget (`rules_with_ap(LEGACY_AP)`), keeping the scenario identical and providing configurable 3 AP coverage. The scene test drains any budget with a loop instead. Affected: `test_turns` (1), `test_movement_modes` (2), `test_equipment` (1), `test_targeting_ui` (1).
3. **Greybox scenarios verified at 3 AP pacing (7 tests).** Scripted walks through the guarded greybox were timed against patrols at 3 AP; at 4 AP the same path meets the guards at different moments. The `test_mission_rules` helper and restart baseline now use an explicit 3 AP budget (6 tests). The scene victory test now follows the reference stealth route, whose turn boundaries are budget-independent, and still uses the E key for the terminal (1 test). The helper change also reaches `test_actions_rejected_after_victory`. Its code is unchanged and it passes under both budgets, so it is not counted.

**Takedown amendment test change:** `test_takedown_rejects_aware_or_alert_guards` asserted the old rule (Investigate, Search and aware guards rejected). It was replaced by four tests that encode the revised D-06; the Pursue rejection it covered is kept.

**Mutation checks (M3A.1):** every movement recorded regardless of probes (4 tests failed); undo restoring position but not AP (8 failed); equipment not committing a boundary (3 failed); end turn keeping history (1 failed); takedown without the vision-cone check (1 failed); takedown allowed on pursuing guards (1 failed). All were reverted; 133/133 pass.

**Leak detection (added in M3A.1):** `tools/run_tests.ps1` now also fails on `ObjectDB instances were leaked` or `resources still in use` at exit. This was prompted by a reference cycle found during M3A.1 and fixed before completion. A deliberate leaking test confirmed the wrapper exits 1.

### 2.1.5 M3B suites and test changes

| File | Covers (ROADMAP M3B criteria) |
|---|---|
| `test_alert.gd` | 2–7: start state, Suspicious on noise response (and not on unheard noise), decay timing, reset by a new incident, active searches block decay, Confirmed on sighting and persistence, budget 3 → 5 for Search and Investigate, no knowledge or rule changes from escalation |
| `test_cameras.gd` | 8, 9, 10, 14, 20: overlay = detection, escalation and reports, report ≠ detection, duplicate suppression, no hidden tracking, doors block cameras, no capture, irreversibility |
| `test_doors.gd` | 11–16, 20: 1 AP open/close, every invalid case at no cost, locked, occupied doorway, door noise radius 2, movement/vision/noise blocking, immediate line-of-sight update, guard open-then-enter (1 and 2 allowance), locked doors impassable to guards, door cost in pathfinding, irreversibility with safe rollback afterwards |
| `test_discovery.gd` | 17, 18, 19: guard and camera discovery, incident-only reports, one incident per episode across repeated evaluation, new episode after recovery, priority below player observations, discovery after a door opens |
| `test_security_integration.gd` | 18, 20–24 on the playable level: structured, ordered, authorized-only feed; no unobserved player position in the feed; irreversible camera lock; safe rollback; restart; determinism; undetected completion route |
| `test_security_ui.gd` | HUD: level loaded, alert symbol and name, escalation reason, camera/security/door log messages, door targeting with Q, cancel, door refusals, and the documented keyboard route (checklist item 11) winning undetected |

**Existing tests modified: 2.** `test_guards::test_older_information_does_not_overwrite_newer` calls the private `_receive_info()`, which gained a knowledge-source argument; the assertion is unchanged. `test_main_scene::test_victory_shown_and_input_locked` now follows the security facility's reference route, because the main scene plays that level; it still accesses the terminal with E and asserts the same victory and input lock. `tests/stealth_route.gd` gained the security route and a `play_route()` helper (also handling `O:` door commands).

**Mutation checks (M3B):** cameras re-reporting unchanged observations (1 failed); closed doors not blocking vision (6 failed); decay ignoring active searches (1 failed); discovery overriding searching guards (1 failed); guard door opening costing no movement (2 failed); door interaction not committing rollback (2 failed). Discovery not limited to one incident per episode initially **survived** because the test never re-evaluated perception while the guard was down. The test was strengthened, and the mutation now fails 1 test. All were reverted; the suite passes (181/181 after the final additions).

**Route tool (M3B):** `tools/find_stealth_route.gd` now clones authoritative state instead of replaying every candidate, and accepts `-- security` and an optional JSON prefix. The security route took about 91 s. Tests always verify found routes by replaying them on a fresh mission.

### 2.1.6 M3C.1 suites and test changes

| File | Covers (ROADMAP M3C.1 criteria) |
|---|---|
| `test_research_facility.gd` | 2–7, 9, 10, 13–15: load, size and population, entity positions, patrol loops (30 phases, no stalls), 9 distinct areas, multiple routes (no single connection required), restart, rollback at a camera edge, determinism, fixtures, 50 ms responsiveness budget |
| `test_research_route.gd` | 8, 14: step-by-step replay of the 109-command reference route (equipment-free, never Confirmed), identical replay, win through the main scene |
| `test_map_scaling.gd` | 11, 12: fit and no overlap at 1280 × 720, readable tile size, pixel ↔ tile round trip for every tile at 5 sizes, logical grid unchanged, mouse targeting after resize |

**Existing tests modified:**
- **4 scene-test launch helpers** (`test_main_scene`, `test_security_ui`, `test_targeting_ui`, `test_undo_ui`) now set `level_id = "security"`. Those tests were written for the M3B level, which is now a fixture; their bodies and assertions are unchanged.
- **One test body:** `test_targeting_ui::test_mouse_selects_only_valid_targets` computes click positions with `tile_rect_px()` instead of assuming 48 px tiles (D-28).
- **One threshold:** in `test_research_facility`, the camera-coverage minimum is 3 tiles, so the deliberately short Atrium camera passes. The check still catches a camera facing a wall.

**Mutation checks (M3C.1):** mouse picking with rounding (4 failed); fitting to width only (2 failed). Both were reverted.

### 2.1.7 M3C.2 suites and test changes

| File | Covers (ROADMAP M3C.2 criteria) |
|---|---|
| `test_rotating_cameras.gd` | 1, 2, 8: sequence cycling only at the end of the enemy phase, next facing and next coverage, rotation-triggered detection, rotation away, movement detection, stationary cameras, restart, undo unaffected, sequence validation, facility mix |
| `test_patrol_schedule.gd` | 3, 5: waits, look stops, wait longer than looks, pingpong vs. loop, plain routes unchanged, determinism and restart, schedule validation, forecast = actual (mixed schedule and all facility guards), no forecast off patrol, forecast has no side effects |
| `test_intel.gd` | 6: map parsing, orthogonal adjacency (diagonal refused), 2 AP once, repeated attempts free, insufficient AP, phase, irreversible boundary, restart, files still required; scene: HUD, I key, button, banner and `[RESULT]` with and without intel, denial text |
| `test_patrol_preview_ui.gd` | 5: P key and button, presentation only, available in every mode, survives enemy phase and restart, waypoint tags |
| `test_research_route.gd` (+2) | 6, 7: primary route wins without intel; intel route collects it and wins |

**Existing tests modified:** `test_main_scene::test_guard_status_and_capture_presentation` gained one assertion (the `[RESULT]` line on defeat). The primary reference route was regenerated for the new schedules and cameras. No assertion was removed or weakened.

**Mutation checks (M3C.2):** no perception update after a camera rotation (2 failed); pingpong routes never reverse (2 failed). Both were reverted.

### 2.1.8 M4 suites

| File | Covers (ROADMAP M4 criteria) |
|---|---|
| `test_security_commander.gd` | 1–5: complementary roles on a camera sighting, broadcast fallback when disabled, distant areas stay guarded, spotter counted, discovery response, engaged guards never reassigned, no hidden information (player position, undiscovered takedowns), cordon exits, validator rejections, rollback boundary, determinism |

No existing test was changed. **Mutation checks (M4):** spotter not counted (1 failed); undiscovered takedown visible to the commander (1 failed). Both reverted.

### 2.1.9 M5E suites

| File | Covers |
|---|---|
| `test_capture.gd` (rewritten) | D-45 front-tile capture (see section 2.1 table) |
| `test_hud_and_wheel.gd` | Action wheel: short right click opens it at the screen centre (also from a screen edge), ring and every description fit at 1280 x 720 / 1366 x 768 / 1920 x 1080 at 80-130 % scale, an outside click or right click closes it without acting, Q, Esc and the HUD button; mode selection and sprint length; unavailable gear explained and the wheel kept open. Mouse targeting: right click cancels, a second click confirms, *Confirm* button. Right drag pans without opening the wheel. Contextual takedown by E and by click, adjacent only, not from the side. Capture tiles marked, mouse paths around them, hazardous destinations refused and previewed, deliberate key step still captures. HUD toggle (V, restore button, HUD button) and the compact HUD controls. A full mission played with the mouse alone (main menu, briefing, pause, quiet mode via the wheel, door, terminal, End Turn, results). New default bindings (P, Q, V) remappable; an old save that conflicts falls back. |

Existing tests changed for M5E: toolbar members replaced by the wheel's item data (`test_targeting_ui`, `test_main_scene`), HUD rows instead of bars (`test_map_scaling`, `test_app` fit test), the patrol preview key Q to P (`test_patrol_preview_ui`), free test keys V / P to B / O (`test_key_bindings`), and the How to Play reference test now checks the manual tabs, every card text and tab switching (`test_app`).

**Release checks (M6):** `powershell -File tools/release/package.ps1` builds the ZIP. Export templates cannot run external scripts, so in-runtime checks use a throwaway debug export whose main scene is a temporary check scene (never committed). Then the release executable is started from the extracted ZIP with Godot off `PATH` and its log checked.

**Tools (not in the suite):**
- `tools/evaluate_commander.gd [count]` compares the commander with the broadcast on generated incidents (about 10 s for 100).
- `tools/measure_performance.gd` prints timings for all levels.
- `tools/find_stealth_route.gd` supports greybox/security breadth-first search and research best-first or waypoint search; `@file` arguments avoid shell quoting problems. The research route command is in CLAUDE.md.

Fixtures: `tests/test_case.gd` provides `ROOM`, `room_mission()`, `guard_spec()` and event counting. `tests/stealth_route.gd` holds the reference route; if the level or guard routes change, regenerate it with `"$GODOT_BIN" --headless --path . --script res://tools/find_stealth_route.gd` (about 45 s).

**Mutation checks (M2):** to confirm the suite detects rule breakage, these deliberate code mutations were applied temporarily and reverted:

| Mutation | Result |
|---|---|
| Capture ignores the reaction-opportunity rule | 3 tests failed |
| Quiet movement emits noise radius 1 | 3 tests failed |
| Spotters re-broadcast on every perception tick (continuous tracking) | 1 test failed |
| Report receivers copy the player's position at report time | 0 failed. This is equivalent behavior: at report time the position *is* the sighting tile |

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
| Commander | Complementary roles, no hidden information, validator rejection cases, broadcast fallback, determinism, rollback boundary | M4 |
| Presentation | Animation and audio never change state; events map to effects and sounds; volume buses; restart resynchronises | M5B |

### 2.3 Conventions

- Core logic is tested directly without scenes.
- Test maps are text fixtures (e.g. `#` wall, `.` floor, `P` player, `G` guard, `T` terminal, `X` extraction, `D` door) so scenarios are readable in diffs.
- Every bug fix adds a regression test reproducing the original failure.

---

## 3. Backend tests

None. There is no backend; the security commander is tested in the GDScript suite.

---

## 4. Manual verification

Checklists are kept per milestone and recorded in [PROGRESS.md](PROGRESS.md) with date and build.

- **M1:** launch from the editor (F5) or `"$GODOT_BIN" --path .`, then check:
  1. Window opens at 1280 × 720, is resizable, and the layout scales without clipping.
  2. Title, objective, map, right panel and event log are visible and legible.
  3. Player (P), walls, terminal (TERM) and extraction (LOCK/EXIT) can be told apart without relying on color.
  4. WASD and arrow keys each move one tile per press; holding a key does not repeat; AP display updates.
  5. Bumping a wall shows a `[DENIED]` message and AP is unchanged.
  6. End Turn (button and Space) shows the enemy phase briefly, then AP returns to 3 and the turn counter goes up by one.
  7. Pressing E (or the button) away from the terminal is denied; from an adjacent tile it acquires the files (FILES ACQUIRED, terminal shows OK, extraction shows EXIT).
  8. Entering extraction without the files shows a message and does not win; with the files, the MISSION COMPLETE banner appears and input is locked.
  9. Restart (button and R) restores the initial screen, mid-mission and after victory.
- **M2:** launch as for M1, then check:
  1. M1 checklist items still hold.
  2. Two guards are visible with ID numbers, a facing wedge and a state tag (PAT/INV/PUR/SRCH). The right panel lists each guard's state in text.
  3. Vision cones can be told apart without color: patrol = plain outlined tiles, investigate/search = dots, pursuit = diagonal hatching. Walls block cones, and corners block them too.
  4. Mode keys 1/2/3 and buttons switch Walk/Quiet/Sprint; the MODE line shows cost and noise. Pressing 3 again cycles the sprint length.
  5. Walking right behind a guard (1 tile) makes it investigate. A quiet move in the same place does not. A sprint within 4 path tiles is heard. The event log shows `[COMMS] … heard a noise`.
  6. Stepping into a cone logs `[ALERT] … spotted you`, the cone turns hatched, and the other guard logs a received report and shows a `?` target.
  7. A sprint that crosses into a cone stops on that tile and AP stays spent.
  8. Breaking line of sight puts the guard into SRCH. It walks to the last known tile, looks around 3 times, then returns to PAT.
  9. Standing next to a guard that has just spotted you does not end the game at once. Staying there one more turn gets you captured: CAPTURED banner, red X marker, input locked.
  10. Restart (R/button) after capture resets guards, cones, log and mode.
  11. The undetected reference route can be followed to a win with no `[ALERT]`. Keys, one line per turn, starting in Walk mode:
      `S D D Space` · `D S S Space` · `D D W Space` · `D D D Space` · `W E Space` · `Space` · `2 D Space` (quiet) · `1 S S S Space` · `S S S`
- **M3A:** launch as before, then check:
  1. The M2 checklist still holds; the reference route still wins with no equipment used.
  2. The equipment buttons show name, key, AP cost and charges (Decoy 2/2, Stun 1/1, Takedown no limit).
  3. **F** (or the Decoy button) highlights valid tiles within 4 grid tiles with line of sight. Tab, Shift+Tab, arrows and WASD cycle; clicking a highlighted tile selects it; clicking elsewhere explains why not.
  4. While targeting, WASD/arrows never move the player, End Turn and Terminal are disabled, and Enter only confirms. **Esc** cancels and AP and charges are unchanged.
  5. A decoy costs 1 AP and 1 charge. Guards within 5 path tiles log `heard a noise` and walk to the decoy tile, not to you.
  6. **G** stun on a guard within 2 grid tiles with line of sight: 2 AP, the guard shows a crossed-out grey marker with "KO 2", its cone disappears, and nearby guards (within 2) investigate the spot.
  7. **T** takedown works only from the tile directly behind the guard (M3A rule: patrolling and unaware; widened in M3A.1, see below): 2 AP, silent, "KO 3". From the side or front it is refused with a reason.
  8. Incapacitated guards never move, see or capture, and block your path. The KO count drops by one per enemy phase; after the last phase the guard turns to SRCH without heading toward you.
  9. Pressing equipment keys with no valid target or not enough AP shows a `[DENIED]` reason and spends nothing.
  10. Restart during targeting or after using equipment restores 2/2 decoys, 1/1 stun and all guards.
- **M3A.1:** launch as before, then check:
  1. The HUD shows `AP 4 / 4` at the start of every turn; costs on the buttons are unchanged.
  2. Walk two tiles away from any guard, then press **Z** twice (or the *Undo Move* button): you step back tile by tile and AP returns to 4. The UNDO line counts the undoable moves.
  3. A quiet move undoes back to +2 AP; a sprint undoes as one action back to its start.
  4. Walk right behind a guard (it hears you): the log shows `(Locked in: G… reacted …)`, the button disables, and the UNDO line says why. Earlier moves this turn are locked too.
  5. Step into a vision cone: `Locked in: G… spotted you`; undo is refused with that reason.
  6. Use a decoy, then walk: only the walk after the decoy can be undone, and the decoy charge is not refunded.
  7. Access the terminal: the movement before it cannot be undone.
  8. Undo is disabled while targeting (F), during the enemy phase, and after victory or capture. **Z** alone does nothing.
  9. End the turn, then try Z: nothing to undo. Restart clears the UNDO line.
  10. Walking back by hand still costs AP; only undo refunds.
  11. Takedown (amendment): from the tile directly behind a patrolling, investigating (e.g. after hearing a noise) or searching guard, **T** works: silent, 2 AP, "KO 3". It is refused with a reason against a pursuing guard or from any other tile, and spends nothing. After a takedown, the movement before it cannot be undone.
  12. Tip for finding takedowns: make a noise (or throw a decoy) so a guard investigates, then quietly approach its back.
- **M3B:** the main scene now plays the **security facility**. Launch as before, then check:
  1. The top bar shows `[ - ] ALERT 0 NORMAL`. Doors show OPEN (5,4), LOCKED (9,5) and SHUT (10,5). Cameras C1 (west wall) and C2 (middle wall) show scan-line coverage on row 6.
  2. Walk near a guard so it hears you: the indicator changes to `[ ! ] ALERT 1 SUSPICIOUS`, and the log has a `[SECURITY]` line naming the guard. After the guard finishes investigating and two quiet enemy phases pass, it returns to NORMAL.
  3. Step into camera coverage (e.g. (1,6)): `[CAMERA] CAM1 spotted you`, `[!!!] ALERT 2 CONFIRMED INTRUSION`, the coverage turns red, and guards get `[COMMS] … received CAM1's report` and investigate that tile without chasing you afterwards. Standing still does not repeat the report.
  4. Next to a door, **E** (or the Interact button) opens or closes it for 1 AP (`[DOOR]` message, noise radius 2). Esc cancels for free. Q next to the locked door, or with no door adjacent, is refused with a reason. You cannot close a door with a guard in it.
  5. Closed doors block your movement, guard vision, camera vision and noise; opening one updates cones immediately.
  6. Guards path through closed doors: they spend one move opening and the next entering, and leave the door open. They never pass the locked door.
  7. Stun or take down a guard within another guard's or a camera's view: `[ALERT] … found G… incapacitated`, CONFIRMED INTRUSION, and other patrolling guards investigate the downed guard's tile, not you. Only once per incapacitation.
  8. At CONFIRMED INTRUSION, searching guards look around 5 times instead of 3.
  9. Door use, camera sightings and alert-causing moves cannot be undone; the UNDO line says why. Safe moves afterwards still can.
  10. Restart restores doors, cameras, alert level and guards.
  11. The undetected reference route wins with the alert never reaching 2. Keys, one group per turn: `S D D D Space` · `S S D D Space` · `W D D D Space` · `2 W Space` · `E Space` · `Space` · `2 D Space` · `1 S S E S Space` (door: Q then Enter) · `S S S`.
- **M3:** equipment targeting previews; event log text; alert indicator includes text/icon.
- **M4:** see the M4 checklist below.
- **M5:** accessibility pass (grayscale screenshot review), audio levels, full playtests.
- **M6:** exported build on a clean Windows machine; export content inspection.
- **M3C.1:** the main scene now plays the **research facility** (24 × 18). Launch as before, then check:
  1. At the default 1280 × 720 window the whole facility is visible beside an unchanged HUD; nothing is clipped or overlapping.
  2. Resize the window larger, smaller and to odd shapes: the map rescales and stays centred and aligned, and the HUD stays intact.
  3. Guards (1–6) with state tags, cameras C1–C5 with scan-line coverage, doors (OPEN / SHUT / LOCKED), TERM and LOCK/EXIT are all legible.
  4. After resizing, F (decoy) highlights targets and clicking a highlighted tile selects exactly that tile.
  5. Explore the nine areas: the locked Security Office door, the two lab entrances, the Atrium "camera curtain" (centre column), the watched Loading Dock door and Vehicle Bay gap, and the Maintenance ring.
  6. Ending turns with six guards feels instant; no stutter when targeting or redrawing.
  7. Undo, restart, doors, cameras, alert and discovery behave as in M3B.
  8. Try to complete the mission undetected without equipment (the automated reference route proves it is possible: in through Storage → Atrium west → Server Room → lab; out through the Break Room top row → Atrium east → Maintenance gap → Maintenance door → Vehicle Bay). Record whether it now feels appropriately challenging.
- **M3C.2:** launch the main scene, then check:
  1. Cameras C2, C3 and C5 are tagged ROT, show a hollow next-facing wedge and dashed next coverage; after End Turn they turn as shown. C1 and C4 never move.
  2. Stand where a rotating camera will look next and end the turn: the sighting happens at once ([CAMERA], alert Confirmed). Walking into current coverage is still detected immediately.
  3. Press P: each patrolling guard shows numbered next moves, look ticks and its next waypoint (`W<id>`, WAIT/LOOK tags). End several turns: guards follow the preview. Make a guard investigate: it shows OFF ROUTE. P works while targeting.
  4. Watch the stops: waits, look-arounds, and the back-and-forth routes of G2 and G4.
  5. Reach the Security Office through Storage (door (2,6)), stand orthogonally next to the INTEL cabinet and press I: 2 AP, `[INTEL]`, HUD `COLLECTED`, cabinet `OK`. Diagonal or repeated attempts are refused for free; earlier moves can no longer be undone.
  6. Win with and without the intel: the banner and the `[RESULT]` line state the intel status. Restart clears it.
  7. The HUD fits at 1280 × 720; text and buttons are readable; turns stay instant.
- **M5E (capture revision, D-45):** in the research facility:
  1. Step onto the tile directly in front of a guard: you are captured at once, also in the same turn the guard spotted you.
  2. Stand beside or behind a guard for several turns: no capture unless it turns to face you, which does capture.
  3. Take a guard down from behind; stun one, stand in front of it, and wait for it to get up: captured on recovery.
  4. Let a guard chase you: it captures as soon as it reaches you and faces you, with no extra turn.
  5. Sprinting through a guard's front tile stops there with a capture. The capture sound, shake and results screen still appear.
  6. Judge the difficulty: does detection still leave a fair chance to escape? (Input for D-30.)
- **M5E (HUD, wheel and mouse play):** in a standalone window at 1280 x 720 and at your desktop resolution:
  1. The HUD stays in the corners; the map is unobstructed at the fitted zoom. AP, alert and End Turn are always visible; Objectives, the ticker and Comms expand and collapse; V (and the HUD buttons) hide and restore it; while hidden, the AP counter (top left) and the wheel and restore buttons (bottom right) stay and work.
  2. The action wheel: Q, the wheel buttons and a short right click open it at the centre of the screen, also when you right-click near an edge, and no description is clipped; hovering a segment highlights it at once, and the map underneath shows no hover, tooltip or path while it is open; icons, costs, charges and greyed-out gear with reasons read clearly; a click outside closes it without moving; selecting closes it. Right and middle drag still pan without opening it.
  3. Targeting: right click cancels; clicking a target twice (or *Confirm*) uses it.
  4. Standing behind an unaware guard: the command row offers *Take down*; E or a click on the guard does it. A click on a distant guard explains instead of walking there.
  5. Red capture tiles in front of active guards are visible but not distracting; hovering one (or a route through one) shows a red X, and clicking does not move you. A key step onto one still captures.
  6. Play a whole mission without touching the keyboard (menus, briefing, movement, doors, terminal, gear, undo, patrol preview, End Turn, pause).
  7. Briefing and How to Play: readable hierarchy; tabs by click and Left / Right; the Controls tab scrolls and shows your current keys.
- **M5D:** launch the game in its own window, not the editor's embedded Game view (that view cannot change display modes): turn off Embed Game on Next Play in the Game tab before F5, or run `--path .`. Then check:
  1. It opens fullscreen at the main menu; keyboard (arrows / Tab, Enter, Esc) and mouse both navigate; menu music plays.
  2. Start Mission shows the briefing; Begin Infiltration fades into the mission; Back returns.
  3. Settings: Fullscreen and Borderless cover the screen at the desktop resolution (the size next to Mode shows it), Windowed uses the chosen window size; the map art stays crisp and evenly pixelled and clicks land on the hovered tile at every size; VSync toggles; interface scale changes the HUD size and the HUD still fits; the three volume sliders act independently; everything persists after quitting and relaunching; Restore Defaults works.
  4. Esc (or Menu) pauses: guards and animation freeze, music continues; Resume, Settings, Restart Mission (asks first) and Return to Main Menu (asks first) work; nothing reacts to game keys while paused.
  5. R mid-mission asks for confirmation (Enter confirms, Esc cancels); after the mission ends it restarts at once.
  6. Extraction and capture each show their results screen after the animation; Retry and Main Menu work.
  7. Mouse movement: hover shows the path (solid within this turn's AP); clicks move in walk, quiet and sprint (straight line) modes; clicking past the AP stops with an explanation; a sighting on the way stops the movement; clicking a closed door, the terminal or the intel next to you uses it; targeting clicks still select targets.
  8. Settings > Controls: rebind a few actions (for example Interact to K, Undo to U). The HUD buttons, the Help panel (H) and How to Play show the new keys and the game responds to them. A key in use (W for Interact) is refused with a message, Esc cancels a capture, the bindings survive a relaunch, and Reset to Defaults restores them. Z undoes by default.
  9. How to Play: headed sections, key caps, scrolls with the wheel and Up / Down / Page keys, fits at every interface scale, and lists the same controls as the in-game Help panel; Credits show the Godot licence; Exit quits.
- **M5C:** launch the main scene with speakers or headphones, then check:
  1. Music and facility hum start at once and loop without clicks or gaps; nothing is harsh or tiring after a few minutes.
  2. Walk, quiet move and sprint have distinct footsteps that match the animation.
  3. Doors, terminal and intel collection each have their sound; decoy (throw, then lure), stun, takedown and the body fall are clear.
  4. Get seen: detection sting; Suspicious beeps and the tension layer fading in; Confirmed siren; when the alert decays, the all-clear and calmer music.
  5. Capture: heavy hit and the music stops; extraction: rising chime.
  6. Mode changes, panels, targeting, refused actions, end turn, new turn, undo and restart give short, quiet feedback.
  7. Guard door openings far away are quiet or silent; nearby ones are audible.
  8. Balance: effects sit above the music without startling; the volume API (Music / Ambience / SFX) is covered by tests, the menu comes in M5D.
- **Interaction and movement revision (after the M5B playtest):**
  1. Next to a door, the terminal or the intel locker, the action bar shows the action and AP cost; E performs it; facing an object picks it first; a locked door explains why it cannot be opened.
  2. Q toggles the patrol preview; Space ends the turn; Enter only confirms targets.
  3. Walk, creep and sprint over stunned or knocked-out guards at normal cost; active guards still block.
  4. Stand on a downed guard until it recovers: it gets up on a neighbouring tile facing away, without catching you on the spot; in a dead end with no free tile it stays down.
- **M5B:** launch the main scene, then check:
  1. Walking, quiet movement (crouched, slower) and sprinting (fast, afterimages) glide between tiles in the facing direction; rapid key presses are all applied and the visuals keep up.
  2. Guards walk their routes, turn (half-turns through a side), fall when stunned or taken down and get up on recovery.
  3. Decoy: arc and noise rings at the target; stun: bolt and flicker; takedown: lunge and impact.
  4. Doors slide open and closed; terminal and intel show "+ FILES" / "+ INTEL".
  5. Detection shows a "!" pop and red ring; a rising alert pulses the screen edge and flashes the indicator; capture shakes; extraction lifts the operative out in a beam.
  6. Restart and undo never leave stale animation; turns stay quick.
- **M5A (revised prototype):** launch the main scene, then check:
  1. At 1280 x 720 the map fills the screen between a slim top bar and the action bar; nothing overlaps at the fitted view.
  2. Characters and cameras are recognisable without labels; guards show `?`, `!` or `Z` and a ring only when not patrolling.
  3. Hover tiles: tooltips name the area, guards (id, state, facing), cameras, doors, objectives and watchers.
  4. Wheel / + / - zoom around the cursor; right or middle drag pans; 0 fits; clicking targets stays exact when zoomed.
  5. L opens and closes the comms panel; H / F1 the controls; targeting opens the controls with restrictions.
  6. In the Server Room: wall thickness and faces, racks, doors, lighting and shadows read as depth; tactical overlays remain clear.
  7. Rollout: every area has a distinct look (floor, wall decor, furniture, light); terminal, intelligence locker and extraction pad read as objectives and change when used; guards are easy to pick out.
  8. Space ends the turn; Enter does nothing outside targeting and confirms a target while targeting.
- **M4:** launch the main scene, then check:
  1. Get seen by a camera (e.g. Storage or the Loading Dock): only about two guards head for the reported tile (`?`), one or two move to nearby exits (`HOLD`), and the others keep patrolling. The log shows who was dispatched.
  2. Get spotted by a guard: it pursues; one more guard investigates; capture works as before.
  3. Escape the area: guards holding exits can spot you; the responders search, then return to patrol.
  4. A takedown that is discovered brings one investigator, not the whole facility.
  5. The responses feel fair and readable; nothing stalls; undo and restart behave as before.

---

## 5. Quality gates

| Gate | Requirement |
|---|---|
| Every change | Relevant tests pass headless |
| Milestone completion | Full suite passes; milestone manual checklist done; PROGRESS/CHANGELOG updated |
| Release | Full suite + manual regression on exported build + export content check |
