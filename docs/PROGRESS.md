# Blacksite: Tactical Heist — Progress

Last updated: 2026-11-25

## Current milestone

**M3A.1 — Four-AP budget and movement rollback: complete.** Automated tests pass; manual gameplay verification performed (positive feedback) and M3A.1 approved by the project owner (2026-11-25).
Previous: M3A complete (`61c7313`). Next: **M3B** (cameras, doors, alert levels, security events), blocked on D-08, D-09, D-10 and the discovery part of D-11.

### M3A.1 verification (2026-11-25)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`, now including leak detection) | Automated | **133 passed, 0 failed** (103 earlier tests, 26 of them adapted to the 4 AP default and 1 replaced by the takedown amendment, + 30 new), no script errors, no leaks, exit 0 |
| Mutation checks | Automated | 6 of 6 caught (4 rollback, 2 takedown amendment; see TESTING.md §2.1.4) |
| Leak check self-test (deliberate reference cycle) | Automated | Wrapper failed the run, exit 1 |
| Windowed launch; screenshots of undo available and locked by equipment | Semi-automated | AP 4/4, Undo Move button, UNDO status line and log render correctly; panel fits at 1280 × 720 |
| Interactive play (TESTING.md §4, M3A.1 checklist) | Manual | **Passed**: positive feedback from the project owner |

### M3A.1 design notes

**M3A.1 review (2026-11-25):** approved the four-AP budget (D-33), the restricted movement rollback (D-34), the revised takedown eligibility (D-06), and the six additional implementation decisions listed in the completion report (items 1–5 and 8 below). Quiet movement stays at 2 AP pending M3C balancing (D-27).

1. **Eligibility from authoritative snapshots:** the guards' full state and knowledge, the information sequence counter, mission flags/phase and inventory, compared before and after each movement. Any difference locks the movement. This is deliberately conservative: hearing the same noise twice also locks.
2. The irreversible movement itself is committed (not undoable) along with everything before it.
3. Undo restores position and AP only and writes no simulation event; the HUD logs it. It re-validates the phase, AP bounds and tile occupancy before applying.
4. Stepping onto extraction without the files is reversible; with the files it completes the mission and is not.
5. Only **Ctrl+Z** undoes; plain Z does nothing. The Undo Move button sits beside Restart.
6. **Defect found and fixed during M3A.1:** the first rollback version created a reference cycle (Mission → history → probe lambdas → Mission) that leaked every Mission object. Probes are now built statically and capture only `MissionState`, and the test wrapper fails on leaks.
7. The reference stealth route (found at 3 AP) remains valid at 4 AP because its turn boundaries are explicit. A shorter 4 AP route may exist; the route tool was not re-run.
8. **Takedown amendment (D-06 revised):** eligibility = rear tile + player outside the guard's vision cone right now + guard in Patrol, Investigate or Search. The vision check calls the same `Perception.can_see` used for detection rather than the cached `sees_player` flag, so a stale flag can neither block nor allow a takedown. With the default 90° cone the rear tile is always outside it; the check matters for configured wider cones.

### Movement rollback limitations

- Only movement can be undone. Equipment, terminal and end turn never can, by design.
- No redo.
- Future hidden-information systems must register an irreversibility probe or commit explicitly (GDD §5.4, ARCHITECTURE §6.1). This is the documented information-revelation restriction.

### M3A closure

**M3A — Tactical equipment and player abilities: complete** (committed `61c7313`). Automated tests passed (103); manual gameplay verification performed and M3A approved by the project owner (2026-11-25).

### M3A verification (2026-11-25)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`) | Automated | **103 passed, 0 failed** (72 M2-era tests unmodified + 31 new), no script errors, exit 0 |
| Mutation checks (rule deliberately broken, then restored) | Automated | 4 of 4 caught: recovery before activations; takedown ignoring awareness; decoy without line of sight; incapacitated guards receiving noise/reports |
| Windowed launch; scripted screenshots of targeting mode and an incapacitated guard | Semi-automated | Target highlights, selection brackets, equipment buttons, KO marker and log render correctly. A clipped controls panel was found and fixed |
| Interactive play (TESTING.md §4, M3A checklist) | Manual | **Passed**, as reported by the project owner; playtest feedback recorded below |

