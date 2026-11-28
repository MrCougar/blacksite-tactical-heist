# Blacksite: Tactical Heist — Architecture

How the game is built: structure, responsibilities and data flow. The rules themselves are specified in [GDD.md](GDD.md); development workflow and tests are in [DEVELOPMENT.md](DEVELOPMENT.md).

---

## 1. Principles

1. **Simulation separated from presentation.** All rules run in a pure-logic layer (GDScript `RefCounted` classes, no scene-tree dependency). Scenes and the HUD observe state and send commands; they never mutate state directly.
2. **Deterministic core.** The same initial state, configuration and command sequence always produce the same result. No wall-clock time, unseeded randomness or frame-dependent logic in the core.
3. **Single authority.** The simulation owns all game state and validates every change, including the security commander's plans. Commands are validated completely before anything is mutated, so a rejected command changes nothing.
4. **Information hiding.** Guard and commander logic read only perceived or reported knowledge, never the player's true position (§6).
5. **Configurable balance.** Every tunable number comes from a configuration resource, not literals in logic.
6. **Testable headless.** The core runs under `godot --headless` without rendering, so the rules are covered by automated tests and scripted replays.

---

## 2. Layers

```
┌───────────────────────── Presentation (scenes, Nodes) ─────────────────────────┐
│  app.tscn: menus, briefing, settings, pause, results                          │
│  main.tscn: map view · HUD · action wheel · input · animation · audio          │
└──────────────▲───────────────────────────────────────────────┬────────────────┘
               │ state + events (read only)                    │ commands
┌──────────────┴──────────────── Simulation core (RefCounted) ──▼────────────────┐
│  Mission (facade) · MissionMap · MissionState · ActionSystem · TurnManager    │
│  MissionRules · GuardSystem · Perception · GridNav · SecuritySystem            │
│  SecurityCommander · DirectiveValidator · MovementHistory · GameRules          │
└───────────────────────────────────────────────────────────────────────────────┘
```

Every command returns an `ActionResult` (`ok`, `code`, `message`). Presentation reacts to `Mission.changed` and to new entries in the event log; it never drives logic.

---

## 3. Modules

### 3.1 Simulation core (`core/`)

| File | Responsibility |
|---|---|
| `mission.gd` | Facade owning all core components. Commands: `move`, `sprint`, `interact_terminal`, `interact_intel`, `interact_door`, `use_equipment`, `undo_move`, `end_turn`, `run_enemy_phase`, `restart`. Read-only queries for presentation (`visible_tiles`, `camera_tiles`, `camera_next_tiles`, `forecast`, `valid_targets`, `validate_equipment`, `player_can_enter`, `capture_tiles`, `security_feed`). Emits `changed`. |
| `mission_map.gd` | Parses text layouts; validates one spawn, terminal and extraction; walkability, opacity, guard passability, adjacency. Door states live in a dictionary shared with `MissionState`. |
| `mission_state.gd` | All mutable state: player, AP, turn, phase, objectives, guards, cameras, doors, alert, event log, information sequence counter; `to_dict()` snapshot for tests. |
| `action_system.gd` | Validates, then applies, every player action. After each movement step: noise → perception and capture → win check. |
| `turn_manager.gd` | Phase gating, AP spending (never negative), end turn (discards AP), next turn. |
| `mission_rules.gd` | Objective acquisition, win and loss. |
| `guard.gd`, `guard_system.gd` | Guard data and behaviour: spawning, perception updates, hearing, reports, enemy-phase activation, patrol schedules and forecast, incapacitation and recovery, capture (`front_captor`, `capture_tiles`). |
| `perception.gd` | The shared vision rule: range, cone, symmetric supercover line of sight. |
| `grid_nav.gd` | Deterministic cheapest paths (closed doors cost 2, locked doors impassable, goal-aligned tie-break) and noise distances. |
| `security_system.gd`, `camera.gd` | Cameras (including rotation), discovery of downed guards, facility alert levels with escalation and decay, alert-dependent search budget. Returns reports instead of calling guards. |
| `security_commander.gd`, `directive_validator.gd` | The deterministic commander (§4.3) and the validation of its plans. |
| `movement_history.gd` | Turn-local movement undo with irreversibility probes (§5). |
| `game_rules.gd` | Every balance value as an exported default (§7). |

