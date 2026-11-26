extends Resource
## Configurable gameplay defaults (GDD §4–§6). Values are defaults, not fixed rules.
## Injected into the simulation so tests and future balance passes can override them.

@export_group("Player")
@export var ap_per_turn: int = 4
@export var walk_cost: int = 1
@export var quiet_cost: int = 2
@export var sprint_cost: int = 2
@export var sprint_max_tiles: int = 3
@export var terminal_cost: int = 2

@export_group("Noise radii (traversable tiles, D-02)")
@export var noise_walk: int = 1
@export var noise_quiet: int = 0
@export var noise_sprint: int = 4
@export var noise_terminal: int = 1

@export_group("Guard perception (D-04)")
@export var vision_range: float = 5.0
@export var vision_fov_degrees: float = 90.0

@export_group("Guard movement per activation (D-14)")
@export var move_patrol: int = 1
@export var move_investigate: int = 1
@export var move_pursue: int = 2
@export var move_search: int = 2

@export_group("Guard search (D-03)")
## Activations spent looking around after reaching a search/investigation destination.
@export var search_budget: int = 3
## Consecutive activations without progress before a destination is abandoned.
@export var max_stalled_activations: int = 3

@export_group("Equipment (D-06, D-07, D-32)")
@export var decoy_charges: int = 2
@export var decoy_cost: int = 1
## Manhattan distance from the player.
@export var decoy_range: int = 4
@export var decoy_noise: int = 5
@export var stun_charges: int = 1
@export var stun_cost: int = 2
## Manhattan distance from the player.
@export var stun_range: int = 2
@export var stun_noise: int = 2
## Complete enemy phases the target stays incapacitated.
@export var stun_duration: int = 2
@export var takedown_cost: int = 2
@export var takedown_noise: int = 0
@export var takedown_duration: int = 3

@export_group("Facility security (D-08, D-09, D-10)")
## Look-around activations at alert level 2 (Confirmed Intrusion); level 0-1 use search_budget.
@export var search_budget_confirmed: int = 5
## Consecutive uneventful enemy phases before Suspicious returns to Normal.
@export var alert_decay_phases: int = 2
@export var camera_range: float = 5.0
@export var camera_fov_degrees: float = 90.0
@export var door_cost: int = 1
## Noise at the acting character's tile when the player opens or closes a door.
@export var door_noise: int = 2

@export_group("Secondary objective (D-38)")
@export var intel_cost: int = 2
## Noise at the player's tile when collecting the intelligence (same as the terminal).
@export var intel_noise: int = 1

@export_group("Security commander (M4)")
## Coordinated response to authorized incidents (GDD §6.7, §9). When false, every report is
## broadcast to all active guards (the M2/M3 behaviour, also used if a plan fails validation).
@export var commander_enabled: bool = true
## Guards sent to the incident tile, including guards already pursuing or heading there.
@export var commander_investigators_sighting: int = 2
@export var commander_investigators_discovery: int = 1
## Guards sent to chokepoints between a sighting and the extraction / terminal routes.
@export var commander_interceptors: int = 2
## An interception point is the first chokepoint at least this many tiles from the incident.
@export var commander_intercept_min_distance: int = 3
## Interceptors are chosen only among guards within this path distance of the point.
@export var commander_intercept_max_guard_distance: int = 12
