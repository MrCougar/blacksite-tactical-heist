# Blacksite: Tactical Heist

A single-player, turn-based tactical stealth game in 2D top-down view. Infiltrate a research facility, retrieve classified files from a terminal, and reach extraction without getting captured.

- **Engine:** Godot 4.7 (Compatibility renderer), GDScript
- **Platform:** Windows
- **Turn budget:** 4 action points per turn.
- **Security commander (M4):** a deterministic commander coordinates guard responses (investigators, exit cordons, patrols kept). Fully offline; no accounts, API keys, models or internet.
- **Visual direction:** dark cyberpunk atmosphere, minimalist tactical visuals

## Status

**Milestone M3C.2 (gameplay depth): complete.** M3C.3 closed without implementation. M4 (deterministic security commander) complete. **M5A (visual development and gameplay layout) and M5B (animations, contextual interaction) complete.** M5C (sound) complete. Current: M5D — menus, settings and mouse movement. Comprehensive balancing moved to M5E. M3C.2 added rotating cameras, patrol stops and back-and-forth routes, a patrol preview (Q), and an optional security-intelligence objective. M3C.1 (facility expansion) is complete. The playable mission is now a 24 × 18 research facility with nine areas, six guards, five cameras and eight doors. The map scales to fit the window. The earlier 12 × 10 levels remain as test fixtures. M3B (facility security) is complete. The playable mission now has interactive doors, security cameras, a three-level facility alert, and discovery of incapacitated guards. The original greybox remains as a test fixture. The greybox prototype has grid movement with walk/quiet/sprint modes, action points and turns, two patrolling guards with vision cones, hearing, pursuit, search, sighting reports and capture, plus the terminal objective, extraction and restart. See [docs/PROGRESS.md](docs/PROGRESS.md) for verification details and open decisions.

| Milestone | Scope |
|---|---|
| M0 | Pre-production and project foundation |
| M1 | Grid, movement, action points, turns, objectives, extraction, restart |
| M2 | Guards, pathfinding, vision, detection, pursuit, capture |
| M3A | Equipment, player abilities, incapacitation and recovery |
| M3B | Cameras, doors, facility alert levels, security events |
| M3C | 24 × 18 facility (M3C.1), gameplay depth (M3C.2), defect and exploit review (M3C.3) |
| M4 | Deterministic security commander: coordinated guard responses, validation |
| M5 | Visual assets, animation, audio, interface; comprehensive balancing (M5E) |
| M6 | Regression testing, documentation, Windows export, release |

## Documentation

- [Game Design Document](docs/GDD.md) — authoritative gameplay rules
- [Architecture](docs/ARCHITECTURE.md) — components and data flow
- [Roadmap](docs/ROADMAP.md) — milestones and acceptance criteria
- [Testing](docs/TESTING.md) — verification strategy
- [Progress](docs/PROGRESS.md) — current state and open decisions
- [Changelog](CHANGELOG.md)

## Setup

Requirements:

- Godot **4.7.2** stable, standard build (not .NET).
- Players need no additional software. Python 3 is used only for developer scripts.

### Configure `GODOT_BIN`

Scripts locate Godot through the `GODOT_BIN` environment variable, so no machine-specific paths are stored in the repository. Point it at the **console** executable (`Godot_v4.7.2-stable_win64_console.exe`), which prints output to the terminal.

PowerShell, persistent for your user account (open a new terminal afterwards):

```powershell
[Environment]::SetEnvironmentVariable("GODOT_BIN", "C:\path\to\Godot_v4.7.2-stable_win64_console.exe", "User")
```

Current session only:

```powershell
$env:GODOT_BIN = "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
```

## Launch the prototype

- **Editor:** open `project.godot` in Godot 4.7 and press **F5**.
- **Command line** (from this folder): `& $env:GODOT_BIN --path .`

