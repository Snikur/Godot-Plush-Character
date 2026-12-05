class_name SpellResource
extends Resource

## Base metadata resource for all spells.
## Contains only display/data fields — no UI coupling, no casting logic.

@export_group("Display")
@export var name: String = ""
@export var description: String = ""
@export var texture: Texture2D = null
@export var activated_texture: Texture2D = null

@export_group("Timing")
@export var cooldown: float = 0.0
@export var max_charges: int = 1
@export var is_activate_spell: bool = false

@export_group("Scene References")
@export var spell_scene: PackedScene = null
@export var vfx_scene: PackedScene = null

## Runtime state (not serialized)
var charges: int = 0
var is_activated: bool = false

func _init() -> void:
	charges = max_charges if not is_activate_spell else 1
