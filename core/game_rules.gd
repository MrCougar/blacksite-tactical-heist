extends Resource
## Configurable gameplay defaults (GDD §4–§6). Values are defaults, not fixed rules.
## Injected into the simulation so tests and future balance passes can override them.

@export_group("Player")
@export var ap_per_turn: int = 3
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
