# Changelog

All notable changes to this project are documented here. The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-11-28

First release.

### Gameplay
- Turn-based stealth on a tile grid with 4 action points per turn: walk, quiet movement and sprint, each with its own AP cost and noise.
- One handcrafted mission: a 24 × 18 research facility with nine themed areas, six guards, five cameras (three rotating) and eight doors. Download the research files at the terminal, then reach the extraction lift; an optional security-intelligence objective.
- Contextual interaction with doors, the terminal, the intelligence cabinet and takedowns from behind.
- Nonlethal gear: noise decoys, a stun device and takedowns, each fully validated before use.
- Movement undo for safe moves, with irreversible boundaries proven by state comparison.
- The mission is always completable undetected and without equipment.

### AI and security
- Deterministic guards with vision cones, line of sight, hearing, investigation, pursuit, search and patrol schedules (waits, look stops, back-and-forth routes).
- Immediate capture on the tile directly in front of an active guard; side and rear approaches stay safe.
- Security cameras, doors, a three-level facility alert and discovery of downed guards.
- A deterministic, fully offline security commander that sends investigators and cordons exits; every plan is validated, with a broadcast fallback. Guards and the commander never see the player's hidden position.

### Interface
- Minimal floating HUD with expandable objectives, security comms and controls panels, and a HUD visibility toggle.
- Radial action wheel for movement modes and gear, with costs, charges and availability.
- Patrol preview, rotating-camera preview and marked capture tiles.
- Main menu, mission briefing, pause menu, results screens and an illustrated How to Play field manual.
- Complete mouse-only play: click-to-move along safe paths, mouse targeting, and every command as a button.

### Presentation
- Layered cyberpunk pixel art with themed areas, lighting, character and effect animation.
- An adaptive two-layer synth score, facility ambience and sound effects.
- Original application icon.

### Settings and accessibility
- Fullscreen, borderless and windowed modes, window size, VSync and interface scale (80–130 %), with pixel-snapped map scaling at any resolution.
- Separate music, ambience and effects volume.
- Remappable keys with conflict checks; the HUD and help always show the active keys.
- Colour is never the only indicator of a game state.

### Platform
- Standalone Windows x64 build: a single executable, no installation or other software, fully offline.

[1.0.0]: https://github.com/MrCougar/blacksite-tactical-heist/releases/tag/v1.0.0