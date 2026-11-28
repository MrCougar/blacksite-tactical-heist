# Blacksite: Tactical Heist — Progress

Last updated: 2026-11-28

## Current milestone

**M6 — Release preparation: release candidate complete** (below): v1.0.0 built, verified and manually approved (2026-11-28). Not published: the publication plan (README, docs, history, licence, tag) awaits approval.
Previous: **Final visual polish complete**: garage vehicle artwork approved (2026-11-28); committed and pushed (`art: redraw the Vehicle Bay security van`).
Before that: **M5E — Gameplay balancing and UX refinements: complete**, `26f18bc`; manual playtest approved, including the radial wheel corrections (2026-11-28); committed and pushed (`feat: implement M5E capture revision and gameplay UX`). The capture revision (D-45) was approved after playtesting (2026-11-28); guard speeds, quiet movement cost, patrol preview and equipment balance are retained as they are.
Before that: M5D complete; committed `1890978` and pushed.

### M6 — Release preparation (2026-11-28, release candidate complete; not published)

**Approved:** the packaged Windows executable passed manual verification (2026-11-28). Automated evidence below is reused unchanged (no code or data changed since).

**Release candidate v1.0.0 (Windows x64):** `build/Blacksite-v1.0.0-windows-x64.zip` (37.2 MB; git-ignored), built by `tools/release/package.ps1` from the `Windows Desktop` preset (`export_presets.cfg`).
- The game data is embedded in a single `Blacksite.exe` (110 MB, almost all of it the engine).
- The package also contains `README.txt` (a player readme draft), `THIRD_PARTY_NOTICES.txt` (the Godot licence, its 102 bundled components and 19 licence texts, written from the engine by `tools/release/write_notices.gd`) and `audio/LICENSE.md`.
- `project.godot` gains `config/version="1.0.0"`.
- The official Godot 4.7.2 export templates were downloaded with approval, checked against the release's published SHA-512, and only the Windows x86_64 templates were installed into the user's Godot data folder (outside the repo).

**Verification (acceptance criteria 1-3):**
- 301/301 automated tests on the release candidate.
- In the exported runtime, run as a throwaway debug export of the same data with a temporary check scene as its main scene (export templates refuse `--script` and scene paths; the temporary scene was removed and `project.godot` restored), 20/20 checks passed:
  - game data present; `tests/`, `tools/`, `docs/`, Markdown files and `export_presets.cfg` not shipped; export template, not the editor; version 1.0.0;
  - settings and key bindings persist across a relaunch;
  - the security mission completes through the menus to the results screen, and retry starts fresh;
  - restart asks first mid-mission;
  - a mouse click moves the player, and the End Turn button and action wheel work.
- The release `Blacksite.exe`, extracted from the ZIP into a fresh folder and started with `PATH` reduced to Windows only (no Godot reachable), ran with a clean exit (code 0). Its log shows OpenGL 3.3 Compatibility on the GPU and no errors or warnings.
- Settings file location confirmed: `%APPDATA%\Godot\app_userdata\Blacksite- Tactical Heist\settings.cfg`.

**Outstanding before a public release:**
- Criterion 4: finalize the README and docs (deferred by request).
- Criterion 5: finalize the CHANGELOG, then tag and publish (not requested).
- The project's own licence is not chosen yet; the ZIP has no game licence file.
- Criterion 2 (a PC without Godot) was verified on this machine with Godot off `PATH`, plus the owner's manual check of the packaged build.

**Known limitations:**
- The executable is not code-signed, so Windows SmartScreen may warn on first launch.
- It carries the default Godot icon and no version resource (setting them needs `rcedit`, which is not installed).
- Requires OpenGL 3.3 graphics.
- No controller support.
- Display modes were verified on one monitor.
### Final visual polish (2026-11-28, complete)

**Approved** after visual review (2026-11-28).

- **Garage vehicle (M5C feedback):** the Vehicle Bay security van is redrawn in `tools/art/generate_art.gd` (`_vehicle_sheet`) at the game's 3/4 top-down angle, facing south. It has a ribbed cargo roof with rack rails, a comms unit, an antenna and crimson / cyan livery, and a red / cyan light bar. The sloped windshield shows the A-pillars, the crew's headrests and reflections. A short hood leads to a lit front with grille and badge, LED headlights, amber indicators, bumper and plate. Wheels sit at the corners, with side mirrors and a contact shadow. Lighting comes from the top left with dithered falloff, in the existing palette.
- Placement and gameplay geometry unchanged: same 96 x 80 sheet, 3 x 2 tile footprint and 16 px rise. Regenerating the art changed only `vehicle.png`.
- Verification: 301/301 automated tests; zoomed before / after screenshots in a standalone window.

### M5E — Final gameplay and UX refinements (2026-11-28, complete)

**Approved** after manual playtesting (2026-11-28), including the radial wheel corrections. Final suite: 301/301. Balance decisions: guard speeds, quiet movement cost (D-27, 2 AP), patrol preview and equipment balance retained. No numeric difficulty targets (D-30) were adopted; the current balance was accepted after the playtest.

Retained by decision: guard movement speeds, quiet movement cost (D-27: 2 AP), the patrol preview and equipment balance. No rule or balance value changed.

**Implemented (GDD §5.6, §7.5, §10.3, §10.9):**
- **Minimal HUD**, replacing the top and bottom bars:
  - status row top left (AP with pips, movement mode, alert, objectives toggle);
  - system buttons top right (comms, controls, HUD, pause);
  - command row bottom right (contextual interaction, undo, patrol preview, action wheel, End Turn);
  - the latest security message bottom left.

  Objectives, comms and controls expand on request. A banner appears only for the enemy phase, targeting (with *Confirm* / *Cancel*) and the result. The fitted map's reserved bands shrank from 50 / 72 px to 44 / 56 px.
- **HUD toggle:** V, remappable, or the HUD button. It hides everything but the banner and a restore button, and the map then fits the whole screen.
- **Radial action wheel** (`scenes/ui/action_wheel.gd`):
  - Q, the wheel button or a short right click opens it at the centre of the screen (final correction, see below);
  - it holds Walk, Quiet, Sprint, Decoy, Stun and Takedown, each with a vector icon, AP cost, charges and availability; unavailable gear is dimmed and gives the reason;
  - left click selects and closes; an outside click, right click, Esc or Q closes it without acting.

  Right and middle drag still pan, using a 6 px threshold that separates a drag from a click. In targeting, a right click cancels.
- **Patrol preview** moved to P. New actions `wheel` (Q) and `hud` (V) are in the remapping and persistence. An old save whose key now conflicts falls back to the default.
- **Contextual takedowns:** E or a click on an eligible adjacent guard takes it down directly. It uses the same validated command, AP and rules as the gear, with no confirmation. Distant guards are never approached; a click on one explains how to take it down.
- **Capture warning:** a red fill, hatching and corner brackets mark the tile in front of each active guard (`Mission.capture_tiles()`, read-only, the same rule as capture), and the tooltip names it.
  - Mouse paths treat capture tiles as blocked. A destination reachable only through one is refused, and its route is previewed with red crosses and an X.
  - Keyboard movement and the authoritative capture rule are unchanged.
- **Mouse-only play:**
  - targeting confirms with a second click or *Confirm*, and cancels with a right click or *Cancel*;
  - every HUD control is a button, and every button names its key.

  A test plays a whole mission from the main menu to the results with the mouse only.
- **Briefing:** a two-line narrative; objective cards (primary 01 and 02, optional); security-intelligence cards (guards, cameras, doors, alert levels, with counts from the level data); loadout tiles (AP, decoy, stun, takedown, with costs and charges from the rules).
- **How to Play:** a field manual with tabs Movement, Stealth, Gear and Controls (click, or Left / Right).
  - Each of the first three tabs has four illustrated cards (`scenes/ui/manual_diagram.gd`) drawn with the game's own sprites, colours and capture-tile marking.
  - The texts (`Controls.MANUAL`) fill in the active keys and the rule values from `GameRules`.
  - Controls shows the shared reference with key caps, and the Help panel still uses the same data.
- Tooltips now name the active interact key, and the map legend lists capture tiles.

**Verification:**
- 299/299 automated tests: the 289 before this pass, plus 10 in the new `test_hud_and_wheel.gd`.
- 7 existing test files were adapted to the new HUD members and keys, with no assertion weakened (TESTING.md section 2.1.9).
- Standalone-window screenshots at 1280 x 720 and 1920 x 1080 of the HUD, expanded panels, wheel (hover and unavailable gear), targeting banner, hidden HUD, zoomed map, briefing and all four manual tabs. Two layout issues found and fixed: the controls panel covered the banner's *Cancel* button, and labels in two diagrams overlapped.

