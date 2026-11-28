# Changelog

All notable changes to this project are documented here. Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added — M6 release preparation
- Release candidate v1.0.0 (Windows x64) built and manually verified; not yet published.
- Windows export preset (single executable, data embedded; tests, tools and docs excluded), version 1.0.0.
- Release tools: `tools/release/package.ps1` builds the distributable ZIP; `tools/release/write_notices.gd` writes the third-party notices from the engine; draft player readme.

### Changed — Final visual polish
- Review: the redrawn vehicle was approved after visual review.
- The Vehicle Bay security van is redrawn as a recognisable van: cargo roof with rack and comms unit, light bar, sloped windshield with crew, hood, lit front with headlights and grille, wheels and mirrors, with shading and texture. Same footprint and placement.

### Added — M5E gameplay and UX refinements
- M5E review: approved after manual playtesting, including the radial wheel corrections. Guard speeds, quiet movement cost, patrol preview and equipment balance retained.
- A minimal gameplay HUD replaces the top and bottom bars. AP, mode, alert and End Turn are always visible; compact buttons cover undo, patrol preview, the action wheel and the pause menu.
- Objectives, security comms and controls are expandable panels, and V (remappable) hides or restores the HUD.
- Radial action wheel (Q, short right click or the HUD button) with the movement modes and gear: icons, AP costs, charges and availability. Right drag still pans; during targeting, a right click cancels.
- Playtest fix: the wheel always opens at the centre of the screen, so its descriptions never clip at screen edges.
- Playtest fix: the wheel now covers the screen when it opens. It used to stay 0 x 0, so it got no hover or clicks and the map reacted underneath. The map ignores the mouse while the wheel is open.
- Hidden HUD keeps a minimal HUD: the AP counter top left, and the wheel button next to the restore button bottom right.
- Patrol preview moved to P.
- Contextual takedowns: E or a click on an eligible adjacent guard.
- Capture warning: the tile in front of each active guard is marked red, and mouse paths never cross one; hazardous destinations are refused and shown in red.
- Mouse-only play: targeting confirms with a second click or Confirm, and every HUD function is a button.
- Redesigned mission briefing with objective cards, security-intelligence cards and loadout tiles.
- How to Play is now a tabbed field manual (Movement, Stealth, Gear, Controls) with illustrated cards drawn from the game's sprites.

### Changed — M5E capture revision (D-45, approved after playtest)
- Capture: an active guard in any state captures the player immediately when the player stands on the tile directly in front of it.
  - The check runs after every player step and action, guard step or turn, recovery and camera rotation.
  - There is no reaction turn: the grace period is removed.
  - Side, rear and diagonal contact never capture, so stealth approaches and takedowns from behind are unchanged.
  - The old pursue-only rule (D-05) is replaced, and the line-of-sight delay (D-25) is resolved.
- A capture stops the enemy phase at once, and a sprint ends on the capturing tile.
- How to Play explains the front-tile rule.

### Added — M5D menus, settings and mouse movement
- M5D review: approved after manual playtesting. The front-tile capture revision (D-45) was revised and recorded for M5E: capture is evaluated after every movement and facing change, there is no grace period, and side and rear approaches are preserved.
- Menu shell as the new main scene: main menu, mission briefing, How to Play, Credits, pause menu (Esc / Menu), results screens for extraction and capture, fade transitions.
- Settings saved to `user://settings.cfg`: fullscreen by default, borderless and windowed modes, window size, VSync, interface scale, persistent Music / Ambience / Effects volume.
- Restart confirmation while a mission is in progress (D-46); confirmation before abandoning a mission.
- Mouse movement (D-24): click to move with the same validated commands and AP rules, hover path preview, click adjacent doors and objectives to use them.
- Keyboard remapping in Settings > Controls through Godot's InputMap (`scenes/ui/key_bindings.gd`). Keys in use are refused with the name of their action, custom keys are saved and applied at launch, invalid saved keys fall back to the defaults, and Reset to Defaults restores them. The HUD, Help panel and How to Play show the active keys.
- Undo defaults to Z instead of Ctrl+Z (Ctrl+Z still reaches it).
- Playtest corrections:
  - The game starts in fullscreen, and Settings shows the actual window size.
  - Settings disables display modes inside the editor's embedded Game view, which ignores them, and says so.
  - Map tiles snap to physical screen pixels at every resolution.
  - How to Play has headed sections, key caps and keyboard scrolling, from the same data as the in-game Help panel.

