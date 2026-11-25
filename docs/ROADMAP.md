# Blacksite: Tactical Heist — Roadmap

Status: M0 complete pending review (2026-11-25). No fixed release deadline; priority is a complete, reliable game with steady progress.

Each milestone must be **independently testable**: its acceptance criteria are verified by automated headless tests where possible and by the manual checklists in [TESTING.md](TESTING.md). A milestone is not complete until its criteria pass, [PROGRESS.md](PROGRESS.md) and [CHANGELOG.md](../CHANGELOG.md) are updated, and any rule changes are in [GDD.md](GDD.md).

Decisions marked [D-xx] (see PROGRESS.md) listed under a milestone must be resolved **before** that milestone's implementation of the affected feature.

---

## Dependency overview

```
M0 ─► M1 ─► M2 ─► M3 ─► M4 ─► M5 ─► M6
                    └──────────────►┘   (M5 art/audio can start in parallel after M3 rules stabilize)
```

| Milestone | Depends on | Blocking decisions |
|---|---|---|
| M1 | M0 | D-01, D-18, D-19, D-20, D-22 |
| M2 | M1 | D-02 (player noise), D-03, D-04, D-05, D-14, D-21 |
| M3 | M2 | D-06, D-07, D-08, D-09, D-10, D-11 |
| M4 | M3 | D-15, D-16, D-17 |
| M5 | M3 (rules), M4 (commander UI) | D-12, D-13 |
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

**Scope:** GridMap, MissionState, ActionSystem (walk, quiet move, sprint, terminal, end turn), TurnManager (player phase + empty enemy phase), MissionRules (files → extraction win), restart, test runner, minimal map view and HUD (turn, AP, objective). Uses a placeholder test map.

Acceptance criteria:
1. Headless test runner executes via a single documented command and returns a non-zero exit code on any failure.
2. Walk costs 1 AP/tile; quiet move 2 AP/tile; sprint 2 AP for 1–3 tiles. Tests cover every cost, including rejection when AP is insufficient.
3. Movement is 4-directional only; walls and occupied tiles are rejected; rejected commands leave the state hash unchanged.
4. A per-step hook fires after every movement step (verified by test: a 3-tile sprint triggers exactly 3 hook calls).
5. End turn works at any AP; AP reset to 3 at the next player phase; turn counter increments exactly once per cycle.
6. Terminal interaction costs 2 AP and marks files retrieved; extraction before retrieval does not win; extraction after retrieval wins.
7. Restart restores the exact initial state hash.
8. Replaying the same command sequence twice yields identical final state hashes.
9. Game launches on Windows with the Compatibility renderer and the player can complete the placeholder mission by mouse/keyboard (manual checklist M1).

---

## M2 — Guards, pathfinding, vision, detection, pursuit, capture

**Scope:** Pathfinder, Perception, GuardAI (patrol, investigate, pursue, search), NoiseSystem for player actions, guard activation in enemy phase, capture, vision-cone rendering with non-color indicators.

Acceptance criteria:
1. Pathfinder returns shortest 4-directional paths and respects walls, closed doors and occupancy (table-driven tests).
2. Vision tests: range 5 and FOV 90° defaults honored; walls and closed doors block LOS; configuration changes alter results.
3. Detection is evaluated after each player movement step, including each sprint step (test: player crossing a cone mid-sprint is detected at the correct step).
4. Information-hiding test: guard decisions are identical whether or not the player's true (unperceived) position changes.
5. Guards move 1 tile normally and up to 2 tiles when alert; never overlap the player or other guards.
6. Capture occurs only when a pursuing guard starts its activation adjacent to a visible player, and never on the same cycle the guard first detected the player (dedicated tests for each condition).
7. Guard behavior is deterministic across repeated runs (replay hash test).
8. Each guard state is distinguishable without color (manual checklist).

---

## M3 — Equipment, nonlethal combat, doors, cameras, security escalation

**Scope:** decoy, stun device, takedown, incapacitation/recovery, doors (open/close/locked), cameras, alert levels 0–2, security events, discovery of incapacitated guards, event log HUD.

Acceptance criteria:
1. Decoy: 2 charges, 1 AP, range 4; out-of-range/no-charge use rejected; guards investigate the decoy location.
2. Stun: 1 charge, 2 AP, range 2, LOS required; target incapacitated for exactly 2 enemy phases.
3. Takedown: 2 AP, adjacent unaware guard facing away only; incapacitated for exactly 3 enemy phases; invalid targets rejected.
4. Incapacitated guards recover after their duration; discovery generates an event and can raise the alert level.
5. Door interaction costs 1 AP; closed doors block movement and vision.
6. Cameras detect via shared perception rules and emit security events.
7. Alert level transitions follow the resolved D-08 rules (table-driven tests).
8. **Solvability test:** an automated search finds a winning command sequence for the mission map without using stun or takedown.
9. Event log shows all security events in order with text labels.

---

## M4 — AI security commander, backend, validation, offline fallback

**Scope:** CommanderClient, OfflineCommander, RemoteCommander, DirectiveValidator, Flask service with Gemini integration.

Acceptance criteria:
1. Game is fully playable with the backend absent; offline commander produces deterministic directives (same summary → same directive).
2. Network calls never block a frame for gameplay; at most one request in flight; request rate never exceeds the configured cadence (tests with a fake clock/transport).
3. Validator rejects: malformed JSON, unknown directive types, unauthorized targets, directives breaking solvability, and stale `state_version` (one test each).
4. Commander summary contains no hidden information (test asserts the player's unobserved position is absent).
5. Backend tests run against a mocked Gemini client; the API key is read only from the server environment and never appears in responses or logs.
6. Timeout, connection failure and backend error each fall back to the offline commander (tests).
7. One manual end-to-end session with the real Gemini API, only when authorized (cost).

---

## M5 — Visual assets, animation, audio, interface, balancing

**Scope:** final palette application, sprites, lighting, animation, audio, HUD polish, final mission layout, balance pass, replayability (D-13).

Acceptance criteria:
1. All HUD regions per GDD §10.3 present; every state indicator passes the "no color-only" checklist.
2. Animations are driven by events and do not affect simulation results (replay hash identical with animations on/off).
3. Balance values changed only through configuration resources; changes recorded in CHANGELOG.
4. Solvability test (M3-8) still passes on the final map.
5. Playtest checklist completed: at least one stealth-only win and one detected-then-escaped run.

---

## M6 — Regression, documentation, Windows export, release

Acceptance criteria:
1. Full automated suite passes headless; manual regression checklist completed on the exported build.
2. Windows export runs on a machine without Godot or Python installed (offline commander active).
3. Export contains no backend code, `.env`, keys or test files.
4. README covers install, play and optional backend setup; docs reflect the shipped rules.
5. Release tagged and CHANGELOG finalized.
