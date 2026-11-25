# Blacksite: Tactical Heist — Game Design Document

Status: **Authoritative gameplay specification.** Version 0.2 (M1, 2026-11-25).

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
- **Loss:** the player is captured (§6.6, from M2). Other loss conditions (turn limit, etc.) are not specified. [D-12]
- **Restart:** the player can restart the mission at any time, including after win/loss. Restart restores the exact initial state (position, AP, turn counter, objective).
- Scoring/rating is not specified. [D-12]

---

## 3. Grid and map

- The facility is a rectangular grid of tiles. Initial mission map: **12 × 10 tiles**, 48 px tiles, resizable window with a 1280 × 720 baseline (D-19).
- Positions are integer grid coordinates (column, row); these are authoritative. Pixel positions are presentation only.
- Tile types required by this spec: floor, wall, door (open/closed/locked, from M3), terminal, extraction point. Camera mounts are attached to tiles or walls (from M3).
- The **terminal tile is impassable**; it is used from an orthogonally adjacent tile. The extraction tile is walkable.
- Movement is **four-directional** (no diagonal steps).
- **Occupancy:** a tile holds at most one character (player or guard). Player and guard tiles can never overlap. Incapacitated guards still occupy their tile. [D-11]
- Walls are impassable and block vision and are treated as blocking noise only if the noise model says so. [D-02]
- Closed doors block movement and vision. Open doors do neither.

---

## 4. Turn structure

The game alternates between a **player phase** and an **enemy phase**.

1. **Player phase.** The player has **3 AP** and performs any sequence of legal actions. The phase ends only when the player chooses End Turn; there is no automatic end. At 0 AP the player can still end the turn but cannot take AP-consuming actions. **Unused AP is discarded when the turn ends and never carries over** (D-01).
2. **Enemy phase.** A distinct phase in which all player actions are rejected. In M1 it contains no enemies and resolves immediately (the prototype shows it briefly). From M2: guards activate one at a time in a deterministic order [D-14]; cameras update; security events are processed; the security commander's latest validated directive, if any, is applied (§9).
3. Win/loss is evaluated after every state change that could affect it (each movement step, each guard activation).

After the enemy phase, AP is replenished to the per-turn amount and the next player phase begins. A **turn counter** starts at 1 and increments by one at the start of each subsequent player phase.

---

## 5. Player

### 5.1 Actions

| Action | AP cost | Effect | Noise |
|---|---|---|---|
| Walk | 1 per tile | Move 1 tile orthogonally | Normal [D-02] |
| Quiet move *(from M2)* | 2 per tile | Move 1 tile orthogonally | Reduced [D-02] |
| Sprint *(from M2)* | 2 total | Move **1–3** tiles orthogonally in one action | Generates noise [D-02] |
| Door interaction *(from M3)* | 1 | Open or close an adjacent door [D-10] | [D-02] |
| Terminal interaction | 2 | Retrieve the research files (§5.2) | [D-02] |
| Noise decoy | 1 | See §7.1 | Decoy noise at target |
| Stun device | 2 | See §7.2 | [D-02] |
| Nonlethal takedown | 2 | See §7.3 | [D-02] |
| End turn | 0 | Ends the player phase voluntarily | None |

Notes:
- With 3 AP, quiet movement allows one quiet tile per turn (leaving 1 AP). This is an accepted consequence of the defaults, flagged for balance review in M5.
- An action is only legal during the player phase, with enough AP, and when all its preconditions hold. Illegal actions are rejected without changing any state and never consume AP. AP can never become negative.
- Movement targets must be inside the grid and walkable (floor or extraction). Walls, the terminal and out-of-bounds tiles are rejected.
- Each input produces at most one action; held-key repeats do not generate extra moves.
- Input: keyboard movement (WASD/arrows) and HUD controls. Mouse-based movement is deferred to M5 (D-24).
- Quiet movement and sprint are deferred to M2 because their only distinction from walking is noise, which arrives with the noise system.
- A sprint path is chosen tile-by-tile; each tile must be a legal step.

### 5.2 Terminal interaction

Resolved by D-22:
- Requires the player to be **orthogonally adjacent** to the terminal (diagonal does not count) and to **explicitly initiate** the interaction (key or button; never automatic).
- Costs **2 AP**. Fails without cost if not adjacent, AP is insufficient, or the files were already acquired.
- Acquires the research files once. Repeated interaction has no effect and costs nothing.