### Added — M5C sound and atmosphere
- Observe-only audio director: layered music that follows the facility alert, facility ambience, per-mode footsteps, door / terminal / intel, decoy / stun / takedown, detection, alert, capture and extraction cues, interface sounds; guard sounds fade with distance.
- Music, Ambience and SFX buses with a volume API for the M5D settings menu.
- 30 original synthesised sounds and their generator (`tools/audio/generate_audio.gd`); licence in `assets/audio/LICENSE.md`.

### Changed — Interaction and movement (M5B playtest)
- E is the contextual interaction for doors, the terminal and the intelligence locker (prefers the faced object; fixed fallback order); one Interact button with action and AP cost; Terminal / Intel / Door buttons, the I key and door targeting removed.
- Patrol preview moved from P to Q.
- The player can step over incapacitated guards; recovery under the player gets the guard up on a free neighbouring tile facing away (or keeps it down if none is free).

### Added — M5B animations and visual effects
- Presentation-only animator: smooth tile-to-tile movement, four-frame directional walk cycles (new sprite-sheet rows), idle breathing, crouched quiet movement, sprint afterimages; guard turning, falling, recovery and capture lunge.
- Effects: decoy throw and noise rings, stun bolt, takedown impact, sliding doors, "+ FILES" / "+ INTEL", detection pops and rings, alert pulse, capture shake, extraction beam.
- Player-only `gear` events carry `pos`; `incapacitated` events carry `cause`. 7 new tests (253 total).

### Added — M5A facility-wide art (approved)
- All nine areas themed with floors, wall-face decor, furniture (console desk, lab benches, crates, pillars, server racks), multi-tile props (table, pump plant, security van) and ambient light; objective props (terminal, intelligence locker, extraction lift pad) with pending-objective chevrons.
- Guards repainted in light steel with crimson accents.

### Changed — M5A
- M5A review: approved after manual playtesting. Front-tile capture revision approved and recorded for M5E (D-45).
- End Turn moved from Enter to Space; Enter only confirms targets.
- Static environment draw commands built once and replayed (about 3 ms per full redraw at 1280 x 720).

### Added — M5A revised visual prototype and gameplay layout (approved)
- Layered 3/4 pixel art for the Server Room (walls with faces, racks, doors, contact shadows, additive lights); 32 x 48 four-direction player and guard sprites, camera sprites; PNG sheets in `assets/art/` with a bootstrap generator (`tools/art/generate_art.gd`).
- Fullscreen map with zoom and pan; top status bar, compact action bar, collapsible comms (L), controls panel (H / F1); hover tooltips and contextual state icons replace persistent entity labels.
- Test wrapper imports assets first; 2 new view tests (246 total); the baseline layout test updated for the fullscreen map.

### Removed — M5A
- Revision 1 code-defined sprites (`scenes/art/pixel_art.gd`), the permanent side panel and the persistent map labels.

### Added — M3C.2 gameplay depth
- Rotating cameras (D-36): 2–3 cardinal facings, one step at the end of each enemy phase with immediate re-evaluation; next facing and next coverage shown. Three facility cameras rotate, two stay stationary.
- Patrol schedules (D-37): per-waypoint waits and look stops, loop or back-and-forth routes; applied to all six facility guards.
- Patrol preview (D-29): P / *Patrols* toggles numbered next moves, next waypoints and their behaviour, computed by the patrol code itself; non-patrolling guards are marked OFF ROUTE.
- Optional security intelligence (D-38): cabinet in the Security Office, I / *Intel* for 2 AP, once per mission, irreversible; HUD status, results banner and `[RESULT]` log line.
- 36 new automated tests (233 total), including a 144-command route that collects the intel and wins.

