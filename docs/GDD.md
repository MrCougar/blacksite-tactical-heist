# Blacksite: Tactical Heist — Game Design Document

The authoritative specification of the game's rules for version 1.0. Every numeric value is a configurable default in `core/game_rules.gd` (`GameRules`), not a hard-coded rule (see [ARCHITECTURE.md](ARCHITECTURE.md#configuration-and-balance)).

---

## 1. Overview

| Item | Value |
|---|---|
| Genre | Single-player, turn-based tactical stealth |
| Perspective | 2D top-down, tile grid, layered 3/4 pixel art |
| Engine / language | Godot 4.7 (Compatibility renderer), GDScript |
| Platform | Windows (64-bit) |
| Content | One handcrafted mission in a 24 × 18 research facility |
| AI | Deterministic guards and a deterministic security commander that coordinates their responses (§9) |

### Mission premise

The player infiltrates a research facility, retrieves classified files from a terminal, and reaches an extraction point.

### Design pillars

1. **Readable, deterministic tactics.** Every outcome follows from visible rules. Guards act only on what they have observed or been told.
2. **Stealth first.** The mission is always completable without detection and without equipment; gear widens options rather than being required.
3. **Fair escalation.** Security reacts to evidence. The commander adds pressure but can never make the mission impossible.

---

## 2. Win and loss conditions

- **Objective:** retrieve the research files by interacting with the terminal (§5.2). The files can be acquired only once.
- **Optional objective:** collect the security intelligence in the Security Office (§5.5). It never affects victory or defeat; its status is shown in the HUD and the mission result.
- **Win:** the player stands on the extraction tile while holding the files. Win is evaluated after every state change. Standing on the extraction tile without the files is allowed but does not complete the mission.
- **Loss:** the player is captured (§6.6). There is no turn limit and no score.
- **After the mission ends,** all gameplay actions are rejected until restart.
- **Restart:** possible at any time, including after win or loss (it asks first while a mission is in progress, §10.9). It restores the exact initial state: player position, AP, turn counter, objectives, every guard (position, facing, state, route progress, schedule, knowledge), camera facings, the event log and information counters.

---

## 3. Grid and map

- The facility is a rectangular grid of tiles; the mission map is **24 × 18** (§8.7). The window is resizable with a 1280 × 720 baseline, and the map scales to fit (§10.5).
- Positions are integer grid coordinates (column, row) and are authoritative. Pixel positions are presentation only.
- Tile types: floor, wall, door (open, closed or locked), terminal, intelligence cabinet, extraction point. Security cameras are mounted on wall tiles and do not occupy floor.
- The **terminal** and the intelligence cabinet are impassable; they are used from an orthogonally adjacent tile. The extraction tile is walkable.
- Movement is **four-directional** (no diagonal steps).
- **Occupancy:** a tile holds at most one active character. Incapacitated guards still occupy their tile for other guards, but the player may step over them (§7.4).
- Walls are impassable and block vision (§6.3) and noise (§6.5). Closed and locked doors block movement, vision and noise; open doors block none of them (§8.3).

### 3.1 Test fixtures

Two smaller 12 × 10 levels are kept as regression fixtures for the automated tests: `levels/greybox_facility.gd` (two patrolling guards, no doors or cameras) and `levels/security_facility.gd` (the same footprint with doors and cameras, §8.6). Each has a reference route that completes it undetected (`tests/stealth_route.gd`).

---

## 4. Turn structure

The game alternates between a **player phase** and an **enemy phase**.

1. **Player phase.** The player has **4 AP** and performs any sequence of legal actions. The phase ends only when the player chooses End Turn. At 0 AP the player can still end the turn but cannot take AP-consuming actions. **Unused AP is discarded when the turn ends.**
2. **Enemy phase.** All player actions are rejected. Guards activate one at a time in ascending ID order; capture is checked after every guard step or turn (§6.6). Rotating cameras then turn, incapacitation timers advance, and the security commander's validated plans take effect as reports arrive (§9).
3. Win and loss are evaluated after every state change that could affect them.

After the enemy phase, AP is replenished and the next player phase begins. The **turn counter** starts at 1 and increases at the start of each player phase.

---

## 5. Player