### M3A design notes: implementation interpretations

Where the approved decisions were silent, these choices were made and recorded in GDD §7. **All seven numbered decisions in the M3A completion report were approved (2026-11-25)**; they correspond to items 1–7 below, and item 8 describes the targeting UI conventions listed in that report.
1. "Valid floor tile" for a decoy = any walkable tile (floor or extraction) other than the player's tile and without a guard.
2. Decoy and stun line of sight use the guard vision line rule (§6.3) traced from the player's tile; the player has no facing or cone.
3. Validation order is phase → charges → AP → target, so an unavailable item reports that reason before any target problem.
4. Incapacitation timers advance at the end of the enemy phase, after all activations. A recovering guard re-evaluates perception at once; a sighting then is a new detection, so capture still waits for a player turn.
5. A stunned guard is incapacitated before the stun noise is emitted, so it does not hear its own stun. Other guards investigate the target tile (discovery is M3B).
6. Incapacitated guards keep their (frozen) knowledge; on recovery it is replaced by a search of their own tile.
7. Takedown "not currently aware" = the guard is in Patrol and does not see the player at that moment.
8. Targeting UI: equipment keys F / G / T; targets ordered nearest first; arrows and WASD also cycle; pressing the active equipment button again cancels; another equipment key switches item; Restart is allowed during targeting and exits it.

### M3A playtest feedback (project owner, 2026-11-25)

| Observation | Follow-up |
|---|---|
| Equipment, inventory consumption, targeting restrictions and incapacitation work correctly. | None |
| Takedown opportunities were difficult to find during manual play. | M3A.1 amendment: D-06 widened to Patrol/Investigate/Search guards; M3C level design may add more opportunities |
| 3 AP per turn feels restrictive. | M3A.1: default raised to 4 AP (D-33) |
| Players need to reconsider safe movement before ending the turn. | M3A.1: restricted movement rollback (D-34) |
| Quiet movement needs further evaluation. | D-27 stays open (M3C); cost unchanged at 2 AP |

### M2 closure clarifications (approved 2026-11-25)

- Guards stop their current movement allowance when their state changes.
- Guards abandon unreachable targets after three unsuccessful activations.

### M2 verification (2026-11-25)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`) | Automated | **72 passed, 0 failed** (31 M1 tests unmodified + 41 new), no script errors, exit 0 |
| Mutation checks (rule deliberately broken, then restored) | Automated | 3 of 4 mutations caught. The 4th is behavior-equivalent (see TESTING.md §2.1.2) |
| Undetected route search (`tools/find_stealth_route.gd`) | Automated | Route found: 29 commands, 9 turns |
| Windowed launch, Compatibility renderer; scripted screenshots of start, mid-mission and pursuit states | Semi-automated | HUD, guard markers, state tags, patrol/search/pursuit cone patterns and event log render correctly. Screenshots revealed a pursuit-pathing problem that was then fixed (see Design notes) |
| Interactive play (TESTING.md §4, M2 checklist) | Manual | **Passed**, as reported by the project owner; playtest feedback recorded below |

### M1 verification (2026-11-25)

| Check | Type | Result |
|---|---|---|
| Headless suite | Automated | 31 passed, 0 failed |
| Runner self-check (deliberate assertion failure + runtime error) | Automated | Both reported as FAIL, exit 1 |
| Windowed launch | Semi-automated | Frame inspected; correct |
| Interactive play (TESTING.md §4, M1) | Manual | **Passed**, as reported by the project owner |

Acceptance criteria mapping is in [ROADMAP.md](ROADMAP.md) and [TESTING.md](TESTING.md).

---

## Verified environment (2026-11-25)