### Added — M4 deterministic security commander
- `core/security_commander.gd`: for each authorized incident report, assigns the nearest available investigators and up to two interceptors holding the exits of the incident area; other guards keep patrolling. Uses only the facility's view (no player position, no undiscovered takedowns).
- `core/directive_validator.gd`: validates every plan; invalid plans fall back to the previous broadcast. `GameRules` group "Security commander (M4)", including an enable flag.
- `Guard.InfoSource.COMMAND`, `dispatch` events, `HOLD` marker for interception posts.
- `tools/evaluate_commander.gd`; 11 new automated tests (244 total).

### Changed — M4
- M4 review: approved after manual verification; GDD §6.7 wording corrected (interceptors receive a post, not the report); limitations, deferred verification and the M5A handoff recorded in PROGRESS.md.
- Reports no longer send every guard to the same tile (GDD §6.7, §9).
- The local-LLM experiment is closed: no language-model commander, no bundled runtime, no Full/Lite distributions (D-41, D-43, D-44 withdrawn; D-42 resolved; D-15 resolved). Findings kept in PROGRESS.md; PoC source, runtime and model kept outside the repository.

### Changed — M4 planning
- M4 revised for fully offline play: offline hybrid commander (deterministic commander plus optional bundled `llama-server` model), nonblocking inference with deterministic fallback, Full and Lite distributions. D-41, D-43 and D-44 resolved; D-16 and D-17 superseded; D-42 opened. GDD §9, ROADMAP M4, ARCHITECTURE, TESTING, README and CLAUDE.md updated.
- Initial proof of concept (Qwen3-1.7B Q4_K_M): reliable structured output and acceptable latency, but 81 % valid directives and no measurable tactical gain; results in PROGRESS.md.

### Changed — M3C.3
- M3C.3 closed without implementation (approved): no confirmed gameplay defects or material exploits. M4 to be re-planned for offline play with a bundled local model.

### Changed — M3C.2
- M3C.2 review: approved, manual verification passed. Roadmap revised: M3C.3 limited to confirmed defects and material exploits (none open; closure without implementation recommended); comprehensive balancing moved to M5E (D-25, D-27, D-30).
- CAM2 moved from (0,8) to the Storage / Security Office wall (4,6). Primary reference route regenerated (133 commands).
- HUD: right-panel separators removed; single-line interaction buttons; *Undo Move* renamed *Undo*; help text updated.
- Route tool: `N` (intel) command and `"I"` leg.

### Added — M3C.1 facility expansion and increased population
- `levels/research_facility.gd`: 24 × 18 handcrafted facility with nine named areas, 6 patrolling guards, 5 fixed cameras and 8 doors (2 open, 5 closed, 1 locked); multiple routes, with no single connection required for either objective. Now the playable mission; the greybox and security facility remain fixtures.
- Responsive map scaling (D-28): the map fills the centre area at any window size with whole-pixel tiles, scaled markers and overlays, minimum-size text, and accurate mouse picking.
- `tools/measure_performance.gd`; route tool cloning search, best-first and waypoint (legs) modes, `@file` arguments.
- 16 new automated tests (197 total), including an automated replay of a 109-command undetected, equipment-free route.

### Changed — M3C.1
- M3C.1 review: approved; playtest confirmed increased difficulty and tactical pressure; further balancing deferred to M3C.3. M3C.2 decisions D-36 – D-40 recorded.
- Guard list shows two guards per line; the bottom panel has a fixed height (both for the 1280 × 720 fit).
- `main.gd` selects levels by `level_id`; scene tests select the M3B fixture.
- ROADMAP: M3C split into M3C.1, M3C.2 and M3C.3. D-28 resolved; D-25 and D-27 – D-30 reassigned to their stages.

### Added — M3B facility security
- Facility alert levels (D-08): Suspicious on noise responses with two-phase decay, Confirmed Intrusion on guard/camera sightings or discovery (persistent; search budget 3 → 5).
- Stationary security cameras (D-09; `core/camera.gd`) using the shared perception rule, with duplicate-report suppression, reports to guards and coverage overlays.
- Interactive doors (D-10): open/closed/locked layout tiles; player open/close (1 AP, noise 2); doors block movement, vision and noise; guards open unlocked doors at one movement and path with door costs.
- Discovery of incapacitated guards by guards and cameras (D-11), one incident per episode, below player observations in priority.
- `core/security_system.gd`, structured security events (`MissionState.log_event()`), and `Mission.security_feed()` (authorized, structured, no hidden player position) for the M4 commander.
- Rollback probes for cameras, doors and the facility alert; player door interactions commit.
- Playable `levels/security_facility.gd` (greybox footprint plus 3 doors and 2 cameras); the greybox stays the regression fixture.
- HUD: alert indicator (symbol, level, name, reason tooltip), door and camera markers with text tags, scan-line camera coverage, Door button and Q targeting, `[CAMERA]` / `[SECURITY]` / `[DOOR]` messages.
- 48 new automated tests (181 total); route tool now clones state and supports `-- security` and a prefix.

