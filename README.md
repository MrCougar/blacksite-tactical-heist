# Blacksite: Tactical Heist

A single-player, turn-based tactical stealth game in 2D top-down view. Infiltrate a research facility, retrieve classified files from a terminal, and reach extraction without getting captured.

- **Engine:** Godot 4.7 (Compatibility renderer), GDScript
- **Platform:** Windows
- **Optional AI:** Python/Flask backend using the Gemini API acts as a security commander. The game is fully playable offline with a deterministic fallback.
- **Visual direction:** dark cyberpunk atmosphere, minimalist tactical visuals

## Status

**Milestone M1 (core gameplay greybox): implemented, with all automated tests passing.** The prototype is playable: grid movement, action points, turns, the terminal objective, extraction and restart. There are no guards yet; they arrive in M2. See [docs/PROGRESS.md](docs/PROGRESS.md) for verification details and open decisions.

| Milestone | Scope |
|---|---|
| M0 | Pre-production and project foundation |
| M1 | Grid, movement, action points, turns, objectives, extraction, restart |
| M2 | Guards, pathfinding, vision, detection, pursuit, capture |
| M3 | Equipment, nonlethal combat, doors, cameras, security escalation |
| M4 | AI security commander, backend integration, validation, offline fallback |
| M5 | Visual assets, animation, audio, interface, balancing |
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
- Python 3 is needed only for the optional AI backend (M4).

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

### Controls

| Input | Action |
|---|---|
| WASD / arrow keys | Move one tile (1 AP) |
| E or *Access Terminal* | Use the terminal from a directly adjacent tile, no diagonals (2 AP) |
| Enter or *End Turn* | End the turn; unused AP is lost |
| R or *Restart* | Restart the mission |

Goal: reach the terminal (**TERM**), take the files, then reach extraction (**LOCK** changes to **EXIT**).

## Run tests

```powershell
powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1
```

This runs every `tests/test_*.gd` headless. It exits non-zero if any test fails or Godot reports a script error. See [docs/TESTING.md](docs/TESTING.md).

## Repository

Private. Generated caches (`.godot/`), build output, local environment files and credentials are excluded via `.gitignore`. API keys belong only in the backend's environment and must never be committed.
