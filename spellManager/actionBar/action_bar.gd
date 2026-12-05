extends HBoxContainer

@export var default_spells: Array[Spell]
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

	# Populate default spells
	for i in default_spells.size():
		if i < slots.size():
			slots[i].spell = default_spells[i]
			spellbook_grid.add_spell(default_spells[i])

	# Register spells with the SpellManager parent
	var _owner: SpellManager = get_parent().get_parent()
	if _owner is SpellManager:
		for spell in default_spells:
			_owner.spells.append(spell)

func add_spell(new_spell: Spell) -> void:
	for slot in slots:
		if slot.spell == null:
			slot.spell = new_spell
			spellbook_grid.add_spell(new_spell)

			# Register with SpellManager
			var _owner: SpellManager = get_parent().get_parent()
			if _owner is SpellManager:
				_owner.spells.append(new_spell)
			break
