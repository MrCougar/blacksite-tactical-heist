# Changelog

All notable changes to this project are documented here. Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added — M1 core gameplay greybox
- Simulation core (`core/`): mission map parsing and validation, mission state, action validation (walk, terminal), turn manager with a distinct enemy phase, mission rules (objective, extraction win, post-victory lock), restart, configurable `GameRules` defaults.
- Handcrafted 12 × 10 greybox facility (`levels/greybox_facility.gd`).
- Greybox main scene with HUD: title, objective, turn, phase, AP, files status, Access Terminal / End Turn / Restart buttons, controls help and event log. Keyboard input (WASD/arrows, E, Enter, R) ignores held-key repeats.
- Dependency-free headless test runner (`tests/run_tests.gd`) with 31 tests, plus `tools/run_tests.ps1` wrapper using `GODOT_BIN`.

### Changed — M1
- `project.godot`: display name "Blacksite: Tactical Heist", main scene, resizable 1280 × 720 window.
- Resolved decisions D-01, D-18, D-19, D-20, D-22; added D-23, D-24.
- Quiet movement and sprint moved from M1 to M2 (introduced with the noise system).
- GDD: terminal is impassable; standing on extraction without files is allowed but does not win; no automatic end of turn.
- Machine-specific Godot path removed from `CLAUDE.md` and `docs/PROGRESS.md`; `GODOT_BIN` is used instead. The M0 commit was amended (`2613962` → `6c7d9ab`) so the path never appears in history.
- M1 review: approved impassable terminal, extraction-without-files allowed without victory, explicit turn end. D-24 resolved: mouse-based movement deferred to M5.

### Added — M0
- Pre-production documentation: README, CLAUDE.md, `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`, `docs/TESTING.md`, `docs/PROGRESS.md`.
- Recorded verified environment: Godot 4.7.2 stable, Compatibility renderer, headless script execution.
- Unresolved design decisions D-01 – D-22 in `docs/PROGRESS.md`.

### Changed — M0
- `.gitignore` extended to exclude build output, local environment files, credentials and Python artifacts.