### 3.2 Levels (`levels/`)

Levels are data scripts: `LAYOUT` (text rows), `GUARDS` (start, facing, route and schedule), `CAMERAS` (position, facing, optional rotation sequence) and optional `AREAS` (named, themed regions). `research_facility.gd` is the mission; `greybox_facility.gd` and `security_facility.gd` are test fixtures.

### 3.3 Presentation (`scenes/`)

| File | Responsibility |
|---|---|
| `app.tscn`, `app.gd` | Application shell and project main scene: main menu, briefing, settings and key remapping, How to Play, credits, pause menu, results, fade transitions. Hosts `main.tscn`; pauses the scene tree for menus (the gameplay holder is pausable, the shell and audio are not). |
| `main.tscn`, `main.gd` | Gameplay screen: input handling, the minimal HUD, contextual interaction, targeting, mouse movement with safe paths, the action wheel, restart confirmation. Runs stand-alone in tests. |
| `map_view.gd` | Fullscreen map: fitting, zoom and pan, pixel snapping, drawing, hover tooltips, move and hazard previews, capture-tile markers. `tile_rect_px()` and `tile_at_point()` are the only pixel ↔ grid conversions. A short right click emits `context_clicked`; drags pan. |
| `art/art_atlas.gd`, `art/environment_art.gd` | Sprite-sheet layouts; area theming and multi-tile props, with draw commands built once and replayed. |
| `art/animator.gd` | Presentation-only animation state (visual positions, walk cycles, turning, falling, door slides, effects, shake). Reads state and events, never writes them. |
| `audio/audio_director.gd`, `audio/audio_settings.gd` | Presentation-only audio driven by state and events; three buses (Music, Ambience, SFX) and their volume API. |
| `ui/ui_style.gd` | One theme for HUD and menus. |
| `ui/icons.gd`, `ui/icon_button.gd`, `ui/icon_view.gd` | Vector icons and compact HUD controls. |
| `ui/action_wheel.gd` | The radial action wheel: a full-screen overlay while open, so no input reaches the map; the gameplay screen supplies its items and performs selections through normal commands. |
| `ui/controls.gd`, `ui/manual_diagram.gd` | The single controls and rules reference (in-game Help panel, How to Play) and its illustrations. |
| `ui/key_bindings.gd` | Keyboard actions registered in Godot's `InputMap`: one remappable primary key per action plus fixed alternates; conflicts and reserved keys are refused. |
| `ui/game_settings.gd` | Loads, validates, saves (`user://settings.cfg`) and applies display, audio and key settings. |

---

## 4. Data flow

### 4.1 Player action

1. Input (keys, HUD buttons, map clicks, the wheel) becomes a `Mission` command. Mouse movement is presentation logic: `main.gd` plans a path with the read-only `player_can_enter()` and `capture_tiles()` and sends ordinary step commands, stopping on refusal, AP or any new event.
2. `ActionSystem` validates the command completely; a rejection returns a reason and changes nothing.
3. On success it mutates `MissionState`. After **each movement step**: noise emission, perception (guards, cameras, discovery), capture check, win check.
4. Events are appended to the log; `Mission` emits `changed`; presentation updates.

### 4.2 Enemy phase

`end_turn()` and `run_enemy_phase()` are separate commands; the presentation inserts a short, pause-aware delay between them, and a restart cancels a pending transition.

1. Guards activate in ascending ID order: state update from their own knowledge → path steps → perception and capture after each step or turn. A capture ends the phase at once.
2. Incapacitation timers advance; recovering guards re-evaluate perception.
3. Rotating cameras turn; coverage and detection are re-evaluated.
4. The facility alert decays if the phase was uneventful; AP is restored and the next turn begins.

### 4.3 Security commander

```
perception update ─► authorized reports (discovery, guard sighting, camera sighting)
     ─► SecurityCommander.view_guards()   facility view only, no player position
     ─► SecurityCommander.plan(incident)  investigators + interceptors; others keep patrolling
     ─► DirectiveValidator.validate()     invalid ─► broadcast to every eligible guard
     ─► GuardSystem._receive_info()       the normal knowledge rule; events logged
```

