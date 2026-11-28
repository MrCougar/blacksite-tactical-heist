# Blacksite: Tactical Heist — Roadmap

Status: M0, M1, M2, M3A, M3A.1, M3B, M3C.1 and M3C.2 complete (2026-11-27). M3C.3 closed without implementation (no confirmed defects or material exploits); comprehensive balancing moved to M5E. M4 (deterministic security commander), M5A and M5B complete. The local-LLM experiment is closed. M5C, M5D and M5E complete. Final visual polish complete (garage vehicle artwork). M6: v1.0.0 release candidate built and verified; publication (docs, licence, tag) pending approval. M3C is split into M3C.1, M3C.2 and M3C.3. M3 is split into M3A, M3A.1, M3B and M3C. No fixed release deadline; priority is a complete, reliable game with steady progress.

Each milestone must be **independently testable**: its acceptance criteria are verified by automated headless tests where possible and by the manual checklists in [TESTING.md](TESTING.md). A milestone is not complete until its criteria pass, [PROGRESS.md](PROGRESS.md) and [CHANGELOG.md](../CHANGELOG.md) are updated, and any rule changes are in [GDD.md](GDD.md).

Decisions marked [D-xx] (see PROGRESS.md) listed under a milestone must be resolved **before** that milestone's implementation of the affected feature.

---

## Dependency overview

```
M0 ─► M1 ─► M2 ─► M3A ─► M3A.1 ─► M3B ─► M3C.1 ─► M3C.2 ─► M3C.3 ─► M4 ─► M5 (… M5E) ─► M6
                                  └──────────────────►┘   (M5 art/audio can start after M3B rules stabilize)
```

| Milestone | Depends on | Blocking decisions |
|---|---|---|
| M1 | M0 | D-01, D-18, D-19, D-20, D-22 (all resolved) |
| M2 | M1 | D-02, D-03, D-04, D-05, D-14, D-21, D-23 (all resolved) |
| M3A | M2 | D-06, D-07, D-11 (recovery part), D-31, D-32 (all resolved) |
| M3A.1 | M3A | D-33, D-34 (resolved) |
| M3B | M3A.1 | D-08, D-09, D-10, D-11 (all resolved) |
| M3C.1 | M3B | D-28 (resolved) |
| M3C.2 | M3C.1 | D-29, D-36, D-37, D-38, D-39, D-40 |
| M3C.3 | M3C.2 | — (closed without implementation) |
| M4 | M3C.3 | D-15 (resolved) |
| M5 | M3C.3 (rules), M4 (commander UI) | D-12, D-13; M5E: D-25, D-27, D-30 |
| M6 | M5 | — |

---

## M0 — Pre-production and project foundation

**Scope:** documentation, environment verification, repository hygiene. No gameplay code.

Acceptance criteria:
- [x] README, CLAUDE.md, GDD, ARCHITECTURE, ROADMAP, TESTING, PROGRESS, CHANGELOG exist and are mutually consistent.
- [x] Godot version, renderer, headless execution and Git configuration verified and recorded in PROGRESS.md.
- [x] `.gitignore` excludes engine caches, local environment files, credentials and build artifacts.
- [x] Unresolved decisions recorded with IDs.

---

## M1 — Grid, movement, AP, turns, objectives, extraction, restart

**Scope:** 12 × 10 handcrafted greybox map, MissionMap, MissionState, ActionSystem (walk, terminal), TurnManager (player phase + distinct empty enemy phase, explicit end turn), MissionRules (files → extraction win, post-victory lock), restart, headless test runner, greybox map view and HUD. **Quiet movement and sprint moved to M2**, since they differ from walking only by noise.

Acceptance criteria (A = automated test, M = manual/graphical check):
1. Main scene launches successfully. (A: headless scene instantiation; M: windowed launch)
2. Player spawns at the correct tile. (A)
3. Valid movement costs exactly 1 AP. (A)
4. Invalid movement (wall, terminal, out of bounds, non-orthogonal, 0 AP) does not change position or consume AP. (A)
5. AP never becomes negative. (A)
6. Ending a turn replenishes AP and increments the turn counter. (A)
7. Unused AP does not carry over. (A)
8. Terminal interaction fails when out of range (including diagonal) or when AP is insufficient. (A)
9. Successful terminal interaction costs exactly 2 AP. (A)
10. Repeated terminal interaction does not reacquire the objective or consume AP. (A)
11. Extraction fails before the objective is acquired. (A)
12. Extraction succeeds after the objective is acquired. (A)
13. Gameplay actions are rejected after victory. (A)
14. Restart restores position, AP, turn count and objective state. (A)
15. The HUD reflects the authoritative gameplay state. (A: label text vs state; M: visual readability)
16. The headless test runner runs via one documented command and exits non-zero on failures or script errors. (A: verified with deliberate failures)