The game opens fullscreen at the main menu (Start Mission, Settings, How to Play, Credits, Exit). Settings (display mode, window size, VSync, interface scale, volumes, key bindings) are saved as `user://settings.cfg` (on Windows in the game's folder under `%APPDATA%\Godot\app_userdata\`); delete the file or use Restore Defaults to reset them. Display modes only take effect in the game's own window: the editor's embedded Game view keeps its own window, so turn off Embed Game on Next Play in the Game tab to test them from the editor.

### Controls

Default keys below. Every keyboard action except Esc, Enter, Tab and Y / N can be remapped in **Settings > Controls**; the HUD, Help panel and How to Play show the active keys.

| Input | Action |
|---|---|
| WASD / arrow keys | Move in the selected mode |
| 1 / 2 / 3, or the action wheel | Walk (1 AP/tile, noise 1) / Quiet (2 AP/tile, silent) / Sprint (2 AP for up to 3 tiles in a line, noise 4). Press 3 again to change the sprint length |
| Q, a short right click on the map, or the wheel button | Action wheel: movement modes and gear with AP cost, charges and availability. Click a segment to choose; click outside, right-click, Esc or Q to close |
| E, or click the object | Contextual: open or close an adjacent door (1 AP), download the files at the terminal (2 AP), collect the intelligence (2 AP) or take down a guard you stand directly behind (2 AP); prefers what you face. The command row shows the action and cost |
| P or *Patrols* | Patrol preview: guards' next moves and waypoints |
| F / G / T, or the action wheel | Decoy (1 AP, 2 charges, range 4, noise 5 at the target) / Stun (2 AP, 1 charge, range 2, guard out 2 enemy phases) / Takedown (2 AP, from directly behind a guard that is not pursuing you and cannot see you, out 3 phases, silent) |
| While targeting | Tab / Shift+Tab, arrows or WASD cycle targets; click a highlighted tile to select it and click it again (or Enter, or *Confirm*) to use it; Esc, right click or *Cancel* cancels (nothing spent) |
| Space or *End Turn* | End the turn; unused AP is lost |
| Left click | Move to the tile in the current mode (path and reach shown on hover; stops when AP runs out or anything reacts). Paths never cross a red capture tile in front of a guard; such destinations are refused and shown in red |
| Mouse wheel, + / - , 0 | Zoom in or out around the cursor; 0 fits the whole map |
| Right or middle drag | Pan the map while zoomed |
| Hover the map | Tooltip: area, guards, cameras, doors, objectives, capture tiles, who watches the tile |
| L / H or F1 / V | Security comms panel / controls panel / show or hide the HUD (also the HUD buttons; the message ticker opens comms) |
| Z or *Undo* | Undo the last safe movement this turn (walk, quiet move or whole sprint). Movement that alerted a guard, or anything before using equipment, the terminal or ending the turn, is locked in |
| R | Restart the mission (asks first while a mission is in progress; also in the pause menu) |
| Esc or *Menu* | Pause menu: resume, restart, settings, return to the main menu |

Goal: reach the terminal (**TERM**), take the files, then reach extraction (**LOCK** changes to **EXIT**) without being captured. Guards (numbered squares, wedge = facing) see 5 tiles in a 90° cone. Their state shows as PAT / INV / PUR / SRCH, and their cones are plain, dotted or hatched. A guard that has spotted you can capture you if it starts its move next to you after you've had a turn to react. Wall cameras (C1, C2) watch the scan-lined tiles: they can't catch you, but they raise the facility alert (top bar: NORMAL / SUSPICIOUS / CONFIRMED INTRUSION) and send guards to where they saw you. Doors show OPEN, SHUT or LOCKED.

## Assets

Art (`assets/art/`) and audio (`assets/audio/`) are original and generated by the project's own scripts; no third-party assets are used. Regenerate them (then import) with:

```powershell
& $env:GODOT_BIN --headless --path . --script res://tools/art/generate_art.gd
& $env:GODOT_BIN --headless --path . --script res://tools/audio/generate_audio.gd
& $env:GODOT_BIN --headless --path . --import
```

After generation the files are the source of truth and may be edited or replaced. Audio licence: [assets/audio/LICENSE.md](assets/audio/LICENSE.md). Volume buses: Music, Ambience, SFX (settings menu in M5D).

## Run tests

```powershell
powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1
# (imports the PNG art first; a fresh clone needs no editor run)
```

This runs every `tests/test_*.gd` headless. It exits non-zero if any test fails or Godot reports a script error. See [docs/TESTING.md](docs/TESTING.md).

## Repository

Private. Generated caches (`.godot/`), build output, local environment files and credentials are excluded via `.gitignore`. Experimental binaries, models and generated results are kept outside the repository.