### 5.1 Actions

| Action | AP cost | Effect | Noise radius |
|---|---|---|---|
| Walk | 1 per tile | Move 1 tile orthogonally | 1, after each step |
| Quiet move | 2 per tile | Move 1 tile orthogonally | 0 (silent) |
| Sprint | 2 total | Move **1–3** tiles in **one** orthogonal direction | 4, after each step |
| Door interaction | 1 | Open or close an orthogonally adjacent unlocked door (§8.3) | 2, at the player's tile |
| Terminal interaction | 2 | Retrieve the research files (§5.2) | 1, at the player's tile |
| Collect intelligence | 2 | Collect the optional objective (§5.5) | 1, at the player's tile |
| Noise decoy | 1 | Noise at a target tile (§7.1) | 5, at the target |
| Stun device | 2 | Incapacitate a guard for 2 enemy phases (§7.2) | 2, at the target |
| Nonlethal takedown | 2 | Incapacitate a guard for 3 enemy phases (§7.3) | 0 (silent) |
| End turn | 0 | Ends the player phase | None |

- An action is legal only in the player phase, with enough AP, and when all its preconditions hold. Illegal actions are rejected without changing any state and never cost AP.
- Movement targets must be inside the grid, walkable and not occupied by an active guard.
- **Sprint:** the player chooses a direction and a distance of 1–3 tiles. The whole path is validated **before** AP is charged; an invalid path is rejected at no cost.
- Each input produces at most one action; held-key repeats do not generate extra moves.
- **Input** (default keys, all remappable, §10.9): WASD or arrows move; 1 / 2 / 3 select Walk / Quiet / Sprint (3 again shortens the sprint 3 → 2 → 1); **E** is the contextual interaction (§5.6); F / G / T select gear; **Space** ends the turn; **Enter** only confirms a target; **Z** undoes; **P** toggles the patrol preview; **Q** opens the action wheel; **V** hides the HUD; **Esc** opens the pause menu. With the mouse, clicking a tile moves there, clicking an adjacent door, terminal, intelligence or eligible guard uses it, and a short right click opens the action wheel. The whole game is playable with the mouse alone (§10.9).

### 5.2 Terminal interaction

- Requires the player to be **orthogonally adjacent** to the terminal and to **explicitly** interact (never automatic).
- Costs **2 AP** and emits noise of radius 1. Fails without cost if not adjacent, AP is insufficient, or the files were already acquired.

### 5.3 Step resolution and detection timing

After **each completed movement step** (walk, quiet move, every tile of a sprint), in order:
1. the player's position updates;
2. noise is emitted at the new tile, if the mode makes noise (§6.5);
3. every guard's and camera's perception is re-evaluated (§6.3, §8.2), and capture is checked (§6.6);
4. win and loss are evaluated.

If a guard **newly** detects the player during a sprint, the sprint stops on that tile and its AP is not refunded.

### 5.4 Movement undo

During the player phase the player may undo recent **safe** movements, most recent first (Z or the Undo button).

- **Eligible:** walk, quiet move and sprint (a sprint is undone as a whole). Undo restores the exact earlier position and AP.
- **Safe** means the movement changed nothing but the player's position and AP. The engine compares snapshots of guard state and knowledge, camera state, the facility alert, doors, security communications, mission state and inventory taken before and after each movement; any difference makes it **irreversible**. Eligibility never depends on log text or visuals.
- **Irreversible boundaries** commit the action and clear earlier undo history: a sighting; any change to a guard's knowledge or behaviour (including noise responses); any change to security communications; equipment use; acquiring the files; collecting the intelligence; a door interaction; completing or failing the mission; ending the turn. If anything irreversible happens during a sprint, the whole sprint is committed.
- Safe movements made **after** a boundary can still be undone back to it.
- Undo is unavailable while targeting, during the enemy phase and after the mission ends. Restart clears all history.
- Walking back is a normal action that costs AP; it is not an undo.
- Any new system that reveals hidden information must treat the revealing movement as an irreversible boundary (ARCHITECTURE.md, "Movement undo").

### 5.5 Security intelligence (optional objective)

