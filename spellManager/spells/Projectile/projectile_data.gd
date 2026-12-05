class_name ProjectileData
extends Resource

## Configurable data for a projectile spell.
## Each projectile spell variant (Fireball, Frostbolt, etc.) has its own .tres.

@export_group("Movement")
@export var speed: float = 10.0
@export var arc_gravity: float = 0.0  ## Downward gravity for arc trajectory (0 = straight)

@export_group("Combat")
@export var damage: float = 10.0
@export var pierce_count: int = 0  ## 0 = stop on first hit, N = hit N additional targets

@export_group("Impact")
@export var aoe_radius: float = 0.0  ## 0 = no AoE, >0 = radius to damage area on impact

@export_group("VFX")
@export var vfx_scene: PackedScene = null

@export_group("Behavior")
@export var is_homing: bool = false  ## Scaffolding: homing toward nearest enemy