| Check | Result | Method |
|---|---|---|
| Godot executable | Official 4.7.2 win64 console build in a user folder (machine-specific path deliberately not recorded). **Not on PATH**; referenced via `GODOT_BIN`. | File search |
| Engine version | `4.7.2.stable.official.ed1daf0bf` | `--version` |
| Project features | `config/features = ("4.7", "GL Compatibility")` | `project.godot` |
| Renderer | `gl_compatibility` (desktop and mobile); OpenGL 3.3 at runtime | `project.godot`, runtime log |
| Headless script execution | Works, exit 0 | test suite |
| Main scene | `res://scenes/main.tscn` launches | test suite, windowed run |
| Git | 2.56.0.windows.4; global `user.name` and `user.email` set | `git --version`, `git config` |
| Git repository | `blacksite/`, branch `main`, tracking `origin/main` (private GitHub repo `MrCougar/blacksite-tactical-heist`). Commits: `8434ce6` M0, `52ed6b0` M1. History rewritten twice, both before M2: the M0 commit was amended (`2613962` → `6c7d9ab`) to remove a machine-specific path, then M0 and M1 were re-created without co-author attribution trailers (`6c7d9ab` → `8434ce6`, `e77dbf6` → `52ed6b0`; identical trees and authorship) and pushed with `--force-with-lease`. Temporary recovery branch `backup/pre-attribution-rewrite` deleted after verification. No reflog expiry or gc. | `git log`, `git ls-remote` |
| Python | 3.14.6, `venv` available; Flask and Gemini SDK **not installed** (expected until M4) | `pip show`, import probe |

### Project configuration notes

- M1 changes to `project.godot`: `config/name = "Blacksite: Tactical Heist"` (D-20), `run/main_scene`, and window size 1280 × 720, resizable (D-19). M2 made no project-setting changes.
- Godot 4.4+ creates `*.uid` files beside scripts when the editor opens the project; headless runs do not. The M1 UID files are committed. The **new M2 scripts have no `.uid` files yet**; they will appear after the editor next opens the project and should be committed with M2.
- `rendering_device/driver.windows = "d3d12"` and `3d/physics_engine = "Jolt Physics"` are generated defaults with no effect on this 2D Compatibility project.

---

## Design notes: M2 implementation interpretations

These details were not fixed by the approved decisions. Each was resolved conservatively and recorded in the GDD. **M2 review (2026-11-25):** the eight decisions listed in the M2 completion report were approved; they correspond to items 1, 2, 4, 6, 7, 8, 9, 11 and 12 below (the report merged items 1 and 2). Item 3 is D-25 (retained provisionally). Items 5 (stop moving on state change) and 10 (bounded fallbacks) are implemented as described but were not listed separately in the report; flag them if they need review.

1. **Investigate also uses the 3-activation look-around** on arrival, like Search, before returning to patrol (GDD §6.2).
2. **Look-around** rotates the guard 90° clockwise once per activation, with no movement.
3. **New detection** means the guard did not see the player at its previous perception check, so reacquiring sight after a loss is a new detection and grants a new reaction opportunity before capture (D-25).
4. **Reports** are broadcast only on a new detection. Continuous observation updates only the spotter (GDD §6.7).
5. A guard **stops moving for the rest of its activation** when its state changes.
6. **Physical collision:** a guard whose planned step is the player's (unknown) tile turns to face it instead of moving. Planning never routes around the hidden player (GDD §6.4).
7. **Pathfinding tie-break:** among equal shortest paths, prefer the step pointing most directly at the goal. This was added after screenshots showed a pursuing guard stepping sideways, losing sight of a stationary player, and dropping into Search (GDD §6.4; regression test added).
8. The **terminal** blocks movement and noise propagation but **not** vision.
9. Guards that currently see the player **ignore noise**.
10. **Bounded fallbacks:** 3 activations without progress make an Investigate/Search guard abandon its destination; a patrolling guard instead skips to its next waypoint. A destination occupied by another guard counts as reached once adjacent.
11. **Sprint distance UI:** pressing 3 while in Sprint mode cycles 3 → 2 → 1. Direction keys then sprint exactly that distance.
12. Win is evaluated after every step. Reaching extraction with the files wins even if a guard spots the player on that same step, because capture only happens at guard activation.

