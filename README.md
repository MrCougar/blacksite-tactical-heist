# Blacksite: Tactical Heist

A single-player, turn-based tactical stealth game in 2D top-down view. Infiltrate a research facility, retrieve classified files from a terminal, and reach extraction without getting captured.

- **Engine:** Godot 4.7 (Compatibility renderer), GDScript
- **Platform:** Windows
- **Optional AI:** Python/Flask backend using the Gemini API acts as a security commander. The game is fully playable offline with a deterministic fallback.
- **Visual direction:** dark cyberpunk atmosphere, minimalist tactical visuals

## Status

**Milestone M0 (pre-production) — complete, awaiting review.** No gameplay is implemented yet. See [docs/PROGRESS.md](docs/PROGRESS.md) for verified environment status, pending work and open decisions.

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

Requirements so far:

- Godot **4.7.2** stable (standard build, not .NET). Open `project.godot` in the editor.
- Python 3 is needed only for the optional AI backend, introduced in M4.

The project cannot be run yet: there is no main scene until M1. Test and backend setup instructions will be added in the milestones that introduce them.

## Repository

Private. Generated caches (`.godot/`), build output, local environment files and credentials are excluded via `.gitignore`. API keys belong only in the backend's environment and must never be committed.