- An intelligence cabinet stands in the Security Office. It is impassable and does not block sight.
- Collecting it follows the terminal rules (§5.2): orthogonally adjacent, explicit interaction, **2 AP**, noise of radius 1. Once per mission; failed attempts cost nothing.
- Collection is an irreversible boundary for undo (§5.4). The facility is not told.
- Victory requires only the files and extraction. The guarantee of an undetected, equipment-free route applies to the primary objective; a separately tested route also collects the intelligence.

### 5.6 Contextual interaction

- **E** uses the interactable next to the player: a door (open or close), the terminal, the intelligence cabinet, or a **takedown** of an eligible guard the player stands directly behind (§7.3). Eligibility and AP costs are the actions' own; a contextual takedown is the same validated command as the gear, with no targeting step.
- **Choice:** the object the player faces (the last movement direction) if it can be used now; otherwise the first usable one in a fixed order: terminal, intelligence, takedowns, then doors Up, Right, Down, Left. If none can be used, the faced (or first) one is tried so its refusal is explained.
- **Mouse:** clicking an adjacent closed door, the terminal, the intelligence or an eligible guard uses it. Distant guards are never approached automatically.
- The HUD's command row shows what E would do and its cost ("Open door [E] 1 AP", "Take down G2 [E] 2 AP"); it is hidden when nothing is next to the player.

---

## 6. Guards

### 6.1 General rules

- Guard behaviour is **deterministic**: identical state and inputs always produce identical decisions. No randomness is used.
- Guards act **only on observed or reported information**: their own vision, noise they hear, and reports from guards, cameras or the commander (§6.7, §9). Guard planning never uses the player's hidden position.
- Each guard holds a **knowledge record**: a destination tile (last observed position, heard disturbance or reported location) with its turn and a global sequence number. Older information never overwrites newer information.
- Level data configures each guard's ID, starting tile, facing and patrol route (§6.8).

### 6.2 States and transitions

| State | Meaning | Movement per activation |
|---|---|---|
| Patrol | Follows its patrol route | 1 tile |
| Investigate | Travels to a heard or reported location, then looks around | 1 tile |
| Pursue | Currently sees the player; chases the observed position | up to 2 tiles |
| Search | Lost sight; travels to the last known position, then looks around | up to 2 tiles |
| Incapacitated | Stunned or taken down: no action, vision, hearing or reports (§7.4) | 0 |

Transitions:
- **Any active state → Pursue:** the guard sees the player (immediately; no suspicion stage).
- **Pursue → Search:** the guard loses sight. The search target is the last observed position.
- **Search / Investigate → Pursue:** sight is reacquired.
- **Patrol / Search / Investigate → Investigate:** the guard hears noise or receives a report with newer information.
- **Investigate / Search → Patrol:** after reaching the destination the guard looks around (one 90° clockwise turn per activation) for **3 activations** (5 at Confirmed Intrusion, §8.1), then resumes its route.
- **Unreachable destination:** an investigating or searching guard that makes no progress for **3 consecutive activations** abandons the destination and resumes patrol. A patrolling guard stalled for 3 activations skips to its next waypoint.
- A destination occupied by another guard counts as reached once the guard is orthogonally adjacent to it.
- Pursuing guards stop when orthogonally adjacent to the observed position and turn to face it.
- A guard stops moving for the rest of its activation when its state changes.

### 6.3 Perception

- Vision range: **5 tiles** (Euclidean distance between tile centres, inclusive). Field of view: **90°** centred on the facing; the cone boundary is included.
- Line of sight: a symmetric supercover line between tile centres. Any opaque tile it touches blocks sight; at an exact corner crossing both side tiles count, so solid corners block. Walls and closed or locked doors are opaque; the terminal and open doors are not. Characters do not block sight.
- Guards face their last movement direction; looking around and collisions rotate them.
- Perception is re-evaluated after every player movement step and every guard step or rotation. The vision overlay uses exactly the same calculation as detection.

### 6.4 Movement and pathfinding

