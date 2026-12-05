class_name SpellEffect
extends Resource

## Abstract base for composable spell effects.
## Each concrete effect handles one atomic behavior (damage, buff, teleport, etc.).
## Spells stack multiple effects to produce their full behavior.

enum TargetType {
	CASTER,       ## The player who cast the spell
	TARGET,       ## The enemy/target the spell was aimed at
	POSITION      ## A specific world position
}

## Called by Spell.cast() to execute this effect.
## Override in subclasses.
## params carries runtime data: target node, position, damage, duration, etc.
func apply(params: Dictionary) -> void:
	push_error("SpellEffect.apply() not overridden — use a concrete effect subclass.")

## Serialize effect parameters for network replication.
## Override in subclasses to include any data remote peers need.
func get_network_data() -> Dictionary:
	return {
		"effect_type": get_script().get_class()
	}