---

## M2 — Guards, pathfinding, vision, detection, pursuit, capture

**Scope:** Pathfinder, Perception, GuardAI (patrol, investigate, pursue, search), NoiseSystem for player actions, **quiet movement and sprint (moved from M1)**, guard activation in the enemy phase, sighting reports, capture and defeat, vision-cone rendering with non-color indicators, event-log feedback. Two guards added to the greybox level; layout unchanged.

Acceptance criteria (A = automated test, M = manual check). Test file in brackets.
1. All M1 tests still pass, unmodified. (A: the 31 M1 tests)
2. Guards follow deterministic patrol routes. (A: `test_guards` exact position sequence)
3. Guards respect obstacles, map boundaries and actor occupancy. (A: `test_guards` 48-phase invariants, corridor head-on test, `test_movement_modes` player blocked by guard)
4. Vision range, cone boundaries and occlusion behave correctly. (A: `test_perception`, including symmetry over all floor pairs and overlay = detection)
5. Visual detection initiates pursuit. (A: `test_guards`)
6. Noise initiates investigation without revealing hidden player movement. (A: `test_noise`)
7. Quiet movement generates no noise. (A: `test_noise`)
8. Sprint costs 2 AP for 1–3 tiles and stops when newly detected, without refund. (A: `test_movement_modes`)
9. Guards pursue observed positions and search last known positions. (A: `test_guards`)
10. Searches terminate, including for unreachable destinations. (A: `test_guards`)
11. Shared sightings do not grant omniscient tracking; older information never overwrites newer. (A: `test_guards`, including the hidden-position test)
12. Capture respects adjacency, visibility and the player's reaction opportunity. (A: `test_capture`)
13. Moving adjacent does not cause immediate capture. (A: `test_capture`)
14. Capture triggers defeat and locks gameplay. (A: `test_capture`, `test_main_scene`)
15. Restart restores every relevant system. (A: `test_stealth_and_replay`, `test_main_scene`)
16. Identical action sequences produce identical outcomes. (A: `test_stealth_and_replay`, two sequences, full state and event log)
17. The mission is completable without detection. (A: `test_stealth_and_replay` reference route)
18. Guard facing, vision, states and feedback are readable, and distinguishable without color. (M: TESTING.md §4, M2 checklist)

---

## M3 — Split into M3A, M3B and M3C (revised after M2 review)

M3 is delivered as three independently testable sub-milestones, in order. Each closes with its own manual verification and commit.

### M3A — Equipment, player abilities, incapacitation and recovery

**Status:** complete (2026-11-25); manual verification passed.

**Scope:** noise decoy, stun device, nonlethal takedown, charges and targeting mode, Incapacitated guard state and recovery, equipment HUD and log events. Built on the greybox map and test fixtures. No cameras, doors, alert levels or discovery (M3B).

Acceptance criteria (A = automated test, M = manual check):
1. All 72 M2 tests pass. (A: unmodified)
2. Equipment starts with the correct inventory. (A: `test_equipment`)
3. Valid equipment actions consume the specified AP and charges. (A: `test_equipment`)
4. Invalid actions consume neither AP nor charges. (A: `test_equipment`, every rejection path)
5. Cancelling targeting does not modify authoritative state. (A: `test_targeting_ui`)
6. Decoys generate noise at the selected location (radius 5). (A: `test_equipment`)
7. Decoy investigation does not reveal the player's hidden position. (A: `test_equipment`)
8. Stun works against every active guard state. (A: `test_equipment`)
9. Takedowns reject ineligible guards (position, state, awareness, already incapacitated). (A: `test_equipment`)
10. Incapacitated guards cannot move, detect, hear, receive reports or capture. (A: `test_incapacitation`)
11. Incapacitation durations are exact, including the final-phase boundary. (A: `test_incapacitation`)
12. Incapacitated guards keep blocking movement. (A: `test_incapacitation`)
13. Guards recover into Search without hidden information. (A: `test_incapacitation`)
14. Targeting controls cannot accidentally end the turn. (A: `test_targeting_ui`)
15. Restart restores all inventory and guard states. (A: `test_incapacitation`, `test_targeting_ui`)
16. Equipment remains optional for mission completion. (A: reference route uses none)
17. Identical action sequences produce identical outcomes. (A: `test_incapacitation`)
18. Targeting, equipment HUD and incapacitated guards are readable and usable by keyboard and mouse. (M: TESTING.md §4, M3A checklist)

