class_name TimeTravelSpell
extends Spell

## Toggle spell: first activation marks a location, next cast teleports back.
## Owner-executed: the mark and the teleport both happen on the caster's peer,
## where the player's position is actually simulated.

var marked_position: Vector3
var is_marked: bool = false

func _init() -> void:
	cooldown = 60.0
	is_activate_spell = true
	run_on_owner = true
	name = &"Time Travel"
	description = &"Mark a location, then teleport back to it."
	texture = preload("res://spellManager/spells/TimeTravel/craftingmarissa.png")
	activated_texture = preload("res://spellManager/spells/TimeTravel/craftingmarissa_inverted.png")

func cast(owner: SpellManager, index: int) -> void:
	if not is_instance_valid(owner.source):
		push_warning("TimeTravel: no owner source")
		return
	if not is_marked:
		push_warning("TimeTravel: cast without a marked position")
		return
	owner.source.global_position = marked_position
	is_marked = false

func activate(owner: SpellManager) -> void:
	super.activate(owner)
	if is_instance_valid(owner.source):
		marked_position = owner.source.global_position
		is_marked = true
	else:
		push_warning("TimeTravel: no owner source to mark")