### 5.3 Detection timing

*(From M2.)* Detection checks run **after each individual movement step**, including every step of a sprint and every quiet step. If the player is detected mid-sprint, the sprint stops at that tile [proposed default; confirm with D-03] and the remaining AP of that action is still spent.

---

## 6. Guards

### 6.1 General rules

- Guard behavior is **deterministic**: identical state and inputs always produce identical decisions.
- Guards act **only on observed or reported information** — their own perception, camera reports, security events, alert level and commander directives. Guard logic must never read the player's true position unless the player is currently perceived by that guard.
- How information is reported between guards/cameras: [D-21].

### 6.2 States

| State | Summary | Movement per enemy phase |
|---|---|---|
| Patrol | Follows an assigned patrol route | 1 tile |
| Investigate | Moves to a reported/heard location to check it | 1 or 2 tiles [D-14] |
| Pursue | Chases a perceived or last-known player position | Up to 2 tiles (alert) |
| Search | Searches around the last-known position after losing contact | 1 or 2 tiles [D-14] |
| Incapacitated | Takes no action; recovers after a set number of enemy phases | 0 |

"Alert movement" (up to 2 tiles) applies at least to Pursue. Whether Investigate and Search are alert states: [D-14].

State transitions (triggers and exit conditions) are specified at the level below; exact thresholds belong to [D-03], [D-08] and [D-11]:

- Patrol → Investigate: hears noise, receives a report, or receives an investigate directive.
- Any non-incapacitated → Pursue: perceives the player (immediately or after a suspicion stage, [D-03]).
- Pursue → Search: loses sight of the player and reaches the last-known position.
- Investigate/Search → Patrol: finds nothing within the search budget. Budget: [D-08].
- Any → Incapacitated: stunned or taken down.
- Incapacitated → (recovered state): after the incapacitation duration elapses. [D-11]

### 6.3 Perception

- Vision range: **5 tiles** (default).
- Field of view: **90°** centered on facing direction (default).
- Walls and closed doors obstruct vision. Line-of-sight algorithm and edge handling: [D-04].
- Facing: guards face their last movement direction unless a rule turns them.
- Whether checks also run after each guard step during the enemy phase: proposed yes, confirm under [D-03].

### 6.4 Movement

- Pathfinding is grid-based, four-directional, and respects walls, closed/locked doors [D-10] and occupancy.
- Normal movement: 1 tile per enemy phase. Alert movement: up to 2 tiles per enemy phase.
- Guards cannot enter the player's tile or another guard's tile.

### 6.5 Hearing

Guards respond to noise from player actions and decoys. Noise radii, propagation (straight distance vs path distance; walls) and whether walking produces any noise: [D-02].

### 6.6 Capture

A guard captures the player only when **all** hold:

1. The guard is in **Pursue**.
2. At the **start of that guard's activation**, the guard is **adjacent** to the player [D-05].
3. The player is **visible** to that guard at that moment.
4. The player has had **at least one player phase since that guard first detected the player** (a guard newly detecting the player cannot capture until the player has received another turn).

Capture ends the mission (loss).

---

## 7. Equipment

All equipment uses AP from the current player phase. Charges do not regenerate during a mission.

### 7.1 Noise decoy

- Charges: **2**. Cost: **1 AP**. Targeting range: **4 tiles**.
- Creates a noise event at the target tile that guards can investigate.
- Distance metric (Manhattan vs path), LOS requirement and valid target tiles: [D-07].

### 7.2 Stun device

- Charges: **1**. Cost: **2 AP**. Range: **2 tiles**. Requires **line of sight** to the target.
- Incapacitates the target guard for **2 enemy phases**.
- Restrictions on target awareness state: [D-07].

### 7.3 Nonlethal takedown

- Cost: **2 AP**. No charges (unlimited uses).
- Target: an **adjacent** [D-05], **unaware** guard **facing away** from the player [D-06].
- Incapacitates the target for **3 enemy phases**.

### 7.4 Incapacitation and recovery

- Incapacitated guards eventually recover. Post-recovery state and behavior: [D-11].
- A guard or camera that **discovers an incapacitated guard** generates a security event that can escalate the alert level (§8). Discovery rules: [D-11].

### 7.5 Nonlethal-free completion

The mission must be completable without using the stun device or takedowns. This is a level-design invariant verified by automated tests (see [TESTING.md](TESTING.md)).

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
