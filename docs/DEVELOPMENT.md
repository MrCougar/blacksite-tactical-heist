# Development

Setup, conventions, tests, tools, assets and the release process for Blacksite: Tactical Heist. Rules are specified in [GDD.md](GDD.md) and structure in [ARCHITECTURE.md](ARCHITECTURE.md).

---

## 1. Setup

- **Godot 4.7.2** stable, standard build (not .NET), Compatibility renderer.
- Scripts find Godot through the `GODOT_BIN` environment variable, so no machine-specific paths are stored in the repository. Point it at the **console** executable, which prints to the terminal:

  ```powershell
  [Environment]::SetEnvironmentVariable("GODOT_BIN", "C:\path\to\Godot_v4.7.2-stable_win64_console.exe", "User")   # persistent
  $env:GODOT_BIN = "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"                                              # this session
  ```

- Open `project.godot` in the editor, or run `& $env:GODOT_BIN --path .`. To test display modes from the editor, turn off *Embed Game on Next Play* in the Game tab: the embedded Game view keeps its own window.

---

## 2. Conventions

- GDScript with static typing; Godot style naming (snake_case, PascalCase classes); tabs.
- Simulation logic lives in `RefCounted` classes with no scene-tree dependency; presentation only observes state and sends commands.
- Scripts reference each other through `preload` constants, not `class_name`, so headless runs never depend on the editor's class cache.
- Commands return an `ActionResult` and validate fully before mutating, so a rejected command changes nothing.
- The core is deterministic: no unseeded randomness, wall-clock time or frame timing in rules.
- Balance values come from `GameRules`, never literals in logic.
- Guard and commander logic never read the player's unperceived position (ARCHITECTURE.md §6).
- No reference cycles between `RefCounted` objects (for example a lambda capturing `self` stored on an owned object); the test wrapper fails on leaked objects.
- A new system that changes security state or reveals hidden information registers an undo irreversibility probe or calls `MovementHistory.commit()` (ARCHITECTURE.md §5).
- Security-relevant changes go through `MissionState.log_event()` with structured fields; anything the commander may see is `authorized` and never contains the player's unobserved position.
- The rules in GDD.md change in the same commit as the code that changes them.

---

## 3. Automated tests

```powershell
powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1
```

Raw equivalent: `& $env:GODOT_BIN --headless --path . --script res://tests/run_tests.gd`. The wrapper imports the assets first, so a fresh clone needs no editor run.

- **Runner:** a dependency-free in-repo runner (`tests/run_tests.gd`). Every `tests/test_*.gd` extends `tests/test_case.gd`; each `test_*` method runs on a fresh instance and may `await`.
- **Failing a run:** exit code 0 only if every test passes. A test fails if an assertion fails or if it makes no assertions (catching tests aborted by a runtime error). The wrapper also fails the run on any `SCRIPT ERROR` or `Parse Error` in Godot's output and on leaked objects at exit.
- **Fixtures:** `tests/test_case.gd` provides an open test room, `room_mission()`, `guard_spec()` and event counting. `tests/stealth_route.gd` holds reference routes that complete each level undetected and without equipment; `levels/greybox_facility.gd` and `levels/security_facility.gd` are frozen fixtures and must not be modified.
- **Coverage (301 tests at 1.0.0):**
  - map parsing, movement, AP and turns, objectives, extraction and restart;
  - guard states, perception, hearing, pathfinding, information sharing, and that guard decisions never depend on the hidden player position;
  - front-tile capture, equipment, incapacitation and recovery, movement undo and its irreversible boundaries;
  - cameras, doors, the facility alert, discovery, the security feed, patrol schedules and preview, the optional objective;
  - the security commander and its validator, against the plain broadcast;
  - determinism and full restart;
  - undetected replays of every reference route;
  - the real gameplay scene: HUD, targeting, undo, key bindings, mouse movement with safe paths, the action wheel with real routed mouse events, contextual takedowns, the HUD toggle, and a complete mission played with the mouse only;
  - the application shell: menus, pause, results, settings persistence and invalid saves, display scaling and pixel snapping, the field manual;
  - art and audio assets load and the audio follows the game state.

### Manual checks before a release

