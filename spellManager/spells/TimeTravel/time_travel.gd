class_name TimeTravelSpell
extends Spell

## Toggle spell: first cast marks a location, second cast teleports back to it.

var original_position: Vector3

func _init() -> void:
	cooldown = 60.0
	is_activate_spell = true
	name = &"Time Travel"
	description = &"Mark a location, then teleport back to it."
	texture = preload("res://spellManager/spells/TimeTravel/craftingmarissa.png")
	activated_texture = preload("res://spellManager/spells/TimeTravel/craftingmarissa_inverted.png")

func cast(owner: SpellManager, index: int) -> void:
	if not is_instance_valid(owner.source):
		print("no owner target on timetravel")
		return

	owner.source.global_position = original_position

func activate(owner: SpellManager) -> void:
	super.activate(owner)
	if is_instance_valid(owner.source):
		original_position = owner.source.global_position
	else:
		print("no owner target on timetravel")