### M3A.1 — Four-AP budget and restricted movement rollback

**Status:** complete (2026-11-25); manual verification passed.

**Scope:** default AP 3 → 4 (configurable; all other costs and values unchanged); turn-local undo of safe walk/quiet/sprint movements, with irreversible boundaries determined from authoritative state; Undo Move button, Ctrl+Z and status text; an extension point for future irreversible systems. **Amendment:** takedown eligibility widened (D-06 revised). No other balance changes.

Acceptance criteria (A = automated, M = manual). Tests in `test_undo.gd` / `test_undo_ui.gd` unless noted.
1. Default starting and replenished AP is 4. (A)
2. Individual action costs are unchanged. (A)
3. Safe walking can be undone. (A)
4. Multiple safe movements undo sequentially. (A)
5. Quiet movement undo restores 2 AP. (A)
6. Sprint undo restores the whole action and its 2 AP. (A)
7. Detection-producing movement cannot be undone. (A)
8. Noise-triggered guard responses cannot be undone. (A)
9. Movement that updates an existing pursuit's player-location information cannot be undone. (A)
10. Equipment use prevents undoing preceding movement. (A)
11. Objective acquisition prevents undoing preceding movement. (A)
12. Safe movement after a boundary remains reversible, back to the boundary only. (A)
13. Ending the turn clears undo history. (A)
14. Invalid actions create no undo entries. (A)
15. Undo cannot exceed the AP budget. (A)
16. Undo cannot duplicate inventory or erase committed security consequences. (A)
17. Restart clears all rollback state. (A)
18. Undo is unavailable during targeting, enemy phases, victory and defeat. (A)
19. Identical action-and-undo sequences produce identical outcomes. (A)
20. Existing gameplay remains functional. (A: full regression suite; M: TESTING.md §4, M3A.1 checklist)
21. Takedown amendment: eligible against Patrol, Investigate and Search guards from the rear tile outside the vision cone; Pursue and Incapacitated rejected; earlier awareness irrelevant; invalid attempts cost nothing; cost, duration, silence and irreversibility unchanged. (A: `test_equipment`, `test_undo`)

### M3B — Cameras, doors, facility alert levels and security events

**Status:** complete (2026-11-26); manual verification passed.

**Scope:** facility alert levels (D-08), stationary cameras (D-09), interactive doors (D-10), discovery of incapacitated guards (D-11), structured security events and `security_feed()` for M4, rollback probes for the new security state, a playable `security_facility` level (the greybox stays the regression fixture), and HUD support: alert indicator, camera and door markers, coverage overlays, door targeting.

Acceptance criteria (A = automated, M = manual). Test file in brackets.
1. All 133 earlier tests pass, with fixture assumptions adapted only where necessary. (A; see TESTING.md §2.1.5)
2. Alert starts at Normal. (A `test_alert`)
3. Qualifying noise escalates to Suspicious. (A `test_alert`)
4. Suspicious decays only after the specified quiet period. (A `test_alert`: timing, reset, active searches)
5. Confirmed sightings escalate to Confirmed Intrusion. (A `test_alert`, `test_cameras`)
6. Confirmed Intrusion persists until restart. (A `test_alert`)
7. Elevated alert increases search duration (3 → 5). (A `test_alert`, Search and Investigate)
8. Cameras use the shared perception rules. (A `test_cameras`)
9. Camera reports do not reveal hidden movement. (A `test_cameras`)
10. Duplicate observations do not generate redundant reports. (A `test_cameras`)
11. Door interactions cost exactly 1 AP. (A `test_doors`)
12. Invalid and locked-door interactions cost nothing. (A `test_doors`)
13. Occupied doorways cannot be closed. (A `test_doors`)
14. Doors affect movement, vision and noise. (A `test_doors`, `test_cameras`)
15. Guard pathfinding handles accessible and locked doors. (A `test_doors`)
16. Guard door interactions use the correct movement allowance. (A `test_doors`)
17. Incapacitated guards can be discovered by guards and cameras. (A `test_discovery`)
18. Discovery reports carry only incident information. (A `test_discovery`, `test_security_integration`)
19. At most one discovery incident per incapacitation episode. (A `test_discovery`)
20. Security consequences are irreversible movement boundaries. (A `test_cameras`, `test_doors`, `test_security_integration`)
21. Safe movement rollback keeps working. (A `test_security_integration`, `test_doors`, existing `test_undo`)
22. Restart restores cameras, doors, alert levels and discovery state. (A `test_security_integration`)
23. Identical action sequences give identical outcomes. (A `test_security_integration`)
24. An undetected completion route exists on the playable mission. (A `test_security_integration`, reference route)
25. Alert, cameras, doors, coverage and security messages are readable without colour. (M: TESTING.md §4, M3B checklist)

