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

## Runtime state (not serialized).
## `charges` lazy-initializes to the spell's full charge pool on first read.
## An _init()-based init is unreliable: subclasses that define their own _init()
## (Blink, Sprint, TimeTravel) do not chain to SpellResource._init(), and .tres
## property application happens after _init() — so a stored initial value would
## be wrong (Frostbolt) or missing (charges stuck at 0, blocking the cast).
## The server keeps authoritative pools in SpellManager._spell_charges; this is
## the client/UI mirror.
var _charges: int = -1
var charges: int:
	get:
		if _charges < 0:
			_charges = max_charges if not is_activate_spell else 1
		return _charges
	set(value):
		_charges = value

var is_activated: bool = false