No approved decision was changed. The greybox layout is unchanged; only guards were added (GDD §3.1).

---

## Pending work

- [x] Manual M2 play-through (TESTING.md §4, M2 checklist): passed.
- [x] M2 commit `feat: implement M2 traditional enemy AI` (with editor-generated `.uid` files), pushed to `origin/main` (approved 2026-11-25).
- [x] Private GitHub repo `blacksite-tactical-heist` created and M0 + M1 pushed (approved 2026-11-25). Future pushes still require approval.
- [ ] Set `GODOT_BIN` persistently on each development machine (README).
- [x] D-25 retained provisionally; D-26 approved.
- [x] Manual M3A play-through passed; M3A committed `61c7313` and pushed.
- [x] Manual M3A.1 play-through passed; M3A.1 committed and pushed (`feat: implement M3A.1 four-AP budget and movement rollback`).
- [ ] Resolve M3B-blocking decisions: D-08, D-09, D-10, D-11 (discovery). Then M3C: D-27 – D-30.

### M2 playtest feedback (project owner, 2026-11-25)

| Observation | Follow-up |
|---|---|
| Difficulty feels slightly too easy. | M3C difficulty adjustment (D-30); reassess after equipment and security systems exist. |
| Quiet movement at 2 AP per tile may need rebalancing. | D-27 (M3C). Until then the cost stays 2 AP. |
| Guard behavior is generally fair, but patrol prediction could be improved. | D-29 (M3C): readability aids for patrol routes. |
| The current 12 × 10 map feels too small. | M3C: new 20 × 16 map (D-28); the greybox stays as a test fixture. |
| The HUD has enough information but needs substantial visual polish. | M5 visual/interface pass. |
| Gameplay depth to be reassessed after tactical equipment and security systems. | Review at the end of M3B and again in M3C. |

Potential exploit (D-25): repeatedly breaking line of sight grants a new reaction turn each time and can delay capture indefinitely. Retained provisionally; must be addressed or accepted in balancing (M3C/M5).

### Known issues and limitations (M3A)

- Guards that investigate a stun noise walk to the stunned guard's tile area and react to nothing there: discovery of incapacitated guards is M3B.
- The on-map "KO n" tag uses a small 9 px font (the guard list shows the state in full); final legibility belongs to M5.
- `valid_targets()` validates every map tile on each HUD refresh while targeting; fine at 12 × 10, to be re-checked on the 20 × 16 map (M3C).

### Known issues and limitations (carried forward from M2)

- The `?` destination marker is drawn under the player when a guard's destination is the player's current tile. (M5 HUD polish)
- The event log shows only the latest 6 lines; there is no scrollback. (M5 HUD polish)
- After a search, a guard walks back to the patrol waypoint it was heading to, which can be a long walk. This is deterministic but may look indirect.
- `tools/find_stealth_route.gd` takes about 45 s. It is a developer tool and is not part of the test suite.
- The capture helper used by `test_main_scene.gd` lives in `test_stealth_and_replay.gd` and is reused by instantiating that test script.

---

## Unresolved decisions

Proposed defaults are suggestions only; nothing is implemented until a decision is recorded here and reflected in the GDD.

