# Blacksite: Tactical Heist — Game Design Document

Status: **Authoritative gameplay specification.** Version 0.7 (M3C.1, 2026-11-26).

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
| AI | Deterministic security commander that coordinates guard responses (§9) |

### Mission premise

The player infiltrates a research facility, retrieves classified files from a terminal, and reaches an extraction point.

### Design pillars

1. **Readable, deterministic tactics.** Every outcome follows from visible rules. Guards act only on what they have observed or been told.
2. **Stealth first.** The mission is always completable without nonlethal combat; equipment widens options rather than being required.
3. **Fair escalation.** Security reacts to evidence. The AI commander can add pressure but can never make the mission impossible.

---

## 2. Win and loss conditions

- **Objective:** retrieve the research files by interacting with the terminal (§5.2). The objective can be acquired only once.
- **Optional objective (M3C.2, D-38):** collect the security intelligence in the Security Office (§5.5). It never affects victory or defeat; its status is shown in the HUD and in the mission result. Scoring for it is deferred (D-12).
- **Win:** the player occupies the extraction tile while holding the files. Win is evaluated after every state change. Standing on the extraction tile without the files is allowed but does not complete the mission.
- **After the mission ends,** all gameplay actions (move, interact, end turn) are rejected until restart.
- **Loss:** the player is captured (§6.6). Other loss conditions (turn limit, etc.) are not specified. [D-12]
- **Restart:** the player can restart the mission at any time, including after win/loss. Restart restores the exact initial state: player position, AP, turn counter, objectives (including the optional intelligence), every guard (position, facing, state, route progress and schedule, knowledge), camera facings, event log and information counters.
- Scoring/rating is not specified. [D-12]

---

## 3. Grid and map

- The facility is a rectangular grid of tiles. The playable mission (M3C.1) is **24 × 18 tiles** (§8.7). The window is resizable with a 1280 × 720 baseline (D-19); the map scales to fit (§10.5, D-28). The 12 × 10 levels from M1–M3B remain as regression fixtures.
- Positions are integer grid coordinates (column, row); these are authoritative. Pixel positions are presentation only.
- Tile types: floor, wall, door (open, closed or locked; M3B), terminal, extraction point. Security cameras are mounted on wall tiles (M3B) and do not occupy floor.
- The **terminal tile is impassable**; it is used from an orthogonally adjacent tile. The extraction tile is walkable.
- Movement is **four-directional** (no diagonal steps).
- **Occupancy:** a tile holds at most one character (player or guard). Player and guard tiles can never overlap. Incapacitated guards still occupy their tile. [D-11]
- Walls are impassable and block both vision (§6.3) and noise propagation (§6.5).
- Closed and locked doors block movement, vision and noise. Open doors block none of them (§8.3).

### 3.1 Greybox mission (M1–M2; regression fixture)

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
2. **Enemy phase.** A distinct phase in which all player actions are rejected. Guards activate one at a time in ascending guard-ID order (D-14); capture is checked after every guard step or turn (§6.6). From M3: cameras update and security events are processed; from M4: the security commander's latest validated directive, if any, is applied (§9).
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
| Door interaction | 1 | Open or close an orthogonally adjacent unlocked door (§8.3) | 2, at the player's tile |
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
- Input (default keys; remappable in Settings > Controls, §10.9): keyboard movement (WASD/arrows), movement-mode keys 1/2/3 (Walk/Quiet/Sprint; pressing 3 again cycles the sprint distance 3 → 2 → 1) and HUD controls. **Space** ends the turn; **Enter** only confirms a target (M5A). **E** is the contextual interaction for doors, the terminal, the intelligence locker and takedowns from behind (§5.6); **P** toggles the patrol preview, **Q** opens the action wheel and **V** hides the HUD (M5E, §10.3). Mouse: click a tile to move there in the current mode, or an adjacent door, terminal, intelligence or eligible guard to use it; a short right click opens the action wheel (M5D / M5E, §10.9). The whole game is playable with the mouse alone. **Esc** opens the pause menu.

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
  - collecting the optional security intelligence (M3C.2, D-40);
  - completing or failing the mission;
  - ending the turn.
- If an irreversible event happens during any step of a sprint, the **whole** sprint is committed.
- Safe movements made **after** a boundary can still be undone, back to that boundary.
- Undo is unavailable during equipment targeting, the enemy phase, and after victory or defeat. Restart clears all history.
- Undo never creates AP beyond the turn's budget and never refunds equipment, objectives or guard consequences.
- Walking back is a normal action that costs AP; it is not an undo.
- **Hidden-information rule for future systems:** there is no fog of war yet. Any future system that can reveal previously hidden information (fog of war, camera feeds, intel pickups and similar) must treat a revealing movement as an irreversible boundary, through the irreversibility probe or explicit commit described in ARCHITECTURE.md §6.1.
- Controls: **Z** (default since M5D; was Ctrl+Z; remappable) or the *Undo* button. The HUD shows how many moves can be undone, or why earlier movement is locked.
- Rotating cameras (§8.2) turn only at the end of the enemy phase, so they never affect player-phase undo; camera state is part of the compared snapshots (D-40).