### Changed — M3B
- M3B committed `fee7363`.
- M3B review: six implementation decisions and D-35 approved; playtest feedback recorded (facility too easy; wants a larger, busier map; keep 4 AP).
- Guard pathfinding is a small weighted search (closed door = 2); identical results without doors.
- Resolved D-08, D-09, D-10, D-11; added D-35.
- Event log shows 5 lines (layout fit).

### Added — M3A.1 four-AP budget and movement rollback
- Turn-local movement undo (`core/movement_history.gd`) for walk, quiet move and sprint (whole action), restoring exact position and AP. Irreversible boundaries are detected from authoritative state (guard state and knowledge, security communications, mission state, inventory) and explicit commits (equipment, objective, end turn, restart). There is an extension point for future irreversible systems.
- Undo Move button, Ctrl+Z, and an UNDO status line explaining availability or why movement is locked.
- 30 new tests (133 total, including the takedown amendment); test wrapper now fails on leaked objects or resources at exit.

### Changed — M3A.1
- M3A.1 review: approved; committed `e8322f5`.
- M3A.1 review: four-AP budget, movement rollback, revised takedown eligibility and six implementation decisions approved; quiet movement kept at 2 AP pending M3C (D-27).
- Takedown eligibility widened (D-06 revised): Patrol, Investigate and Search guards from the rear tile with the player outside the vision cone; Pursue and Incapacitated remain ineligible; cost, duration, silence and unlimited uses unchanged.
- Default AP per turn 3 → 4 (D-33); all individual costs and other balance values unchanged.
- 26 existing tests adapted to the 4 AP default without weakening assertions (see TESTING.md §2.1.4).
- Resolved D-33 and D-34.

### Fixed — M3A.1
- Reference cycle in the first rollback implementation that leaked every Mission object (found by the new leak check before completion).

### Added — M3A tactical equipment and player abilities
- Noise decoy (2 charges, 1 AP, Manhattan range 4, line of sight, noise radius 5 at the target), stun device (1 charge, 2 AP, range 2, line of sight, any active guard, 2 enemy phases, noise radius 2), nonlethal takedown (2 AP, rear adjacency, unaware patrolling guard, 3 enemy phases, silent). All values configurable in `GameRules`.
- Incapacitated guard state: no movement, vision, hearing, reports or capture; still blocks its tile; timers advance at the end of each enemy phase; recovery into Search of its own tile without hidden information.
- Equipment targeting mode: F/G/T and HUD buttons, highlighted targets, Tab/arrow/WASD cycling, mouse selection, Enter to confirm, Esc to cancel; movement, End Turn and terminal blocked while targeting.
- HUD: equipment buttons with cost and charges, targeting status and restrictions, KO marker with remaining phases, `[GEAR]` log events.
- 31 new automated tests (103 total).

### Changed — M3A
- M3A review: approved; playtest feedback recorded (takedowns hard to find, 3 AP restrictive, need to reconsider movement, quiet movement to evaluate).
- M3A review: the seven implementation decisions from the completion report approved; playtest feedback recorded in PROGRESS.md.
- Resolved D-06, D-07, D-31, D-32 and the recovery part of D-11; recorded the two approved M2 clarifications (stop moving on state change; abandon unreachable targets after three activations).
- Controls help text condensed so the bottom panel fits at 1280 × 720.

