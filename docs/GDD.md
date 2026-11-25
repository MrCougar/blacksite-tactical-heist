# Blacksite: Tactical Heist — Game Design Document

Status: **Authoritative gameplay specification.** Version 0.5 (M3A.1, 2026-11-25).

Rules in this document take precedence over other docs. Any feature added, removed or changed must be reflected here in the same change. Items marked **[D-xx]** are unresolved decisions tracked in [PROGRESS.md](PROGRESS.md#unresolved-decisions); they must not be filled in with invented mechanics during implementation. Resolve them by updating this document first.

All numeric values are **configurable defaults**, not hardcoded rules (see [ARCHITECTURE.md](ARCHITECTURE.md#configuration-and-balance)).

---

## 1. Overview

| Item | Value |
|---|---|
| Genre | Single-player, turn-based tactical stealth |
| Perspective | 2D top-down, tile grid |
| Engine / language | Godot 4 (Compatibility renderer), GDScript |
| Platform | Windows |
| Scope of initial release | One polished, replayable mission |
| AI | Optional Gemini-backed security commander via Python/Flask backend, with deterministic offline fallback |

### Mission premise

The player infiltrates a research facility, retrieves classified files from a terminal, and reaches an extraction point.

### Design pillars

1. **Readable, deterministic tactics.** Every outcome follows from visible rules. Guards act only on what they have observed or been told.
2. **Stealth first.** The mission is always completable without nonlethal combat; equipment widens options rather than being required.
3. **Fair escalation.** Security reacts to evidence. The AI commander can add pressure but can never make the mission impossible.

---

## 2. Win and loss conditions

- **Objective:** retrieve the research files by interacting with the terminal (§5.2). The objective can be acquired only once.
- **Win:** the player occupies the extraction tile while holding the files. Win is evaluated after every state change. Standing on the extraction tile without the files is allowed but does not complete the mission.
- **After the mission ends,** all gameplay actions (move, interact, end turn) are rejected until restart.
- **Loss:** the player is captured (§6.6). Other loss conditions (turn limit, etc.) are not specified. [D-12]
- **Restart:** the player can restart the mission at any time, including after win/loss. Restart restores the exact initial state: player position, AP, turn counter, objective, every guard (position, facing, state, route progress, knowledge), event log and information counters.
- Scoring/rating is not specified. [D-12]

---

## 3. Grid and map

- The facility is a rectangular grid of tiles. Initial mission map: **12 × 10 tiles**, 48 px tiles, resizable window with a 1280 × 720 baseline (D-19).
- Positions are integer grid coordinates (column, row); these are authoritative. Pixel positions are presentation only.
- Tile types required by this spec: floor, wall, door (open/closed/locked, from M3), terminal, extraction point. Camera mounts are attached to tiles or walls (from M3).
- The **terminal tile is impassable**; it is used from an orthogonally adjacent tile. The extraction tile is walkable.
- Movement is **four-directional** (no diagonal steps).
- **Occupancy:** a tile holds at most one character (player or guard). Player and guard tiles can never overlap. Incapacitated guards still occupy their tile. [D-11]
- Walls are impassable and block both vision (§6.3) and noise propagation (§6.5).
- Closed doors block movement and vision. Open doors do neither.

### 3.1 Greybox mission (M1–M2)

Layout data: `levels/greybox_facility.gd`. The M1 layout is unchanged in M2; only guards were added.

| Guard | Start | Facing | Patrol route (looping) |
|---|---|---|---|
| G1 | (6, 1) | Right | Clockwise loop around the terminal room: (10,1) → (10,3) → (6,3) → (6,1) |
| G2 | (8, 6) | Left | Back and forth in the lower east corridor: (6,6) ↔ (10,6) |

An undetected route exists (29 commands, 9 turns; `tests/stealth_route.gd`, found by `tools/find_stealth_route.gd`).

**Planned (M3C):** the release mission moves to a new handcrafted **20 × 16** map (presentation scaling: D-28). The 12 × 10 greybox is retained as a test fixture with its tests and reference route.

---

## 4. Turn structure

The game alternates between a **player phase** and an **enemy phase**.

1. **Player phase.** The player has **4 AP** (configurable; raised from 3 in M3A.1, D-33) and performs any sequence of legal actions. The phase ends only when the player chooses End Turn; there is no automatic end. At 0 AP the player can still end the turn but cannot take AP-consuming actions. **Unused AP is discarded when the turn ends and never carries over** (D-01).
2. **Enemy phase.** A distinct phase in which all player actions are rejected. Guards activate one at a time in ascending guard-ID order (D-14); each activation begins with the capture check (§6.6). From M3: cameras update and security events are processed; from M4: the security commander's latest validated directive, if any, is applied (§9).
3. Win/loss is evaluated after every state change that could affect it (each movement step, each guard activation).

After the enemy phase, AP is replenished to the per-turn amount and the next player phase begins. A **turn counter** starts at 1 and increments by one at the start of each subsequent player phase.

---

## 5. Player

### 5.1 Actions

| Action | AP cost | Effect | Noise radius (D-02) |
|---|---|---|---|
| Walk | 1 per tile | Move 1 tile orthogonally | 1, after each step |
| Quiet move | 2 per tile | Move 1 tile orthogonally | 0 (silent) |
| Sprint | 2 total | Move **1–3** tiles in **one** orthogonal direction (D-23) | 4, after each step |
| Door interaction *(from M3)* | 1 | Open or close an adjacent door [D-10] | M3 |
| Terminal interaction | 2 | Retrieve the research files (§5.2) | 1, from the player's tile |
| Noise decoy | 1 | Noise at a target tile (§7.1) | 5, at the target |
| Stun device | 2 | Incapacitate a guard 2 phases (§7.2) | 2, at the target |
| Nonlethal takedown | 2 | Incapacitate a guard 3 phases (§7.3) | 0 (silent) |
| End turn | 0 | Ends the player phase voluntarily | None |

Notes:
- Quiet movement costs 2 AP per tile, so a 4 AP turn allows two quiet tiles. Playtesting flagged the cost for re-evaluation [D-27, M3C]; it is unchanged.
- An action is only legal during the player phase, with enough AP, and when all its preconditions hold. Illegal actions are rejected without changing any state and never consume AP. AP can never become negative.
- Movement targets must be inside the grid, walkable (floor or extraction) and not occupied by a guard. Walls, the terminal, guards and out-of-bounds tiles are rejected.
- **Sprint** (D-23): the player chooses a direction and a distance of 1–3 tiles. The entire path is validated (bounds, walls, guards) **before** AP is charged; an invalid path is rejected at no cost. Guards do not move during the player phase, so a validated path stays valid.
- Each input produces at most one action; held-key repeats do not generate extra moves.
- Input: keyboard movement (WASD/arrows), movement-mode keys 1/2/3 (Walk/Quiet/Sprint; pressing 3 again cycles the sprint distance 3 → 2 → 1) and HUD controls. Mouse-based movement is deferred to M5 (D-24).

### 5.2 Terminal interaction

Resolved by D-22:
- Requires the player to be **orthogonally adjacent** to the terminal (diagonal does not count) and to **explicitly initiate** the interaction (key or button; never automatic).
- Costs **2 AP**. Fails without cost if not adjacent, AP is insufficient, or the files were already acquired.
- Acquires the research files once. Repeated interaction has no effect and costs nothing.
- Emits noise of radius 1 from the player's tile.

### 5.3 Step resolution and detection timing

After **each completed movement step** (walk, quiet move, every tile of a sprint), in order:
1. the player's position updates;
2. noise is emitted at the new tile, if the mode makes noise (§6.5);
3. every guard's perception is re-evaluated (§6.3);
4. win/loss is evaluated.

If a guard **newly** detects the player during a sprint, the sprint stops on that tile and the sprint's AP is not refunded (D-03).

### 5.4 Movement rollback (M3A.1, D-34)

During the player phase, the player may undo recent **safe** movements, most recent first.

- **Eligible actions:** walk, quiet move, and sprint. A sprint is undone as one complete action.
- **Effect:** undo restores the exact pre-action position and AP. A safe movement changed nothing else, so nothing else needs restoring.
- **Safe** means the movement changed no authoritative state other than the player's position and AP. The engine compares snapshots of guard state and knowledge, security communications, mission state and inventory taken before and after the movement. Any difference makes the movement **irreversible**. Eligibility never depends on log text or visuals.
- **Irreversible boundaries:** an irreversible action is committed and clears all earlier undo history; undo never crosses it. These include:
  - a confirmed sighting;
  - any update to a guard's knowledge of the player (including an ongoing pursuit tracking the new position);
  - any guard noise response or behaviour change;
  - any change to security communications;
  - equipment use or inventory consumption;
  - acquiring the objective;
  - completing or failing the mission;
  - ending the turn.
- If an irreversible event happens during any step of a sprint, the **whole** sprint is committed.
- Safe movements made **after** a boundary can still be undone, back to that boundary.
- Undo is unavailable during equipment targeting, the enemy phase, and after victory or defeat. Restart clears all history.
- Undo never creates AP beyond the turn's budget and never refunds equipment, objectives or guard consequences.
- Walking back is a normal action that costs AP; it is not an undo.
- **Hidden-information rule for future systems:** there is no fog of war yet. Any future system that can reveal previously hidden information (fog of war, camera feeds, intel pickups and similar) must treat a revealing movement as an irreversible boundary, through the irreversibility probe or explicit commit described in ARCHITECTURE.md §6.1.
- Controls: **Ctrl+Z** or the *Undo Move* button. The HUD shows how many moves can be undone, or why earlier movement is locked.


---

## 6. Guards

### 6.1 General rules

- Guard behavior is **deterministic**: identical state and inputs always produce identical decisions. No randomness is used.
- Guards act **only on observed or reported information**: their own vision, noise they hear, and sighting reports (§6.7). Later milestones add camera reports, alert level and commander directives. Guard movement planning never uses the player's hidden position.
- Each guard holds a **knowledge record**: a destination tile (last observed position, heard disturbance, or reported location) with its turn and a global sequence number. Older information never overwrites newer information.
- Level data configures each guard's ID, starting tile, facing and patrol route (waypoints visited in order, looping).

### 6.2 States and transitions (D-03, D-14)

| State | Meaning | Movement per activation |
|---|---|---|
| Patrol | Follows its patrol route | 1 tile |
| Investigate | Travels to a heard or reported location, then looks around | 1 tile |
| Pursue | Currently sees the player; chases the observed position | up to 2 tiles |
| Search | Lost sight; travels to the last known position, then looks around | up to 2 tiles |
| Incapacitated | Stunned or taken down: no action, vision, hearing or reports; still blocks its tile (§7.4) | 0 |

Transitions:
- **Any → Pursue:** the guard sees the player (immediately; no suspicion stage). This is a *new detection* whenever the guard did not see the player at its previous perception check.
- **Pursue → Search:** the guard no longer sees the player. The search target is the last observed position.
- **Search/Investigate → Pursue:** sight reacquired. This is a new detection, so it grants a new reaction opportunity before capture. Retained provisionally [D-25]: repeated line-of-sight breaking is a known potential exploit to be balanced.
- **Patrol/Search/Investigate → Investigate:** hears noise or receives a sighting report with newer information.
- **Investigate/Search → Patrol:** after reaching the destination, the guard looks around for **3 activations** (Investigate uses the same budget, D-26) (rotating 90° clockwise each activation, `search_budget`). If the player is not seen, it resumes its patrol route.
- **Unreachable destination (bounded fallback):** an Investigate/Search guard that makes no progress for **3 consecutive activations** (`max_stalled_activations`) abandons the destination and resumes patrol (approved in the M2 review). A patrolling guard stalled for 3 activations skips to its next waypoint.
- A destination occupied by another guard counts as reached once the guard is orthogonally adjacent to it.
- Pursuing guards stop when orthogonally adjacent to the observed position and turn to face it.
- **Active → Incapacitated:** stunned or taken down (§7). **Incapacitated → Search:** after the duration, searching its own tile (§7.4).

### 6.3 Perception (D-04)

- Vision range: **5 tiles**, Euclidean distance between tile centres, inclusive.
- Field of view: **90°** centred on the facing direction; the cone boundary (exactly 45°) is **included**.
- Line of sight: a symmetric supercover line between tile centres. Any opaque tile it touches blocks sight; where the line passes exactly through a tile corner, **both** side tiles count, so solid corners block. Walls are opaque; the terminal is not. Closed doors become opaque in M3.
- Actors (player, guards) do not block sight.
- Facing: guards face their last movement direction; looking around and collisions (§6.4) rotate them.
- Perception is re-evaluated after every player movement step and after every guard step or rotation.
- The displayed vision overlay uses exactly the same calculation as detection.

### 6.4 Movement and pathfinding (D-14)

- Four-directional shortest paths over walkable tiles; walls, the terminal and map bounds are never entered.
- Among equally short paths, each step prefers the direction pointing most directly at the destination, then the fixed order Up, Right, Down, Left. This keeps a pursuing guard facing its target.
- Guards never share a tile with the player or another guard. If the next step is occupied by another guard, the guard re-plans once around guards; if no step is available, it waits this activation (counts toward the stall limit).
- A guard planning only from its knowledge may step toward the player's actual tile without knowing it is occupied. This is a **physical collision**: the guard does not move and instead turns to face that tile (which re-evaluates perception).
- A guard stops moving for the rest of its activation when its state changes (approved in the M2 review).

### 6.5 Hearing (D-02)

- Noise propagates by **shortest traversable grid distance**: walls and other non-walkable tiles obstruct it; actors do not.
- A guard hears a noise if its tile is within the noise radius. Radius 0 produces no noise.
- Default radii: walk 1, quiet move 0, sprint 4, terminal interaction 1, decoy 5, stun 2, takedown 0 (equipment noise is emitted at the target tile). Door noise: M3B.
- Hearing reveals the **disturbance location only**, never the player's later position. A guard that currently sees the player ignores noise.

### 6.6 Capture (D-05)

A guard captures the player only when **all** hold at the **start of that guard's activation**:

1. The guard is in **Pursue**.
2. The guard is **orthogonally adjacent** to the player.
3. The player is **visible** to the guard (same perception rule).
4. The player has had **at least one player phase since that guard's most recent new detection** (implemented as `detection_turn < current turn`).

Moving adjacent to a guard never causes an immediate capture: capture is only checked at guard activation. Capture ends the mission (loss); all gameplay actions are rejected until restart.

### 6.7 Information sharing (D-21)

- Noise is **local**: only guards within the noise radius hear it.
- A **new detection** broadcasts a sighting report (observed tile, turn number, sequence number) to every other active guard that does not currently see the player. Receivers investigate the reported tile.
- Receiving a report is **not** a detection: it never sets Pursue, never enables capture, and the receiver does not track the player afterwards.
- Continuous observation by the spotter updates only the spotter's own knowledge; it does not re-broadcast.
- Older reports never overwrite newer knowledge.
- Camera reporting is deferred to M3.

---

## 7. Equipment and abilities (M3A)

All equipment uses AP from the current player phase. Charges do not regenerate during a mission. Every use is **fully validated before any effect**; a rejected use costs neither AP nor charges. Validation order: player phase → charges → AP → target. Values are configurable defaults (`GameRules`).

| Item | Start | Cost | Target | Effect | Noise (D-32) |
|---|---|---|---|---|---|
| Noise decoy | 2 charges | 1 AP | Walkable, unoccupied tile at Manhattan distance 1–4, with clear line of sight | Noise event at the target tile | radius 5 at the target |
| Stun device | 1 charge | 2 AP | Any active (not incapacitated) guard at Manhattan distance 1–2, with clear line of sight | Incapacitated for **2** enemy phases | radius 2 at the target |
| Nonlethal takedown | unlimited | 2 AP | A guard in **Patrol, Investigate or Search** whose **rear tile** (the tile opposite its facing) the player occupies, with the player **outside its current vision cone** | Incapacitated for **3** enemy phases | none (radius 0) |

### 7.1 Noise decoy (D-07)

- Line of sight uses the same symmetric line rule as guard vision (§6.3), traced from the player's tile; the player has no facing or cone.
- "Valid floor tile" means any walkable tile (floor or extraction) that is not the player's tile and holds no guard.
- Guards hear the decoy through the normal noise system (§6.5) and investigate the **decoy tile**. A decoy is never a sighting: it does not set Pursue, enable capture or reveal the player's position.

### 7.2 Stun device (D-07)

- Works against every active guard state: Patrol, Investigate, Pursue and Search.
- The target is incapacitated first, then the noise is emitted, so the target itself does not hear it. Other guards within 2 path tiles investigate the target tile. (Discovering the incapacitated guard there is M3B.)

### 7.3 Nonlethal takedown (D-06, revised in M3A.1)

- Requires orthogonal rear adjacency: the player stands on `guard tile − guard facing`. Side, front, diagonal or distant positions are rejected.
- The player must be **outside the guard's current vision cone**, checked with the detection rule (§6.3) at the moment of the takedown, not a remembered flag.
- Eligible guard states: **Patrol, Investigate, Search**. A guard is not rejected merely for being suspicious or for having seen the player earlier. **Pursue** and **Incapacitated** guards are ineligible.
- Silent (no noise event), 2 AP, 3 enemy phases, unlimited uses. Invalid attempts cost nothing.
- A takedown is an irreversible action for movement rollback (§5.4).
- *History:* M3A allowed only unaware patrolling guards; M3A playtesting found opportunities too rare, so M3A.1 widened eligibility.

### 7.4 Incapacitation and recovery (D-11)

- **Incapacitated** guards cannot move, see, hear, investigate, receive or send reports, or capture. They **keep occupying their tile**, which blocks the player and other guards. They cannot be targeted by another stun or takedown. Their knowledge is frozen.
- **Duration** counts complete enemy phases. Timers advance at the **end** of each enemy phase, after every guard has activated. A guard disabled for N phases therefore skips exactly N activations, and recovery never grants a move or capture within the final disabled phase.
- **Recovery:** the guard enters **Search** centred on **its own tile** (look-around budget, then patrol). It gains no knowledge of the player. Perception is re-evaluated immediately: if the player is in view, this is a new detection dated to that turn, so capture still requires the player to have had a turn (§6.6).
- The HUD shows the remaining enemy phases ("KO n") and a crossed-out marker.
- **M3B:** discovery of incapacitated guards by other guards or cameras, and the resulting security events and alert changes.

### 7.5 Targeting controls (D-31)

- Selecting equipment (keys **F** decoy, **G** stun, **T** takedown, or HUD buttons) enters a targeting mode if the item is available and has at least one valid target; otherwise the reason is shown and nothing changes.
- Valid targets are highlighted, nearest first. **Tab / Shift+Tab**, arrow keys or WASD cycle the selection; a **mouse click** on a highlighted tile selects it. **Enter** confirms, and **Esc** cancels without spending anything.
- While targeting, movement, End Turn and terminal interaction are disabled, so Enter can only confirm a target. Restart remains available and exits targeting.
- Mouse-based player movement remains deferred to M5 (D-24); the mouse is used only to select targets.

### 7.6 Nonlethal-free completion

The mission must be completable without using the stun device or takedowns. Since M2 a stronger property is tested: the greybox mission can be completed **without any detection and without any equipment** (reference route in `tests/stealth_route.gd`).

---

## 8. Security systems

### 8.1 Alert levels

| Level | Name | Meaning |
|---|---|---|
| 0 | Normal | No evidence of intrusion |
| 1 | Suspicious | Unconfirmed evidence (noise, brief sighting, anomaly) |
| 2 | Confirmed intrusion | Player positively identified or strong evidence found |

Escalation triggers, any de-escalation or decay, and per-level effects on guards: [D-08].

### 8.2 Security cameras

Cameras perceive the player using vision rules like guards and report sightings as security events. Fixed vs sweeping, range/FOV and whether cameras can be disabled: [D-09]. Cameras never capture.

### 8.3 Doors

Doors can be open, closed or locked. Open/close costs the player 1 AP. Whether guards use doors and how locks work: [D-10]. Security doors may be locked only through validated commander directives (§9) or level setup.

### 8.4 Security events

Discrete, structured records produced by the simulation, e.g. noise heard, player sighted (by guard/camera), incapacitated guard discovered, door state changed, alert level changed. Events drive guard reactions, the HUD event log and the commander's input summary.

---

## 9. AI security commander

The commander is an **advisory** layer. The game engine remains authoritative over all state and rules.

- **Input:** a structured summary of recent security events and relevant non-secret state. It never includes the player's hidden position.
- **Output:** one directive chosen from an authorized set:
  - Reinforce sector — sourcing of reinforcements (reassign existing guards vs spawn): [D-15].
  - Investigate disturbance.
  - Lock an authorized security door.
  - Maintain patrols.
- **Validation:** every directive is schema-checked and rule-checked before use. A directive is rejected if it targets an unauthorized object, is malformed, or would make the mission impossible (e.g. a lock that removes every path to the terminal or extraction).
- **Staleness:** each request carries a state version; a response whose version no longer matches the relevant state is discarded.
- **Fallback:** a deterministic offline commander produces directives from the same summary. The game is fully playable with the AI backend absent.
- **Bounded frequency:** at most one request in flight, and requests only at defined points with a minimum interval. Cadence: [D-15].
- **Non-blocking:** gameplay never waits on the network.
- **Credentials:** the Gemini API key exists only on the backend. The game client never stores or transmits it. Deployment model for release: [D-16].

---

## 10. Presentation

### 10.1 Visual direction

Dark cyberpunk atmosphere with minimalist tactical visuals: readable grid tiles, geometric/simplified sprites, subtle environmental lighting, clearly differentiated enemy vision indicators, consistent HUD panels.

### 10.2 Palette (initial)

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

### 10.3 HUD layout

- **Top:** mission objective and security alert level.
- **Center:** playable facility map.
- **Right:** turn counter, action points, equipment (with charges) and end-turn control.
- **Bottom:** security communications and event log.

### 10.4 Accessibility

Color is never the sole indicator of a gameplay state. Alert levels, guard states, vision cones, objectives and noise must also use text labels, icons, patterns or shapes.

---

## 11. Out of scope for initial release

Multiple missions, multiplayer, lethal combat, procedural map generation, non-Windows platforms. Replayability mechanism within the single mission: [D-13].
