# Blacksite: Tactical Heist — Progress

Last updated: 2026-11-25

## Current milestone

**M0 — Pre-production and project foundation: complete, awaiting review.**
Next: **M1** (blocked on decisions D-01, D-18, D-19, D-20, D-22 and on Git initialization — see below).

---

## Verified environment (2026-11-25)

| Check | Result | Method |
|---|---|---|
| Godot executable | Official 4.7.2 win64 console build in a user folder (machine-specific path deliberately not recorded). **Not on PATH**; referenced via `GODOT_BIN`. | File search |
| Engine version | `4.7.2.stable.official.ed1daf0bf` | `--version` |
| Project features | `config/features = ("4.7", "GL Compatibility")` | `project.godot` |
| Renderer | `gl_compatibility` (desktop and mobile) | `project.godot` + runtime `ProjectSettings` probe |
| Headless script execution | Works, exit 0 | `--headless --path . --script <probe>` |
| Headless project run | Fails as expected: *"no main scene defined"* (no scenes exist yet) | `--headless --path . --quit` |
| Git | 2.56.0.windows.4; global `user.name` and `user.email` set | `git --version`, `git config` |
| Git repository | **Not initialized** in `blacksite/` or its parent | `git rev-parse` |
| Python | 3.14.6, `venv` available; Flask and Gemini SDK **not installed** (expected until M4) | `pip show`, import probe |

### Project configuration notes

- `project.godot` is engine-generated and left unmodified.
- `config/name = "Blacksite"` (not the full title) — see D-20.
- `rendering_device/driver.windows = "d3d12"` applies only to Forward+/Mobile renderers; no effect under Compatibility. Harmless, left as generated.
- `3d/physics_engine = "Jolt Physics"` is a 4.x default; unused by a 2D game. Left as generated.
- No main scene yet (created in M1).
- Existing `.gitattributes` (`* text=auto eol=lf`) and `.editorconfig` (utf-8) kept.
- `.gitignore` extended for local environment files, credentials, Python artifacts and build output.

---

## Pending work

- [ ] Review M0 documents.
- [ ] Initialize Git repository at `blacksite/` and create the private remote (D-20); first commit requires approval.
- [ ] Resolve M1-blocking decisions.
- [ ] Optional: set a `GODOT_BIN` environment variable or add Godot to PATH so test commands are portable.

---

## Unresolved decisions

Proposed defaults are suggestions only; nothing is implemented until a decision is recorded here and reflected in the GDD.

| ID | Decision | Proposed default | Needed by |
|---|---|---|---|
| D-01 | Does unspent AP carry over between turns? | No carry-over | M1 |
| D-02 | Noise model: radii per action (walk, quiet, sprint, door, terminal, equipment, decoy); does walking make noise; propagation metric; do walls attenuate? | Path-distance radius; walking makes small noise; quiet smaller | M2 (decoy M3) |
| D-03 | Detection: instant pursue on sight vs suspicion stage; does a sprint stop when detected; checks after guard steps and camera updates? | Suspicion stage at range edge, instant at close range; sprint stops; check after every guard step | M2 |
| D-04 | Line-of-sight algorithm and FOV edge/corner rules | Symmetric tile-center raycast; corners block | M2 |
| D-05 | "Adjacent" for capture and takedown | Orthogonal (4-neighbour), consistent with movement | M2 |
| D-06 | Takedown "facing away" and "unaware" definitions | Player outside guard FOV and on the tile behind; guard in Patrol or Investigate without having perceived the player | M3 |
| D-07 | Decoy: distance metric, LOS requirement, valid tiles. Stun: may it target aware/pursuing guards? | Decoy: Manhattan ≤4, any visible floor tile; Stun: any guard state | M3 |
| D-08 | Alert level triggers, thresholds, decay, per-level effects, search budgets | — (needs design) | M3 |
| D-09 | Cameras: fixed vs sweeping, range/FOV, disable-able? | Fixed or scripted sweep, guard vision rules, not disable-able | M3 |
| D-10 | Doors: do guards open/close doors? Locked-door rules; can the player unlock? | Guards open and pass; locked doors only via level setup or validated directive; player cannot unlock | M3 |
| D-11 | Recovered-guard behavior; discovery rules for incapacitated guards; does an incapacitated guard block a tile? | Recovers into Search; discovery when seen by guard/camera; occupies tile | M3 |
| D-12 | Loss conditions beyond capture; mission scoring/rating | Capture only; no score | M5 |
| D-13 | Replayability mechanism within a single mission | Seeded variants of patrol routes/camera timing, deterministic per seed | M5 (map data may need it earlier) |
| D-14 | Guard activation order; which states use alert movement (2 tiles) | Fixed ID order; Pursue and Search alert, Investigate normal | M2 |
| D-15 | Commander cadence and timing; directive parameter schema; reinforcement source (reassign vs spawn) | Request on alert change or ≥N new events, min interval 3 turns; reassign existing guards only | M4 |
| D-16 | Backend deployment for release (local Flask process vs hosted service) and key custody | Release ships offline-only; backend optional for developers/advanced users | M4 |
| D-17 | Gemini model and SDK version | Choose at M4 start from current models; structured JSON output | M4 |
| D-18 | Test framework | In-repo headless runner (no dependency) | M1 |
| D-19 | Map size, tile size, base window resolution | — (needs design) | M1 |
| D-20 | Repo root (`blacksite/` assumed), remote host for the private repo, project display name in `project.godot` | Root = `blacksite/`; rename display name to full title via editor | M1 |
| D-21 | Information sharing: how guards receive reports (radio range, alert-wide broadcast, cameras → guards) | Cameras and alert changes broadcast last-known position to all guards | M2 |
| D-22 | Terminal: single 2-AP action completes retrieval? Must the player be adjacent or on the tile? | Single action from an adjacent tile | M1 |

---

## Milestone history

| Milestone | Status | Date |
|---|---|---|
| M0 | Complete (pending review) | 2026-11-25 |