### Added — M2 traditional enemy AI
- Guards (`core/guard.gd`, `core/guard_system.gd`): deterministic patrol, investigate, pursue and search states; activation in guard-ID order; look-around search budget; bounded fallback for unreachable or blocked destinations; capture with adjacency, visibility and reaction-opportunity rules; defeat.
- Perception (`core/perception.gd`): Euclidean 5-tile range, 90° cone with inclusive boundary, symmetric supercover line of sight with solid corners. Shared by detection and the vision overlay.
- Pathfinding and noise distance (`core/grid_nav.gd`): deterministic shortest paths with a goal-aligned tie-break; noise propagates by traversable distance and walls obstruct it.
- Quiet movement (2 AP, silent) and sprint (2 AP, 1–3 tiles in one direction, validated before charging, stops on new detection).
- Noise: walk 1, quiet 0, sprint 4, terminal 1; hearing reveals the disturbance location only.
- Sighting reports broadcast to other guards, with recency ordering; no omniscient tracking.
- Greybox level: two guards with patrol routes (layout unchanged).
- Presentation: guard markers with facing wedge and state tags, state-patterned vision cones, search-target markers, movement-mode controls, guard status list, event-log feed for noise, sightings, reports, searches and capture, plus a defeat banner.
- 41 new automated tests (72 total); `tools/find_stealth_route.gd` finds the undetected reference route in `tests/stealth_route.gd`.

### Changed — M2
- M2 review: the eight implementation decisions from the completion report approved; D-26 resolved; D-25 retained provisionally (potential exploit noted); playtest feedback recorded in PROGRESS.md.
- ROADMAP: M3 split into M3A (equipment, abilities, incapacitation), M3B (cameras, doors, alert levels, security events) and M3C (20 × 16 map, difficulty, preliminary balancing); greybox retained as a test fixture. New decisions D-27 – D-32.
- `GameRules` extended with movement, noise, vision, guard movement and search defaults.
- `MissionState` tracks guards, the event log, the information sequence and mission failure; restart resets all of them.
- Turn manager split so the mission facade resolves guards between end of turn and the next player turn.
- Resolved D-02, D-03, D-04, D-05, D-14, D-21, D-23; added D-25 and D-26. GDD §3.1 and §4–§6 rewritten to match.

### Added — M1 core gameplay greybox
- Simulation core (`core/`): mission map parsing and validation, mission state, action validation (walk, terminal), turn manager with a distinct enemy phase, mission rules (objective, extraction win, post-victory lock), restart, configurable `GameRules` defaults.
- Handcrafted 12 × 10 greybox facility (`levels/greybox_facility.gd`).
- Greybox main scene with HUD: title, objective, turn, phase, AP, files status, Access Terminal / End Turn / Restart buttons, controls help and event log. Keyboard input (WASD/arrows, E, Enter, R) ignores held-key repeats.
- Dependency-free headless test runner (`tests/run_tests.gd`) with 31 tests, plus `tools/run_tests.ps1` wrapper using `GODOT_BIN`.

### Changed — M1
- `project.godot`: display name "Blacksite: Tactical Heist", main scene, resizable 1280 × 720 window.
- Resolved decisions D-01, D-18, D-19, D-20, D-22; added D-23, D-24.
- Quiet movement and sprint moved from M1 to M2 (introduced with the noise system).
- GDD: terminal is impassable; standing on extraction without files is allowed but does not win; no automatic end of turn.
- Machine-specific Godot path removed from `CLAUDE.md` and `docs/PROGRESS.md`; `GODOT_BIN` is used instead. The M0 commit was amended (`2613962` → `6c7d9ab`) so the path never appears in history.
- Repository history: M0 and M1 commit messages re-created without co-author attribution trailers (now `8434ce6`, `52ed6b0`); file contents and authorship unchanged.
- M1 review: approved impassable terminal, extraction-without-files allowed without victory, explicit turn end. D-24 resolved: mouse-based movement deferred to M5.

### Added — M0
- Pre-production documentation: README, CLAUDE.md, `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`, `docs/TESTING.md`, `docs/PROGRESS.md`.
- Recorded verified environment: Godot 4.7.2 stable, Compatibility renderer, headless script execution.
- Unresolved design decisions D-01 – D-22 in `docs/PROGRESS.md`.

### Changed — M0
- `.gitignore` extended to exclude build output, local environment files, credentials and Python artifacts.