- Four-directional cheapest paths; walls, the terminal, locked doors and the map edge are never entered. A closed unlocked door costs 2 (the guard opens it with one movement and enters with the next).
- Among equally short paths, each step prefers the direction pointing most directly at the destination, then the order Up, Right, Down, Left, which keeps a pursuing guard facing its target.
- Guards never share a tile with the player or another guard. If the next step is held by another guard, the guard re-plans once around guards; if no step is available, it waits.
- A guard planning from its knowledge may step toward the player's actual tile without knowing it is occupied. This is a **physical collision**: the guard does not move but turns to face that tile.

### 6.5 Hearing

- Noise propagates by **shortest traversable grid distance**; walls, closed doors and other non-walkable tiles stop it, characters do not.
- A guard hears a noise if its tile is within the radius. Radius 0 is silent. Guards opening doors make no noise.
- Hearing reveals the **disturbance location only**, never the player's later position. A guard that currently sees the player ignores noise.

### 6.6 Capture

- An **active** guard (any state except Incapacitated) captures the player **immediately** when the player stands on the tile **directly in front of it**: orthogonally adjacent, in its facing direction. The guard's state, awareness and detection history do not matter.
- Capture is checked whenever perception is re-evaluated: after every player step (a sprint stops there) and action, every guard step, door opening or turn, recovery from incapacitation and camera rotation.
- There is **no grace period**: a pursuer that walks up to the player and turns to face them captures in that same activation.
- **Side, rear and diagonal** contact never captures on its own, so side and rear approaches stay open for stealth and takedowns (§7.3). A guard that turns or steps to face an adjacent player does capture.
- Capture ends the mission at once: the enemy phase stops and gameplay actions are rejected until restart. If one step would both capture and complete extraction, capture takes precedence.
- The front tile of every active guard is marked on the map, and mouse paths never cross it (§10.3, §10.9).

*Design note:* an earlier rule captured only at the start of a pursuing guard's activation, after the player had had a turn to react. Breaking line of sight repeatedly could then delay capture indefinitely. The front-tile rule is immediate and visible, and it keeps the rear approach meaningful.

### 6.7 Information sharing

- Noise is **local**: only guards within the radius hear it.
- A **new detection** produces a sighting report (observed tile, turn, sequence number). The security commander (§9) decides who responds: **investigators** receive the report and go to the reported tile, **interceptors** receive only an exit to hold, and the rest keep patrolling.
- Receiving a report or an interception post is **not** a detection: it never sets Pursue and the guard does not track the player afterwards.
- Continuous observation by the spotter updates only its own knowledge; it is not re-broadcast. Older reports never overwrite newer knowledge.
- **Camera reports** are handled like sightings (§8.2). **Discovery reports** about an incapacitated guard rank below player observations (§8.5).
- **Broadcast fallback:** with the commander disabled (`commander_enabled = false`) or if its plan fails validation, a report goes to every eligible guard.

### 6.8 Patrol schedules

- A waypoint is a tile or `{pos, wait, look}`: `wait` is the number of activations the guard stays; `look` is a list of facings it turns to, one per activation. The stop lasts `max(wait, number of looks)` activations.
- Routes loop by default; `pingpong` routes walk back and forth without repeating the end waypoints.
- A stop happens only when the guard arrives at the waypoint while patrolling. Leaving patrol cancels it; on return the guard heads for the same waypoint and stops again.
- Schedules are deterministic and restart restores them.

---

## 7. Equipment and abilities

All equipment uses AP from the current player phase. Charges do not regenerate. Every use is **fully validated before any effect**; a rejected use costs neither AP nor charges.

| Item | Start | Cost | Target | Effect | Noise |
|---|---|---|---|---|---|
| Noise decoy | 2 charges | 1 AP | Walkable, unoccupied tile at grid distance 1–4, with clear line of sight | Noise at the target tile | radius 5 at the target |
| Stun device | 1 charge | 2 AP | Any active guard at grid distance 1–2, with clear line of sight | Incapacitated for **2** enemy phases | radius 2 at the target |
| Nonlethal takedown | unlimited | 2 AP | A guard in Patrol, Investigate or Search whose **rear tile** the player occupies, with the player outside its vision cone | Incapacitated for **3** enemy phases | silent |

### 7.1 Noise decoy

- Line of sight uses the same rule as guard vision (§6.3), traced from the player's tile.
- Guards hear the decoy through the normal noise system and investigate the **decoy tile**. A decoy never reveals the player's position.