**Playtest corrections (2026-11-28):**
- *Wheel did not highlight on hover, and the map kept reacting.*
  - Root cause: Godot does not resize hidden controls with their parent. The wheel is created hidden, so it stayed 0 x 0 when shown. No mouse event ever reached it, and the map underneath kept its hover, tooltips, path preview and clicks; clicks could move the player.
  - Fix: the wheel sets itself to cover the whole screen each time it opens, also after a resolution or interface-scale change.
  - Opening the wheel clears the map's hover, drag and path preview. Map clicks, hovers and context clicks are ignored while it is open, and normal map input returns once it closes.
  - The earlier tests called the wheel's input handler directly and so missed this. A new test sends real events through `Viewport.push_input`: hover highlight, the map staying quiet, select-and-close, outside click without a gameplay action, and the map responding again afterwards.
  - Verified in a standalone window at 1280 x 720 and 1920 x 1080, at 80 %, 100 % and 130 % interface scale, with events pushed in window coordinates. Every check passed.
- *Minimal HUD:* while the HUD is hidden, the AP counter and pips stay top left, and the action-wheel button (with its key) sits next to the restore button bottom right. Both update normally.
- Tests: 300/300.
- *Wheel descriptions clipped near screen edges* (final playtest): the wheel now always opens at the centre of the screen, whatever opened it and wherever the cursor is. A description too wide for the screen falls back to a smaller font, down to 9 px; none needs it at the supported sizes.
  - New test: the ring and every description and unavailability reason fit at 1280 x 720, 1366 x 768 and 1920 x 1080, each at 80-130 % interface scale (15 combinations).
  - The standalone real-input check was repeated at 1280 x 720 and 1920 x 1080 at 80, 100 and 130 %: hover, selection, outside click and map input afterwards all pass.
  - Final suite: 301/301.

**Limitations:**
- Closing a door with the mouse uses the command row's contextual button, which acts on the faced or first door when several are adjacent.
- The wheel has no gamepad navigation.
- Key remapping still needs a keyboard.
- Text in the wheel and diagrams uses the default font at 9-12 px, which is readable at 100 % and larger interface scales and small at 80 %.
### M5E — Capture revision (2026-11-28, approved after playtest)

**Implemented (D-45, GDD §6.6):**
- An active guard captures the player immediately when the player is on its front tile, whatever the guard's state.
- `GuardSystem.front_captor()` checks this at the end of every `update_perception()`, which already runs after each player step and action, guard step, door opening, turn, recovery and camera rotation.
- A capture calls `MissionRules.fail` through `on_capture`, stops the enemy phase and any further guard steps or turns, and ends a sprint on that tile. The capture event is logged, and the move result reads "Captured by Gn".
- The D-05 rule and its grace period (`detection_turn < turn`) are removed. `detection_turn` remains as information.
- Side, rear and diagonal contact never capture, and takedowns from behind are unchanged.
- If one step would both capture and complete extraction, capture wins.
- The How to Play rules text explains the front tile.

**Revalidation:**
- 289/289 automated tests.
- The undetected reference routes still complete with no detection: greybox, security, research and research-with-intel. The routes did not need regenerating.
- The intel and primary-objective research routes take 43 and 46 turns.
- Rewritten `test_capture.gd` (9 tests): front-tile step captures in the same turn as detection; capture in Patrol, Investigate, Search and Pursue; no capture from the sides, rear or diagonals (several turns at a post); side approach to the rear followed by a takedown; a guard turning to face the player; a guard walking up; a guard recovering with the player in front; capture stopping the enemy phase; mid-sprint stop; lock and restart.
- Adjusted setups that put the player in a guard's front tile by shortcut:
  - `test_mission_rules`: 4 tests now walk the greybox without guards, since their scripted walks ignore guards; guarded determinism stays in `test_stealth_and_replay`;
  - `test_incapacitation`: 3 tests start beside or two tiles in front, and now assert immediate capture after recovery instead of a grace turn;
  - `test_equipment`: the front tile was removed from the "wrong takedown positions" list.
- `tools/evaluate_commander.gd`: the commander and the broadcast stay about equal under the new rule, as before (for example, guard-sighting/hide 20/20 against 20/20). Captures come sooner: when hiding, 1.95 turns instead of 2.44. The scenario mix changed (20/20 against 25/15) because careless play is now captured earlier, so the other rows are not directly comparable.
- `tools/measure_performance.gd`: unchanged; the slowest research operation is 1.8 ms.

**Balancing review (recommendations, not implemented):**
1. **D-25 is closed** by D-45: there is no reaction turn left to exploit.
2. **Recommended:**
   - a front-tile danger cue on the map and in the move preview;
   - mouse paths that never route through a guard's front tile.

   A click path can now end a mission with no warning, and the front tile is not marked apart from the rest of the vision cone. This is presentation only, not a balance value.
