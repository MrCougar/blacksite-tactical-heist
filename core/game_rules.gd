extends Resource
## Configurable gameplay defaults for M1. Values are defaults, not fixed rules (GDD §4, §5).
## Injected into the simulation so tests and future balance passes can override them.

@export var ap_per_turn: int = 3
@export var walk_cost: int = 1
@export var terminal_cost: int = 2