### 7.2 Stun device

- Works against every active guard state, including Pursue.
- The target is incapacitated first, then the noise is emitted, so the target does not hear it. Other guards within 2 path tiles investigate and may discover the downed guard (§8.5).

### 7.3 Nonlethal takedown

- The player must stand on the guard's rear tile (the tile opposite its facing) and be **outside its current vision cone**, checked at that moment.
- Eligible states: Patrol, Investigate and Search. A guard is not rejected for having seen the player earlier. Pursuing and incapacitated guards are ineligible.
- Available through the gear (choosing the target) or contextually with E or a click on the guard (§5.6).

### 7.4 Incapacitation and recovery

- Incapacitated guards cannot move, see, hear, investigate, report or capture. They keep occupying their tile for other guards; the player may **step over** them at normal movement cost. They cannot be stunned or taken down again until they recover. Their knowledge is frozen.
- **Duration** counts complete enemy phases; timers advance at the end of each enemy phase, after every guard has activated.
- **Recovery:** the guard searches **its own tile** and gains no knowledge of the player. Perception is re-evaluated at once: a guard that gets up with the player on its front tile captures (§6.6); beside or behind a downed guard is safe.
- **Recovery under the player:** if the player stands on the guard's tile, the guard gets up on the first free neighbouring floor tile (Up, Right, Down, Left), facing away from the player. If none is free, it stays down one more enemy phase.

### 7.5 Targeting

- Choosing equipment (F / G / T or the action wheel) enters targeting if the item is available and has a valid target; otherwise the reason is shown and nothing changes.
- Valid targets are highlighted, nearest first. Tab / Shift+Tab or the movement keys cycle; a click selects a highlighted tile. **Enter**, a second click on the selected tile or the banner's *Confirm* button uses it; **Esc**, a right click or *Cancel* cancels without spending anything.
- While targeting, movement, End Turn and interactions are disabled. Restart remains available.

### 7.6 Completion without equipment

The mission is completable without detection and without any equipment. Reference routes for the mission and both fixtures are replayed by the automated tests.

---

## 8. Security systems

### 8.1 Facility alert levels

| Level | Name | Trigger | Effect |
|---|---|---|---|
| 0 | Normal | Mission start | Look-around budget 3 |
| 1 | Suspicious | A guard responds to a noise disturbance | None beyond the incident itself |
| 2 | Confirmed Intrusion | A player sighting by a guard or camera, or discovery of an incapacitated guard | Look-around budget 5 for searching and investigating guards; movement and vision unchanged |

- Suspicious returns to Normal after **2 consecutive uneventful enemy phases** (no qualifying incident and no guard investigating or searching). Confirmed Intrusion persists until restart.
- Escalation never gives guards the player's position; only reports do, and only of observed locations.
- The HUD shows the level as a symbol, number and name; the reason is in the event log and the indicator's tooltip.

### 8.2 Security cameras

- Wall-mounted, with configurable position, facing, range (default 5) and field of view (default 90°), using the shared vision rule (§6.3) including occlusion by walls and closed doors.
- **Rotating cameras** cycle through 2–3 facings, advancing one step at the **end of each enemy phase**; coverage and detection are re-evaluated immediately. The next facing is shown in advance (§10.6).
- Detection is immediate, also during player movement. Cameras never move, capture or get disabled.
- A new observation escalates to Confirmed Intrusion and reports the observed tile. An unchanged observation is not reported again.

### 8.3 Doors

- States: **open**, **closed**, **locked**, set per door in the level. There is no automatic locking.
- **Player:** opening or closing costs **1 AP**, requires orthogonal adjacency and explicit interaction, and makes noise of radius 2 at the player's tile after the door changes (so a closing door blocks its own noise). Locked doors cannot be opened; an occupied doorway cannot be closed.
- **Guards** open unlocked doors (one movement to open, the next to enter), leave them open, make no noise doing so, and never pass locked doors.

### 8.4 Security events

All events use one ordered log (`MissionState.events`) with structured fields: `id`, `turn`, `phase`, `type`, `reporter`, `pos` (observed location or none), `alert_from` / `alert_to`, `authorized`, plus player-facing text.

