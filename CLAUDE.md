# Blacksite — Project Instructions

Project-specific instructions only. General engineering rules come from the user's global CLAUDE.md.

## Sources of truth
- Gameplay rules: [docs/GDD.md](docs/GDD.md) — authoritative. Change it in the same change as any feature addition/removal.
- Structure and data flow: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Milestone scope and acceptance criteria: [docs/ROADMAP.md](docs/ROADMAP.md)
- Test strategy: [docs/TESTING.md](docs/TESTING.md)
- Current state, environment, open decisions (D-xx): [docs/PROGRESS.md](docs/PROGRESS.md)

## Scope discipline
- Work only within the current milestone (see PROGRESS.md). Stop at milestone boundaries.
- Do not implement features affected by an unresolved decision [D-xx]; ask or record a proposal instead. Do not invent mechanics beyond the GDD.
- Create modules/directories only in the milestone that implements them.

## Environment
- Repository root = this folder (`blacksite/`), which is the Godot project root.
- Godot 4.7.2, Compatibility renderer (`gl_compatibility`). Not on PATH: the executable is found through the `GODOT_BIN` environment variable (path to the `_console.exe` build). Never commit machine-specific paths.
- Run tests: `powershell -File tools/run_tests.ps1` (see README for `GODOT_BIN` setup).
- Do not hand-edit `project.godot` or `*.import` files unless necessary; prefer editor-equivalent settings and explain changes.
- Do not install dependencies (GUT, Python packages, runtimes) or download models without approval.

## Code conventions
- GDScript with static typing; Godot style guide naming (snake_case, PascalCase classes); tabs (Godot default).
- Simulation logic in `RefCounted` classes with no scene-tree dependency; presentation only observes state and sends commands.
- Reference scripts through `preload` constants, not `class_name`, so headless runs don't depend on the editor's class cache.
- Commands return an `ActionResult`; validate fully before mutating, so rejected commands change nothing.
- Core must stay deterministic: no unseeded randomness, wall-clock time, or frame timing in rules.
- Balance values come from configuration resources, never literals in logic.
- Guard and commander logic must never read the player's unperceived position (see GuardSystem header for the sanctioned reads: vision, collision, recovery co-location and front-tile capture contact).
- Avoid reference cycles between RefCounted objects (e.g. lambdas capturing `self` stored on an owned object); the test wrapper fails on leaks.
- New systems that change security state or reveal hidden information must register a movement-rollback irreversibility probe or call `MovementHistory.commit()` (GDD §5.4).
- If a level layout, guard routes, cameras, doors or detection rules change, regenerate the matching route in `tests/stealth_route.gd` with `tools/find_stealth_route.gd` and keep the undetected-route tests passing. Greybox and security levels are regression fixtures: do not modify them. The research facility needs waypoint mode, e.g. `-- research "[]" @legs.json` with legs `[[6,10],[8,8],[9,7],[9,5],[15,3],[17,3],"T",[20,7],[12,10],[11,12],[15,14],[17,14],"E"]`; the intel route (`RESEARCH_INTEL_ROUTE`) used `[[2,7],"I",[6,10],[8,8],[9,7],[9,5],[15,3],[17,3],"T",[20,7],[12,10],[11,12],[15,14],"E"]`. Legs are greedy: if one fails, try merging or dropping intermediate waypoints.
- Performance: check `tools/measure_performance.gd` after level or rule changes; keep expensive searches out of the test suite.
- Security-relevant state changes go through `MissionState.log_event()` with structured fields; anything the commander may see must be `authorized` and must never contain the player's unobserved position.

## Security commander (M4)
- Deterministic and in-engine (`core/security_commander.gd`): no external runtimes, models, network access or API keys.
- It sees only the facility view and authorized reports (never the player's position or undiscovered takedowns); every plan goes through `DirectiveValidator`, with the broadcast as fallback.
- After changing commander logic, check `tools/evaluate_commander.gd` against the broadcast (`commander_enabled = false`).
- Never commit experimental binaries, models or generated results; the closed LLM experiment lives outside the repo (`../llm-poc/`).

## Milestone completion
- Run the full headless suite; complete the milestone's manual checklist.
- Update PROGRESS.md (status, verified checks, decisions) and CHANGELOG.md.