### M3C — Split into M3C.1, M3C.2 and M3C.3 (revised after the M3B review)

Each stage is independently testable and closes with its own manual verification and commit.

#### M3C.1 — Facility expansion and increased population

**Status:** complete (2026-11-26); manual verification passed. Further difficulty balancing deferred to M5E.

**Scope:** new handcrafted 24 × 18 research facility (`levels/research_facility.gd`) with 6 guards, 5 fixed cameras, 8 doors and 9 named areas, becoming the playable mission. Responsive map scaling (D-28). Performance evaluation on the larger map. The greybox and security facility stay as regression fixtures. No balance-value changes.

Acceptance criteria (A = automated, M = manual). Tests in `test_research_facility.gd` / `test_map_scaling.gd` unless noted.
1. The 181-test baseline still passes. (A)
2. The expanded level loads. (A)
3. All entities have valid starting positions. (A)
4. Guard patrols are valid loops: floor waypoints, reachable, one area each, no stalls over 30 phases. (A)
5. Doors, cameras and obstacles work: doors sit in wall gaps, cameras are wall-mounted with coverage, and the M3B rules apply. (A, plus M3B suites)
6. Intended population and distinct areas: 6 guards, 5 cameras, 8 doors (open/closed/locked), 9 non-overlapping areas with floor, objectives in the right areas. (A)
7. Objectives and extraction are reachable, with no single door or gap required. (A)
8. A verified equipment-free route avoids Confirmed Intrusion. (A: reference route replayed in `test_research_route`)
9. Restart restores every entity and mission state. (A)
10. Rollback respects security consequences. (A)
11. The map fits 1280 × 720 without clipping or overlapping the HUD. (A; M: visual)
12. Resizing preserves grid alignment and mouse targeting; the logical grid never changes. (A)
13. Guard activations, rendering and targeting stay responsive. (A: budgets; measurements in PROGRESS.md)
14. Identical action sequences are deterministic. (A)
15. Previous levels remain available as fixtures. (A)
16. Readability and feel of the larger facility. (M: TESTING.md §4, M3C.1 checklist)

#### M3C.2 — Rotating cameras, patrol variety, patrol readability, additional objectives

**Status:** complete (2026-11-27); manual verification passed.

**Scope:** rotating cameras (D-36), patrol variety (D-37), patrol preview (D-29), optional security intelligence (D-38), route guarantee (D-39), rollback rules (D-40). Balance values stay for M5E.

Acceptance criteria:
1. Three cameras rotate through 2–3 cardinal facings, one step at the end of each enemy phase; two stay stationary. The next facing is shown. *(test_rotating_cameras)*
2. Coverage and detection are re-evaluated immediately after a rotation; detection during player movement stays immediate. *(test_rotating_cameras)*
3. Patrols support waypoint waits, look stops, loop and back-and-forth routes; deterministic; restart restores them; plain routes behave as before; movement allowances unchanged. *(test_patrol_schedule)*
4. The facility uses a meaningful mixture of schedules. *(GDD §8.7)*
5. An on-demand preview shows scheduled routes, next waypoints and waypoint behaviour; it matches actual scheduled behaviour; non-patrolling guards are not predicted. *(test_patrol_schedule, test_patrol_preview_ui)*
6. Security intelligence: explicit orthogonal interaction, 2 AP, once per mission, irreversible, restart clears it; HUD and results show its status; victory works with and without it. *(test_intel, test_research_route)*
7. An undetected, equipment-free route for the primary objective exists and is replayed; the intel is shown to be achievable. *(test_research_route)*
8. Existing undo restrictions unchanged; camera rotation does not affect player-phase undo. *(test_rotating_cameras, test_undo)*
9. All previous tests pass; HUD fits 1280 × 720; responsiveness budget met. *(full suite, test_map_scaling)*
10. Manual: readability of the preview, rotating cameras and intel HUD (TESTING.md §4).

#### M3C.3 — Confirmed gameplay defects and material exploits (revised 2026-11-27)

**Scope:** only confirmed gameplay defects and material exploits that should be fixed before M4. Comprehensive balancing moved to M5E.

**Status:** closed without implementation (2026-11-27): no confirmed defects or material exploits were open (PROGRESS.md, "M3C.3 review and closure").

Acceptance criteria (if reopened): each fix has a reproducing test; all tests pass; the primary undetected route still exists.

---

## M4 — Deterministic security commander (revised 2026-11-27)