- `Mission.security_feed()` exposes only **authorized** events and only their structured fields. It is the commander's only view of incidents and never contains the player's unobserved position. Door events name the door and a "door sensor", not the player.
- Player-only events (gear, incapacitation, intelligence) and internal events (rejected commander plans) are not in the feed.

### 8.5 Discovery of incapacitated guards

- Active guards and cameras discover an incapacitated guard in their sightline, evaluated with every perception update.
- Discovery escalates to Confirmed Intrusion and reports the **downed guard's tile**, never the player's. One incident per incapacitation.
- Discovery reports never override player observations: pursuing and searching guards, and investigators acting on a sighting, keep their contact.

### 8.6 Security fixture

`levels/security_facility.gd` uses the 12 × 10 fixture footprint with an open door at the west–east chokepoint, a locked and a closed door guarding the extraction wing, and two wall cameras. It is a regression fixture for the automated tests.

### 8.7 The mission: research facility

`levels/research_facility.gd`, 24 × 18 tiles, nine named areas in three bands:

| Band | West | Centre | East |
|---|---|---|---|
| North | Security Office (desk block, **intelligence**) | Server Room (two rack rows) | Research Lab (benches, **terminal**) |
| Middle | Storage (crate stacks) | Atrium (pillars) | Break Room (tables) |
| South | Loading Dock (**spawn**) | Maintenance (ring corridor round a pump plant) | Vehicle Bay (security van, **extraction**) |

- **Population:** 6 guards (Research Lab, Break Room, Atrium, Maintenance, Vehicle Bay, Server Room) with varied schedules (waits, look stops, back-and-forth routes), and 5 wall cameras, 3 of them rotating.
- **Doors (8):** 2 open, 5 closed, 1 locked. The Security Office is reached only through Storage. The Research Lab has two entrances.
- **Routes:** four one-tile gaps join the bands; no single door or gap is required to reach the terminal or extraction (verified by a test). Camera coverage makes some connections costly.
- The mission is completable **undetected and without equipment**; reference routes with and without the intelligence are replayed by the tests.

---

## 9. AI security commander

A **deterministic security commander** coordinates the existing guards when the facility receives an authorized incident report. It runs in the engine, needs no external runtime, model or network, and never changes movement, perception, alert or capture rules: it only decides which guards receive which report.

- **Input (authorized information only):** the incident tile from a guard sighting, camera sighting or discovery; the facility's view of its guards (position, state, current task; a downed guard nobody has discovered looks like a patrolling one); and the map. It never receives the player's position.
- **Roles:**
  - **Investigate:** the nearest available guards go to the reported tile: 2 for a player sighting (a guard already pursuing counts as one), 1 for a discovery.
  - **Intercept** (player sightings only): up to 2 guards hold exits of the area around the incident (a cordon). An exit is a door, or a one-tile passage with no detour within 8 steps; the exit on the route to the extraction comes first. Only guards within 12 steps of an exit are sent.
  - **Everyone else keeps patrolling.**
- **Availability:** patrolling guards, and investigating guards whose current task ranks lower (player sightings and interception posts above discoveries, discoveries above noise). Pursuing, searching and known-incapacitated guards are never reassigned.
- **Execution:** investigators receive the report itself; interceptors receive their post as a destination (shown as `HOLD` on the map). Both then follow the usual guard rules.
- **Validation:** every plan is checked before use (known, available guards; no guard twice; investigators sent to the reported tile; posts are chokepoints; targets reachable; role limits). An invalid plan is discarded and the report is broadcast instead (§6.7).
- **Determinism:** stateless; the same view and incident always give the same plan.

*Design note:* a language-model commander was prototyped and rejected. The deterministic commander plays fully offline, is reproducible and testable, and can be evaluated against the simple broadcast (`tools/evaluate_commander.gd`).

---

## 10. Presentation

### 10.1 Visual direction

