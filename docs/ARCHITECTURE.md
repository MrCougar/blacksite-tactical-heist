# Blacksite: Tactical Heist — Architecture

Status: **Proposed**; M1 and M2 portions implemented (2026-11-25). Components are implemented in the milestone that needs them; no empty modules are created ahead of time. Gameplay rules live in [GDD.md](GDD.md); this document describes structure, responsibilities and data flow only.

---

## 1. Principles

1. **Simulation separated from presentation.** All rules run in a pure-logic layer (GDScript `RefCounted` classes, no scene-tree dependency). Scenes and the HUD observe state and send player commands; they never mutate state directly.
2. **Deterministic core.** Given the same initial state, configuration, seed and command sequence, the simulation produces identical results. No wall-clock time, unseeded randomness, or frame-dependent logic in the core.
3. **Single authority.** The simulation owns all game state and validates every change, including AI commander directives.
4. **Information hiding for AI.** Guard logic and the commander summary read only perceived/reported knowledge, never the player's true position.
5. **Configurable balance.** Every tunable number comes from configuration resources, not literals in logic.
6. **Testable headless.** The core runs under `godot --headless` without rendering, enabling automated tests and scripted replays.

---

## 2. Layers

```
┌──────────────────────────── Presentation (Nodes / scenes) ───────────────────────────┐
│  MapView · CharacterViews · VisionOverlay · HUD (top/right/bottom) · InputController │
└───────────────▲─────────────────────────────────────────────────────┬────────────────┘
                │ state snapshots + events (signals)                  │ PlayerCommand
┌───────────────┴─────────────────────────────────────────────────────▼────────────────┐
│                         Game Session (Node, thin orchestrator)                       │
│                  owns MissionState, TurnManager, CommanderClient                     │
└───────────────▲─────────────────────────────────────────────────────┬────────────────┘
                │                                                     │
┌───────────────┴──────────────── Simulation core (RefCounted) ───────▼────────────────┐
│ GridMap · ActionSystem · TurnManager · GuardAI · Pathfinder · Perception · Noise     │
│ Equipment · SecuritySystem · MissionRules · EventLog · DirectiveValidator            │
└───────────────────────────────────────────────────────────────────────▲──────────────┘
                                                                        │ validated Directive
┌─────────────────────────────── Commander layer ───────────────────────┴──────────────┐
│  CommanderClient → OfflineCommander (deterministic)                                  │
│                  → RemoteCommander (HTTPRequest, async) ──HTTP──► Python/Flask svc   │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Components

| Component | Layer | Responsibility | Milestone |
|---|---|---|---|
| **GridMap** | Core | Tile data, passability, occupancy, door state, objects (terminal, extraction, cameras). Loads level definition. | M1 (doors M3) |
| **MissionState** | Core | Aggregate of all mutable state: grid, player, guards, cameras, alert level, objectives, turn number, `state_version`. Supports snapshot/hash for tests. | M1 |
| **ActionSystem** | Core | Player commands → validation (AP, preconditions, occupancy) → application. Emits events. Runs detection hook after each movement step. | M1 (equipment actions M3) |
| **TurnManager** | Core | Phase sequencing (player → enemy → commander apply → player), AP reset, turn counter, deterministic guard activation order. | M1 (enemy phase M2) |
| **MissionRules** | Core | Objective progress, win (files + extraction), loss (capture), restart. | M1 (capture M2) |
| **Pathfinder** | Core | 4-directional A*/BFS over GridMap with occupancy/door constraints; also used for reachability validation. | M2 |
| **Perception** | Core | Vision cone (range, FOV), line of sight through walls/closed doors, shared by guards and cameras. | M2 (cameras M3) |
| **GuardAI** | Core | Per-guard state machine (patrol, investigate, pursue, search, incapacitated) plus a knowledge model (last-known position, heard noises, reports). Capture eligibility tracking. | M2 (incapacitated M3) |
| **NoiseSystem** | Core | Converts actions/decoys into noise events; resolves which guards hear them. | M2 (decoys M3) |
| **Equipment** | Core | Decoy, stun device, takedown: charges, range, LOS and targeting validation; incapacitation timers. | M3 |
| **SecuritySystem** | Core | Alert level transitions, cameras, security events, discovery of incapacitated guards, door locks. | M3 |
| **EventLog** | Core | Ordered, typed security/gameplay events. Source for HUD log, guard reports and commander summaries. | M1 (basic), M3 |
| **DirectiveValidator** | Core | Schema + rule validation of commander directives, authorization checks, solvability check (terminal and extraction remain reachable), staleness check against `state_version`. | M4 |
| **CommanderClient** | Commander | Decides when to request a directive (bounded cadence, one in flight), builds the redacted summary, routes to Remote or Offline commander, hands results to the validator. | M4 |
| **OfflineCommander** | Commander | Deterministic directive selection from the same summary. Always available; also used on timeout/error/rejection. | M4 |
| **RemoteCommander** | Commander | Non-blocking `HTTPRequest` to the backend with timeout. Holds no credentials. | M4 |
| **AI service** (optional) | Python | Flask service: validates request schema, builds Gemini prompt, requests structured output limited to authorized directives, validates response, returns JSON. Reads API key from server-side environment only. | M4 |
| **Presentation** | Nodes | Map and character rendering, vision overlays, alert indicators (color + icon/text), animations, audio. | M1 basic, M5 polish |
| **HUD** | Nodes | Top: objective + alert. Right: turn, AP, equipment, end turn. Bottom: comms/event log. | M1 basic, M3/M4 additions, M5 polish |
| **InputController** | Nodes | Mouse/keyboard → `PlayerCommand`; previews (path, AP cost, sprint range, targeting). | M1 |

---

## 4. Data flow

### 4.1 Player action

1. `InputController` builds a `PlayerCommand` (e.g. `Move(path, mode)`, `Interact(target)`, `UseItem(item, target)`, `EndTurn`).
2. `GameSession` passes it to `ActionSystem.validate()`; rejected commands return a reason for the HUD and change nothing.
3. `ActionSystem.apply()` mutates `MissionState` step by step. After **each movement step**: perception/detection check, noise emission, win/loss check.
4. Events are appended to `EventLog`; `state_version` increments on relevant changes.
5. `GameSession` emits signals; presentation updates from state + events (animations play from events, never drive logic).

### 4.2 Enemy phase

1. `TurnManager` activates guards in deterministic order.
2. Each guard: capture check (§6.6 GDD) at activation start → state-machine update from its own knowledge → path step(s) → perception check after each step.
3. Cameras update and report; `SecuritySystem` processes events and alert level.
4. If a **validated, non-stale** commander directive is pending, it is applied at its defined point in the phase.
5. Win/loss check; AP reset; turn counter increments; player phase begins.

### 4.3 Commander request

```
SecurityEvent(s) ─► CommanderClient (cadence gate, 1 in flight)
      ─► redacted Summary {state_version, alert, events, authorized_targets}
      ─► RemoteCommander ──HTTP──► Flask ─► Gemini (structured output)
      ◄─ Directive JSON  (or timeout / error ─► OfflineCommander)
      ─► DirectiveValidator: schema → authorization → solvability → staleness
      ─► accepted: queued for next application point │ rejected: logged, fallback used
