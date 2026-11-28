# Blacksite: Tactical Heist

A single-player, turn-based tactical stealth game in cyberpunk pixel art. Slip into a guarded research facility, download the files from the lab terminal and reach the extraction lift without being caught. Every guard follows readable, deterministic rules, so every plan you make can work.

![Gameplay: the research facility with the patrol preview and a planned path](docs/media/gameplay.png)

## Features

- **Turn-based stealth on a grid.** Four action points per turn; walk, move quietly or sprint, each with its own noise.
- **Readable guards.** Vision cones, hearing, investigation, pursuit and search; a patrol preview shows where each guard will step and turn next. Step onto the tile directly in front of a guard and you are caught at once; that tile is marked on the map.
- **A security system that reacts.** Rotating cameras, doors, a three-level facility alert, discovery of downed guards, and a deterministic security commander that sends investigators and cordons exits.
- **Nonlethal gear.** Decoys, a stun device and takedowns from behind. The mission can always be completed undetected, without any gear.
- **One handcrafted mission:** a 24 × 18 facility with nine themed areas, six guards, five cameras, eight doors and an optional objective.
- **Built for any input.** Full keyboard control with remappable keys, or play entirely with the mouse: click to move along safe paths, and use a radial action wheel for modes and gear.
- **Polished presentation.** Layered pixel art with lighting, animation, a reactive synth score and sound effects; a minimal HUD; an illustrated in-game field manual.
- **Fully offline.** No accounts, no network, no telemetry.

## Screenshots

| | |
|---|---|
| ![Main menu](docs/media/main-menu.png) | ![Mission briefing](docs/media/briefing.png) |
| ![Radial action wheel](docs/media/action-wheel.png) | ![Field manual](docs/media/field-manual.png) |

![Close-up of the pixel art](docs/media/pixel-art.png)

## Download and play

1. Download [`Blacksite-v1.0.0-windows-x64.zip`](https://github.com/MrCougar/blacksite-tactical-heist/releases/download/v1.0.0/Blacksite-v1.0.0-windows-x64.zip) from the [v1.0.0 release](https://github.com/MrCougar/blacksite-tactical-heist/releases/tag/v1.0.0) (SHA-256 `BA933310C14590D5EB5295C8DA9E16B600183B285132AA5179AEF00BF20C982C`).
2. Extract it anywhere and run `Blacksite.exe`. No installation, other software or internet connection is needed.

**Requirements:** Windows 10 or 11 (64-bit) with OpenGL 3.3 capable graphics. Version 1.0.0 has been tested on one Windows PC so far; independent testing on other Windows machines is pending.

The executable is not code-signed, so Windows SmartScreen may ask for confirmation on first launch (*More info* → *Run anyway*). Settings and key bindings are saved to `%APPDATA%\Godot\app_userdata\Blacksite- Tactical Heist\settings.cfg`.

## Controls

Default keys; every key can be remapped in **Settings → Controls**, and everything also works with the mouse alone. **How to Play** in the main menu explains the rules.

| Input | Action |
|---|---|
| WASD / arrow keys, or left-click a tile | Move (the mouse follows the shortest safe path) |
| 1 / 2 / 3 | Walk / Quiet / Sprint (press 3 again to shorten the sprint) |
| Q, right-click or the wheel button | Action wheel: movement modes and gear |
| E, or click the object | Doors, terminal, intelligence, takedown from behind |
| F / G / T | Decoy / Stun / Takedown (then Enter or click twice to confirm, Esc or right-click to cancel) |
| Space | End turn |
| Z | Undo the last safe move |
| P | Patrol preview |
| Mouse wheel, + / -, 0; right or middle drag | Zoom, fit, pan |
| L / H / V | Security comms / controls panel / hide the HUD |
| R / Esc | Restart (asks first) / pause menu |

## Technical overview

Blacksite was created by MrCougar. It is built with Godot 4.7 in statically typed GDScript.

- **Architecture.**
  - The rules run in a deterministic simulation core of plain `RefCounted` classes with no scene-tree dependency. The interface only observes state and sends commands.
  - Every command is fully validated before anything changes, and guards and the security commander never read the player's hidden position.
  - The commander's plans are validated, with a broadcast fallback.
  - Details: [ARCHITECTURE.md](docs/ARCHITECTURE.md).
- **Development methodology.**
  - The game was built in small, reviewed stages, each with written acceptance criteria.
  - The [Game Design Document](docs/GDD.md) is the authoritative rule specification and is updated in the same change as the code.
  - Every stage was manually playtested and approved before it was committed.
- **Testing.**
  - 301 automated tests run headless with a dependency-free in-repo runner.
  - They cover rules, determinism, information hiding and full restart; replays of reference routes that complete each level undetected; the real game scenes, including routed mouse input and a complete mouse-only mission; and settings persistence.
  - The exported build is checked separately before release.
  - Details: [DEVELOPMENT.md](docs/DEVELOPMENT.md).
- **Assets.** All art, audio and the icon are original. They are generated procedurally by scripts in this repository (`tools/art/`, `tools/audio/`); no third-party assets are used.
## Build from source

Requires [Godot 4.7.2](https://godotengine.org/download) (standard build, not .NET).

```powershell
# Point GODOT_BIN at the console executable (once per user)
[Environment]::SetEnvironmentVariable("GODOT_BIN", "C:\path\to\Godot_v4.7.2-stable_win64_console.exe", "User")

# Run the game from source
& $env:GODOT_BIN --path .

# Run the test suite (headless)
powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1
```

Exporting, the release package and the developer tools are described in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Documentation

- [Game Design Document](docs/GDD.md): the complete rules
- [Architecture](docs/ARCHITECTURE.md): structure, data flow and design decisions
- [Development](docs/DEVELOPMENT.md): setup, tests, tools, assets and releases
- [Changelog](CHANGELOG.md)

## License

- **Source code:** [MIT](LICENSE).
- **Original artwork, audio, icon and screenshots:** [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Godot Engine** and its bundled components keep their own licences.

See [LICENSING.md](LICENSING.md) for exactly what each licence covers.