Play the exported build in its own window:
1. a complete mission with keyboard and with mouse only;
2. capture from the front, safe side and rear approaches, a takedown from behind;
3. every display mode, VSync and interface scale (80–130 %), and settings and key bindings surviving a relaunch;
4. restart and abandon confirmations, both results screens;
5. the action wheel at screen edges and while targeting;
6. audio levels and the three volume sliders.

---

## 4. Developer tools

| Tool | Purpose |
|---|---|
| `tools/run_tests.ps1` | Test wrapper (§3). |
| `tools/find_stealth_route.gd` | Searches for an undetected winning route. `-- greybox` and `-- security` use breadth-first search; the research facility needs waypoint (legs) mode, for example `-- research "[]" @legs.json` with legs `[[6,10],[8,8],[9,7],[9,5],[15,3],[17,3],"T",[20,7],[12,10],[11,12],[15,14],[17,14],"E"]` (with the intelligence: `[[2,7],"I",[6,10],[8,8],[9,7],[9,5],[15,3],[17,3],"T",[20,7],[12,10],[11,12],[15,14],"E"]`). Legs are greedy: if one fails, merge or drop intermediate waypoints. Regenerate the matching route in `tests/stealth_route.gd` whenever a layout, route, camera, door or detection rule changes. |
| `tools/measure_performance.gd` | Timings of the simulation hot paths per level; check after level or rule changes. |
| `tools/evaluate_commander.gd [count]` | Compares the security commander with the plain broadcast on generated incidents. Run after changing commander logic. |

Run a tool with `& $env:GODOT_BIN --headless --path . --script res://tools/<tool>.gd -- <args>`.

---

## 5. Assets

All art, audio and the icon are original and produced by the project's own generators. After generation the files are the source of truth and may be edited or replaced; record any external replacement and its licence (see [LICENSING.md](../LICENSING.md)).

```powershell
& $env:GODOT_BIN --headless --path . --script res://tools/art/generate_art.gd     # assets/art (32 px per tile)
& $env:GODOT_BIN --headless --path . --script res://tools/art/generate_icon.gd    # assets/icon (PNG sizes + .ico)
& $env:GODOT_BIN --headless --path . --script res://tools/audio/generate_audio.gd # assets/audio (deterministic)
& $env:GODOT_BIN --headless --path . --import
```

Audio buses (`default_bus_layout.tres`): Music, Ambience, SFX.

---

## 6. Release process

1. **Export templates:** install the official Godot 4.7.2 export templates (Editor → Manage Export Templates, or the `.tpz` from the official release, verified against its published `SHA512-SUMS.txt`).
2. **rcedit** (icon and version metadata on the executable): `rcedit-x64.exe` v2.0.0 from the official [electron/rcedit](https://github.com/electron/rcedit/releases) release. The upstream binary is unsigned and has no published checksum; the copy used for 1.0.0 matched the release's file size (1,360,384 bytes), passed a Windows Defender scan, and has SHA-256 `3E7801DB1A5EDBEC91B49A24A094AAD776CB4515488EA5A4CA2289C400EADE2A`. Set its path in the editor settings (*Export → Windows → rcedit*). It is not stored in the repository.
3. **Checks:** run the test suite and the manual checks (§3).
4. **Package:**

   ```powershell
   powershell -File tools/release/package.ps1 -Version 1.0.0
   ```

   This exports the *Windows Desktop* preset (a single `Blacksite.exe` with the game data embedded; `tests/`, `tools/`, `docs/` and Markdown files excluded) and builds `build/Blacksite-v<version>-windows-x64.zip` with `README.txt`, `LICENSE.txt`, `LICENSING.txt` and `THIRD_PARTY_NOTICES.txt`. The notices are generated from the engine's own licence data (`tools/release/write_notices.gd`). It prints the size and SHA-256.
5. **Verify the exported build:**
   - Run the release executable from a fresh extraction with Godot off `PATH`, and check its log (`%APPDATA%\Godot\app_userdata\Blacksite- Tactical Heist\logs\godot.log`).
   - Export templates refuse `--script` and scene arguments. For scripted checks inside the exported runtime, make a throwaway debug export whose main scene is a temporary check scene. Never commit it, and restore `project.godot` afterwards.
6. **Release notes** live in `docs/release-notes/`; the changelog follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).