The commander runs synchronously inside the perception update, so response timing matches the plain broadcast. `GameRules.commander_enabled = false` restores the broadcast.

### 4.4 Capture

`GuardSystem.update_perception()` ends with `front_captor()`: the first active guard whose front tile the player occupies. That read of the player's position is physical contact, not knowledge. On a capture, `Mission` (through the `on_capture` callback to `MissionRules.fail`) ends the mission, and guard steps and turns stop immediately.

---

## 5. Movement undo

`Mission` wraps each walk, quiet move or sprint:

1. take snapshots from every registered irreversibility probe;
2. execute the action through `ActionSystem`;
3. compare the snapshots. Equal snapshots record an undo entry `{pos, ap, action}`; any difference commits a boundary.

Probes cover guards (full state and knowledge), cameras, the facility alert, doors, security communications, mission flags and phase, and inventory. Equipment, objectives, door interactions, end turn and restart commit or clear explicitly. `undo_move()` restores only position and AP, after validating phase, AP bounds and occupancy.

**Extension rule:** any new system that changes security state or reveals hidden information must register a probe (`MovementHistory.register_probe(name, snapshot, describe)`) or call `commit(reason)`. Probe lambdas capture only `MissionState`, never the `Mission`, so no reference cycle can form.

---

## 6. Information hiding

The player's true position is read in exactly four places in `GuardSystem`:
- the vision check, which yields an *observed* position;
- physical collision, where a guard only turns toward a blocked tile;
- co-location on recovery, where a guard gets up beside the player;
- front-tile capture contact.

Movement planning, hearing and reports use guard knowledge only; a test verifies that guard decisions are identical for different hidden player positions. Security-relevant changes go through `MissionState.log_event()` with structured fields, and `Mission.security_feed()` exposes only authorized entries without the player's unobserved position. That feed and the facility view are the commander's whole input.

---

## 7. Configuration and balance

- Balance values (AP, costs, ranges, field of view, durations, charges, noise radii, alert behaviour, commander parameters) are exported defaults in `core/game_rules.gd`, grouped by system.
- Core classes receive configuration by injection, so tests can run with custom values.
- Level definitions are data, loadable headless.

---

## 8. Design decisions

- **Deterministic, in-engine security commander.** A language-model commander was prototyped and rejected. The deterministic commander plays offline, is reproducible, cannot see hidden information, and every plan is validated with a broadcast fallback.
- **Front-tile capture.** Immediate capture on the guard's front tile replaced a delayed pursuit capture that could be stalled by repeatedly breaking line of sight. It is visible on the map and keeps rear approaches meaningful.
- **Undo by state comparison.** Movement is undoable only when probe snapshots prove nothing else changed, so undo can never leak or erase information.
- **Presentation never writes state.** Animation and audio read state and events; mouse movement and contextual actions issue the same commands as the keyboard.
- **Scripts by `preload`, not `class_name`.** Headless runs never depend on the editor's class cache.
- **One shared door dictionary.** `MissionState.doors` and `MissionMap.doors` are the same object, so walkability, opacity, noise and pathfinding always see live door state.

---

## 9. Repository layout

```
blacksite/                 Godot project root = repository root
├─ project.godot, export_presets.cfg, default_bus_layout.tres
├─ core/                   simulation (RefCounted) and GameRules
├─ levels/                 level data (mission and test fixtures)
├─ scenes/                 app shell, gameplay screen, map view, art, audio, ui
├─ assets/art/             PNG tilesets and sprite sheets (32 px per tile)
├─ assets/audio/           music, ambience and effects (16-bit mono WAV)
├─ assets/icon/            application icon (PNG sizes and .ico)
├─ tests/                  headless test runner and suites
├─ tools/                  test wrapper, art / audio / icon generators, route search,
│                          performance and commander evaluation, release packaging
└─ docs/                   design, architecture, development, release notes, media
```

---

## 10. Security considerations

- No accounts, network services, API keys or external runtimes; the game runs fully offline.
- The commander's input excludes hidden information (the player's true position, undiscovered takedowns), and every plan is validated before use.
