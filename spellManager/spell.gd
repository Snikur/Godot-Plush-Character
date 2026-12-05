class_name Spell
extends SpellResource

## Base class for all castable spells.
## Extends SpellResource (metadata) and adds casting logic + effect composition.
## Concrete spells override cast() and activate() for custom behavior,
## or rely on the @export effects array for data-driven composition.

@export_group("Effects")
@export var effects: Array[SpellEffect]

## Override in subclasses or use the effects array.
## Called on the server; effects are applied server-authoritatively.
func cast(owner: SpellManager, index: int) -> void:
	if effects.is_empty():
		return

	var direction: Vector3 = owner.source.skin.global_basis.z if owner.source else Vector3.FORWARD
	var params: Dictionary = {
		"caster": owner.source,
		"target": owner.target,
		"owner": owner,
		"index": index,
		"direction": direction,
		"origin": owner.source.global_position if owner.source else Vector3.ZERO
	}

	for effect in effects:
		if effect:
			effect.apply(params)

## Override in subclasses for toggle-on behavior.
func activate(owner: SpellManager) -> void:
	is_activated = true

## Serialize all effects for network replication.
func get_network_data() -> Dictionary:
	var effect_data: Array[Dictionary] = []
	for effect in effects:
		if effect:
			effect_data.append(effect.get_network_data())
	return {
		"spell_name": name,
		"effects": effect_data
	}
