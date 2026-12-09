extends HBoxContainer

@onready var spellbook_grid: GridContainer = %SpellGridContainer

var slots: Array[SpellTextureButton]

func _ready() -> void:
	init.call_deferred()

func init() -> void:
	slots = []
	for child in get_children():
		if child is SpellTextureButton:
			slots.append(child as SpellTextureButton)

	# Assign key bindings and slot indices
	for i in slots.size():
		slots[i].change_key = str(i + 1)
		slots[i].slot_index = i

	# Fill slots + spellbook from the SpellManager's registered spells (the
	# source of truth). Registration lives in SpellManager._ready/add_spell —
	# this node is UI-only and is freed on remote puppets, so it never registers.
	var _owner: SpellManager = get_parent().get_parent()
	if _owner is SpellManager:
		for i in slots.size():
			if i < _owner.spells.size():
				slots[i].spell = _owner.spells[i]
				spellbook_grid.add_spell(_owner.spells[i])

func add_spell(new_spell: Spell) -> void:
	for slot in slots:
		if slot.spell == null:
			slot.spell = new_spell
			spellbook_grid.add_spell(new_spell)
			break

## Update a slot's charge counter. SpellManager calls this when the server
## pushes an authoritative charge count (consume/regen) for a spell.
func update_charge_display(spell_idx: int, charges: int) -> void:
	if spell_idx < 0 or spell_idx >= slots.size():
		return
	slots[spell_idx].set_charges_display(charges)