```

Gameplay never awaits the response; if none is ready at the application point, the offline directive (or "maintain patrols") is used.

---

## 5. Configuration and balance

- Balance values (AP, costs, ranges, FOV, durations, charges, noise radii, alert thresholds, commander cadence) live in a typed Godot `Resource` script (`core/game_rules.gd`) whose exported defaults are the configurable defaults. A `.tres` override is added when a balance pass needs one (M5).
- Implemented: `ap_per_turn`, `walk_cost`, `terminal_cost` (M1); `quiet_cost`, `sprint_cost`, `sprint_max_tiles`, noise radii, `vision_range`, `vision_fov_degrees`, per-state guard movement, `search_budget`, `max_stalled_activations` (M2).
- Core classes receive configuration by injection, so tests can use custom values.
- Level definitions (layout, patrol routes, cameras, authorized security doors, terminal, extraction) are data, loadable headless.

---

## 6. Repository layout

Directories are created only when their milestone begins.

```
blacksite/                 Godot project root = repository root
├─ project.godot
├─ docs/                   GDD, architecture, roadmap, testing, progress
├─ core/                   simulation (RefCounted) + GameRules defaults — M1
├─ levels/                 map data (text layouts), no presentation — M1
├─ scenes/                 presentation scenes, map view, HUD — M1
├─ tests/                  headless runner and suites — M1
├─ tools/                  developer scripts (test wrapper) — M1
├─ commander/              CommanderClient, Offline/Remote commanders — M4 (planned)
└─ backend/                Python/Flask AI service (with .gdignore) — M4 (planned)
```

### 6.1 As implemented (M1–M2)

| File | Role | Since |
|---|---|---|
| `core/mission.gd` | Facade: owns map, rules, state and components; commands `move(dir, mode)`, `sprint`, `interact_terminal`, `end_turn`, `run_enemy_phase`, `restart`; `visible_tiles(guard)` for the overlay; emits `changed`. | M1 |
| `core/mission_map.gd` | Parses text layouts; validates exactly one spawn/terminal/extraction; walkability and adjacency. M3B: door tiles (`O`/`D`/`L`), live door states shared with `MissionState.doors`, `is_opaque`, `is_guard_passable`. | M1 |
| `core/mission_state.gd` | Mutable state: player, AP, turn, phase, objective, win/fail, guards, event log, information sequence counter; `to_dict()` snapshot. | M1 |
| `core/action_system.gd` | Validates, then applies, walk / quiet move / sprint / terminal and equipment (decoy, stun, takedown). Equipment: availability check, full target validation, `valid_targets()` for the HUD. After each step: noise → perception → win check. | M1 (equipment M3A) |
| `core/turn_manager.gd` | Phase gating, AP spending (clamped ≥ 0), end turn (discards AP), next player turn. | M1 |
| `core/mission_rules.gd` | Terminal reach, objective acquisition, win and fail evaluation. | M1 |
| `core/action_result.gd` | `ok`, `code`, `message` for every command. | M1 |
| `core/game_rules.gd` | Configurable defaults (AP, costs, noise radii, vision, guard movement, search budget, stall limit). | M1 |
| `core/security_system.gd` | Facility security (M3B): camera spawning and evaluation with duplicate suppression, discovery of incapacitated guards (one incident per episode), facility alert level with escalation and decay, search budget per alert level. Returns reports; never references GuardSystem (no cycle). | M3B |
| `core/camera.gd` | Camera data: id, position, facing, range, FOV, current observation and last reported tile. | M3B |
| `levels/security_facility.gd` | M3B mission (greybox footprint plus doors and cameras); regression fixture since M3C.1. | M3B |
| `levels/research_facility.gd` | Playable M3C.1 mission: 24 × 18, 6 guards, 5 cameras, 8 doors, named `AREAS`. | M3C.1 |
| `tools/measure_performance.gd` | Developer tool: timings of the simulation hot paths per level. | M3C.1 |
| `core/movement_history.gd` | Turn-local movement rollback (M3A.1): undo entries `{pos, ap, action}`, irreversibility probes, `commit(reason)` boundaries. Not a save-state system. | M3A.1 |
| `core/guard.gd` | Guard data: position, facing, state (incl. Incapacitated), route progress, knowledge record, detection turn, sweep/stall counters, incapacitation timer. | M2 |
| `core/guard_system.gd` | Guard AI (§3 *GuardAI* + *NoiseSystem*): spawn from level specs, perception updates, hearing, sighting reports, enemy-phase activation, capture check; incapacitation and end-of-phase recovery (M3A). | M2 |
| `core/perception.gd` | Vision rule (§3 *Perception*): range, cone, symmetric supercover line of sight; `visible_tiles` for the overlay. | M2 |
| `core/grid_nav.gd` | §3 *Pathfinder*: deterministic cheapest paths (closed doors cost 2, locked doors impassable; goal-aligned tie-break) and noise distances (closed doors block). | M2 |
| `levels/greybox_facility.gd` | 12 × 10 layout data and guard specs. | M1 |
| `scenes/main.tscn`, `main.gd` | HUD layout, keyboard/button input, movement modes, equipment buttons and targeting mode (presentation state only), guard list, event feed, enemy-phase transition delay, win/defeat banners. | M1 |
| `scenes/map_view.gd`, `palette.gd` | Placeholder grid, guards (incl. KO marker), vision overlays, search targets, equipment target highlights and mouse target selection; responsive scaling (D-28): one draw transform from 48-unit design space, `tile_rect_px()` / `tile_at_point()` as the only pixel ↔ grid conversions; GDD palette. | M1 |
| `tools/find_stealth_route.gd` | Developer tool: breadth-first search for an undetected winning route. | M2 |

Conventions:
- Scripts reference each other through `preload` constants rather than `class_name`, so headless runs never depend on the editor's global class cache.
- The enemy phase is two explicit steps (`end_turn` → `run_enemy_phase`). The presentation inserts a short visible delay between them. The core rejects player commands during that window, and a restart cancels a pending transition.
- GridMap from §3 is `MissionMap`. The `GameSession` role is split between `core/mission.gd` (simulation facade) and `scenes/main.gd` (presentation).
- **Information hiding (M2):** `GuardSystem` reads the player's true position in exactly two places: the vision check (which yields an *observed* position) and physical collision in `_step_toward` (the guard only turns toward the blocked tile). Movement planning, hearing and reports use guard knowledge only. A test verifies that guard decisions are identical for different hidden player positions.
- Simulation events (noise heard, sightings, reports, lost sight, search end, abandon, capture) are appended to `MissionState.events`. The HUD renders them; the simulation never reads them back.
- **Movement rollback (M3A.1).** `Mission` wraps each walk, quiet move or sprint as follows:
  1. capture probe snapshots;
  2. execute the action through `ActionSystem` (unchanged);
  3. on success, compare the snapshots. Equal snapshots record an undo entry; any difference commits a boundary.
  Equipment, objective, end turn and restart commit or clear explicitly. `undo_move()` restores only position and AP, after validating the phase, AP bounds and tile occupancy.
- **Irreversibility extension point.** Probes (`MovementHistory.register_probe(name, snapshot, describe)`) currently cover guards (full state and knowledge), the information sequence counter, mission flags/phase and inventory. Future cameras, doors, facility alerts, AI-commander directives and any hidden-information reveal must either register a probe over their authoritative state or call `commit(reason)` for explicit irreversible actions.
- **Doors share one Dictionary.** `MissionState.doors` is the authoritative door state, and `MissionMap.doors` refers to the same Dictionary object. Walkability, opacity, noise distance and pathfinding therefore always see live door state with no extra plumbing. Restart refills the Dictionary in place.
- **Security evaluation point (M3B).** `GuardSystem.update_perception()` already ran after every player step, guard step or rotation, incapacitation and recovery. It now also calls `SecuritySystem.evaluate_cameras()` and `evaluate_discovery()`, and broadcasts their reports in priority order: discovery first, then guard sightings, then camera reports, so newer player information wins. Player door interactions and guard door opening call it too.
- **Ownership without cycles.** `Mission` owns `SecuritySystem`, which is passed to `GuardSystem`. `SecuritySystem` holds only the map, state and rules, and returns reports instead of calling guards.
- **Security events.** There is one event pipeline, `MissionState.log_event()`, with structured fields (id, turn, phase, type, reporter, pos, alert transition, authorized). `Mission.security_feed()` returns authorized structured entries only, as the M4 commander interface; it never includes the player's unobserved position.
- **Rollback probes (M3B).** Cameras, guards (now including `ko_discovered` and `info_source`), facility alert, doors, security communications, mission and inventory. Player door interactions commit explicitly.
- **Levels and scenes (M3C.1).** Levels are data scripts (`LAYOUT`, `GUARDS`, `CAMERAS`, optional `AREAS`). `Mission.new()` defaults to the greybox fixture; `main.gd` selects by `level_id` (default `research`). Earlier levels remain as fixtures.
- **Gameplay depth (M3C.2).** `GuardSystem._patrol_core(g, step, face)` implements one patrol activation (waits, looks, loop/pingpong); real guards pass `_step_toward`/`_face`, and `forecast()` passes side-effect-free callables on a copied guard, so the preview cannot drift from the rules. `SecuritySystem.rotate_cameras()` runs at the end of `run_enemy_phase`, followed by `update_perception()`. `Mission.interact_intel()` commits movement history; camera `sequence_index`, guard `route_dir`/`dwell` and `intel_acquired` are part of the probes. Read-only presentation queries: `Mission.forecast()`, `Mission.camera_next_tiles()`.
- **No reference cycles in probes.** Probe lambdas are built in a static function and capture only `MissionState`, never the `Mission`. A cycle would leak every Mission, and the test wrapper now fails on leaked objects at exit.

`backend/` will contain a `.gdignore` so Godot does not import it, and its own `requirements.txt` and `.env.example` (never a real `.env`).

---

## 7. Security considerations

- API key: backend environment variable only; excluded from Git; never logged; never sent to the client.
- Backend binds to localhost by default; validates request size and schema; returns only directives from the authorized set.
- Client treats all backend output as untrusted data and re-validates it.
- Commander summary excludes hidden information (player true position, unobserved state).

---

## 8. Open architectural questions

Tracked in [PROGRESS.md](PROGRESS.md#unresolved-decisions): test framework [D-18], backend deployment model [D-16], Gemini model/SDK [D-17], commander cadence and reinforcement sourcing [D-15], map/tile/resolution [D-19].
