class_name SprintSpell
extends Spell

## Grants the caster a temporary speed buff through the Buffs registry.
## The registry replicates the buff to the caster's owner peer (where movement
## is simulated) and feeds the buff UI.

func _init() -> void:
	cooldown = 0.5
	name = &"Sprint"
	description = &"Boost your run speed for 2 seconds."
	texture = preload("res://spellManager/spells/Sprint/trallgard.png")

func cast(owner: SpellManager, index: int) -> void:
	if not is_instance_valid(owner.source):
		return
	Buffs.apply_buff(owner.source, &"speed", 2.0, 2.0, false)