### 5.5 Security intelligence (optional objective, M3C.2, D-38)

- An intelligence cabinet (`I` in the layout) stands in the research facility's Security Office. It is impassable and does not block sight.
- Collecting it follows the terminal rules (§5.2): the player must be **orthogonally adjacent** and **explicitly** interact (**E**, the contextual interaction, §5.6). It costs **2 AP** and emits noise of radius 1 from the player's tile.
- It can be collected once per mission. Repeated attempts fail without cost; failures for distance, AP or phase cost nothing.
- Collection is an irreversible boundary for movement rollback (§5.4). The event (`intel`) is player-only: the facility is not told.
- Victory still requires only the research files and extraction. The intelligence is reachable from the Loading Dock through Storage; the guarantee of an undetected, equipment-free route applies to the primary objective only (D-39).


### 5.6 Contextual interaction (revised after the M5B playtest)

- **E** uses the interactable next to the player: a door (open / close), the terminal, the intelligence locker or (M5E) a **takedown** of an eligible guard the player stands directly behind. Eligibility and AP costs are the actions' own (§5.2, §5.5, §7.3, §8.3); a contextual takedown is the same validated command as the gear, with no targeting step and no confirmation.
- **Choice:** the object in front of the player (the last movement direction) if it can be used now; otherwise the first usable object in a fixed order: terminal, intelligence, takedowns, then doors Up, Right, Down, Left. If none can be used, the faced (or first) object is tried so its refusal is explained. Nothing adjacent: refused at no cost.
- **Mouse:** clicking an adjacent closed door, the terminal, the intelligence or an eligible guard uses it (as E while facing it). Distant guards are never approached automatically.
- The HUD's command row shows what E would do and its AP cost ("Open door [E] 1 AP", "Take down G2 [E] 2 AP", ...); it is hidden when nothing is next to the player.

---

## 6. Guards

### 6.1 General rules

- Guard behavior is **deterministic**: identical state and inputs always produce identical decisions. No randomness is used.
- Guards act **only on observed or reported information**: their own vision, noise they hear, and sighting reports (§6.7). Later milestones add camera reports, alert level and commander directives. Guard movement planning never uses the player's hidden position.
- Each guard holds a **knowledge record**: a destination tile (last observed position, heard disturbance, or reported location) with its turn and a global sequence number. Older information never overwrites newer information.
- Level data configures each guard's ID, starting tile, facing and patrol route (waypoints visited in order, looping or back-and-forth, with optional stops; §6.8).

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
- **Search/Investigate → Pursue:** sight reacquired (a new detection). Since D-45 no detection grants a reaction turn before capture, which closes the line-of-sight exploit (D-25).
- **Patrol/Search/Investigate → Investigate:** hears noise or receives a sighting report with newer information.
- **Investigate/Search → Patrol:** after reaching the destination, the guard looks around for **3 activations** (Investigate uses the same budget, D-26) (rotating 90° clockwise each activation, `search_budget`). If the player is not seen, it resumes its patrol route.
- **Unreachable destination (bounded fallback):** an Investigate/Search guard that makes no progress for **3 consecutive activations** (`max_stalled_activations`) abandons the destination and resumes patrol (approved in the M2 review). A patrolling guard stalled for 3 activations skips to its next waypoint.
- A destination occupied by another guard counts as reached once the guard is orthogonally adjacent to it.
- Pursuing guards stop when orthogonally adjacent to the observed position and turn to face it.
- **Active → Incapacitated:** stunned or taken down (§7). **Incapacitated → Search:** after the duration, searching its own tile (§7.4).

### 6.3 Perception (D-04)

- Vision range: **5 tiles**, Euclidean distance between tile centres, inclusive.
- Field of view: **90°** centred on the facing direction; the cone boundary (exactly 45°) is **included**.
- Line of sight: a symmetric supercover line between tile centres. Any opaque tile it touches blocks sight; where the line passes exactly through a tile corner, **both** side tiles count, so solid corners block. Walls and closed or locked doors are opaque (live door state); the terminal and open doors are not.
- Actors (player, guards) do not block sight.
- Facing: guards face their last movement direction; looking around and collisions (§6.4) rotate them.
- Perception is re-evaluated after every player movement step and after every guard step or rotation.
- The displayed vision overlay uses exactly the same calculation as detection.

### 6.4 Movement and pathfinding (D-14)

- Four-directional cheapest paths; walls, the terminal, locked doors and map bounds are never entered. A closed unlocked door costs 2 (the guard opens it with one movement, then enters with the next); every other step costs 1 (§8.3).
- Among equally short paths, each step prefers the direction pointing most directly at the destination, then the fixed order Up, Right, Down, Left. This keeps a pursuing guard facing its target.
- Guards never share a tile with the player or another guard. If the next step is occupied by another guard, the guard re-plans once around guards; if no step is available, it waits this activation (counts toward the stall limit).
- A guard planning only from its knowledge may step toward the player's actual tile without knowing it is occupied. This is a **physical collision**: the guard does not move and instead turns to face that tile (which re-evaluates perception).
- A guard stops moving for the rest of its activation when its state changes (approved in the M2 review).

