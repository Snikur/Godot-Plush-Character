class_name SprintSpell
extends Spell

## Doubles the caster's run speed for a short duration.

func _init() -> void:
	cooldown = 0.5
	name = &"Sprint"
	description = &"Double your run speed for 2 seconds."
	texture = preload("res://spellManager/spells/Sprint/trallgard.png")

func cast(owner: SpellManager, index: int) -> void:
	if not is_instance_valid(owner.source):
		return

	owner.source.speed_modifier += 2.0
	owner.get_tree().create_timer(2.0).timeout.connect(func() -> void:
		owner.source.speed_modifier -= 2.0
	)