| ID | Decision | Proposed default | Needed by |
|---|---|---|---|
| ~~D-01~~ | **Resolved (M1):** unused AP does not carry over between turns. | — | — |
| ~~D-02~~ | **Resolved (M2):** shortest traversable distance, walls obstruct; radii walk 1, quiet 0, sprint 4, terminal 1; noise per completed step; hearing reveals location only. Equipment/door/decoy noise: M3. | — | — |
| ~~D-03~~ | **Resolved (M2):** hearing → investigate; sight → pursue immediately; lost sight → search last known position; reacquire → pursue; 3-activation search budget; bounded fallback for unreachable destinations; detection after every player step and guard step/rotation; sprint stops on new detection without refund. | — | — |
| ~~D-04~~ | **Resolved (M2):** range 5 (Euclidean), FOV 90° with boundaries included, symmetric tile-centre occlusion, solid corners block, the same calculation for detection and overlay. | — | — |
| ~~D-05~~ | **Resolved (M2):** capture requires a pursuing guard, orthogonal adjacency at activation start, visibility, and a player phase since the newest detection; moving adjacent never captures immediately; capture ends and locks the mission. | — | — |
| ~~D-06~~ | **Resolved (M3A), revised (M3A.1):** takedown 2 AP, 3 enemy phases, unlimited, silent; orthogonal rear adjacency (tile opposite facing) with the player outside the guard's current vision cone; eligible against Patrol, Investigate and Search guards (earlier awareness or suspicion does not matter); Pursue and Incapacitated guards ineligible; invalid attempts cost nothing; irreversible for movement rollback. *(M3A version: only unaware patrolling guards.)* | — | — |
| ~~D-07~~ | **Resolved (M3A):** decoy 2 charges, 1 AP, Manhattan 4, line of sight to a valid unoccupied floor tile, noise radius 5 at the target; stun 1 charge, 2 AP, Manhattan 2, line of sight, any active guard state, 2 enemy phases, noise radius 2 at the target; equipment noise is never a sighting. | — | — |
| D-08 | Alert level triggers, thresholds, decay, per-level effects | — (needs design) | M3B |
| D-09 | Cameras: fixed vs sweeping, range/FOV, disable-able? | Fixed or scripted sweep, guard vision rules, not disable-able | M3B |
| D-10 | Doors: do guards open/close doors? Locked-door rules; can the player unlock? | Guards open and pass; locked doors only via level setup or validated directive; player cannot unlock | M3B |
| D-11 | **Recovery part resolved (M3A):** Incapacitated state; no movement, detection, investigation, reports or capture; still occupies its tile; cannot be re-incapacitated; remaining duration shown; durations count complete enemy phases with no extra action in the final phase; recovers into Search without hidden information. **Open (M3B):** discovery by guards/cameras and alert changes. | Discovery when an active guard or camera sees the incapacitated guard | M3B |
| D-12 | Loss conditions beyond capture; mission scoring/rating | Capture only; no score | M5 |
| D-13 | Replayability mechanism within a single mission | Seeded variants of patrol routes/camera timing, deterministic per seed | M5 (map data may need it earlier) |
| ~~D-14~~ | **Resolved (M2):** sequential activation in stable ID order; patrol 1, investigate 1, pursue up to 2, search up to 2 tiles; no overlapping actors; deterministic blocked-path handling with bounded retries. | — | — |
| D-15 | Commander cadence and timing; directive parameter schema; reinforcement source (reassign vs spawn) | Request on alert change or ≥N new events, min interval 3 turns; reassign existing guards only | M4 |
| D-16 | Backend deployment for release (local Flask process vs hosted service) and key custody | Release ships offline-only; backend optional for developers/advanced users | M4 |
| D-17 | Gemini model and SDK version | Choose at M4 start from current models; structured JSON output | M4 |
| ~~D-18~~ | **Resolved (M1):** lightweight, dependency-free Godot headless runner. | — | — |
| ~~D-19~~ | **Resolved (M1):** 12 × 10 map, 48 px tiles, resizable 1280 × 720 baseline window. | — | — |
| ~~D-20~~ | **Resolved (M1):** display name "Blacksite: Tactical Heist"; `blacksite/` is the repository root; GitHub repo `blacksite-tactical-heist`, private (created 2026-11-25). | — | — |
| ~~D-21~~ | **Resolved (M2):** noise is local; confirmed sightings broadcast location and turn to active guards; a report is not detection and receivers investigate; no hidden coordinates in planning; older reports never overwrite newer. Cameras: M3. | — | — |
| ~~D-22~~ | **Resolved (M1):** orthogonal adjacency, explicit initiation, 2 AP, single action, acquired once. Terminal tile is impassable. | — | — |
| ~~D-23~~ | **Resolved (M2):** walk 1 AP/1 tile; quiet 2 AP/1 tile; sprint 2 AP for up to 3 tiles in one direction; validated before charging; per-step collision, noise and detection; explicit mode controls. | — | — |
| ~~D-24~~ | **Resolved (M1 review):** keyboard movement and HUD controls are sufficient for M1; mouse-based movement is deferred to M5. | — | — |
| D-25 | **Provisionally retained (M2 review):** reacquiring sight grants a fresh reaction turn before capture. Recorded as a potential exploit (repeated line-of-sight breaking delays capture) requiring balancing. | Final decision in balancing | M3C / M5 |
| ~~D-26~~ | **Resolved (M2 review):** Investigate uses the same 3-activation look-around budget as Search. | — | — |
| D-27 | Quiet movement cost (currently 2 AP/tile; playtest: may need rebalancing; kept at 2 AP in the M3A.1 review pending M3C balancing) | Evaluate 1 AP + reduced radius vs. 2 AP; decide with M3C data | M3C |
| D-28 | Presentation of the 20 × 16 map: at 48 px tiles the map is 960 × 768 and exceeds the 720 px baseline. Smaller tiles, scaling, or a scrolling camera? | Fit to the available map area by scaling the tile size (about 36 px) — no scrolling | M3C |
| D-29 | Patrol predictability aids (playtest feedback) | Show the selected guard's route and next waypoint on hover/toggle | M3C (could slip to M5) |
| D-30 | Measurable difficulty targets for preliminary balancing | Minimum undetected-route length in turns, number of distinct undetected routes, and capture rate in scripted playtests; values agreed before M3C | M3C |
| ~~D-31~~ | **Resolved (M3A):** dedicated targeting mode; HUD buttons and keyboard shortcuts; valid targets highlighted; keyboard cycling and mouse selection; Enter confirms, Esc cancels at no cost; movement and turn end blocked while targeting; costs, inventory and restrictions shown. Mouse movement still deferred to M5. | — | — |
| ~~D-32~~ | **Resolved (M3A):** decoy radius 5 and stun radius 2, both emitted at the target tile; takedown radius 0. All configurable. | — | — |
| ~~D-33~~ | **Resolved (M3A.1):** default AP per turn raised from 3 to 4 (configurable); every individual action cost, guard movement, detection range, inventory and duration unchanged. | — | — |
| ~~D-34~~ | **Resolved (M3A.1):** turn-local undo of safe walk/quiet/sprint movements in reverse order; irreversible boundaries (sighting, guard knowledge or noise response, security communications, information reveal, equipment, objective, mission end, end turn) commit and clear history; a sprint is committed whole; Ctrl+Z and HUD button; unavailable while targeting, in the enemy phase and after the mission ends. | — | — |