**Status:** complete (2026-11-27); manual verification passed. Limitations and deferred verification: PROGRESS.md.

**Scope:** a lightweight, deterministic commander in the engine that coordinates existing guards on authorized incidents (complementary investigation and interception roles), with plan validation and broadcast fallback. No external runtime, model or network dependency. The local-LLM experiment is closed (PROGRESS.md).

Acceptance criteria:
1. Incidents no longer pull every guard: a bounded number investigate, interceptors hold exits, the rest keep patrolling. *(test_security_commander)*
2. Roles are complementary and based only on authorized information; plans do not depend on the player's true position or on undiscovered takedowns. *(test_security_commander)*
3. Movement, perception, alert and capture rules are unchanged; engaged guards (pursuing, searching) are never reassigned. *(test_security_commander, full suite)*
4. Every plan is validated; invalid plans fall back to the broadcast; the commander can be disabled by configuration. *(test_security_commander)*
5. Deterministic; dispatches are logged and are irreversible boundaries for movement rollback. *(test_security_commander)*
6. Measured against the broadcast on representative incidents (`tools/evaluate_commander.gd`); all previous tests pass. *(tool, full suite)*
7. Manual: coordinated responses are readable and feel fair (TESTING.md §4).
---

## M5 — Visual assets, animation, audio, interface, balancing

**Scope:** final palette application, sprites, lighting, animation, audio, HUD polish, mouse-based movement (deferred from M1, D-24), final mission layout, replayability (D-13). Comprehensive gameplay balancing is the final sub-stage, **M5E**, after visual and audio development.

**Sub-stages (revised 2026-11-27):**
- **M5A — Visual development and core gameplay layout** (complete 2026-11-27): REPLACED-inspired layered pixel art (prototype: Server Room, then the whole facility after approval); fullscreen map with zoom and pan, compact action bar, contextual indicators and tooltips, collapsible comms, on-demand controls. Status: complete (2026-11-27); manual playtest passed.
- **M5B — Animations and visual effects** (complete 2026-11-27): smooth movement, directional animation, guard turning and takedown, decoy and stun effects, door animation, objective, detection, alert, capture and extraction feedback; plus the playtest interaction and movement revision (contextual E, Q patrol preview, stepping over downed guards). Status: complete (2026-11-27); manual playtest passed.
- **M5C — Sound and atmosphere** (complete 2026-11-28; audio playtest passed): music, ambience, movement, interaction, equipment, alert and UI sounds from original or freely licensed local assets; separate music, ambience and effects volume buses ready for the M5D settings menu.
- **M5D — Menus and settings** (complete 2026-11-28; manual playtest passed): main, pause, briefing and results screens; display and volume settings; controls reference and key remapping; restart confirmation (D-46); mouse movement (D-24).
- **M5E — Comprehensive gameplay balancing and UX refinements** (complete 2026-11-28; manual playtest passed): front-tile capture (D-45); balance retained by decision (D-27, D-30); minimal HUD, radial action wheel, contextual takedowns, capture warning, mouse-only play, briefing and field manual.
- **Final visual polish** (complete 2026-11-28; approved): redrawn Vehicle Bay security van (M5C playtest feedback).

**M5E — Comprehensive gameplay balancing (moved from M3C.3, 2026-11-27):** the approved front-tile capture revision (D-45, revised 2026-11-28: immediate capture on the front tile after any movement or facing change, no grace period, side and rear approaches preserved), difficulty targets (D-30), quiet movement cost (D-27), the line-of-sight capture delay (D-25), patrol-preview difficulty, and tuning of all mission content. Balance changes only through configuration resources. Criteria: measured targets met and recorded; every change justified in the CHANGELOG; all tests pass; playtest feedback recorded.

Acceptance criteria:
1. All HUD regions per GDD §10.3 present; every state indicator passes the "no color-only" checklist.2. Animations are driven by events and do not affect simulation results (replay hash identical with animations on/off).
3. (M5E) Balance values changed only through configuration resources; changes recorded in CHANGELOG.
4. Solvability test (M3-8) still passes on the final map.
5. Playtest checklist completed: at least one stealth-only win and one detected-then-escaped run.
6. Mouse-based movement issues the same validated commands as the keyboard (identical state after equivalent input sequences).

---

## M6 — Regression, documentation, Windows export, release

Acceptance criteria:
1. Full automated suite passes headless; manual regression checklist completed on the exported build.
2. Windows export runs on a machine without Godot or other software installed.
3. Export contains no test files, developer tools or local configuration.
4. README covers install and play; docs reflect the shipped rules.
5. Release tagged and CHANGELOG finalized.