3. **D-27 quiet cost:** keep 2 AP. Quiet moves are rare in the reference routes (6 of about 80 moves), because walking makes noise only within 1 tile. 1 AP would make quiet nearly free and remove a real choice. Revisit only if playtests show quiet is never worth it.
4. **Patrol preview:** keep it as it is. With instant front-tile capture, knowing where a guard will step and turn is the main defence, and taking it away would make capture feel unfair.
5. **D-30 targets:** agree on numbers before any content tuning. Suggested starting points:
   - at least one undetected route of 35-50 turns (the current routes take 43 and 46);
   - at least 2 meaningfully different routes;
   - about a 50 % capture rate for careless play after a sighting (the commander evaluation's evade policy is a ready-made measure).

   Content tuning only if a target is missed.
6. **No other balance changes recommended** until the D-45 playtest shows how much harder detection has become.
### M5E handoff (2026-11-28)

**Scope (ROADMAP M5E):** balance changes only through configuration resources, each justified in the CHANGELOG, with measured targets recorded.
1. **D-45: front-tile capture (approved and revised 2026-11-28).** Immediate capture on the front tile, checked after every movement step and every guard move or facing change, with no grace period. Side and rear approaches stay safe. Afterwards, regenerate the stealth routes (`tools/find_stealth_route.gd`) and re-check takedowns and the commander evaluation.
2. **D-25: line-of-sight capture delay.** Under D-05, breaking line of sight grants a fresh reaction turn. Decide first whether "no grace period" applies only to the D-45 front tile or also to pursuit captures; the second option would also settle D-25.
3. **D-30: difficulty targets.** Agree on numbers before tuning: minimum undetected-route length in turns, number of distinct undetected routes, and capture rate in scripted playtests.
4. **D-27: quiet movement cost.** Currently 2 AP per tile; the alternative is 1 AP with a reduced noise radius.
5. **Patrol preview difficulty.** Q reveals full patrol schedules; decide whether to keep, limit or tie it to the intel.
6. **Content tuning:** guard and camera placement, the intel route and gear charges, measured against D-30.

**Also open:** D-12 (scoring; the results screen shows a debrief only) and D-13 (replayability).

**Polish after M5E, before M6:**
- Vehicle Bay (garage) vehicle artwork (M5C feedback).
- Any remaining art feedback.
- Optional: a bundled title font (system Consolas now) and controller support (not planned).

**Known limitations carried over:** display modes cannot be changed in the editor's embedded Game view; display modes were verified on one 2560 x 1440 monitor; art pixels are uneven at non-integer scales such as 1.5x; mouse paths never span turns; fixed alternate keys cannot be remapped.

### M5D — Menus, settings and mouse movement (2026-11-28, complete)

**Approved** after manual playtesting (2026-11-28): menus, settings, display corrections, How to Play, mouse movement, restart confirmation and key remapping. Final suite: 286/286. Committed and pushed.

**Implemented** (GDD §10.9):
- **Menu shell** `scenes/app.tscn` (new project main scene) around the unchanged-in-role gameplay screen: main menu over a dimmed live facility view; mission briefing (story, objectives, intel and loadout from level and rules); How to Play (rules plus the in-game controls reference from one source); Credits (original work, Godot licence and components); pause menu (Esc / Menu button; scene tree paused, music continues); results screens for extraction and capture with a debrief from the final state and event log (no score, D-12); fade transitions.
- **Restart confirmation (D-46)** for R, the Restart button and the pause menu while a mission is in progress; abandoning a mission from the pause menu also asks.
- **Settings** saved to `user://settings.cfg`: Fullscreen (default) / Borderless / Windowed, window size, VSync, interface scale 80-130 %, Music / Ambience / Effects volume; invalid values fall back to defaults.
- **Mouse movement (D-24)**: click to move in the current mode through ordinary step commands (shortest path for walk and quiet, straight line for sprint), stopping on AP, refusals or any new event; adjacent door / terminal / intel clicks interact; hover path preview with this turn's reach. Core change: one read-only query, `Mission.player_can_enter()`.
- One shared UI style (`scenes/ui/ui_style.gd`) for HUD and menus; the HUD look is unchanged.

**Verification:** 280/280 automated tests (266 + 7 in `test_app.gd` + 7 in `test_mouse_movement.gd`, including click-versus-keys state equivalence, ROADMAP M5 criterion 6). Changed tests: restart calls in UI tests use the confirmed `restart_mission()`; key-driven restarts mid-mission confirm with Enter (`test_main_scene` also checks Esc cancels); the project main scene is now `app.tscn`; one targeting test asserted that clicks outside targeting never move the player, now that they move (D-24). Windowed screenshots of every menu, the briefing, settings, pause, restart confirmation, results and the move preview; no runtime errors.

**Playtest corrections (2026-11-28):**
- *Display modes had no effect, game stuck at 1280 x 720.* Root cause: the playtest ran inside the editor's embedded Game view, which owns its window. Godot ignores window mode and size requests there, and the view showed the project's 1280 x 720 base size. Measured in a standalone window on a 2560 x 1440 monitor, all three modes work: Fullscreen and Borderless at 2560 x 1440, Windowed at the chosen size. Corrections:
  - Settings detects the embedded view (`Engine.is_embedded_in_editor()`), disables the display controls there and says why.
  - Settings shows the window's actual pixel size next to the mode.
  - The project now starts in fullscreen (`display/window/size/mode`), so there is no 1280 x 720 window before the settings apply.
  - The map snaps its tile size (multiples of 8 screen pixels) and grid origin to the physical pixels of the current resolution, not to the 1280 x 720 layout units. Pixel art stays even at non-integer scales such as 1.5x (1920 x 1080) and 1.07x (1366 x 768), and redraws when only the window's pixel scale changes.
  - Integer stretch was tried and rejected: it letterboxes 1920 x 1080 to 1280 x 720 and ignores the interface scale.
  - The interface keeps its 1280 x 720 layout scaled to the screen (`canvas_items`, `expand`). Text and panels render at native resolution.
- *How to Play hard to read.*
  - The controls reference is now structured data (`Controls.GROUPS`, `Controls.RULES`).
  - How to Play shows headed rule sections, then the controls in groups (Movement, Actions and gear, View and information, Map symbols) with key caps.
  - It scrolls with the wheel, Up / Down and Page Up / Page Down, and its height follows the window and interface scale.
  - The in-game Help panel is generated from the same data, grouped, with bracketed keys.
- Tests (281/281):
  - added `test_app.gd::test_map_snaps_to_physical_pixels_at_any_scale`, which checks tile size, origin, zoom steps and picking at a 1.15 pixel scale;
  - extended the reference-screen test, which now checks every group, entry, key and rule section, the Help panel text, the frame fit and Page Down scrolling;
  - changed `test_map_scaling` to treat the tile size as a float. Screenshots were taken in a standalone window at 2560 x 1440 fullscreen and borderless, 1920 x 1080 and 1366 x 768 windowed, and 1280 x 720 at a 130 % interface scale.
- The display corrections and the revised How to Play were approved after a manual playtest (2026-11-28).

**Control customization (2026-11-28, final M5D addition):**
- Undo now defaults to **Z** instead of Ctrl+Z. Z was not used by anything else, and Ctrl+Z still reaches undo because modifiers are ignored.
- `scenes/ui/key_bindings.gd` registers 20 keyboard actions in Godot's InputMap. Each action has one remappable primary key and fixed alternates (arrow keys, F1, keypad zoom keys, Home). Esc, Enter, Tab and Y / N are reserved.
- `main.gd` maps key events to actions instead of hard-coded keycodes; behaviour with the default keys is unchanged.
- Settings > Controls lists every action:
  - select an action, then press a key; Esc cancels, and modifier keys alone are ignored while it waits;
  - a key already used (including fixed alternates), a reserved key, a modifier combination or an unknown key is refused, and the message names the action that has it;
  - Reset to Defaults restores every key.
- Custom keys are saved under `[controls]` in `user://settings.cfg`, and only keys that differ from the defaults are stored. At launch they are applied in two passes, so saved swaps such as W and S work. Unknown actions, wrong types, reserved, non-key or conflicting entries fall back to the default; if a default is no longer free, all keys reset.
- The HUD buttons, the targeting help, the Help panel and How to Play (including the rules text) all read the active keys. A rebind refreshes them immediately.
- Tests (286/286):
  - new `test_key_bindings.gd` (5 tests): unique defaults with Z for undo; conflict, reserved and modifier refusals; the game responding to new keys and alternates; every key reference updating; capture, cancel, persistence, a saved swap and reset; invalid saved entries;
  - `test_undo_ui` changed from "plain Z does nothing" to "Z undoes; Ctrl+Z still works";
  - `test_app` resolves keys through the bindings.
- Screenshots: Settings > Controls with a refused key, and the HUD after a rebind, at 1920 x 1080 in a standalone window.

**Limitations:** display modes and VSync cannot be changed in the editor's embedded Game view (run the game in its own window: turn off Embed Game on Next Play in the Game tab, or use the exported build); they were verified on one 2560 x 1440 monitor only; at non-integer scales such as 1.5x, art pixels alternate between 1 and 2 screen pixels (unavoidable without shrinking the map); the interface scale stops at 130 % because the full HUD needs about 940 px of width; menus use the default UI font plus a system monospace face (Consolas on Windows) for titles; mouse movement never plans across turns (click again next turn); controller support is not included; each action has one remappable key (the fixed alternates cannot be changed or removed, so they cannot be reused for other actions); key names follow the keyboard layout through Godot's physical-key mapping (checked only on this machine's layout); mouse buttons and Esc / Enter / Tab cannot be remapped.


### M5C playtest feedback (project owner, 2026-11-28)

| Observation | Follow-up |
|---|---|
| Audio approved after playtesting. | M5C closed |
| The Vehicle Bay (garage) vehicle artwork should be improved. | Recorded for the final visual polish pass (ROADMAP M5, "Final visual polish") |

### M5C — Sound and atmosphere (2026-11-27, approved)

**Implemented** (GDD §10.8): an observe-only audio director (`scenes/audio/audio_director.gd`) with layered music (calm layer plus a tension layer cross-faded by alert level; silent after capture), a looping facility ambience, per-mode footsteps timed with the animation, door / terminal / intel sounds, decoy (throw and lure) / stun / takedown / body fall, detection sting, Suspicious beeps, Confirmed siren, all-clear, capture and extraction cues, and interface sounds (clicks, targeting sweeps, refusal buzz, end and new turn, undo, restart). Guard-made sounds fade with distance.

**Volume:** three buses (Music, Ambience, SFX; `default_bus_layout.tres`) and a linear volume API (`scenes/audio/audio_settings.gd`) for the M5D settings menu; mix balance is built into the director.

**Assets:** 30 original sounds (3 MB, 16-bit mono 22.05 kHz WAV) synthesised by `tools/audio/generate_audio.gd` (deterministic, about 3 s; no samples, downloads or dependencies). Licence: `assets/audio/LICENSE.md` (original work of the project). Loops measured seamless; no clipping.

**Verification:** 266/266 automated tests (259 + 7 in `test_audio.gd`: assets load and loops loop, three independent volume controls, footsteps per mode, interaction and equipment sounds, objective / capture / detection cues, music follows the alert without changing state, scene interface sounds and restart). A windowed launch with the real audio driver showed no errors. Listening checks are manual (TESTING.md, M5C).

**Limitations:** synthesised sounds are functional placeholders in a consistent style (a sound designer could replace any file by name); playback is not positional (distance only lowers guard sounds); headless runs record sounds without playing them; volume levels are not saved yet (M5D).


### M5B playtest feedback (project owner, 2026-11-27)

| Observation | Follow-up |
|---|---|
| Animations, interaction and movement refinements approved after playtesting. | M5B closed |
| R (restart) sits next to WASD and can restart a mission by accident. | Restart confirmation recorded as D-46, implemented in M5D |

### Interaction and movement revision (M5B playtest, 2026-11-27, approved)

Visuals approved; no further cosmetic changes. Gameplay refinements requested and implemented:
- **Contextual interaction (E)** for doors, the terminal and the intelligence locker (GDD §5.6): prefers the faced object when usable, otherwise a fixed order (terminal, intel, doors Up/Right/Down/Left); refusals explained. One *Interact* button shows the action and AP cost; the Terminal, Intel and Door buttons, the I key and the door targeting mode were removed. Eligibility and costs unchanged.
- **Keyboard:** patrol preview moved from P to **Q** (freed by the door change, next to WASD); Space ends the turn; Enter confirms targets; L / H stay.
- **Downed guards:** the player steps over incapacitated guards at normal cost (walk, quiet, sprint, undo); active guards still block; guards still cannot pass downed guards. A guard recovering under the player gets up on the first free neighbouring tile facing away (no shared tile, no instant sighting or capture); with no free tile it stays down one more phase. This is a third, physical read of the player's position (GuardSystem header, CLAUDE.md).
- **Verification:** 259/259 automated tests (253 + 5 in `test_downed_guards.gd` + 1 interaction-choice test). Changed tests: door, intel and preview UI tests use E and Q; the documented key route uses E for its door; `test_incapacitation` now asserts the player may cross a taken-down guard while guards still cannot (the revised rule).

### M5B — Animations and visual effects (2026-11-27, approved)

**Implemented** (GDD §10.7): presentation-only animator (`scenes/art/animator.gd`) driving smooth tile-to-tile movement along paths, directional four-frame walk cycles (derived from the approved sprites: stride, passing bob, stride) with idle breathing, crouched quiet movement, sprint afterimages; guard turning, falling (stun, takedown), getting up (recovery) and capture lunge; decoy throw and noise rings; stun bolt and flicker; takedown lunge and impact; sliding doors (reusing the door sheets); "+ FILES" / "+ INTEL" bursts; detection pops and rings; alert-rise screen pulse and indicator flash; capture shake; extraction beam.

**Separation:** the rules resolve instantly; the animator only reads state and new events, never writes them; input is never gated (actions retarget the visuals; lag capped at 3 tiles); picking ignores the shake; restart snaps everything. Two player-only events gained presentation fields (`gear.pos`, `incapacitated.cause`); nothing in the security feed changed.

**Verification:** 253/253 automated tests (246 + 7 in `test_animation.gd`: no state change and convergence, bounded lag and sprint speed, restart snap, decoy and stun effects, capture and objective feedback, door slide, input never gated). Mid-animation screenshots of walking, sprinting, a door sliding, decoy throw and rings, stun bolt and fall, file collection and extraction. Redraws run every frame only while something animates (about 3 ms per full redraw), otherwise five times a second for idle poses and LEDs.

**Limitations:** walk frames are pixel shifts of the base sprites (a pixel artist would add arm swing and richer poses); there is no dedicated takedown or recovery pose (crossfade between standing and down sprites); guard paths are reconstructed with the same pathfinding the guards use, so a guard that waited behind another guard may take a slightly different visual route; enemy-phase moves animate together after the 0.4 s phase pause; camera rotation snaps.

### M5A playtest feedback (project owner, 2026-11-27)

| Observation | Follow-up |
|---|---|
| Facility-wide art and the fullscreen layout approved after playtesting. | M5A closed |
| Approved gameplay revision: Immediate capture when the player occupies the orthogonally adjacent tile directly in front of an active guard, regardless of the guard's state; side and rear adjacency do not trigger capture on their own; normal detection and pursuit beyond adjacent range are unchanged. | Recorded as D-45, implemented in M5E (GDD §6.6 note) |


### M5A — Facility-wide visual rollout (2026-11-27, approved)

**Revision 2 approved** for facility-wide implementation, with playtest feedback: keep the protagonist sprite; make guards easier to recognise (lighter steel-grey armour, crimson accents, stronger silhouettes); End Turn moves from Enter to Space (Enter keeps confirming targets).

**Implemented:**
- **All nine areas themed** (floor, wall-face decor chosen by the room the face looks into, furniture, ambient light): see GDD §10.1. Obstacles inside an area become that area's furniture: single tiles use the area's prop (console desk, lab bench, crates, pillar, server rack); multi-tile blocks get matching large props (break-room table 2 x 1, maintenance pump plant 4 x 3, security van 3 x 2). Wall gaps get threshold grating with guide lights.
- **Objectives as props:** terminal (green screen; check mark once the files are taken), intelligence locker (crimson lock light; drawer open once collected), extraction lift pad (crimson padlock while locked, green arrow when the files are held). A small green chevron marks pending objectives; a green frame shows when one can be used from the player's tile; beacon lights in the light layer.
- **Guards** repainted in light steel with crimson visor, shoulder stripes and chest light; the player sprite is unchanged.
- **Space ends the turn**; Enter only confirms targets (help text, action bar, GDD, README, TESTING updated).
- **Rendering:** static ground and object draw commands are built once and replayed; per frame only doors, rack blink frames, objectives and overlays are evaluated. A forced full redraw costs about 3 ms per frame with vsync off at 1280 x 720 (the earlier "16 ms" figures were the 60 Hz vsync cap).
- Fixtures without `AREAS` (greybox, security facility) keep the placeholder shapes, so their tests are unchanged.

**Verification:** 246/246 automated tests. Test changes for the key move only: `test_main_scene` presses Space to end the turn and now also checks that Enter no longer ends it; the documented key route in `test_security_ui` uses Space for turn ends (its door confirmation stays Enter). Screenshots of the fitted facility and zoomed views of every area.

**Limitations:** character and prop art is programmatic pixel art (no animation frames yet); the lab floor and some wall accents repeat noticeably at the fitted zoom; camera next-coverage and patrol overlays can still be busy in rooms with two cameras; tooltips appear after Godot's hover delay.

### M5A — Visual development and core gameplay layout (revision 2, 2026-11-27, approved)

**Revision 1 feedback (not approved):** characters and cameras too small; persistent labels and overlapping indicators cluttered; the interface felt cramped, like a debugging dashboard; the environment lacked depth and detail. The core gameplay layout was moved into M5A; complete menus and settings stay in M5D.

**Asset strategy:** proper PNG sprite sheets and tilesets in `assets/art/` (32 px per tile), imported by Godot as usual (lossless, no mipmaps; nearest filtering on the map). They are original: bootstrapped by `tools/art/generate_art.gd`, which paints them with shading, dithering and an outline pass; after that the PNGs are the source of truth and can be repainted in any pixel editor (layouts in `scenes/art/art_atlas.gd`). No external packs: none matched this style without provenance work and mixed looks. `tools/run_tests.ps1` now runs `--import` first, so fresh clones work.

**Implemented:**
- **Layered 3/4 environment (Server Room):** walls with caps and ribbed south faces (restrained cyan / violet neon strips, warning plates), server racks that rise above their tile with blinking LED bays, sliding doors seen from the front or the side with state lights, perforated floor and cable grates, ambient occlusion next to walls, contact shadows, and an additive light layer (rack glow, ceiling lamps, door lights, a faint glow around the player). Objects and characters are drawn row by row for depth; every footprint stays on its grid tile.
- **Characters:** 32 x 48 sprites in four directions (about 1.6x the previous height at the fitted view): armoured guard with crimson visor and rifle, a lying pose when down; hooded operative with cyan visor and scarf. Cameras: 24 px dome sprites per facing.
- **Layout:** fullscreen map; slim top status bar; compact bottom action bar; collapsible security comms (L) with log, guard roster and undo status; controls panel (H / F1, also during targeting). Zoom (wheel, + / -, 0) and pan (right / middle drag), following the player while zoomed.
- **Contextual indicators:** persistent guard, camera, door and player labels removed; hover tooltips; `?` / `!` / `Z` icons and an alert-state ring only when a guard is not patrolling; hover brackets. Patrol preview, targeting, objective markers and coverage overlays unchanged.
- No gameplay, rule or geometry change.

**Verification:** 246/246 automated tests (244 + 2 new: zoom and pan keep mouse picking exact; tooltips carry the removed labels). One test changed with the approved layout: `test_map_fits_baseline_window_without_overlap` now checks that the fitted map stays clear of the top and action bars and that every visible HUD element is inside the window (it previously required the map not to overlap the removed side panel). Screenshots at 1280 x 720, fitted and zoomed. Forced full redraw about 16 ms per frame; redraws happen on state changes, hover, zoom or pan and the 0.6 s LED blink.

**Limitations:** only the Server Room has the new environment; the rest is still flat placeholder art, so the map mixes styles. Objective markers (terminal, intel, extraction) are still placeholders. Character art is programmatic pixel art; a human pixel artist would add more nuance (animation frames are not included yet). Tooltips appear after Godot's standard hover delay. Godot warns once in the scaling tests when they resize the anchored map directly (harmless).

**Next (after approval):** extend the environment area by area (furniture per area, objective props for terminal, intel cabinet and extraction), then decide M5B / M5C.

### Handoff: M5A — Visual Development

- **State:** gameplay rules are complete through M4 and locked for M5A. 244 automated tests pass; the playable mission is the 24 × 18 research facility (`levels/research_facility.gd`); greybox and security levels are test fixtures.
- **Presentation code:** `scenes/main.gd` (HUD layout, input, log) and `scenes/map_view.gd` (all map drawing in 48-unit design space with one draw transform, D-28). Colours come from `scenes/palette.gd`. There are no sprites, animations or audio yet.
- **Constraints:** presentation only observes state and sends commands; animations must be driven by events and never change simulation results (ROADMAP M5 criterion 2); no colour-only indicators (GDD §10.4); the HUD must fit 1280 × 720 (`test_map_scaling`); text at least 8 px; scene tests read HUD labels (`_status_label`, `_intel_label`, `_log`), so keep those names or update the tests.
- **Visual backlog** (known issues below): 8 px tags at 28 px tiles; guard cones overlapping camera coverage; `?` marker under the player; no log scrollback; small `KO n` tag; busy patrol-preview and `HOLD` overlays at the minimum tile size.
- **Deferred to later M5 sub-stages:** mouse movement (D-24), camera zoom/pan, audio, replayability (D-13), scoring (D-12); comprehensive balancing is M5E (D-25, D-27, D-30).
- **To decide at M5A start:** M5 sub-stage split and M5A acceptance criteria; art direction and asset sources/licences; sprite and tile resolution against the 28 px baseline tile; whether new dependencies or asset tools are needed (approval required).

### M4 verification (2026-11-27)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`, leak detection) | Automated | **244 passed, 0 failed** (233 baseline + 11 new), no script errors, no leaks |
| Mutation checks | Automated | 2 of 2 caught: spotter not counted as an investigator (1 failed); undiscovered takedown visible to the commander (1 failed) |
| Commander vs. broadcast, 100 scenarios (`tools/evaluate_commander.gd`) | Automated | See below |
| Interactive play (TESTING.md §4, M4 checklist) | Manual | **Passed** (project owner, 2026-11-27) |

**Evaluation** (research facility; 62 guard-sighting and 38 camera-sighting incidents from the reference routes plus seeded careless play; three intruder stand-ins over 8 turns; ground truth used only for scoring):

| Incident | Responders (investigate + intercept) | Guards still patrolling | Captures: hide / evade / flee (broadcast → commander) |
|---|---|---|---|
| Guard sighting | 4.97 → 2.39 (1.42 interceptors) | 0 → 2.55 | 62 → 62 / 24 → 21 / 52 → 54 |
| Camera sighting | 5.61 → 2.47 (0.79 interceptors) | 0 → 3.13 | 30 → 30 / 9 → 8 / 31 → 28 |

Re-detection rates are within one scenario of the broadcast in every group. The commander halves the number of responding guards and keeps 2.5 – 3 guards on patrol, so one incident no longer empties the facility (tested: a Loading Dock camera sighting leaves the Research Lab guard on patrol), while capture outcomes stay within a few scenarios of the broadcast. A first version that placed interceptors on the routes to the extraction and terminal did worse against evading intruders (17 captures vs. 24); the area cordon replaced it.

### M4 design notes

1. **Hook:** the commander replaces the three report broadcasts in `GuardSystem.update_perception()` (discoveries first, then guard sightings, then camera reports, as before). Each report is planned against the current facility view, so later reports in the same update see earlier assignments.
2. **Information:** `SecurityCommander.view_guards()` exposes only id, position, facility-known state, task and task priority. Plans are stateless, so no rollback probe is needed; their effects are guard-state changes, already covered.
3. **Interceptors** use a new knowledge source, `InfoSource.COMMAND` (priority equal to sightings): discovery reports cannot pull them away; newer sightings can.
4. **Chokepoints:** doors, and straight one-tile passages without a detour within 8 steps. Vehicle-bay lanes qualify; aisles between desks or racks do not.
5. **Not implemented** (out of the approved scope): commander door locking, reinforcement by spawning, cadence or delayed directives (the commander answers each report at once).

### Known issues and limitations (M4)

- Capture outcomes are about equal to the broadcast (slightly lower against evading intruders after a guard sighting: 21 vs. 24 of 62); the gain is coordination and retained patrol coverage, not more captures against the simple stand-ins. Difficulty tuning belongs to M5E.
- Interceptors move at investigation speed (1 tile per activation) and are chosen only within 12 steps of an exit, so remote areas (e.g. the Loading Dock) may get no interceptor.
- The evaluation uses scripted intruder stand-ins over 8 turns; real-player effectiveness is judged in playtests.
- **Deferred verification:** the broadcast fallback after a *rejected* plan is covered by validator tests and by the disabled-commander path, but cannot be forced end-to-end in the live game code (the commander's own plans always validate). Add an end-to-end test if the planner gains a way to produce invalid plans.

### M4 LLM experiment (closed 2026-11-27)

**Decision:** no language-model commander. Rationale: the bundled model failed the quality gate (81 % valid directives, poor guard choice), its output is not reproducible across machines, and the measured problem (every guard converging) is solved deterministically without a 1.3 GB runtime and model. The approved offline-hybrid architecture (D-41, D-43, D-44) is withdrawn.

#### Proof-of-concept record (2026-11-27)

**Architecture evaluated:** offline hybrid commander. The engine is authoritative; a deterministic commander is always available; an optional local model runs in a bundled `llama-server` (127.0.0.1 only) and proposes directives that the engine validates. Inference is nonblocking; if no valid response is available when required, the deterministic directive is used without delay. Full (with model) and Lite (without) Windows distributions. Decisions D-41 – D-44.

**Proof of concept** (source, runtime, model and results kept outside the repository in `../llm-poc/`; the source in `../llm-poc/poc-source/`):
- Runtime: official llama.cpp `b12774` (= stable tag v1.1.0) Windows CPU x64 build; SHA-256 matches the GitHub release digest. Model: `ggml-org/Qwen3-1.7B-GGUF` Q4_K_M (llama.cpp maintainers' conversion of Qwen's weights; Qwen's own GGUF repo offers only Q8_0); SHA-256 matches the Hugging Face LFS hash at a pinned revision. Licences: Qwen3 Apache-2.0; llama.cpp MIT, with MIT, BSD-2, public-domain/Unlicense and Apache-2.0 (LLVM OpenMP) components. All redistributable with notices.
- 32 scenarios from the research facility (8 each: sighting, lost contact, discovery, disturbance), each a deterministic command sequence ending at a request point where no guard has contact. Both commanders get the same summary (authorized feed and facility-known state only); directives are validated and applied with the existing guard knowledge rule at the next enemy phase; ground truth is used only for scoring (8 enemy phases, a hiding and an evading player stand-in).

| Measure (Ryzen 7 9800X3D, 32 GB) | Result |
|---|---|
| Output parses (grammar-constrained) | 32/32 |
| Valid at application time | **26/32 (81 %)**; 6 named guards that were searching |
| Decision quality | Nearest available guard chosen 3/32; always `investigate`, never `maintain`; 15 dispatches when no guard was available |
| Tactical effect (evading player) | No measurable gain: detected 27/32 vs. 28/32 baseline vs. 27/32 no commander; the baseline itself detects earlier than no commander in only 2/32 |
| Latency, compact output (~37 tokens), 8 / 2 threads | p50 1.67 / 2.76 s; p95 1.94 / 3.29 s; server start about 1 s |
| Memory (context 2048, prompt RAM cache off) | about 2.1 GB peak (3 – 4.3 GB with default server settings) |
| Determinism | Identical run to run only with prompt caching off (about 0.4 s slower); differs across thread counts (3/32) |
| Size | Runtime about 46 MB (server, libraries, CPU variants) + model 1.28 GB |

**Findings:** structured output is reliable, latency is acceptable on this machine, and size and licensing fit the Full/Lite plan. Decision quality is not: the 1.7B model ignores availability rules and does not choose sensible guards, so it fails the ≥ 99 % validity gate. More importantly, existing broadcast reports already pull guards to every incident, so even a sensible deterministic commander barely changes outcomes with one-shot dispatch directives. No larger model was evaluated: the evaluation could not show a benefit for any commander.

### M3C.3 review and closure (2026-11-27)

Revised scope: confirmed gameplay defects and material exploits only. Outstanding items reviewed:

| Item | Assessment | Blocks M4? | Recommendation |
|---|---|---|---|
| D-25 line-of-sight capture delay | Potential exploit recorded in the M2 review; never observed in playtests (M2 – M3C.2). It follows the approved capture rule (D-05); changing it is a fairness/balance decision. The M4 commander does not depend on capture timing. | No | Move to M5E; reopen as a defect if a playtest shows it materially |
| D-27 quiet movement cost, D-30 difficulty targets | Balancing, not defects | No | Move to M5E |
| Preview reveals full patrol schedules (M3C.2) | Difficulty question | No | M5E |
| Visual issues (8 px tags, cone/coverage overlap, `?` under the player, log without scrollback, KO tag size) | Presentation polish | No | M5 |
| Guards converge on the same reported tile | Coordination is commander territory | No | M4 |
| Performance re-checks on the large map (`valid_targets`, route tool) | Done in M3C.1: research facility measured at about 1 ms | No | None (closed) |

No confirmed gameplay defects and no confirmed material exploits are open. **M3C.3 closed without implementation** (approved by the project owner, 2026-11-27). No code changed.

### M3C.2 verification (2026-11-26)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`, leak detection) | Automated | **233 passed, 0 failed** (197 baseline + 36 new), no script errors, no leaks |
| Primary route (`test_research_route`) | Automated | Regenerated: 133 commands, 45 turn ends; equipment-free, never Confirmed Intrusion, identical on replay, wins through the main scene, intel not collected |
| Optional-objective route | Automated | 144 commands: collects the intel and wins; also undetected and equipment-free (more than D-39 requires) |
| Patrol forecast = actual | Automated | Exact for a mixed schedule (14 activations) and for all six research-facility guards (8 activations, real doors) |
| Mutation checks | Automated | 2 of 2 caught: no perception update after rotation (2 failed); pingpong without reversal (2 failed) |
| Windowed launch at 1280 × 720; screenshots | Semi-automated | HUD fits (separators removed, single-line interaction buttons); preview, ROT cameras, next-coverage outlines, intel cabinet, banner and `[RESULT]` line legible |
| Performance | Automated | Research enemy phase 0.35 / 0.63 ms (mean / max); windowed frame with the preview on and forced redraw 7.9 ms |
| Interactive play (TESTING.md §4, M3C.2 checklist) | Manual | **Passed** (project owner, 2026-11-27): "feels fine for now". Readability, the OFF ROUTE label and the intel flow checked in a real window |

### M3C.2 design notes and deviations

1. **CAM2 relocated** from the Storage west wall (0,8) to the Storage / Security Office wall (4,6), rotating down (Storage) and up (Office). A rotating camera on the west wall would only have swept Storage; on the shared wall it puts the optional objective under part-time watch, so collecting the intel needs timing. The primary route was regenerated around it.
2. **Rotating cameras:** CAM2 (4,6) down/up, CAM3 (11,6, range 3) down/up, CAM5 (16,16) right/left; CAM1 and CAM4 stay stationary. The rotation step runs after all guard activations and incapacitation timers and before alert decay; perception (including discovery) is re-evaluated at once.
3. **Patrol schedules:** the stop lasts `max(wait, looks)` activations; looks come first and the last look facing is held. A stop begins only on arrival while patrolling; leaving patrol cancels it. All six facility guards now stop somewhere: 2 back-and-forth routes, 4 loops (3 with look-arounds).
4. **Forecast:** the same patrol function runs on a copy with side-effect-free step/face callables; doors are opened virtually (one movement), other actors are ignored. The preview shows 6 activations for every patrolling guard (a presentation constant, not a rule) rather than a selected guard on hover.
5. **Intelligence:** noise radius 1 (as the terminal, `intel_noise`); the `intel` event is player-only (not authorized), although the noise can still be heard. Collection commits movement history.
6. **HUD:** to stay within 1280 × 720 the two right-panel separators were removed, interaction buttons became single-line (`Term [E] 2AP`, `Intel [I] 2AP`, `Door [Q] 1AP`), and *Undo Move* became *Undo*. The results line is logged once per mission end, also when the end is reached through direct core calls.

### M3C.2 known issues and limitations

- The preview reveals full patrol schedules; whether that makes the facility too easy is a balancing question for M5E (D-30).
- The forecast assumes no interference. Guard-to-guard blocking or a door closed by the player can make a guard deviate from it; the preview is exact only while nothing interferes.
- The intel route was found with hand-chosen waypoints (CLAUDE.md), like the primary route.

### M3C.1 closure

M3C.1 approved and committed `4520118` (`feat: implement M3C.1 facility expansion`), pushed to `origin/main` (2026-11-26).

### M3C.1 verification (2026-11-26)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`, leak detection) | Automated | **197 passed, 0 failed** (181 baseline + 16 new), no script errors, no leaks |
| Reference route replay (`test_research_route`) | Automated | 109 commands: equipment-free, never Confirmed Intrusion, identical on replay, wins through the real main scene |
| Mutation checks (map scaling) | Automated | 2 of 2 caught: mouse picking rounding instead of flooring (4 tests failed); fitting to width only (2 failed) |
| Windowed launch at 1280 × 720; screenshots | Semi-automated | The 24 × 18 map draws at 28 px per tile beside the full HUD with no overlap; markers, doors, cameras and coverage legible; targeting works |
| Interactive play (TESTING.md §4, M3C.1 checklist) | Manual | **Passed**: the expanded facility adds difficulty and tactical pressure (feedback below) |

### M3C.1 performance (measured with `tools/measure_performance.gd`, 2026-11-26)

| Operation | Greybox, mean ms | Research facility, mean / max ms |
|---|---|---|
| Build mission (incl. initial perception) | 0.08 | 0.19 / 0.26 |
| Perception update (6 guards, 5 cameras, discovery) | 0.003 | 0.008 / 0.013 |
| Full enemy phase (all guard activations) | 0.08 | 0.37 / 0.68 |
| Longest guard path (spawn → farthest tile) | 0.24 | 0.75 / 1.11 |
| Decoy target scan, whole map | 0.34 | 1.17 / 1.60 |
| All vision and camera overlays (per redraw) | 0.16 | 0.82 / 0.90 |
| Windowed frame with forced full map redraw | — | 6.0 ms per frame (about 165 fps) |

Costs grow roughly with map area and stay around one millisecond, so no optimisation was needed and nothing was weakened. A test enforces a 50 ms budget for enemy phase, targeting and overlays. **Route search** is the only expensive operation: on the research facility, plain best-first search did not finish in reasonable time. The tool gained a cloning search and a waypoint (legs) mode; the reference route took about 10 s in legs mode. It stays outside the regression suite.

### M3C.1 playtest feedback (project owner, 2026-11-26)

| Observation | Follow-up |
|---|---|
| The expanded facility provides increased difficulty and tactical pressure. | None for M3C.1; further difficulty balancing deferred to M5E (D-30) |

### M3C.1 design notes

1. **Layout:** three bands of three areas (see GDD §8.7). Connections are 8 doors plus 4 one-tile gaps, and no single connection is required for either objective (tested).
2. **Three camera placements were corrected during route validation,** because each made undetected completion impossible:
   - **Server Room door moved from (12,6) to (9,6).** The Atrium camera saw the only tile from which (12,6) can be opened as soon as the door opened.
   - **CAM4 (Break Room) moved to (23,10) and given range 4.** At (23,8) it watched the lab-door approach; at range 5 it watched the Break Room's top row, the only way west past the tables.
   - **CAM3 (Atrium) given range 3.** At range 5 all three entrances to the south-east (Loading Dock door, Atrium–Maintenance gap, Break Room–Vehicle Bay gap) were watched.

   CAM3 at range 3 forms a "camera curtain" down the Atrium's centre column. The Maintenance gap can be reached only from the Atrium's east half, so the stealth route enters the lab through the Server Room and leaves through the Break Room. The Loading Dock–Maintenance door and the Break Room–Vehicle Bay gap stay watched.
3. **Map presentation (D-28):** all drawing stays in 48-unit design space with a single transform. Tiles are whole pixels between 16 and 64 px, and text has an 8 px minimum. The guard list shows two guards per line, and the bottom panel has a fixed 144 px height so the map never resizes as the log fills. At 1280 × 720 the layout is exactly 48 + 516 + 144 px plus separators.
4. **Level selection:** `main.gd` plays the research facility by default; `level_id` selects fixtures (scene tests use `"security"`).
5. **The Security Office** had no objective in M3C.1 (it holds the optional intelligence since M3C.2); it is reachable only through Storage.

### M3B closure

**M3B — Facility security: complete** (committed `fee7363`). 181 automated tests; manual verification passed (2026-11-26).

### M3B verification (2026-11-26)

| Check | Type | Result |
|---|---|---|
| Headless suite (`tools/run_tests.ps1`, with leak detection) | Automated | **181 passed, 0 failed** (133 earlier tests, 2 adapted, + 48 new), no script errors, no leaks |
| Mutation checks | Automated | 7 of 7 caught (one test strengthened first; see TESTING.md §2.1.5) |
| Undetected route on the security facility (`find_stealth_route.gd -- security`) | Automated | Found: 30 commands, alert never Confirmed, no equipment; replayed and verified by a test |
| Windowed launch; screenshots of start, door targeting and camera sighting | Semi-automated | Alert indicator, door states, camera markers and coverage, door targeting and security log render correctly. A clipped log line was found and fixed (log reduced to 5 lines) |
| Interactive play (TESTING.md §4, M3B checklist) | Manual | **Passed**: security systems work correctly; playtest feedback recorded below |

### M3B design notes: implementation interpretations

Where D-08 to D-11 were silent, these choices were made and recorded in GDD §8. **M3B review (2026-11-26): the six implementation decisions in the completion report were approved** (items 1, 3, 4, 5, 6 and 8 below; item 2 is D-35, also approved).
1. **Decay timing:** a phase is uneventful when no qualifying incident occurred since the previous evaluation and no guard was investigating or searching at the start or end of the phase. The enemy phase right after a player-phase incident is therefore never uneventful. Qualifying incidents: noise responses, guard sightings, camera sightings, discoveries.
2. **Confirmed search budget 5 also applies to Investigate,** because D-26 ties Investigate to Search's budget (D-35, approved).
3. **Camera re-reports:** an observation is new when the camera starts seeing the player again or the player is on a different tile. While in view, a moving player is therefore reported tile by tile (direct observation).
4. **Camera report receivers:** every active guard not currently seeing the player, including searching guards (newer player information).
5. **Discovery report receivers:** patrolling guards and investigators whose knowledge came from noise, discovery or recovery. Pursuing guards, searching guards and investigators acting on a sighting or camera report keep their contact. Implemented with a new `info_source` on guard knowledge.
6. **Guards opening doors make no noise;** D-10 specifies door noise for player interactions only.
7. **Door noise is emitted after the door changes,** so closing a door also stops its own noise.
8. **Security feed:** player door events are reported by a "door sensor" without actor identity. Equipment use and incapacitation are player-only until discovered.
9. **Cameras are wall-mounted** and never occupy floor. Guard patrol waypoints may not be door tiles.
10. **The playable mission moved to `levels/security_facility.gd`;** the original greybox stays the `Mission.new()` default and regression fixture.
11. **The event log shows 5 lines** (was 6) so the bottom panel fits at 1280 × 720 with security messages.

### M3A.1 closure

**M3A.1 — Four-AP budget and movement rollback: complete** (committed `e8322f5`). 133 automated tests; manual verification passed (2026-11-25).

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
- [x] Manual M3B play-through passed; M3B committed and pushed (`feat: implement M3B facility security`).
- [x] D-35 approved.
- [x] Manual M3C.1 play-through passed; M3C.1 committed and pushed (`feat: implement M3C.1 facility expansion`).
- [x] M3C.2 decisions D-29 and D-36 – D-40 approved (2026-11-26).
- [x] Manual M3C.2 play-through passed; M3C.2 committed and pushed (`feat: implement M3C.2 gameplay depth`).
- [x] Roadmap revised: M3C.3 limited to confirmed defects and material exploits; comprehensive balancing moved to M5E.
- [x] M3C.3 closed without implementation (approved 2026-11-27).
- [x] M4 architecture approved (offline hybrid commander, D-41, D-43, D-44); initial PoC done.
- [x] LLM experiment closed; M4 revised to a deterministic security commander (2026-11-27).
- [x] Manual M4 play-through passed; M4 committed and pushed (`feat: implement deterministic security commander`).
- [ ] Define the M5 sub-stages and the M5A acceptance criteria before starting M5A.
- [ ] Resolve M3C decisions: D-27 – D-30.

### M2 playtest feedback (project owner, 2026-11-25)

| Observation | Follow-up |
|---|---|
| Difficulty feels slightly too easy. | M3C difficulty adjustment (D-30); reassess after equipment and security systems exist. |
| Quiet movement at 2 AP per tile may need rebalancing. | D-27 (M3C). Until then the cost stays 2 AP. |
| Guard behavior is generally fair, but patrol prediction could be improved. | D-29 (M3C): readability aids for patrol routes. |
| The current 12 × 10 map feels too small. | M3C: new 20 × 16 map (D-28); the greybox stays as a test fixture. |
| The HUD has enough information but needs substantial visual polish. | M5 visual/interface pass. |
| Gameplay depth to be reassessed after tactical equipment and security systems. | Review at the end of M3B and again in M3C. |

Potential exploit (D-25): repeatedly breaking line of sight grants a new reaction turn each time and can delay capture indefinitely. Retained provisionally; must be addressed or accepted in balancing (M5E; reopened in M3C.3 only if confirmed as material).

### Known issues and limitations (M3C.1)

- At 28 px tiles the smallest text tags (guard state, door state, "TERM") are at the 8 px minimum: readable, but tight. Final readability and zoom/pan belong to M5.
- Wide window shapes leave empty margins around the centred map; that is deliberate, because the grid keeps square tiles.
- The reference route was found with hand-chosen waypoints. Route search on large maps needs such guidance, and the plain modes are practical only on the small fixtures.

### M3B playtest feedback (project owner, 2026-11-26)

| Observation | Follow-up |
|---|---|
| Cameras and the other security systems work correctly. | None |
| The facility is still too easy to navigate. | M3C.1: larger, more populated facility |
| Wants a larger, more populated environment with more obstacles, more tension and meaningful tactical decisions. | M3C.1 (24 × 18, 6 guards, 5 cameras, 8 doors); M3C.2 patrol variety, rotating cameras, objectives |
| Keep 4 AP; don't reduce flexibility prematurely. | 4 AP preserved; balance in M5E |

### Known issues and limitations (M3B)

- Guard cones and camera coverage overlap visually where both apply; both patterns stay visible, but the overlap is busy (M5 polish).
- The alert *reason* is shown in the event log and the indicator tooltip, not permanently on screen.
- Guards never close doors and never re-lock them; the facility's door state only moves toward open unless the player closes doors. This follows D-10 (no automatic locking).
- Several guards can converge on the same reported tile; there is no coordination beyond deterministic ID order (M4 commander territory).
- `find_stealth_route.gd` keeps cloned missions in memory; fine at 12 × 10 (about 91 s), to be re-checked on the 20 × 16 map.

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
| ~~D-05~~ | **Resolved (M2):** capture requires a pursuing guard, orthogonal adjacency at activation start, visibility, and a player phase since the newest detection; moving adjacent never captures immediately; capture ends and locks the mission. **Superseded by D-45 in M5E (2026-11-28).** | — | — |
| ~~D-06~~ | **Resolved (M3A), revised (M3A.1):** takedown 2 AP, 3 enemy phases, unlimited, silent; orthogonal rear adjacency (tile opposite facing) with the player outside the guard's current vision cone; eligible against Patrol, Investigate and Search guards (earlier awareness or suspicion does not matter); Pursue and Incapacitated guards ineligible; invalid attempts cost nothing; irreversible for movement rollback. *(M3A version: only unaware patrolling guards.)* | — | — |
| ~~D-07~~ | **Resolved (M3A):** decoy 2 charges, 1 AP, Manhattan 4, line of sight to a valid unoccupied floor tile, noise radius 5 at the target; stun 1 charge, 2 AP, Manhattan 2, line of sight, any active guard state, 2 enemy phases, noise radius 2 at the target; equipment noise is never a sighting. | — | — |
| ~~D-08~~ | **Resolved (M3B):** Normal → Suspicious on a guard's noise response; Suspicious → Normal after 2 consecutive uneventful enemy phases with no investigations/searches (reset by new incidents); Confirmed Intrusion on guard/camera sighting or discovery, persistent until restart, search budget 3 → 5, no movement or vision change, no knowledge granted; level and reason in HUD and log. | — | — |
| ~~D-09~~ | **Resolved (M3B):** stationary wall cameras (configurable position, facing, range 5, FOV 90°), shared perception and coverage rule, immediate detection, walls/closed doors occlude, never move/capture/disable; sighting escalates to Confirmed and reports the observed tile; duplicate observations suppressed; reports are not detection; irreversible for rollback. Rotating cameras and disabling deferred. | — | — |
| ~~D-10~~ | **Resolved (M3B):** open/closed/locked doors; player open/close 1 AP, orthogonal adjacency, noise 2 at the actor's tile, explicit, invalid/locked free, cannot close an occupied doorway, irreversible; closed/locked block movement, vision, noise with immediate updates; guards open unlocked doors (1 allowance) then enter (another), leave them open, never pass locked doors. No automatic locking; commander locking is M4. | — | — |
| ~~D-11~~ | **Resolved (M3A recovery, M3B discovery):** Incapacitated state and recovery as in M3A; active guards and cameras discover incapacitated guards in sightline after movement, rotation, incapacitation and door changes; discovery escalates to Confirmed and reports the incapacitated guard's tile only; one incident per episode (new episode after recovery); discovery reports never override player observations. | — | — |
| D-12 | Loss conditions beyond capture; mission scoring/rating | Capture only; no score | M5 |
| D-13 | Replayability mechanism within a single mission | Seeded variants of patrol routes/camera timing, deterministic per seed | M5 (map data may need it earlier) |
| ~~D-14~~ | **Resolved (M2):** sequential activation in stable ID order; patrol 1, investigate 1, pursue up to 2, search up to 2 tiles; no overlapping actors; deterministic blocked-path handling with bounded retries. | — | — |
| ~~D-15~~ | **Resolved (M4, 2026-11-27):** the deterministic commander answers each authorized incident report immediately (no cadence or queue); reinforcement reassigns existing guards only (2 investigators per sighting, 1 per discovery, up to 2 interceptors). | — | — |
| ~~D-41~~ | **Withdrawn (2026-11-27):** bundled `llama-server` runtime; LLM experiment closed. | — | — |
| ~~D-42~~ | **Resolved (2026-11-27):** no local model. Qwen3-1.7B Q4_K_M failed the PoC gate; the deterministic commander is used instead. | — | — |
| ~~D-43~~ | **Withdrawn (2026-11-27):** Full/Lite distributions; a single standard Windows export (M6). | — | — |
| ~~D-44~~ | **Withdrawn (2026-11-27):** nonblocking inference policy; the deterministic commander runs synchronously. | — | — |
| D-45 | **Implemented and approved after playtest (M5E, 2026-11-28):** an active guard, in any state, captures the player at once when the player is on the tile directly in front of it (orthogonally adjacent, in its facing direction). The check runs at the end of every perception update: after each player step and action, each guard step, door opening or turn, recovery and camera rotation. There is no grace period. Side, rear and diagonal contact never capture. The rule replaces D-05 completely: with a 90° cone the only adjacent tile a guard can see is its front tile, so the old rule was a delayed subset of this one. GDD §6.6. | — | — |
| ~~D-46~~ | **Implemented (M5D, 2026-11-28):** restart confirmation. Restarting a mission in progress (R or the Restart button) asks for confirmation, so an accidental press next to WASD does not discard the run; restarting after the mission has ended needs no confirmation. | Implement with the M5D menus | M5D |
| ~~D-16~~ | **Superseded (M4 revision, 2026-11-27):** no backend, no hosted service, no keys; local runtime per D-41. | — | — |
| ~~D-17~~ | **Superseded (M4 revision, 2026-11-27):** no Gemini; local model choice is D-42. | — | — |
| ~~D-18~~ | **Resolved (M1):** lightweight, dependency-free Godot headless runner. | — | — |
| ~~D-19~~ | **Resolved (M1):** 12 × 10 map, 48 px tiles, resizable 1280 × 720 baseline window. | — | — |
| ~~D-20~~ | **Resolved (M1):** display name "Blacksite: Tactical Heist"; `blacksite/` is the repository root; GitHub repo `blacksite-tactical-heist`, private (created 2026-11-25). | — | — |
| ~~D-21~~ | **Resolved (M2):** noise is local; confirmed sightings broadcast location and turn to active guards; a report is not detection and receivers investigate; no hidden coordinates in planning; older reports never overwrite newer. Cameras: M3. | — | — |
| ~~D-22~~ | **Resolved (M1):** orthogonal adjacency, explicit initiation, 2 AP, single action, acquired once. Terminal tile is impassable. | — | — |
| ~~D-23~~ | **Resolved (M2):** walk 1 AP/1 tile; quiet 2 AP/1 tile; sprint 2 AP for up to 3 tiles in one direction; validated before charging; per-step collision, noise and detection; explicit mode controls. | — | — |
| ~~D-24~~ | **Resolved (M1 review):** keyboard movement and HUD controls are sufficient for M1; mouse-based movement is deferred to M5. **Implemented in M5D** (GDD §10.9): clicks issue the same validated step commands. | — | — |
| ~~D-25~~ | **Resolved by D-45 (M5E, 2026-11-28):** no detection grants a reaction turn before capture any more, so repeatedly breaking line of sight no longer delays capture. | — | — |
| ~~D-26~~ | **Resolved (M2 review):** Investigate uses the same 3-activation look-around budget as Search. | — | — |
| ~~D-27~~ | **Resolved (M5E, 2026-11-28):** quiet movement stays at 2 AP per tile, silent (retained by decision after the M5E playtest). | — | — |
| ~~D-28~~ | **Resolved (M3C.1):** responsive map scaling. The map fills the centre area with whole-pixel tiles (16–64 px; 28 px for 24 × 18 at 1280 × 720), markers and overlays scale together, text has an 8 px minimum, drawing and mouse use the same conversion, and the logical grid never changes. No clipping or HUD overlap. Camera controls and interface redesign deferred to M5. | — | — |
| ~~D-29~~ | **Resolved (M3C.2):** on-demand patrol preview (P / button) of scheduled routes, next waypoints and upcoming waypoint behaviour; patrolling guards only, investigating/searching/pursuing guards marked OFF ROUTE. | — | — |
| ~~D-30~~ | **Closed (M5E, 2026-11-28):** no numeric difficulty targets adopted; the current balance (guard speeds, patrol preview, equipment) was accepted after the M5E playtest. Reference routes: 46 turns (primary), 43 (with intel). | — | — |
| ~~D-35~~ | **Resolved (M3B review):** at Confirmed Intrusion both Search and Investigate get a 5-activation look-around budget. | — | — |
| ~~D-36~~ | **Resolved (M3C.2):** three existing cameras rotate through 2–3 configured cardinal facings, one step at the end of each enemy phase; the next facing is displayed; coverage and detection are re-evaluated immediately after rotation; detection during player movement stays immediate; two cameras stay stationary. | — | — |
| ~~D-37~~ | **Resolved (M3C.2):** per-waypoint `wait` and `look` stops, loop or back-and-forth (`pingpong`) routes, deterministic, movement allowances unchanged; a mixture applied to all six facility guards. | — | — |
| ~~D-38~~ | **Resolved (M3C.2):** optional security intelligence in the Security Office; explicit orthogonally adjacent interaction for 2 AP; once per mission, irreversible; status in HUD and mission results; primary victory unchanged; scoring deferred (D-12). | — | — |
| ~~D-39~~ | **Resolved (M3C.2):** a verified undetected, equipment-free route for the primary objective is required; the optional objective must be achievable but need not be risk-free. | — | — |
| ~~D-40~~ | **Resolved (M3C.2):** cameras rotate only in the enemy phase and existing undo restrictions are kept; camera state is in the probe; intel collection is an irreversible boundary. | — | — |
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
| M3A.1 | Complete (incl. takedown amendment); 133/133 automated tests; manual verification passed; committed `e8322f5` and pushed (`feat: implement M3A.1 four-AP budget and movement rollback`) | 2026-11-25 |
| M3B | Complete; 181/181 automated tests; manual verification passed; committed `fee7363` and pushed (`feat: implement M3B facility security`) | 2026-11-26 |
| M3C.1 | Complete; 197/197 automated tests; manual verification passed; committed `4520118` and pushed (`feat: implement M3C.1 facility expansion`) | 2026-11-26 |
| M3C.2 | Complete; 233/233 automated tests; manual verification passed; committed `5137e40` and pushed (`feat: implement M3C.2 gameplay depth`) | 2026-11-27 |
| M3C.3 | Closed without implementation: no confirmed defects or material exploits; balancing moved to M5E | 2026-11-27 |
| M4 | Complete (deterministic security commander); 244/244 automated tests; manual verification passed; committed `2a7376c` and pushed (`feat: implement deterministic security commander`) | 2026-11-27 |
| M5A | Complete (layered pixel art for the whole facility, fullscreen layout, zoom/pan, tooltips, Space ends the turn); 246/246 automated tests; manual playtest passed; committed `03dede7` and pushed (`feat: implement M5A visual development and gameplay layout`) | 2026-11-27 |
| M5B | Complete (animations and effects; contextual E interaction, Q patrol preview, stepping over downed guards); 259/259 automated tests; manual playtest passed; committed `91a38bb` and pushed (`feat: implement M5B animations and interaction refinements`) | 2026-11-27 |
| M5C | Complete (layered music, ambience, effects and interface sounds; Music / Ambience / SFX buses); 266/266 automated tests; audio playtest passed; committed `e9e2fc1` and pushed (`feat: implement M5C sound and atmosphere`) | 2026-11-28 |
| M5D | Complete (menu shell, briefing, pause, results, display / audio settings, How to Play, restart confirmation D-46, mouse movement D-24, key remapping); 286/286 automated tests; manual playtest passed; committed `1890978` and pushed (`feat: implement M5D menus, settings and controls`) | 2026-11-28 |
| M5E | Complete (front-tile capture D-45, minimal HUD, radial action wheel, contextual takedowns, capture warning and safe mouse paths, mouse-only play, briefing and field manual); 301/301 automated tests; manual playtest passed; committed and pushed (`feat: implement M5E capture revision and gameplay UX`) | 2026-11-28 |