Cinematic cyberpunk pixel art on the top-down grid, with depth from layered 2D artwork: walls with visible thickness (a cap and a south face), furniture, machinery, doors and the security van rising above their tiles, contact shadows, soft additive lighting and restrained cyan, crimson, amber and violet neon. Art is 32 px per tile: original sprite sheets and tilesets in `assets/art/`, produced by `tools/art/generate_art.gd`. Each area has its own theme (floor, wall decor, furniture, ambient light). Objectives are real props (terminal, cabinet, lift pad). Characters are 32 × 48 sprites in four directions: guards in light steel armour with crimson accents, the operative dark with cyan accents. Objects and characters are drawn row by row so nearer rows overlap farther ones.

### 10.2 Palette

| Role | Hex |
|---|---|
| Background | `#101820` |
| Floors | `#263540` |
| Walls | `#52616B` |
| Player | `#40D9D0` |
| Suspicion | `#E9B44C` |
| Danger | `#EF5350` |
| Objectives | `#58C78D` |
| Typography | `#DCE6ED` |
| HUD panels | `#192630` |

### 10.3 HUD

The map is the fullscreen gameplay view; a minimal HUD floats in the corners.

- **Status row** (top left): AP (number and pips), movement mode, alert level and an *Objectives* toggle.
- **System buttons** (top right): security comms (L), controls (H / F1), HUD toggle (V), pause menu (Esc).
- **Command row** (bottom right): the contextual interaction (only when something is next to the player), undo (Z), patrol preview (P), the action wheel (Q) and **End Turn** (Space). Every button names its key.
- **Message ticker** (bottom left): the latest security message; clicking it opens the comms panel.
- **Expandable panels:** objectives (files, optional intelligence, turn and phase), security comms (event log, guard roster, undo status) and controls (also shown during targeting with the item's restrictions).
- **Banner** (top centre): only for the enemy phase, targeting (with *Confirm* / *Cancel*) and the mission result.
- **Action wheel** (Q, the wheel button or a short right click): a radial menu at the centre of the screen with six segments (Walk, Quiet, Sprint with its length, Decoy, Stun, Takedown), each with an icon, AP cost, charges and availability; unavailable gear is dimmed and the reason shown. A click selects and closes it; a click outside, a right click, Esc or Q closes it without acting. While it is open the map takes no hover or clicks. Right and middle drags still pan; during targeting a right click cancels instead.
- **HUD toggle** (V): hides everything except the banner and a minimal HUD (AP top left; the wheel and restore buttons bottom right), and the map uses the whole screen.
- **Capture tiles:** the tile in front of each active guard has a red fill, hatching and red corner brackets (and a tooltip line), distinct from the vision cone.
- **On the map:** no persistent labels. Hovering a tile shows a tooltip (area, guard, state and facing, camera rotation, door state, objective, who watches the tile). Icons appear over guards that are not patrolling (`?` checking, `!` pursuing, `Z` down), and a coloured ring marks their alert state.

### 10.4 Accessibility

Colour is never the sole indicator of a gameplay state. Alert levels, guard states, vision cones, capture tiles, objectives and noise also use text, icons, patterns or shapes. Every control works with the mouse alone, every key can be remapped, and the interface scales from 80 to 130 %.

### 10.5 Map presentation and scaling

- The map fits the area between the HUD rows (the whole screen while the HUD is hidden) and is centred. Tile sizes and the grid origin snap to the screen's physical pixels (multiples of 8 pixels per tile), so pixel art stays even at every resolution.
- **Zoom and pan:** mouse wheel or + / - zoom in steps around the cursor or the centre; right or middle drag pans; 0 or Home returns to the fitted view. While zoomed, the view follows the player near the edge.
- Resizing never changes the logical grid. Mouse picking and drawing use the same pixel ↔ tile conversion.

### 10.6 Patrol and camera preview

- **Patrol preview** (P or the Patrols button; available at any time): for each patrolling guard, a dashed path through its next 6 scheduled activations with activation numbers, look facings as ticks, and its next waypoint tagged `W<id>` with `WAIT n` or `LOOK n` for stops. The forecast uses the same patrol code on a copy of the guard. Guards off their route show **OFF ROUTE**.
- **Rotating cameras** are tagged `ROT`; a hollow wedge shows the next facing and dashed outlines mark the tiles that will newly enter coverage.

### 10.7 Animation and effects

Animation is presentation only: the rules resolve instantly and the visuals follow within a fraction of a second, never blocking input.

- **Movement:** characters walk between tiles (walk about 0.11 s per tile, quiet about 0.17 s crouched, sprint about 0.06 s with afterimages; guards about 0.14 s), with four-frame directional walk cycles and an idle pose.
- **Guards:** turning, falling when stunned or taken down, getting up, lunging at capture.
- **Equipment:** decoy throw arc and noise rings; stun bolt and flicker; takedown lunge and impact. **Doors** slide open and closed.
- **Feedback:** "+ FILES" / "+ INTEL" bursts; a "!" pop and red ring on detection; a screen-edge pulse when the alert rises; capture shake; an extraction beam.

### 10.8 Sound and atmosphere

Audio is presentation only and follows the mission state and event log.

- **Music:** a synth score in two synchronised layers (24 s loop, A minor). A tension layer fades in at Suspicious and rises at Confirmed Intrusion; music falls silent on capture.
- **Ambience:** a looping facility hum.
- **Effects:** footsteps per movement mode, doors, terminal and intelligence, decoy, stun, takedown and body fall, detection sting, alert beeps and siren, all-clear, capture hit, extraction chime, and interface sounds. Guard sounds fade with distance.
- **Volume:** Music, Ambience and Effects buses with separate 0–100 % controls (Settings).
- **Assets:** original, synthesised by `tools/audio/generate_audio.gd`; see `assets/audio/LICENSE.md`.

### 10.9 Menus, settings and mouse play

- **Flow:** the main menu (Start Mission, Settings, How to Play, Credits, Exit) over a dimmed live view of the facility; Start Mission opens the **mission briefing** (a short narrative, objective cards, security-intelligence cards and loadout tiles), then the mission. Screens fade through black.
- **Pause menu** (Esc or the Menu button): Resume, Restart Mission, Settings, Return to Main Menu. The game is paused; music continues. Leaving or restarting a mission in progress asks first.
- **Restart:** R, the pause menu or the results screen. While a mission is in progress (a later turn or AP spent) it asks for confirmation (Enter / Y confirms, Esc / N cancels); otherwise it is immediate.
- **Results** (shortly after the mission ends): *Extraction successful* or *Operative captured*, with turns, files, optional intelligence, highest alert, times detected, guards neutralised and gear used. Retry or Main Menu.
- **Settings** (apply at once, saved to `user://settings.cfg`): display mode **Fullscreen** (default), **Borderless window** or **Windowed**; window size; **VSync**; **interface scale** 80–130 %; **Music**, **Ambience** and **Effects** volume; Restore Defaults. Invalid saved values fall back to defaults.
- **Controls** (Settings > Controls): every keyboard action with its key. Select one and press a new key, or Esc to cancel. A key can belong to one action only; a key in use is refused with the name of its action. Esc, Enter, Tab and Y / N are fixed, as are the extra arrow, F1 and keypad keys. Custom keys are saved and applied at launch; invalid saved entries fall back to the defaults. The HUD, the Help panel and How to Play always show the active keys.
- **How to Play:** a field manual with tabs **Movement**, **Stealth**, **Gear** and **Controls** (click a tab or Left / Right). The first three hold short illustrated cards whose texts name the active keys and the configured values; **Controls** lists every control with key caps. **Credits** list the project's original work and the Godot Engine licence and components.
- **Mouse movement:** clicking a map tile moves there in the current mode with the same validated commands as the keyboard, one step at a time: walk and quiet move follow the shortest path; sprint only in a straight line. Movement stops when AP runs out (the log says how far remains), when a step is refused, or when anything reacts. Hovering previews the path (solid dots this turn, hollow ones later). **Safe paths:** mouse paths never cross a capture tile (§6.6); a destination reachable only through one is refused and its route shown in red. A deliberate key step onto a capture tile is still allowed (and captures).
- **Mouse-only play:** movement and interactions (map clicks), modes and gear (wheel), targeting (clicks, *Confirm* / *Cancel*, right click), undo, patrol preview, panels, End Turn and the pause menu (HUD buttons), zoom and pan (wheel, drag) and all menus (buttons). Only key remapping needs a keyboard.

---

## 11. Out of scope for version 1.0

Multiple missions, multiplayer, lethal combat, procedural maps, controller support and non-Windows builds.