### 6.5 Hearing (D-02)

- Noise propagates by **shortest traversable grid distance**: walls and other non-walkable tiles obstruct it; actors do not.
- A guard hears a noise if its tile is within the noise radius. Radius 0 produces no noise.
- Default radii: walk 1, quiet move 0, sprint 4, terminal interaction 1, decoy 5, stun 2, takedown 0 (equipment noise is emitted at the target tile), player door interaction 2 (at the player's tile). Guards opening doors make no noise. Closed doors stop noise propagation.
- Hearing reveals the **disturbance location only**, never the player's later position. A guard that currently sees the player ignores noise.

### 6.6 Capture (D-45, M5E; replaces D-05)

- An **active** guard (any state except Incapacitated) captures the player **immediately** when the player stands on the tile **directly in front of it**: orthogonally adjacent, in its facing direction. The guard's state, awareness and detection history do not matter.
- Capture is checked whenever perception is re-evaluated: after every player movement step (also mid-sprint, which stops there), every guard step, door opening or turn (patrol looks, sweeps, collisions, pursuers turning to their target), recovery from incapacitation, camera rotation and every other player action.
- There is **no grace period**: no reaction turn after a detection. A pursuer that walks up to the player and faces them captures in that same activation.
- **Side, rear and diagonal** contact never capture on their own, so side and rear approaches remain available for stealth and takedowns (§7.3). A guard that turns or steps to face an adjacent player does capture.
- Capture ends the mission at once (loss): the enemy phase stops, and all gameplay actions are rejected until restart. If the same step would also complete extraction, capture takes precedence.
- Normal detection and pursuit beyond adjacent range are unchanged.
- Superseded rule (D-05, M1-M5D): capture only at the start of a pursuing guard's activation, adjacent and visible, after at least one player phase since its detection.

### 6.7 Information sharing (D-21)

- Noise is **local**: only guards within the noise radius hear it.
- A **new detection** produces a sighting report (observed tile, turn number, sequence number). Since M4 the security commander (§9) decides who responds: **investigators** receive the report and go to the reported tile; **interceptors** receive only an exit to hold, not the report; the rest keep patrolling.
- Receiving a report or an interception post is **not** a detection: it never sets Pursue, never enables capture, and the guard does not track the player afterwards.
- Continuous observation by the spotter updates only the spotter's own knowledge; it does not re-broadcast.
- Older reports never overwrite newer knowledge.
- **Camera reports (M3B):** a camera observation is a report like a sighting; the commander assigns responders. Receiving one is not a detection (§8.2).
- **Discovery reports (M3B):** a discovered incapacitated guard's tile is reported with lower priority than player observations (§8.5); the commander sends one investigator.
- **Broadcast fallback:** with the commander disabled (`commander_enabled = false`) or if its plan fails validation, a report goes to every eligible guard, as before M4.

### 6.8 Patrol schedules (M3C.2, D-37)

- A waypoint is either a tile or `{pos, wait, look}`. `wait` is the number of activations the guard stays at the waypoint; `look` is a list of cardinal facings it turns to, one per activation. The stop lasts `max(wait, number of looks)` activations; after the looks it keeps the last facing.
- A route is a loop by default; `pingpong` routes walk back and forth (A B C B A B ...), reversing at the ends without repeating the end waypoint.
- A stop happens only when the guard **arrives** at the waypoint while patrolling. Leaving patrol (investigate, search, pursue, incapacitated) cancels the stop; on return to patrol the guard heads for its current waypoint and stops there again.
- Movement allowances are unchanged (1 tile per patrol activation). Stall handling (skip a blocked waypoint) also ends any stop.
- Schedules are fully deterministic and restart restores them.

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
- The target is incapacitated first, then the noise is emitted, so the target itself does not hear it. Other guards within 2 path tiles investigate the target tile, and may discover the incapacitated guard there (§8.5).

### 7.3 Nonlethal takedown (D-06, revised in M3A.1)

- Requires orthogonal rear adjacency: the player stands on `guard tile − guard facing`. Side, front, diagonal or distant positions are rejected.
- The player must be **outside the guard's current vision cone**, checked with the detection rule (§6.3) at the moment of the takedown, not a remembered flag.
- Eligible guard states: **Patrol, Investigate, Search**. A guard is not rejected merely for being suspicious or for having seen the player earlier. **Pursue** and **Incapacitated** guards are ineligible.
- Silent (no noise event), 2 AP, 3 enemy phases, unlimited uses. Invalid attempts cost nothing.
- A takedown is an irreversible action for movement rollback (§5.4).
- *History:* M3A allowed only unaware patrolling guards; M3A playtesting found opportunities too rare, so M3A.1 widened eligibility.

### 7.4 Incapacitation and recovery (D-11)

- **Incapacitated** guards cannot move, see, hear, investigate, receive or send reports, or capture. They **keep occupying their tile**, which blocks other guards. The player may **step over** them at normal movement cost (walk, quiet move, sprint; revised after the M5B playtest). They cannot be targeted by another stun or takedown. Their knowledge is frozen.
- **Duration** counts complete enemy phases. Timers advance at the **end** of each enemy phase, after every guard has activated. A guard disabled for N phases therefore skips exactly N activations, and recovery never grants a move within the final disabled phase.
- **Recovery:** the guard enters **Search** centred on **its own tile** (look-around budget, then patrol). It gains no knowledge of the player. Perception is re-evaluated immediately: if the player is in view, this is a new detection dated to that turn. A guard that gets up with the player on its front tile captures at once (§6.6); standing beside or behind a downed guard is safe.
- **Recovery under the player:** if the player stands on the guard's tile when it recovers, the guard gets up on the first free neighbouring floor tile (Up, Right, Down, Left), facing away from the player, so active characters never share a tile and the guard does not see the player the moment it wakes (normal perception and capture rules apply from then on). If no neighbouring tile is free, it stays down for one more enemy phase.
- The HUD shows the remaining enemy phases ("KO n") and a crossed-out marker.
- **Discovery (M3B):** see §8.5.

### 7.5 Targeting controls (D-31)

- Selecting equipment (keys **F** decoy, **G** stun, **T** takedown, or the action wheel, §10.3) enters a targeting mode if the item is available and has at least one valid target; otherwise the reason is shown and nothing changes.
- Valid targets are highlighted, nearest first. **Tab / Shift+Tab**, arrow keys or WASD cycle the selection; a **mouse click** on a highlighted tile selects it. **Enter**, a second click on the selected tile or the banner's *Confirm* button confirms; **Esc**, a right click or *Cancel* cancels without spending anything (M5E).
- While targeting, movement, End Turn and terminal interaction are disabled, so Enter can only confirm a target. Restart remains available and exits targeting.
- While targeting, the mouse only selects targets; outside targeting a click moves the player (M5D, §10.9).

### 7.6 Nonlethal-free completion

The mission must be completable without using the stun device or takedowns. Since M2 a stronger property is tested: the greybox mission can be completed **without any detection and without any equipment** (reference route in `tests/stealth_route.gd`).

---

## 8. Security systems (M3B)

### 8.1 Facility alert levels (D-08)

| Level | Name | Trigger | Effect |
|---|---|---|---|
| 0 | Normal | Mission start | Existing behaviour; look-around budget 3 |
| 1 | Suspicious | A guard responds to a noise disturbance (any source: movement, door, terminal, decoy, stun) | None beyond the incident itself |
| 2 | Confirmed Intrusion | A confirmed player sighting by a guard or camera, or discovery of an incapacitated guard | Look-around budget 5 for Search and Investigate (D-35). Guard movement and vision are **not** changed |

- Levels only rise automatically, with one exception: Suspicious returns to Normal after **2 consecutive uneventful enemy phases**. A phase is uneventful when no qualifying incident (noise response, sighting, camera sighting, discovery) occurred since the previous evaluation, and no guard was investigating or searching at the start or end of that phase. Any qualifying incident resets the count. (The enemy phase right after a player-phase incident is therefore never uneventful.)
- Confirmed Intrusion persists until restart.
- Escalation never grants guards knowledge of the player's position; only reports do, and only of observed locations.
- The HUD shows the level as a symbol, number and name; the escalation reason is in the event log and the indicator's tooltip.

### 8.2 Security cameras (D-09)

- Wall-mounted, with configurable position, facing, range (default 5) and field of view (default 90°). They use the shared vision rule (§6.3), including occlusion by walls and closed doors. Coverage overlays use the same calculation.
- **Rotating cameras (M3C.2, D-36):** a camera may have a `sequence` of 2–3 cardinal facings. It starts on the first and advances one step (cyclically) at the **end of each enemy phase**, after all guard activations and incapacitation timers. Coverage and detection, including discovery, are re-evaluated immediately after the rotation, so a camera that turns toward the player sees them before the next player phase. Cameras without a sequence are stationary.
- The next facing of a rotating camera is shown in advance (§10.6).
- Detection is immediate, also during player movement. Cameras never move position, capture or get disabled (disabling: deferred).
- Evaluated with every perception update: after each player step, guard step or rotation, door change, incapacitation and recovery.
- On a new observation the camera escalates to Confirmed Intrusion and reports the **observed** tile to all active guards that do not see the player. An unchanged observation (same tile, still in view) is not reported again. A different tile, or seeing the player again after losing sight, is a new observation.
- Receiving a camera report is not a detection: it never sets Pursue, never enables capture, and the receiver does not track the player afterwards.

### 8.3 Doors (D-10)

- States: **open**, **closed**, **locked**, set per door in the level layout. There is no automatic locking or unlocking; commander-controlled locking is not implemented (out of M4 scope).
- **Player:** opening or closing costs **1 AP** and requires orthogonal adjacency and explicit interaction (**E**, the contextual interaction, §5.6). It makes noise of radius **2 at the player's tile**, emitted after the door changes (so a door being closed blocks its own noise). Locked doors cannot be opened. An occupied doorway cannot be closed. Invalid attempts cost nothing. A successful door interaction is irreversible for movement rollback.
- **Environment:** closed and locked doors block movement, vision and noise; open doors permit all three. Perception, camera coverage, noise reach and pathfinding update immediately.
- **Guards:** can open unlocked doors. Opening uses one tile of the guard's movement allowance; entering the doorway uses another. Guards leave doors open, make no noise when opening, and never pass locked doors.

### 8.4 Security events

All events use one ordered log (`MissionState.events`) with structured fields: `id` (increasing), `turn`, `phase`, `type`, `reporter`, `pos` (observed location or none), `alert_from` / `alert_to`, `authorized`, plus player-facing `text`.

- Player-only `gear` events carry the decoy target as `pos`, and `incapacitated` events carry `cause` (stunned / taken down), for presentation (M5B); neither is in the feed.
- Types: `sighting`, `camera_sighting`, `lost_contact`, `disturbance`, `report`, `dispatch` (commander interception post), `discovery`, `door`, `alert_change`, `search_end`, `abandon`, `recovery`, `capture` (authorized), and `gear`, `incapacitated`, `intel`, `command` (rejected commander plan) (player-only or internal: not in the feed).
- `Mission.security_feed()` exposes only authorized events and only the structured fields. It is the interface for the M4 commander and never contains the player's unobserved position. Door events name the door tile and a "door sensor" reporter, not the player.

### 8.5 Discovery of incapacitated guards (D-11)

- Active guards (guard vision rule) and cameras (camera rule) discover an incapacitated guard in their sightline. This is evaluated with every perception update, including right after an incapacitation, door changes, movement and rotation.
- Discovery escalates to Confirmed Intrusion and reports the **incapacitated guard's tile**, never the player's.
- One incident per incapacitation episode. Recovery followed by a new incapacitation starts a new episode.
- Discovery reports never override player observations. Pursuing guards, searching guards and investigators acting on a sighting or camera report keep their contact. Patrolling guards and other investigators (noise, discovery, recovery) respond to the incident.

### 8.6 Security facility (M3B; regression fixture since M3C.1)

`levels/security_facility.gd` uses the greybox footprint and patrols, with an open door at the west–east chokepoint (5,4), a locked door (9,5) and a closed door (10,5) guarding the extraction wing, and two wall cameras. CAM1 covers the west wing's lower corridor; CAM2 covers G2's patrol lane with range 4, leaving the column-10 approach dark. The original greybox (`levels/greybox_facility.gd`) is unchanged and remains the regression fixture.

### 8.7 Playable mission: research facility (M3C.1)

`levels/research_facility.gd`, 24 × 18 tiles, nine named areas in three bands:

| Band | West | Centre | East |
|---|---|---|---|
| North | Security Office (desk block) | Server Room (two rack rows) | Research Lab (benches, **terminal**) |
| Middle | Storage (crate stacks) | Atrium (pillars) | Break Room (tables) |
| South | Loading Dock (**spawn**) | Maintenance (ring corridor round a pipe block) | Vehicle Bay (parked vehicle, **extraction**) |

- **Population:** 6 guards, one per area (Research Lab, Break Room, Atrium, Maintenance, Vehicle Bay, Server Room), and 5 wall cameras.
- **Patrol schedules (M3C.2):** G1 (Research Lab) loops with looks down and left at (22,1) and a 1-activation wait at (17,5); G2 (Break Room) goes back and forth between (17,7) (wait 1), (22,7) and (22,10) (look left); G3 (Atrium) loops with looks up and right at (8,10); G4 (Maintenance) goes back and forth between (8,12) (wait 1), (15,12) and (15,16) (wait 1); G5 (Vehicle Bay) loops with a 2-activation wait at (21,15); G6 (Server Room) loops with a look down at (15,1).
- **Cameras (M3C.2):** stationary: CAM1 on the Loading Dock door, CAM4 on the Break Room floor and gap (range 4). Rotating: CAM2 on the Storage / Security Office wall (4,6), alternating Storage and Office; CAM3 on the Atrium / Server Room wall (11,6, range 3), alternating Atrium and Server Room; CAM5 on the Maintenance / Vehicle Bay wall (16,16), alternating east and west.
- **Doors (8):** 2 open, 5 closed, 1 locked. The Security Office's door to the Server Room is locked, so the office is reached only through Storage. The Research Lab has two entrances: the Break Room door and the Server Room door.
- **Routes:** four one-tile gaps join the bands. No single door or gap is required to reach the terminal or extraction (verified by test). Camera coverage makes some connections costly: the Atrium–Maintenance gap and the Loading Dock–Maintenance door are watched.
- **Completable undetected and without equipment:** a reference route that never raises Confirmed Intrusion is replayed by a test (regenerated for M3C.2).
- **Optional objective:** the security intelligence cabinet at (3,3) in the Security Office (§5.5). A second tested route collects it and still wins.

---

## 9. AI security commander

A **deterministic security commander** (M4) coordinates the existing guards when the facility receives an authorized incident report. It is part of the engine, needs no external runtime or model, and never changes movement, perception, alert or capture rules: it only decides which guards receive which report.

- **Input (authorized information only):** the incident tile from the report (guard sighting, camera sighting or discovery), the facility's view of its guards (position, state, current task; an incapacitated guard nobody has discovered looks like a patrolling guard) and the facility map. It never receives the player's position.
- **Roles:**
  - **Investigate:** the nearest available guards go to the reported tile: 2 for a player sighting (a guard already pursuing counts as one), 1 for a discovery.
  - **Intercept** (player sightings only): up to 2 guards hold the exits of the area around the incident (a cordon). An exit is a door, or a one-tile passage with no detour within 8 steps. The exit on the route to the extraction comes first, then the nearest. Only guards within 12 steps of an exit are sent.
  - **Everyone else keeps patrolling.**
- **Availability:** patrolling guards, and investigating guards whose current task has no higher priority (player sightings and interception posts rank above discoveries, which rank above noise). Pursuing, searching and known-incapacitated guards are never reassigned.
- **Execution:** assignments use the existing knowledge rule (§6.1): investigators receive the report itself; interceptors receive their post as a destination. They move, look around and resume patrol under the usual rules (§6.2, §6.4). On the map, a post reads `HOLD`.
- **Validation:** every plan is checked before use (known and available guards, no guard twice, investigators sent to the reported tile, interception posts are chokepoints and answer player sightings only, targets passable and reachable, role limits). An invalid plan is discarded and the report is broadcast instead (§6.7).
- **Determinism:** stateless; the same view and incident always give the same plan. Dispatches are logged (`dispatch` events for interceptors) and, like other guard knowledge changes, make earlier movement irreversible (§5.4).
- **Configuration:** `GameRules` group "Security commander (M4)": enable flag, investigators per incident type, number of interceptors, minimum exit distance, maximum interceptor distance.
- A language-model commander was evaluated and rejected (PROGRESS.md, "M4 LLM experiment").

---

## 10. Presentation

### 10.1 Visual direction

Dark cyberpunk atmosphere with minimalist tactical visuals: readable grid tiles, geometric/simplified sprites, subtle environmental lighting, clearly differentiated enemy vision indicators, consistent HUD panels.

**M5A direction (approved; facility-wide rollout pending visual review):** cinematic cyberpunk pixel art inspired by REPLACED, adapted to the top-down grid with simulated 3D depth through layered 2D artwork: walls with visible thickness (cap plus south face), dimensional furniture, machinery and doors that rise above their tile, contact shadows, soft additive lighting and restrained cyan, crimson, amber and violet neon. Art is 32 px per tile: original PNG sprite sheets and tilesets in `assets/art/` (bootstrapped by `tools/art/generate_art.gd`, then editable). Each area has its own theme (floor, wall-face decor, furniture, ambient light): Security Office (carpet, monitor walls, console desk, intelligence locker), Server Room (raised floor, racks), Research Lab (clean tiles, lab benches, terminal), Storage (concrete, shelving, crates), Atrium (stone, screens, pillars), Break Room (warm tiles, vending machines, table), Loading Dock (hazard bands, shutters), Maintenance (diamond plate, pipes, pump plant), Vehicle Bay (asphalt, lanes, security van, extraction lift pad). Objectives are real props (terminal, locker, lift pad) with a green chevron while pending. Characters are 32 x 48 sprites in four directions; guards wear light steel armour with crimson accents, the operative is dark with cyan accents. Objects and characters are drawn row by row so nearer rows overlap farther ones; every footprint is unchanged.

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

Since M5A the map is the fullscreen gameplay view and the HUD floats over it:
Minimal gameplay HUD (M5E; replaces the M5A top and bottom bars). Always visible, in the corners:
- **Status row** (top left): AP (number and pips), movement mode, alert level, and an *Objectives* toggle.
- **System buttons** (top right): security comms (L), controls (H / F1), HUD toggle (V), pause menu (Esc).
- **Command row** (bottom right): the contextual interaction (only when something is next to the player), undo (Z), patrol preview (P), the action wheel (Q) and **End Turn** (Space). Every button names its key.
- **Message ticker** (bottom left): the latest security message; clicking it opens the comms panel.
Expandable: the **objectives** panel (objective, files, optional intelligence, turn and phase), the **security comms** panel (event log, guard roster, undo status) and the **controls** panel (controls and map legend; it also opens by itself during targeting with the item's restrictions). A **banner** (top centre) appears only for the enemy phase, targeting (with *Confirm* / *Cancel*) and the mission result.
- **Action wheel** (Q, the wheel button or a short right click on the map): a radial menu that always opens at the centre of the screen, whatever opened it and wherever the cursor is, so the ring and its descriptions never clip (a description too long for the screen width uses a smaller font, down to 9 px). Six segments: Walk, Quiet, Sprint (with its length), Decoy, Stun, Takedown, each with an icon, AP cost, charges left and availability (unavailable gear is dimmed and the reason shown). Left click selects and closes; a click outside, a right click, Esc or Q closes it without acting. Right and middle drags still pan; during targeting a right click cancels instead.
- **HUD toggle** (V, remappable, or the HUD button): hides every row and panel except the banner and a minimal HUD: the AP counter and pips top left, and the action-wheel button (with its key) and the restore button bottom right. The fitted map then uses the whole screen.
- While the wheel is open it is the only thing under the mouse: the map shows no hover, tooltip or path preview and takes no clicks; a click outside the wheel only closes it.
- **Capture tiles** (D-45): the tile directly in front of each active guard has a red fill, hatching and red corner brackets (and a tooltip line), distinct from the vision cone.
- **On the map:** no persistent entity labels. Hovering a tile shows a tooltip (area, guard id, state and facing, camera rotation, door state, objective, who watches the tile). Contextual icons appear over guards only when they are not patrolling: `?` checking, `!` pursuing, `Z` down; a coloured ring under a guard marks its alert state.
- **Results:** the end banner and a `[RESULT]` log line state the outcome and whether the optional intelligence was collected; the results screen follows (§10.9).
- Menus, settings and the results screen: §10.9 (M5D).

### 10.4 Accessibility

Color is never the sole indicator of a gameplay state. Alert levels, guard states, vision cones, objectives and noise must also use text labels, icons, patterns or shapes.

### 10.5 Map presentation and scaling (D-28)

- The map fits the area between the HUD rows (44 px top, 56 px bottom at the baseline; the whole screen while the HUD is hidden) and is centred. Fitted tiles are whole pixels between 16 and 64 px, rounded down to a multiple of 8 for crisp art; at the 1280 × 720 baseline the 24 × 18 facility draws at 32 px per tile.
- **Zoom and pan (M5A):** mouse wheel or + / - zoom in steps (32, 48, 64, 96, 128 px) around the cursor or the centre; right or middle drag pans; 0 or Home returns to the fitted view. While zoomed, the view follows the player when they near the edge. An axis on which the whole grid fits stays centred.
- Markers, doors, overlays and patterns scale together. Text tags keep a minimum of 8 px.
- Resizing never changes the logical grid. Mouse targeting and drawing use the same pixel ↔ tile conversion.
- The guard roster (comms panel) shows two guards per line.

### 10.7 Animation and effects (M5B)

Animation is presentation only: the rules resolve instantly and deterministically; the visuals follow within a fraction of a second and never block input (a new action retargets them; they never lag more than 3 tiles).

- **Movement:** characters walk between tiles along their path (walk about 0.11 s per tile, quiet about 0.17 s with a crouched stance, sprint about 0.06 s with afterimages; guards about 0.14 s per tile). Four-frame directional walk cycles; a short idle breathing pose.
- **Guards:** turning (half-turns pass through a side facing), falling when stunned or taken down, getting up on recovery, lunging at capture.
- **Equipment:** decoy throw arc and expanding noise rings; stun bolt and flicker; takedown lunge and impact.
- **Doors:** panels slide open and closed (front doors from the jambs, side doors from the wall pocket).
- **Feedback:** "+ FILES" / "+ INTEL" with a burst at the terminal or locker; a "!" pop and red ring on detection (guard or camera); a screen-edge pulse when the alert rises (amber Suspicious, red Confirmed) and a flash of the alert indicator; capture shake and red pulse; an extraction beam lifting the operative out.
- Effects last 0.2 – 1.2 s. Restart snaps everything to the new state.

### 10.8 Sound and atmosphere (M5C)

Audio is presentation only: it follows the mission state and event log and never changes either.

- **Music:** an atmospheric synth score in two synchronised layers (24 s loop, A minor). The calm layer plays throughout; a tension layer (pulsing bass, muted hats) fades in at Suspicious and rises at Confirmed Intrusion while the calm layer recedes. Music falls silent on capture and settles back to the calm layer after extraction.
- **Ambience:** a looping facility hum (mains hum, air handling, distant relay ticks).
- **Movement:** one footstep per tile, timed with the animation: soft for walking, very soft for quiet movement, quick and sharp for sprinting.
- **Interaction:** door open and close (servo and hiss), terminal download (data chirps and a confirmation), intelligence collection (drawer and chime).
- **Equipment:** decoy throw and electronic lure where it lands, stun zap, takedown impact, a body fall after both.
- **Security:** a sting on detection (guard sighting, camera, discovered takedown; once per update), warning beeps when the alert rises to Suspicious, a siren whoop at Confirmed Intrusion, a soft all-clear when it returns to Normal, a heavy capture hit, a rising extraction chime.
- **Guard sounds** (guards opening doors, getting up) fade with distance from the player and are silent beyond 18 tiles.
- **Interface:** clicks for mode changes, panels and target cycling; target on / cancel sweeps; a low buzz for every refused action; end-turn and new-turn cues; an undo cue (undo makes no footsteps); a confirmation on restart.
- **Volume:** three buses, **Music**, **Ambience** and **SFX** (interface sounds included), each with a linear 0-100 % control (`scenes/audio/audio_settings.gd`); 0 mutes the bus. The mix balance is built in, so 100 % is the intended level. The settings menu and saving the levels are part of M5D.
- **Assets:** original, synthesised by `tools/audio/generate_audio.gd` (deterministic; no samples or third-party material); see `assets/audio/LICENSE.md`.

### 10.6 Patrol and camera preview (M3C.2, D-29, D-36)

- **Patrol preview** (key **P** since M5E, or the *Patrols* button; on demand, available in every phase and while targeting; presentation only): for each **patrolling** guard, a dashed path through its next 6 scheduled activations, with activation numbers on the tiles (several numbers on one tile = a stop), look facings as short ticks, and a diamond on its next waypoint tagged `W<id>` and, if it has a stop, `WAIT n` or `LOOK n`.
- The forecast is produced by the same patrol code on a copy of the guard, assuming no interference (other guards, the player, new information). Guards that are investigating, searching, pursuing or incapacitated show **OFF ROUTE** instead: their movement is not predictable from the schedule.
- **Rotating cameras** are tagged `ROT`. A hollow wedge shows the facing after the next enemy phase, and dashed outlines mark the tiles that will newly enter coverage.

### 10.9 Menus, settings and mouse movement (M5D)

- **Flow:** the game starts at the **main menu** (Start Mission, Settings, How to Play, Credits, Exit) over a dimmed live view of the facility. Start Mission opens the **mission briefing** (M5E: a two-line narrative, objective cards for the primary and optional objectives, security-intelligence cards with counts from the level data, loadout tiles with costs and charges from the rules), then the mission. Screen changes fade through black (0.25 s each way).
- **Pause menu** (Esc or the *Menu* button when no panel, targeting or confirmation is open): Resume, Restart Mission, Settings, Return to Main Menu. The game is paused (no enemy phase, animation or input); music continues. Returning to the main menu mid-mission asks for confirmation.
- **Results** (1.6 s after the mission ends, so the capture or extraction plays): *Extraction successful* or *Operative captured*, with turns, files, optional intel, highest alert, times detected, guards neutralised and gear used (read from the final state and event log; no score, D-12). Retry Mission or Main Menu.
- **Restart confirmation (D-46):** R, the Restart button or the pause menu ask "Restart mission?" while a mission is in progress (a later turn or AP spent); Enter / Y confirms, Esc / N cancels. Before any action and after the mission has ended, restart is immediate.
- **Settings** (apply at once, saved to `user://settings.cfg`): display mode **Fullscreen** (default, exclusive), **Borderless window** or **Windowed**; window size for windowed mode (1280 x 720 up to 3840 x 2160, limited to the screen); **VSync**; **interface scale** 80-130 % (the largest keeps the full HUD inside 1280 x 720); **Music**, **Ambience** and **Effects and interface** volume. Restore Defaults. Invalid saved values fall back to defaults.
- **Resolution:** the interface keeps its 1280 x 720 layout, scaled to the window; text and panels render at native resolution. The map snaps tile size and position to the screen's physical pixels, so pixel art stays even at every resolution. Inside the editor's embedded Game view the display options are disabled, because that view keeps its own window.
- **Controls** (Settings > Controls): every keyboard action is listed with its key. Select one and press the new key, or Esc to cancel. A key can belong to only one action, so a key already in use is refused with the name of its action. Esc, Enter, Tab and Y / N are fixed. The arrow keys, F1 and keypad zoom keys are fixed extra keys and are also refused. Custom keys are saved in `user://settings.cfg` and applied at launch; unknown, malformed, reserved or conflicting saved entries fall back to the defaults. Reset to Defaults restores all keys. The HUD buttons, the Help panel and How to Play always show the active keys. Undo defaults to **Z**, a key not used by anything else; Ctrl+Z still works because modifiers are ignored.
- **How to Play** (M5E field manual): tabs **Movement**, **Stealth**, **Gear** and **Controls** (click a tab or Left / Right). The first three hold short cards, each with an illustration drawn from the game's own sprites, colours and capture-tile marking; card texts name the active keys and the rule values from the configuration. **Controls** lists every control group with key caps (scrollable). The in-game Help panel is generated from the same controls reference. **Credits** list the project's original work and the Godot Engine licence and third-party components.
- **Mouse movement (D-24):** left-clicking a map tile moves there in the current mode with the same commands as the keyboard, one validated step at a time: walk and quiet move follow the shortest path of enterable tiles (no walls, closed doors or active guards); sprint only in a straight line up to the selected length. Movement stops when the AP runs out (the log says how many tiles remain), when a step is refused, or when anything reacts (a new event, e.g. a sighting or noise response), so a click never does more than the same keys would. Clicking a closed or locked door, the terminal or the intelligence next to the player uses it (as E while facing it). Hovering shows the path: solid dots for this turn's AP, hollow amber dots beyond, a ring on the destination. **Safe paths (M5E):** mouse paths never cross a capture tile (D-45); a destination reachable only through one, or a capture tile itself, is refused and its route previewed with red crosses and a red X. Keyboard movement stays deliberate: a key step onto a capture tile is allowed and captures. Targeting keeps its own click selection.
- **Mouse-only play (M5E):** every gameplay function has a mouse path: movement and interactions (map clicks), modes and gear (wheel), targeting (clicks, *Confirm* / *Cancel*, right click), undo, patrol preview, panels, End Turn and the pause menu (HUD buttons), zoom and pan (wheel, drag), menus (buttons). Only key remapping needs a keyboard.

---

## 11. Out of scope for initial release

Multiple missions, multiplayer, lethal combat, procedural map generation, non-Windows platforms. Replayability mechanism within the single mission: [D-13].