### Approved in M1 review (2026-11-25)

| Decision | Recorded in |
|---|---|
| Terminal tiles are impassable. | GDD §3, §5.2 |
| Entering extraction before acquiring the objective is permitted but does not trigger victory. | GDD §2 |
| Turns end explicitly, never automatically. | GDD §4 |
| Keyboard movement and HUD controls are sufficient for M1; mouse-based movement deferred to M5 (D-24). | GDD §5.1, ROADMAP M5 |
| Quiet movement and sprint deferred until M2's noise system (D-23). | GDD §5.1 |

---

## Milestone history

| Milestone | Status | Date |
|---|---|---|
| M0 | Complete; committed `8434ce6` (`chore: initialize Blacksite project and design documentation`) | 2026-11-25 |
| M1 | Complete; manual verification passed; committed `52ed6b0` (`feat: implement M1 core gameplay greybox`) | 2026-11-25 |
| M2 | Complete; 72/72 automated tests; manual verification passed; committed `d5ba7f9` and pushed (`feat: implement M2 traditional enemy AI`) | 2026-11-25 |
| M3A | Complete; 103/103 automated tests; manual verification passed; committed `61c7313` and pushed (`feat: implement M3A tactical equipment and abilities`) | 2026-11-25 |
| M3A.1 | Complete (incl. takedown amendment); 133/133 automated tests; manual verification passed; committed and pushed (`feat: implement M3A.1 four-AP budget and movement rollback`) | 2026-11-25 |
